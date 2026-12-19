import 'dart:io';
import 'operation_models.dart';
import 'operation_path_utils.dart';
import 'operation_recovery_journal.dart';

enum OperationReconciliationIssueType {
  pendingRecovery,
  orphanedRecoveryRecord,
  inconsistentRecoveryRecord,
  unrecordedCompletion,
  missingRecoveryRecord,
  interruptedOperation,
}

class OperationReconciliationIssue {
  final OperationReconciliationIssueType type;
  final String operationId;
  final String message;
  final String? source;
  final String? recoveryRecordId;

  const OperationReconciliationIssue({
    required this.type,
    required this.operationId,
    required this.message,
    this.source,
    this.recoveryRecordId,
  });
}

class OperationReconciliationResult {
  final List<OperationSnapshot> operations;
  final List<OperationReconciliationIssue> issues;
  final List<OperationRecoveryRecord> orphanedRecords;

  final int reconciledOperations;
  final int verifiedCompletedSources;

  OperationReconciliationResult({
    required Iterable<OperationSnapshot> operations,
    required Iterable<OperationReconciliationIssue> issues,
    required Iterable<OperationRecoveryRecord> orphanedRecords,
    required this.reconciledOperations,
    required this.verifiedCompletedSources,
  })  : operations = List.unmodifiable(operations),
        issues = List.unmodifiable(issues),
        orphanedRecords = List.unmodifiable(orphanedRecords);

  bool get hasIssues => issues.isNotEmpty;

  bool get hasOrphanedRecords => orphanedRecords.isNotEmpty;

  bool get hasPendingRecovery => issues.any(
        (issue) =>
            issue.type == OperationReconciliationIssueType.pendingRecovery,
      );

  bool get hasInconsistentRecords => issues.any(
        (issue) =>
            issue.type ==
                OperationReconciliationIssueType.inconsistentRecoveryRecord ||
            issue.type ==
                OperationReconciliationIssueType.missingRecoveryRecord,
      );

  bool get hasUnrecordedCompletions => issues.any(
        (issue) =>
            issue.type == OperationReconciliationIssueType.unrecordedCompletion,
      );

  bool get requiresInspection => hasIssues || hasOrphanedRecords;

  // This is only a reconciliation eligibility check.
  // It does not independently authorize file deletion.
  bool get canConsiderImportCleanup => !requiresInspection;
}

class OperationReconciliationService {
  OperationReconciliationService._();

  static OperationReconciliationResult reconcile({
    required Iterable<OperationSnapshot> operations,
    required OperationRecoveryJournal journal,
  }) {
    if (!journal.isInitialized || journal.isWriteBlocked) {
      throw StateError(
        'The recovery journal is unavailable. '
        'Startup reconciliation cannot continue.',
      );
    }

    final history = <String, OperationSnapshot>{};

    final issues = <OperationReconciliationIssue>[];

    final orphanedRecords = <OperationRecoveryRecord>[];

    final groupedRecords = <String, List<OperationRecoveryRecord>>{};

    int reconciledOperations = 0;
    int verifiedCompletedSources = 0;

    // Validate operation identity before reconciliation.
    for (final operation in operations) {
      final id = operation.request.id;

      if (id.trim().isEmpty || history.containsKey(id)) {
        throw StateError(
          'Invalid or duplicate operation identity.',
        );
      }

      history[id] = operation;
    }

    // Capture a consistent in-memory journal snapshot.
    final records = journal.records;

    for (final record in records) {
      groupedRecords
          .putIfAbsent(
            record.operationId,
            () => <OperationRecoveryRecord>[],
          )
          .add(record);

      if (!history.containsKey(record.operationId)) {
        orphanedRecords.add(record);

        issues.add(
          OperationReconciliationIssue(
            type: OperationReconciliationIssueType.orphanedRecoveryRecord,
            operationId: record.operationId,
            source: record.sourcePath,
            recoveryRecordId: record.id,
            message: record.requiresAttention
                ? 'An unfinished recovery record has '
                    'no matching operation history.'
                : 'A terminal recovery record has '
                    'no matching operation history.',
          ),
        );
      }
    }

    final reconciled = <OperationSnapshot>[];

    for (final operation in history.values) {
      final operationRecords = groupedRecords[operation.request.id] ??
          const <OperationRecoveryRecord>[];

      final outcome = _reconcileOperation(
        operation: operation,
        records: operationRecords,
        journal: journal,
        issues: issues,
      );

      reconciled.add(outcome.operation);

      verifiedCompletedSources += outcome.verifiedCompletedSources;

      if (outcome.changed) {
        reconciledOperations++;
      }
    }

    return OperationReconciliationResult(
      operations: reconciled,
      issues: issues,
      orphanedRecords: orphanedRecords,
      reconciledOperations: reconciledOperations,
      verifiedCompletedSources: verifiedCompletedSources,
    );
  }

  // --------------------------------------------------
  // Individual operation reconciliation.
  // --------------------------------------------------

  static _ReconciledOperation _reconcileOperation({
    required OperationSnapshot operation,
    required List<OperationRecoveryRecord> records,
    required OperationRecoveryJournal journal,
    required List<OperationReconciliationIssue> issues,
  }) {
    final request = operation.request;

    final result = operation.result;

    final verifiedSources = <String>{};

    bool inconsistent = false;
    bool pendingRecovery = false;
    bool unrecordedCompletion = false;

    final matchedRecords = <String, List<OperationRecoveryRecord>>{};

    for (final record in records) {
      final item = _matchingItem(
        request,
        record,
      );

      if (item == null || !_matchesOperation(request, record)) {
        inconsistent = true;

        issues.add(
          OperationReconciliationIssue(
            type: OperationReconciliationIssueType.inconsistentRecoveryRecord,
            operationId: request.id,
            source: record.sourcePath,
            recoveryRecordId: record.id,
            message: 'The recovery record does not '
                'match its saved operation request.',
          ),
        );

        continue;
      }

      matchedRecords
          .putIfAbsent(
            item.source,
            () => <OperationRecoveryRecord>[],
          )
          .add(record);

      if (record.requiresAttention) {
        pendingRecovery = true;

        issues.add(
          OperationReconciliationIssue(
            type: OperationReconciliationIssueType.pendingRecovery,
            operationId: request.id,
            source: item.source,
            recoveryRecordId: record.id,
            message: record.message ?? 'The transaction did not finish safely.',
          ),
        );
      }
    }

    // Check existing history references against
    // the persistent recovery journal.
    if (result != null) {
      for (final recovery in result.recoveryItems) {
        final recordId = recovery.recoveryRecordId;

        if (recordId == null || recordId.isEmpty) {
          // Some backends cannot provide a journal ID.
          pendingRecovery = true;
          continue;
        }

        final record = journal.recordById(recordId);

        if (record == null ||
            record.operationId != request.id ||
            !_matchesBackend(request, record) ||
            record.type != request.type ||
            !_sameSource(
              record.sourcePath,
              recovery.source,
              request.backend,
            )) {
          inconsistent = true;

          issues.add(
            OperationReconciliationIssue(
              type: OperationReconciliationIssueType.missingRecoveryRecord,
              operationId: request.id,
              source: recovery.source,
              recoveryRecordId: recordId,
              message: 'A recovery reference is missing '
                  'or does not match its operation.',
            ),
          );
        }
      }
    }

    // Evaluate source-level completion evidence.
    for (final entry in matchedRecords.entries) {
      final source = entry.key;
      final sourceRecords = entry.value;

      final completed = sourceRecords
          .where(
            (record) => record.hasVerifiedCompletion,
          )
          .toList();

      final hasPending = sourceRecords.any(
        (record) => record.requiresAttention,
      );

      if (completed.length > 1) {
        inconsistent = true;

        issues.add(
          OperationReconciliationIssue(
            type: OperationReconciliationIssueType.inconsistentRecoveryRecord,
            operationId: request.id,
            source: source,
            message: 'Multiple completed transactions '
                'exist for the same operation source.',
          ),
        );

        continue;
      }

      if (completed.isEmpty || hasPending) {
        continue;
      }

      verifiedSources.add(source);

      final explicitlySuccessful = result?.isSourceSuccessful(source) ?? false;

      final aggregateCompletion =
          operation.status == OperationStatus.completed &&
              result != null &&
              result.successfulItems == request.totalItems &&
              !result.hasErrors &&
              !result.hasSkippedItems &&
              !result.requiresRecovery;

      // Aggregate completion is only accepted as
      // consistent history when every item succeeded.
      // It is not converted into new source-level
      // success evidence.
      if (!explicitlySuccessful && !aggregateCompletion) {
        unrecordedCompletion = true;

        issues.add(
          OperationReconciliationIssue(
            type: OperationReconciliationIssueType.unrecordedCompletion,
            operationId: request.id,
            source: source,
            recoveryRecordId: completed.single.id,
            message: 'The journal contains verified '
                'completion evidence that is not fully '
                'represented in operation history.',
          ),
        );
      }
    }

    // Import success must have matching journal evidence.
    if (request.backend == OperationBackend.fileImport && result != null) {
      for (final source in result.successfulSources) {
        if (!verifiedSources.contains(source)) {
          inconsistent = true;

          issues.add(
            OperationReconciliationIssue(
              type: OperationReconciliationIssueType.missingRecoveryRecord,
              operationId: request.id,
              source: source,
              message: 'A successful import source has '
                  'no matching verified completion record.',
            ),
          );
        }
      }
    }

    // Never automatically turn an uncertain operation
    // into a successful operation.
    //
    // Preserve the original result and historical counts.
    // The manager will separately handle retry lineage
    // and persistence validation.
    if (pendingRecovery || inconsistent || unrecordedCompletion) {
      final status = pendingRecovery
          ? OperationStatus.requiresRecovery
          : OperationStatus.interrupted;

      final message = pendingRecovery
          ? 'Startup reconciliation found unfinished '
              'recovery transactions. Inspection is required.'
          : inconsistent
              ? 'Startup reconciliation found inconsistent '
                  'operation or recovery history.'
              : 'Verified transaction evidence was found '
                  'after an incomplete history update. '
                  'Review before retrying.';

      final updated = _withAttentionStatus(
        operation,
        status: status,
        message: message,
      );

      return _ReconciledOperation(
        operation: updated,
        changed: true,
        verifiedCompletedSources: verifiedSources.length,
      );
    }

    // Restored active operations must never resume
    // automatically after an unexpected shutdown.
    if (!operation.isTerminal) {
      issues.add(
        OperationReconciliationIssue(
          type: OperationReconciliationIssueType.interruptedOperation,
          operationId: request.id,
          message: 'An active operation was restored '
              'after application shutdown.',
        ),
      );

      return _ReconciledOperation(
        operation: _withAttentionStatus(
          operation,
          status: OperationStatus.interrupted,
          message: 'The operation was interrupted by '
              'application shutdown. Review before retrying.',
        ),
        changed: true,
        verifiedCompletedSources: verifiedSources.length,
      );
    }

    if (operation.needsAttention) {
      issues.add(
        OperationReconciliationIssue(
          type: operation.requiresRecovery
              ? OperationReconciliationIssueType.pendingRecovery
              : OperationReconciliationIssueType.interruptedOperation,
          operationId: request.id,
          message: operation.errorMessage ??
              'This operation still requires inspection.',
        ),
      );
    }

    return _ReconciledOperation(
      operation: operation,
      changed: false,
      verifiedCompletedSources: verifiedSources.length,
    );
  }

  // --------------------------------------------------
  // Operation and recovery record identity checks.
  // --------------------------------------------------

  // ZIP and document publication uses the platform transfer transaction. Match its
  // exact staged source, destination parent and operation-specific workspace.
  static bool _matchesBackend(
      OperationRequest request, OperationRecoveryRecord record) {
    if (request.backend != OperationBackend.conversion &&
        request.backend != OperationBackend.document &&
        request.backend != OperationBackend.zipCreate &&
        request.backend != OperationBackend.zipExtract)
      return request.backend == record.backend;
    final parent = File(record.sourcePath).parent;
    return request.destination != null &&
        request.type == OperationType.copy &&
        record.backend ==
            (Platform.isAndroid
                ? OperationBackend.androidSharedStorage
                : OperationBackend.windows) &&
        OperationPathUtils.samePath(parent.parent.path, request.destination!) &&
        OperationPathUtils.basename(parent.path)
            .startsWith(request.backend == OperationBackend.conversion
                ? '.sv-convert-${request.id}-'
                : request.backend == OperationBackend.document
                    ? '.sv-doc-${request.id}-'
                    : '.sv-zip-${request.id}-');
  }

  static bool _matchesOperation(
    OperationRequest request,
    OperationRecoveryRecord record,
  ) {
    if (request.id != record.operationId ||
        !_matchesBackend(request, record) ||
        request.type != record.type) {
      return false;
    }

    if (request.type != OperationType.copy &&
        request.type != OperationType.move) {
      return false;
    }

    final destination = request.destination;

    if (destination == null || destination.trim().isEmpty) {
      return false;
    }

    if (request.backend == OperationBackend.androidSaf) {
      // SAF document relationships cannot be validated
      // using ordinary filesystem path comparisons.
      return false;
    }

    // The final destination must be an immediate
    // child of the requested destination directory.
    // Keep-both names may differ from the original.
    try {
      final normalizedTarget = OperationPathUtils.normalize(
        record.destinationPath,
      );

      final normalizedDestination = OperationPathUtils.normalize(destination);

      if (!OperationPathUtils.isInside(
        normalizedTarget,
        normalizedDestination,
      )) {
        return false;
      }

      final prefix = normalizedDestination.endsWith('/')
          ? normalizedDestination
          : '$normalizedDestination/';

      if (!normalizedTarget.startsWith(prefix)) {
        return false;
      }

      final relative = normalizedTarget.substring(prefix.length);

      return relative.isNotEmpty && !relative.contains('/');
    } catch (_) {
      return false;
    }
  }

  static OperationItem? _matchingItem(
    OperationRequest request,
    OperationRecoveryRecord record,
  ) {
    final matches = request.items
        .where(
          (item) =>
              item.isDirectory == record.isDirectory &&
              _sameSource(
                item.source,
                record.sourcePath,
                request.backend,
              ),
        )
        .toList();

    if (matches.length != 1) {
      return null;
    }

    return matches.single;
  }

  static bool _sameSource(
    String first,
    String second,
    OperationBackend backend,
  ) {
    if (first.trim().isEmpty || second.trim().isEmpty) {
      return false;
    }

    if (backend == OperationBackend.androidSaf) {
      return first == second;
    }

    try {
      return OperationPathUtils.samePath(
        first,
        second,
      );
    } catch (_) {
      return false;
    }
  }

  // --------------------------------------------------
  // Conservative history state updates.
  // --------------------------------------------------

  static OperationSnapshot _withAttentionStatus(
    OperationSnapshot operation, {
    required OperationStatus status,
    required String message,
  }) {
    final previous = operation.progress;

    return OperationSnapshot(
      request: operation.request,
      status: status,
      capabilities: operation.capabilities,
      result: operation.result,
      conflict: null,
      startedAt: operation.startedAt,
      finishedAt: operation.finishedAt ?? DateTime.now(),
      errorMessage: message,
      progress: OperationProgress(
        processedBytes: previous.processedBytes,
        totalBytes: previous.totalBytes,
        completedItems: previous.completedItems,
        failedItems: previous.failedItems,
        skippedItems: previous.skippedItems,
        recoveryRequiredItems: previous.recoveryRequiredItems,
        totalItems: previous.totalItems,
        bytesPerSecond: 0,
        currentItem: null,
        elapsed: previous.elapsed,
      ),
    );
  }
}

class _ReconciledOperation {
  final OperationSnapshot operation;
  final bool changed;
  final int verifiedCompletedSources;

  const _ReconciledOperation({
    required this.operation,
    required this.changed,
    required this.verifiedCompletedSources,
  });
}
