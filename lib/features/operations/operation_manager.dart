import 'dart:async';

import 'package:flutter/foundation.dart';

import '../files/file_import_service.dart';

import 'operation_controller.dart';
import 'operation_executor.dart';
import 'operation_models.dart';
import 'operation_path_utils.dart';
import 'operation_persistence.dart';
import 'operation_recovery_journal.dart';
import 'operation_reconciliation_service.dart';

class OperationManager extends ChangeNotifier {
  OperationManager({
    required OperationExecutorRegistry registry,
    OperationPersistence? persistence,
    bool enableImportCleanup = false,
  })  : _registry = registry,
        _persistence = persistence ?? OperationPersistence(),
        _importCleanupEnabled = enableImportCleanup;

  final OperationExecutorRegistry _registry;
  final OperationPersistence _persistence;

  final OperationRecoveryJournal _journal = OperationRecoveryJournal.instance;

  final bool _importCleanupEnabled;

  final Map<String, OperationSnapshot> _operations = {};

  final List<String> _queue = [];

  OperationController? _activeController;
  String? _activeOperationId;

  bool _processing = false;
  bool _disposed = false;
  bool _initialized = false;
  bool _initializing = false;
  bool _persistenceBlocked = false;
  bool _cleaningImports = false;
  bool _cleanupRequested = false;

  // Cleanup must remain disabled until startup
  // recovery reconciliation has been implemented.
  bool _startupRecoveryReconciled = false;
  OperationReconciliationResult? _startupReconciliationResult;

  bool get isStartupRecoveryReconciled => _startupRecoveryReconciled;

  OperationReconciliationResult? get startupReconciliationResult =>
      _startupReconciliationResult;

  bool get hasStartupRecoveryIssues =>
      _startupReconciliationResult?.requiresInspection ?? false;

  List<OperationReconciliationIssue> get startupRecoveryIssues =>
      _startupReconciliationResult?.issues ??
      const <OperationReconciliationIssue>[];

  List<OperationRecoveryRecord> get orphanedRecoveryRecords =>
      _startupReconciliationResult?.orphanedRecords ??
      const <OperationRecoveryRecord>[];

  bool get _automaticCleanupApproved => false;

  Future<void>? _initializationFuture;

  String? _persistenceError;
  String? _importCleanupError;

  ImportCleanupResult? _lastImportCleanupResult;

  Timer? _saveTimer;

  int _idCounter = 0;

  bool get isInitialized => _initialized;

  bool get isInitializing => _initializing;

  bool get isPersistenceBlocked => _persistenceBlocked;

  String? get persistenceError => _persistenceError;

  bool get isImportCleanupEnabled =>
      _importCleanupEnabled &&
      _startupRecoveryReconciled &&
      _automaticCleanupApproved;

  bool get isCleaningImports => _cleaningImports;

  String? get importCleanupError => _importCleanupError;

  ImportCleanupResult? get lastImportCleanupResult => _lastImportCleanupResult;

  List<OperationSnapshot> get operations =>
      List.unmodifiable(_operations.values);

  List<OperationSnapshot> get activeOperations => List.unmodifiable(
        _operations.values.where(
          (operation) => operation.isActive,
        ),
      );

  List<OperationSnapshot> get history {
    final items = _operations.values
        .where(
          (operation) => operation.isTerminal,
        )
        .toList();

    items.sort(
      (a, b) => (b.finishedAt ?? b.request.createdAt).compareTo(
        a.finishedAt ?? a.request.createdAt,
      ),
    );

    return List.unmodifiable(items);
  }

  List<OperationSnapshot> get interruptedOperations => List.unmodifiable(
        history.where(
          (operation) => operation.isInterrupted,
        ),
      );

  List<OperationSnapshot> get recoveryRequiredOperations => List.unmodifiable(
        history.where(
          (operation) => operation.requiresRecovery,
        ),
      );

  List<OperationSnapshot> get attentionRequiredOperations => List.unmodifiable(
        history.where(
          (operation) => operation.needsAttention,
        ),
      );

  List<OperationSnapshot> get queuedOperations => List.unmodifiable(
        _queue.map((id) => _operations[id]).whereType<OperationSnapshot>(),
      );

  OperationSnapshot? get activeOperation => _operations[_activeOperationId];

  int get activeCount => activeOperations.length;

  int get queuedCount => _queue.length;

  int get recoveryRequiredCount => recoveryRequiredOperations.length;

  int get interruptedCount => interruptedOperations.length;

  int get attentionRequiredCount => attentionRequiredOperations.length;

  bool get hasRecoveryRequiredOperations => recoveryRequiredCount > 0;

  bool get hasAttentionRequiredOperations => attentionRequiredCount > 0;

  bool get isProcessing => _processing;

  OperationSnapshot? operationById(String id) => _operations[id];

  // --------------------------------------------------
  // Initialization and persistence restoration.
  // --------------------------------------------------

  Future<void> initialize() {
    _ensureAvailable();

    if (_initialized) {
      return Future<void>.value();
    }

    return _initializationFuture ??= _restoreOperations();
  }

  Future<void> _restoreOperations() async {
    _initializing = true;
    _startupRecoveryReconciled = false;
    _startupReconciliationResult = null;
    _notify();

    try {
      final restored = await _persistence.load();

      if (_disposed) return;

      _operations.clear();

      for (final operation in restored) {
        _operations[operation.request.id] = operation;
      }

      await _journal.initialize();

      if (_disposed) return;

      if (!_journal.isInitialized || _journal.isWriteBlocked) {
        throw StateError('The recovery journal is unavailable.');
      }

      final reconciliation = OperationReconciliationService.reconcile(
        operations: restored,
        journal: _journal,
      );

      _startupReconciliationResult = reconciliation;

      _operations.clear();

      for (final operation in reconciliation.operations) {
        _operations[operation.request.id] = operation;
      }

      if (reconciliation.requiresInspection) {
        _persistenceBlocked = true;
        _persistenceError = 'Startup recovery requires inspection. '
            '${reconciliation.issues.length} issue(s) detected. '
            'Existing operation history has been preserved.';

        _initialized = true;

        return;
      }

      for (final operation in operations) {
        _reconcileRetrySuccess(operation);
      }

      await _persistence.save(operations);

      if (_disposed) return;

      _persistenceBlocked = false;
      _persistenceError = null;
      _startupRecoveryReconciled = true;
      _initialized = true;
    } catch (error) {
      if (_disposed) return;

      _startupRecoveryReconciled = false;
      _persistenceBlocked = true;

      _persistenceError =
          'Unable to restore and reconcile operation state: $error';

      _initialized = true;
    } finally {
      _initializing = false;
      _notify();
    }
  }

  String generateId() {
    _ensureAvailable();

    String id;

    do {
      _idCounter++;

      id = '${DateTime.now().microsecondsSinceEpoch}'
          '-$_idCounter';
    } while (_operations.containsKey(id));

    return id;
  }

  // --------------------------------------------------
  // Operation submission.
  // --------------------------------------------------

  String enqueue(OperationRequest request) {
    _ensureReady();

    if (_cleaningImports) {
      throw StateError(
        'SmartVault is finalizing temporary '
        'import storage. Please try again shortly.',
      );
    }

    if (_persistenceBlocked || _persistenceError != null) {
      throw StateError(
        'Operation history is unavailable. '
        'Resolve the history error before '
        'starting new operations.',
      );
    }

    if (request.id.trim().isEmpty) {
      throw ArgumentError(
        'Operation ID cannot be empty.',
      );
    }

    if (_operations.containsKey(request.id)) {
      throw StateError(
        'Operation ID already exists: ${request.id}',
      );
    }

    if (request.items.isEmpty) {
      throw const OperationValidationException(
        'No items were selected.',
      );
    }

    if (request.isRetry) {
      _validateRetryRequest(request);
    }

    if (request.backend == OperationBackend.fileImport) {
      for (final item in request.items) {
        if (_hasActiveImportSource(item.source)) {
          throw const OperationValidationException(
            'A selected prepared file is already '
            'being processed by another import.',
          );
        }

        if (_hasPendingRecoveryForSource(
          item.source,
          request.backend,
        )) {
          throw const OperationValidationException(
            'A selected prepared file requires '
            'recovery before it can be imported.',
          );
        }

        if (_hasCompletedImportEvidence(item.source)) {
          throw const OperationValidationException(
            'A selected prepared file has already '
            'been imported. Select the original '
            'file again to create a new import.',
          );
        }
      }
    }

    final executor = _registry.executorFor(request);

    final capabilities = executor.capabilitiesFor(request);

    _operations[request.id] = OperationSnapshot(
      request: request,
      capabilities: capabilities,
      progress: OperationProgress(
        totalItems: request.totalItems,
      ),
    );

    _queue.add(request.id);

    _notify();

    _scheduleSave(immediate: true);

    unawaited(_processQueue());

    return request.id;
  }

  // --------------------------------------------------
  // Queue processing.
  // --------------------------------------------------

  Future<void> _processQueue() async {
    if (_processing ||
        _cleaningImports ||
        _disposed ||
        !_initialized ||
        _initializing ||
        _persistenceBlocked ||
        _persistenceError != null) {
      return;
    }

    _processing = true;

    try {
      while (_queue.isNotEmpty &&
          !_disposed &&
          !_persistenceBlocked &&
          _persistenceError == null) {
        final id = _queue.removeAt(0);

        final operation = _operations[id];

        if (operation == null || operation.status != OperationStatus.queued) {
          continue;
        }

        await _executeOperation(operation);
      }
    } finally {
      _processing = false;

      _notify();

      if (!_disposed && !_persistenceBlocked && _persistenceError == null) {
        if (_queue.isNotEmpty) {
          unawaited(_processQueue());
        } else {
          _startRequestedCleanup();
        }
      }
    }
  }

  Future<void> _executeOperation(
    OperationSnapshot operation,
  ) async {
    final request = operation.request;
    final id = request.id;

    final controller = OperationController(
      capabilities: operation.capabilities,
    );

    _activeOperationId = id;
    _activeController = controller;

    bool executionStarted = false;

    try {
      _update(
        id,
        status: OperationStatus.preparing,
        startedAt: DateTime.now(),
      );

      if (request.isRetry) {
        _validateRetryRequest(
          request,
          excludedOperationId: id,
        );
      }

      final executor = _registry.executorFor(request);

      await executor.validate(request);

      await controller.checkpoint();

      _update(
        id,
        status: OperationStatus.running,
      );

      // Persist the operation before allowing
      // filesystem modifications.
      await flushPersistence();

      await controller.checkpoint();

      if (_persistenceError != null || _persistenceBlocked) {
        throw StateError(
          'Unable to persist operation state. '
          'No filesystem changes were started.',
        );
      }

      executionStarted = true;

      final result = await executor.execute(
        request: request,
        controller: controller,
        onProgress: (progress) {
          if (_disposed || _activeOperationId != id) {
            return;
          }

          _update(
            id,
            progress: progress,
          );
        },
        onConflict: (conflict) {
          if (_disposed || _activeOperationId != id || controller.isCancelled) {
            return;
          }

          _update(
            id,
            status: OperationStatus.waitingForConflict,
            conflict: conflict,
          );
        },
      );

      final status = _statusForResult(
        result,
        request.totalItems,
      );

      _finish(
        id,
        status: status,
        result: result,
        errorMessage: result.requiresRecovery
            ? '${result.recoveryRequiredItems} '
                'item(s) require recovery '
                'or additional finalization.'
            : status == OperationStatus.interrupted
                ? 'The executor returned an '
                    'incomplete operation result.'
                : null,
      );
    } on OperationCancelledException {
      _finish(
        id,
        status: executionStarted
            ? OperationStatus.interrupted
            : OperationStatus.cancelled,
        result: executionStarted ? null : OperationResult(cancelled: true),
        errorMessage: executionStarted
            ? 'Cancellation interrupted execution '
                'before a complete result was returned. '
                'Review the operation before retrying.'
            : null,
      );
    } catch (error) {
      _finish(
        id,
        status: executionStarted
            ? OperationStatus.interrupted
            : OperationStatus.failed,
        errorMessage: error.toString(),
      );
    } finally {
      controller.dispose();

      _activeController = null;
      _activeOperationId = null;

      // Persist the completed operation and all
      // reconciled ancestors in the same snapshot.
      await flushPersistence();

      _notify();
    }
  }

  OperationStatus _statusForResult(
    OperationResult result,
    int totalItems,
  ) {
    if (result.requiresRecovery) {
      return OperationStatus.requiresRecovery;
    }

    if (result.cancelled) {
      if (result.successfulItems == totalItems &&
          !result.hasErrors &&
          !result.hasSkippedItems) {
        return OperationStatus.completed;
      }

      return OperationStatus.cancelled;
    }

    if (result.processedItems != totalItems) {
      return OperationStatus.interrupted;
    }

    if (result.hasErrors) {
      if (result.hasSuccessfulItems || result.hasSkippedItems) {
        return OperationStatus.partiallyCompleted;
      }

      return OperationStatus.failed;
    }

    if (result.hasSkippedItems) {
      return OperationStatus.partiallyCompleted;
    }

    return OperationStatus.completed;
  }

  // --------------------------------------------------
  // Operation controls.
  // --------------------------------------------------

  bool pause(String id) {
    if (_disposed || _activeOperationId != id) {
      return false;
    }

    final operation = _operations[id];

    if (operation == null || !operation.canPause) {
      return false;
    }

    if (_activeController?.pause() != true) {
      return false;
    }

    _update(
      id,
      status: OperationStatus.paused,
      progress: _withoutSpeed(operation.progress),
    );

    return true;
  }

  bool resume(String id) {
    if (_disposed || _activeOperationId != id) {
      return false;
    }

    final operation = _operations[id];

    if (operation == null || !operation.canResume) {
      return false;
    }

    if (_activeController?.resume() != true) {
      return false;
    }

    _update(
      id,
      status: OperationStatus.running,
    );

    return true;
  }

  bool cancel(String id) {
    if (_disposed || _cleaningImports) {
      return false;
    }

    final operation = _operations[id];

    if (operation == null || !operation.canCancel) {
      return false;
    }

    if (operation.status == OperationStatus.queued) {
      _queue.remove(id);

      _finish(
        id,
        status: OperationStatus.cancelled,
        result: OperationResult(
          cancelled: true,
        ),
      );

      _startRequestedCleanup();

      return true;
    }

    if (_activeOperationId != id) {
      return false;
    }

    if (_activeController?.cancel() != true) {
      return false;
    }

    _update(
      id,
      status: OperationStatus.cancelling,
      progress: _withoutSpeed(operation.progress),
      clearConflict: true,
    );

    return true;
  }

  bool resolveConflict(
    String id,
    OperationConflictPolicy policy, {
    bool applyToAll = false,
  }) {
    if (_disposed ||
        _activeOperationId != id ||
        policy == OperationConflictPolicy.ask) {
      return false;
    }

    final operation = _operations[id];

    if (operation == null ||
        operation.status != OperationStatus.waitingForConflict) {
      return false;
    }

    if (operation.request.backend == OperationBackend.fileImport &&
        policy == OperationConflictPolicy.replace) {
      return false;
    }

    if (operation.request.backend == OperationBackend.androidSaf &&
        policy != OperationConflictPolicy.skip) {
      return false;
    }

    final resolved = _activeController?.resolveConflict(
      policy,
      applyToAll: applyToAll,
    );

    if (resolved != true) {
      return false;
    }

    _update(
      id,
      status: OperationStatus.running,
      clearConflict: true,
    );

    return true;
  }

  // --------------------------------------------------
  // Persistent retry lifecycle.
  // --------------------------------------------------

  String? retryFailed(String id) {
    _ensureReady();

    if (_persistenceBlocked ||
        _persistenceError != null ||
        _cleaningImports ||
        !_journal.isInitialized ||
        _journal.isWriteBlocked) {
      return null;
    }

    final operation = _operations[id];

    if (operation == null ||
        !operation.canRetryFailedItems ||
        _activeOperationId == id) {
      return null;
    }

    final result = operation.result;

    if (result == null || result.requiresRecovery) {
      return null;
    }

    final original = operation.request;

    final retryableSources =
        result.retryableFailures.map((failure) => failure.source).toSet();

    final items = original.items.where((item) {
      if (!retryableSources.contains(item.source)) {
        return false;
      }

      return _canRetryItem(
        operation: operation,
        item: item,
      );
    }).toList();

    if (items.isEmpty) {
      return null;
    }

    try {
      final request = original.createRetry(
        newId: generateId(),
        retryItems: items,
        retryConflictPolicy: OperationConflictPolicy.ask,
      );

      return enqueue(request);
    } catch (error) {
      debugPrint(
        'Unable to retry operation $id: $error',
      );

      return null;
    }
  }

  bool _sameSource(
    String first,
    String second,
    OperationBackend backend,
  ) {
    if (backend == OperationBackend.androidSaf) {
      return first == second;
    }

    return OperationPathUtils.samePath(
      first,
      second,
    );
  }

  bool _sameItem(
    OperationItem first,
    OperationItem second,
  ) {
    return first.source == second.source &&
        first.name == second.name &&
        first.isDirectory == second.isDirectory &&
        first.sizeBytes == second.sizeBytes;
  }

  bool _sameRetryConfiguration(
    OperationRequest first,
    OperationRequest second,
  ) {
    return first.backend == second.backend &&
        first.type == second.type &&
        first.destination == second.destination &&
        first.newName == second.newName;
  }

  List<OperationSnapshot>? _retryAncestors(
    OperationRequest request,
  ) {
    final ancestors = <OperationSnapshot>[];

    if (!request.isRetry) {
      return ancestors;
    }

    final visited = <String>{request.id};

    var child = request;

    while (child.isRetry) {
      final parentId = child.retryOfOperationId;

      if (parentId == null || !visited.add(parentId)) {
        return null;
      }

      final parent = _operations[parentId];

      if (parent == null ||
          !parent.isTerminal ||
          parent.needsAttention ||
          parent.hasRecoveryRecords ||
          parent.result == null) {
        return null;
      }

      if (!_sameRetryConfiguration(
        child,
        parent.request,
      )) {
        return null;
      }

      if (child.rootOperationId != parent.request.rootOperationId ||
          child.retryAttempt != parent.request.retryAttempt + 1) {
        return null;
      }

      final originalFailures = parent.result!.originalRetryableFailures
          .map((failure) => failure.source)
          .toSet();

      for (final item in child.items) {
        if (!originalFailures.contains(item.source)) {
          return null;
        }

        final matches = parent.request.items.where(
          (candidate) => _sameItem(candidate, item),
        );

        if (matches.length != 1) {
          return null;
        }
      }

      ancestors.add(parent);

      child = parent.request;
    }

    if (child.id != request.rootOperationId) {
      return null;
    }

    return ancestors;
  }

  void _validateRetryRequest(
    OperationRequest request, {
    String? excludedOperationId,
  }) {
    if (!_journal.isInitialized || _journal.isWriteBlocked) {
      throw const OperationValidationException(
        'The recovery journal is unavailable.',
      );
    }

    final ancestors = _retryAncestors(request);

    if (ancestors == null || ancestors.isEmpty) {
      throw const OperationValidationException(
        'The retry history is incomplete '
        'or requires attention.',
      );
    }

    final parent = ancestors.first;

    if (!parent.canRetryFailedItems) {
      throw const OperationValidationException(
        'The original operation has no '
        'unresolved retryable failures.',
      );
    }

    final seen = <String>{};

    for (final item in request.items) {
      if (!seen.add(item.source)) {
        throw const OperationValidationException(
          'Duplicate retry source.',
        );
      }

      if (!_canRetryItem(
        operation: parent,
        item: item,
        excludedOperationId: excludedOperationId,
      )) {
        throw const OperationValidationException(
          'A retry source has already been resolved, '
          'is active, or requires inspection.',
        );
      }
    }
  }

  bool _canRetryItem({
    required OperationSnapshot operation,
    required OperationItem item,
    String? excludedOperationId,
  }) {
    final request = operation.request;
    final result = operation.result;

    if (!operation.canRetryFailedItems ||
        result == null ||
        !result.canRetrySource(item.source)) {
      return false;
    }

    if (_retryAncestors(request) == null) {
      return false;
    }

    if (_hasPendingRecoveryForSource(
      item.source,
      request.backend,
    )) {
      return false;
    }

    if (request.backend == OperationBackend.fileImport) {
      if (_hasActiveImportSource(
        item.source,
        excludedOperationId: excludedOperationId,
      )) {
        return false;
      }

      if (_hasCompletedImportEvidence(item.source)) {
        return false;
      }
    }

    for (final candidate in _operations.values) {
      final other = candidate.request;

      if (other.id == request.id ||
          other.id == excludedOperationId ||
          other.rootOperationId != request.rootOperationId) {
        continue;
      }

      final containsSource = other.items.any(
        (otherItem) => _sameSource(
          otherItem.source,
          item.source,
          request.backend,
        ),
      );

      if (!containsSource) {
        continue;
      }

      if (candidate.isActive ||
          candidate.needsAttention ||
          candidate.hasRecoveryRecords) {
        return false;
      }

      final otherResult = candidate.result;

      if (otherResult?.isSourceSuccessful(
            item.source,
          ) ==
          true) {
        return false;
      }

      if (otherResult?.isRetrySourceResolved(
            item.source,
          ) ==
          true) {
        return false;
      }

      // Do not infer per-source success from
      // aggregate counts returned by older executors.
      //
      // For a later attempt with uncertain source
      // outcomes, require review instead of blindly
      // retrying the earlier operation.
      if (other.retryAttempt > request.retryAttempt) {
        if (otherResult == null) {
          return false;
        }

        final explicitlyFailed = otherResult.originalRetryableFailures.any(
          (failure) => failure.source == item.source,
        );

        if (!explicitlyFailed &&
            otherResult.successfulItems > 0 &&
            !otherResult.hasCompleteSuccessTracking) {
          return false;
        }

        if (!explicitlyFailed &&
            !otherResult.isSourceSuccessful(item.source) &&
            otherResult.failures.any(
              (failure) => failure.source == item.source && !failure.retryable,
            )) {
          return false;
        }
      }
    }

    return true;
  }

  bool _hasActiveImportSource(
    String source, {
    String? excludedOperationId,
  }) {
    for (final operation in _operations.values) {
      if (operation.request.id == excludedOperationId ||
          !operation.isActive ||
          operation.request.backend != OperationBackend.fileImport) {
        continue;
      }

      for (final item in operation.request.items) {
        if (OperationPathUtils.pathsOverlap(
          item.source,
          source,
        )) {
          return true;
        }
      }
    }

    return false;
  }

  bool _hasPendingRecoveryForSource(
    String source,
    OperationBackend backend,
  ) {
    if (!_journal.isInitialized || _journal.isWriteBlocked) {
      return true;
    }

    for (final record in _journal.pendingRecords) {
      if (backend == OperationBackend.androidSaf ||
          record.backend == OperationBackend.androidSaf) {
        if (backend == record.backend &&
            (record.sourcePath == source || record.destinationPath == source)) {
          return true;
        }

        continue;
      }

      final protectedPaths = <String?>[
        record.sourcePath,
        record.destinationPath,
        record.stagingPath,
        record.backupPath,
        record.workspacePath,
        record.sourceQuarantinePath,
        record.sourceWorkspacePath,
      ];

      for (final path in protectedPaths) {
        if (path == null) {
          continue;
        }

        if (path.trim().isEmpty) {
          return true;
        }

        if (OperationPathUtils.pathsOverlap(
          source,
          path,
        )) {
          return true;
        }
      }
    }

    return false;
  }

  bool _hasCompletedImportEvidence(String source) {
    for (final operation in _operations.values) {
      if (!_isImportOperation(operation)) {
        continue;
      }

      final result = operation.result;

      if (result == null) {
        continue;
      }

      for (final successful in result.successfulSources) {
        if (OperationPathUtils.samePath(
          successful,
          source,
        )) {
          return true;
        }
      }

      for (final resolved in result.resolvedRetrySources) {
        if (OperationPathUtils.samePath(
          resolved,
          source,
        )) {
          return true;
        }
      }
    }

    // Completed journal records also prevent a
    // duplicate import if the application stopped
    // before saving its final operation result.
    for (final record in _journal.records) {
      if (record.backend != OperationBackend.fileImport ||
          record.phase != RecoveryPhase.completed ||
          !record.destinationPublished ||
          !record.destinationVerified) {
        continue;
      }

      if (OperationPathUtils.samePath(
        record.sourcePath,
        source,
      )) {
        return true;
      }
    }

    return false;
  }

  bool _hasVerifiedImportJournalEvidence(
    OperationSnapshot operation,
    String source,
  ) {
    if (!_journal.isInitialized || _journal.isWriteBlocked) {
      return false;
    }

    if (_hasPendingRecoveryForSource(
      source,
      OperationBackend.fileImport,
    )) {
      return false;
    }

    final records = _journal.recordsForOperation(
      operation.request.id,
    );

    return records.any(
      (record) =>
          record.backend == OperationBackend.fileImport &&
          record.type == OperationType.copy &&
          record.phase == RecoveryPhase.completed &&
          record.destinationPublished &&
          record.destinationVerified &&
          OperationPathUtils.samePath(
            record.sourcePath,
            source,
          ),
    );
  }

  // --------------------------------------------------
  // Verified retry reconciliation.
  // --------------------------------------------------

  void _reconcileRetrySuccess(
    OperationSnapshot operation,
  ) {
    if (!operation.request.isRetry ||
        !_isImportOperation(operation) ||
        !operation.isTerminal ||
        operation.needsAttention ||
        operation.hasRecoveryRecords) {
      return;
    }

    final result = operation.result;

    if (result == null ||
        result.requiresRecovery ||
        result.successfulSources.isEmpty) {
      return;
    }

    final ancestors = _retryAncestors(
      operation.request,
    );

    if (ancestors == null || ancestors.isEmpty) {
      return;
    }

    final requestSources =
        operation.request.items.map((item) => item.source).toSet();

    final verifiedSources = <String>{};

    for (final source in result.successfulSources) {
      if (!requestSources.contains(source)) {
        continue;
      }

      if (!_hasVerifiedImportJournalEvidence(
        operation,
        source,
      )) {
        continue;
      }

      verifiedSources.add(source);
    }

    if (verifiedSources.isEmpty) {
      return;
    }

    // Prepare every ancestor update first.
    // No listeners or persistence writes are
    // triggered until the updates are complete.
    final updates = <String, OperationSnapshot>{};

    for (final ancestor in ancestors) {
      final current = _operations[ancestor.request.id];

      if (current == null ||
          !current.isTerminal ||
          current.needsAttention ||
          current.hasRecoveryRecords) {
        return;
      }

      final ancestorResult = current.result;

      if (ancestorResult == null || ancestorResult.requiresRecovery) {
        return;
      }

      final resolved = ancestorResult.retryableFailures
          .where(
            (failure) => verifiedSources.contains(failure.source),
          )
          .map((failure) => failure.source)
          .toSet();

      if (resolved.isEmpty) {
        continue;
      }

      updates[current.request.id] = current.withResolvedRetrySources(resolved);
    }

    _operations.addAll(updates);
  }

  // --------------------------------------------------
  // Import staging cleanup coordination.
  // --------------------------------------------------

  bool _isImportOperation(
    OperationSnapshot operation,
  ) {
    return operation.request.backend == OperationBackend.fileImport &&
        operation.request.type == OperationType.copy;
  }

  bool _canCollectCleanupCandidates(
    OperationSnapshot operation,
  ) {
    if (!_isImportOperation(operation) ||
        !operation.isTerminal ||
        operation.needsAttention ||
        operation.hasRecoveryRecords) {
      return false;
    }

    final result = operation.result;

    if (result == null ||
        result.requiresRecovery ||
        result.successfulSources.isEmpty) {
      return false;
    }

    switch (operation.status) {
      case OperationStatus.completed:
      case OperationStatus.partiallyCompleted:
      case OperationStatus.cancelled:
        return true;

      default:
        return false;
    }
  }

  Iterable<OperationItem> _collectImportCleanupCandidates() sync* {
    final seen = <String>{};

    for (final operation in _operations.values) {
      if (!_canCollectCleanupCandidates(operation)) {
        continue;
      }

      final result = operation.result!;

      for (final item in operation.request.items) {
        if (item.isDirectory) {
          continue;
        }

        // Only explicitly successful sources
        // can become cleanup candidates.
        //
        // Never assume skipped, cancelled,
        // unattempted or non-retryable files
        // are safe to remove.
        if (!result.isSourceSuccessful(item.source)) {
          continue;
        }

        if (!_hasVerifiedImportJournalEvidence(
          operation,
          item.source,
        )) {
          continue;
        }

        final normalized = OperationPathUtils.normalize(
          item.source,
        );

        if (seen.add(normalized)) {
          yield item;
        }
      }
    }
  }

  Iterable<String> _collectProtectedImportPaths() sync* {
    if (_disposed ||
        !_initialized ||
        _initializing ||
        _persistenceBlocked ||
        _persistenceError != null ||
        !_journal.isInitialized ||
        _journal.isWriteBlocked) {
      throw StateError(
        'Operation state is unavailable. '
        'Import cleanup must stop.',
      );
    }

    for (final operation in _operations.values) {
      final request = operation.request;

      if (request.backend == OperationBackend.androidSaf) {
        continue;
      }

      final protectEntireRequest = operation.isActive ||
          operation.needsAttention ||
          operation.hasRecoveryRecords ||
          operation.result == null;

      if (protectEntireRequest) {
        for (final item in request.items) {
          yield item.source;
        }

        final destination = request.destination;

        if (destination != null && destination.trim().isNotEmpty) {
          yield destination;
        }

        continue;
      }

      final result = operation.result;

      if (result == null) {
        continue;
      }

      if (_isImportOperation(operation)) {
        for (final item in request.items) {
          final verifiedSuccess = result.isSourceSuccessful(item.source) &&
              _hasVerifiedImportJournalEvidence(
                operation,
                item.source,
              );

          final resolvedRetry = result.isRetrySourceResolved(item.source);

          if (!verifiedSuccess && !resolvedRetry) {
            yield item.source;
          }
        }
      }

      for (final failure in result.retryableFailures) {
        yield failure.source;
      }

      for (final recovery in result.recoveryItems) {
        yield recovery.source;

        final destination = recovery.destination;

        if (destination != null && destination.trim().isNotEmpty) {
          yield destination;
        }
      }
    }
  }

  void _requestImportCleanup() {
    if (!isImportCleanupEnabled || _disposed) {
      return;
    }

    _cleanupRequested = true;
  }

  void _startRequestedCleanup() {
    if (!isImportCleanupEnabled ||
        !_cleanupRequested ||
        _disposed ||
        !_initialized ||
        _initializing ||
        _processing ||
        _cleaningImports ||
        _activeOperationId != null ||
        _queue.isNotEmpty ||
        _persistenceBlocked ||
        _persistenceError != null) {
      return;
    }

    unawaited(_runImportCleanup());
  }

  Future<ImportCleanupResult?> _runImportCleanup() async {
    if (!isImportCleanupEnabled ||
        _disposed ||
        !_initialized ||
        _initializing ||
        _processing ||
        _cleaningImports ||
        _activeOperationId != null ||
        _queue.isNotEmpty ||
        _persistenceBlocked ||
        _persistenceError != null) {
      return null;
    }

    // Lock manager mutations before the first
    // asynchronous operation.
    _cleaningImports = true;
    _cleanupRequested = false;

    _notify();

    try {
      await flushPersistence();

      if (_disposed || _persistenceBlocked || _persistenceError != null) {
        return null;
      }

      await _journal.initialize();
      if (!_journal.isInitialized || _journal.isWriteBlocked) {
        throw StateError(
          'The recovery journal is unavailable.',
        );
      }

      if (_disposed) {
        return null;
      }

      final candidates = _collectImportCleanupCandidates().toList();

      if (candidates.isEmpty) {
        _importCleanupError = null;

        return null;
      }

      final result = await FileImportService.cleanupPreparedItems(
        candidates: candidates,
        protectedPathsProvider: _collectProtectedImportPaths,
      );

      if (_disposed) {
        return result;
      }

      _lastImportCleanupResult = result;

      if (result.hasErrors) {
        _importCleanupError = '${result.failures.length} '
            'temporary import cleanup '
            'issue(s) were reported.';

        for (final failure in result.failures) {
          debugPrint(
            'Import cleanup failed: '
            '${failure.path}: '
            '${failure.message}',
          );
        }
      } else {
        _importCleanupError = null;
      }

      return result;
    } catch (error) {
      if (!_disposed) {
        _importCleanupError = 'Unable to clean temporary '
            'import storage: $error';

        debugPrint(_importCleanupError);
      }

      // Cleanup errors must not change the
      // result of a successful import.
      return null;
    } finally {
      _cleaningImports = false;

      if (!_disposed) {
        _notify();

        if (_queue.isNotEmpty) {
          unawaited(_processQueue());
        }
      }
    }
  }

  Future<ImportCleanupResult?> cleanupImportStorage() async {
    _ensureReady();

    if (!isImportCleanupEnabled ||
        _processing ||
        _cleaningImports ||
        _queue.isNotEmpty ||
        _activeOperationId != null ||
        _persistenceBlocked ||
        _persistenceError != null) {
      return null;
    }

    return _runImportCleanup();
  }

  // --------------------------------------------------
  // Protected operation history.
  // --------------------------------------------------

  bool canRemoveHistoryItem(String id) {
    if (_disposed ||
        !_initialized ||
        _initializing ||
        _persistenceBlocked ||
        _persistenceError != null ||
        _cleaningImports ||
        !_journal.isInitialized ||
        _journal.isWriteBlocked) {
      return false;
    }

    final operation = _operations[id];

    if (operation == null ||
        !operation.canRemoveFromHistory ||
        _activeOperationId == id) {
      return false;
    }

    final request = operation.request;
    final result = operation.result;

    // Preserve import history until durable
    // staging cleanup bookkeeping is available.
    if (_isImportOperation(operation)) {
      return false;
    }

    // Preserve all retry-chain evidence.
    if (request.isRetry ||
        operation.canRetryFailedItems ||
        result?.hasResolvedRetries == true) {
      return false;
    }

    for (final candidate in _operations.values) {
      if (candidate.request.id == id) {
        continue;
      }

      if (candidate.request.retryOfOperationId == id ||
          candidate.request.rootOperationId == id) {
        return false;
      }
    }

    if (_journal.recordsForOperation(id).isNotEmpty) {
      return false;
    }

    return true;
  }

  bool removeHistoryItem(String id) {
    if (!canRemoveHistoryItem(id)) {
      return false;
    }

    _operations.remove(id);

    _notify();

    _scheduleSave(immediate: true);

    return true;
  }

  void clearHistory() {
    if (_disposed ||
        !_initialized ||
        _initializing ||
        _persistenceBlocked ||
        _persistenceError != null ||
        _cleaningImports) {
      return;
    }

    final removableIds = _operations.keys.where(canRemoveHistoryItem).toList();

    if (removableIds.isEmpty) {
      return;
    }

    for (final id in removableIds) {
      _operations.remove(id);
    }

    _notify();

    _scheduleSave(immediate: true);
  }

  // --------------------------------------------------
  // Progress and state updates.
  // --------------------------------------------------

  OperationProgress _withoutSpeed(
    OperationProgress progress,
  ) {
    return OperationProgress(
      processedBytes: progress.processedBytes,
      totalBytes: progress.totalBytes,
      completedItems: progress.completedItems,
      failedItems: progress.failedItems,
      skippedItems: progress.skippedItems,
      recoveryRequiredItems: progress.recoveryRequiredItems,
      totalItems: progress.totalItems,
      bytesPerSecond: 0,
      currentItem: progress.currentItem,
      elapsed: progress.elapsed,
    );
  }

  void _finish(
    String id, {
    required OperationStatus status,
    OperationResult? result,
    String? errorMessage,
  }) {
    if (_disposed) {
      return;
    }

    final previous = _operations[id];

    if (previous == null || previous.isTerminal) {
      return;
    }

    final oldProgress = previous.progress;

    final finalProgress = OperationProgress(
      processedBytes: oldProgress.processedBytes,
      totalBytes: oldProgress.totalBytes,
      completedItems: result?.successfulItems ?? oldProgress.completedItems,
      failedItems: result?.failedItems ?? oldProgress.failedItems,
      skippedItems: result?.skippedItems ?? oldProgress.skippedItems,
      recoveryRequiredItems:
          result?.recoveryRequiredItems ?? oldProgress.recoveryRequiredItems,
      totalItems: previous.request.totalItems,
      bytesPerSecond: 0,
      currentItem: null,
      elapsed: oldProgress.elapsed,
    );

    final finished = OperationSnapshot(
      request: previous.request,
      status: status,
      progress: finalProgress,
      capabilities: previous.capabilities,
      result: result,
      conflict: null,
      startedAt: previous.startedAt,
      finishedAt: DateTime.now(),
      errorMessage: errorMessage,
    );

    _operations[id] = finished;

    // Reconcile verified retry successes before
    // notifying listeners or scheduling persistence.
    try {
      _reconcileRetrySuccess(finished);
    } catch (error) {
      _persistenceBlocked = true;

      _persistenceError = 'Unable to reconcile retry history: $error';

      debugPrint(_persistenceError);
    }

    if (_canCollectCleanupCandidates(finished)) {
      _requestImportCleanup();
    }

    _notify();

    _scheduleSave(immediate: true);
  }

  void _update(
    String id, {
    OperationStatus? status,
    OperationProgress? progress,
    OperationResult? result,
    OperationConflict? conflict,
    DateTime? startedAt,
    DateTime? finishedAt,
    String? errorMessage,
    bool clearConflict = false,
  }) {
    if (_disposed) return;

    final previous = _operations[id];

    if (previous == null || previous.isTerminal) {
      return;
    }

    final nextStatus = status ?? previous.status;

    var nextProgress = progress ?? previous.progress;

    if (nextStatus == OperationStatus.paused ||
        nextStatus == OperationStatus.cancelling ||
        nextStatus == OperationStatus.waitingForConflict) {
      nextProgress = _withoutSpeed(nextProgress);
    }

    _operations[id] = OperationSnapshot(
      request: previous.request,
      status: nextStatus,
      progress: nextProgress,
      capabilities: previous.capabilities,
      result: result ?? previous.result,
      conflict: clearConflict ? null : conflict ?? previous.conflict,
      startedAt: startedAt ?? previous.startedAt,
      finishedAt: finishedAt ?? previous.finishedAt,
      errorMessage: errorMessage ?? previous.errorMessage,
    );

    _notify();

    _scheduleSave(
      immediate: status != null && status != previous.status,
    );
  }

  // --------------------------------------------------
  // Durable operation history persistence.
  // --------------------------------------------------

  void _scheduleSave({
    bool immediate = false,
  }) {
    if (_disposed || !_initialized || _persistenceBlocked) {
      return;
    }

    if (immediate) {
      _saveTimer?.cancel();
      _saveTimer = null;

      unawaited(flushPersistence());

      return;
    }

    // Avoid saving operation history for
    // every transfer progress callback.
    if (_saveTimer?.isActive == true) {
      return;
    }

    _saveTimer = Timer(
      const Duration(seconds: 2),
      () {
        _saveTimer = null;

        unawaited(flushPersistence());
      },
    );
  }

  Future<void> flushPersistence() async {
    _saveTimer?.cancel();
    _saveTimer = null;

    if (_disposed || !_initialized || _persistenceBlocked) {
      return;
    }

    final snapshot = operations;

    try {
      await _persistence.save(snapshot);

      if (_disposed) return;

      final hadError = _persistenceError != null;

      if (hadError) {
        _persistenceError = null;

        _notify();

        if (!_initializing &&
            !_processing &&
            !_cleaningImports &&
            _queue.isNotEmpty) {
          unawaited(_processQueue());
        }
      }
    } catch (error) {
      if (_disposed) return;

      _persistenceError = 'Unable to save operation history: $error';

      _notify();
    }
  }

  // --------------------------------------------------
  // Manager lifecycle.
  // --------------------------------------------------

  void _ensureAvailable() {
    if (_disposed) {
      throw StateError(
        'Operation Manager has been disposed.',
      );
    }
  }

  void _ensureReady() {
    _ensureAvailable();

    if (!_initialized || _initializing) {
      throw StateError(
        'Operation Manager has not '
        'finished initialization.',
      );
    }
  }

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    if (_disposed) return;

    _saveTimer?.cancel();
    _saveTimer = null;

    if (_initialized && !_persistenceBlocked) {
      final snapshot = operations;

      unawaited(
        Future<void>.sync(
          () => _persistence.save(snapshot),
        ).catchError(
          (
            Object error,
            StackTrace stackTrace,
          ) {
            debugPrint(
              'Unable to save operation history: '
              '$error',
            );
          },
        ),
      );
    }

    _disposed = true;

    _cleanupRequested = false;

    _activeController?.dispose();

    _queue.clear();

    super.dispose();
  }
}
