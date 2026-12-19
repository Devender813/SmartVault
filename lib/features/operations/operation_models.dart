enum OperationType {
  copy,
  move,
  delete,
  rename,
  createFolder,
  scan,
}

enum OperationStatus {
  queued,
  preparing,
  running,
  paused,
  waitingForConflict,
  cancelling,
  completed,
  partiallyCompleted,
  failed,
  cancelled,
  interrupted,
  requiresRecovery,
}

enum OperationBackend {
  windows,
  androidSharedStorage,
  androidSaf,
  fileImport,
  document,
  zipCreate,
  zipExtract,
  storageScan,
  previewCache,
  conversion,
}

extension OperationBackendDetails on OperationBackend {
  String get label {
    switch (this) {
      case OperationBackend.previewCache:
        return 'Closed preview cleanup';
      case OperationBackend.storageScan:
        return 'Storage scan';
      case OperationBackend.conversion:
        return 'File conversion';
      case OperationBackend.document:
        return 'Document export';
      case OperationBackend.zipCreate:
        return 'Create ZIP';
      case OperationBackend.zipExtract:
        return 'Extract ZIP';
      case OperationBackend.windows:
        return 'Windows';

      case OperationBackend.androidSharedStorage:
        return 'Android Internal Storage';

      case OperationBackend.androidSaf:
        return 'Android Documents';

      case OperationBackend.fileImport:
        return 'SmartVault Import';
    }
  }

  bool get isImportBackend => this == OperationBackend.fileImport;

  bool get isDirectFilesystemBackend =>
      this == OperationBackend.windows ||
      this == OperationBackend.androidSharedStorage;

  bool get isSafBackend => this == OperationBackend.androidSaf;
}

enum OperationConflictPolicy {
  ask,
  skip,
  replace,
  keepBoth,
}

class OperationItem {
  final String source;
  final String name;
  final bool isDirectory;
  final int? sizeBytes;

  const OperationItem({
    required this.source,
    required this.name,
    required this.isDirectory,
    this.sizeBytes,
  });
}

class OperationRequest {
  final String id;
  final OperationType type;
  final OperationBackend backend;

  final List<OperationItem> items;

  final String? destination;
  final String? newName;
  final bool reviewedCleanup;

  final OperationConflictPolicy conflictPolicy;

  final DateTime createdAt;

  // Persistent retry relationship.
  final String? retryOfOperationId;

  // Original operation at the beginning
  // of the retry chain.
  final String? retryRootOperationId;

  // Original operations use attempt zero.
  final int retryAttempt;

  OperationRequest({
    required this.id,
    required this.type,
    required this.backend,
    required List<OperationItem> items,
    this.destination,
    this.newName,
    this.reviewedCleanup = false,
    this.conflictPolicy = OperationConflictPolicy.ask,
    DateTime? createdAt,
    this.retryOfOperationId,
    this.retryRootOperationId,
    this.retryAttempt = 0,
  })  : items = List.unmodifiable(items),
        createdAt = createdAt ?? DateTime.now() {
    _validateRetryRelationship();
  }

  void _validateRetryRelationship() {
    final parentId = retryOfOperationId;
    final rootId = retryRootOperationId;

    if (retryAttempt < 0) {
      throw ArgumentError(
        'Retry attempt cannot be negative.',
      );
    }

    if (parentId == null) {
      if (rootId != null || retryAttempt != 0) {
        throw ArgumentError(
          'An original operation cannot contain '
          'retry relationship information.',
        );
      }

      return;
    }

    if (parentId.trim().isEmpty || rootId == null || rootId.trim().isEmpty) {
      throw ArgumentError(
        'A retry requires valid parent and '
        'root operation IDs.',
      );
    }

    if (parentId == id || rootId == id) {
      throw ArgumentError(
        'An operation cannot retry itself.',
      );
    }

    if (retryAttempt < 1) {
      throw ArgumentError(
        'A retry operation must have a positive '
        'attempt number.',
      );
    }

    if (retryAttempt == 1 && parentId != rootId) {
      throw ArgumentError(
        'The first retry must reference the '
        'original operation.',
      );
    }

    if (retryAttempt > 1 && parentId == rootId) {
      throw ArgumentError(
        'A subsequent retry must reference '
        'its preceding retry operation.',
      );
    }
  }

  int get totalItems => items.length;

  bool get isImport =>
      backend == OperationBackend.fileImport && type == OperationType.copy;

  bool get isTransfer =>
      type == OperationType.copy || type == OperationType.move;

  bool get isBulk => items.length > 1;

  bool get isRetry => retryOfOperationId != null;

  String get rootOperationId => retryRootOperationId ?? id;

  String get backendLabel => backend.label;

  String get title {
    if (reviewedCleanup)
      return type == OperationType.move
          ? 'Cleanup · Move to Trash'
          : 'Cleanup · Permanent removal';
    if (backend == OperationBackend.conversion ||
        backend == OperationBackend.document ||
        backend == OperationBackend.zipCreate ||
        backend == OperationBackend.zipExtract) return backend.label;
    if (isImport) {
      return 'Import files';
    }

    switch (type) {
      case OperationType.copy:
        return 'Copy files';

      case OperationType.move:
        return 'Move files';

      case OperationType.delete:
        return 'Delete files';

      case OperationType.rename:
        return 'Rename item';

      case OperationType.scan:
        return 'Storage scan';
      case OperationType.createFolder:
        return 'Create folder';
    }
  }

  String get retryLabel {
    if (!isRetry) {
      return 'Original operation';
    }

    return 'Retry attempt $retryAttempt';
  }

  String get displayTitle {
    if (!isRetry) {
      return title;
    }

    return '$title · Retry $retryAttempt';
  }

  OperationRequest createRetry({
    required String newId,
    required List<OperationItem> retryItems,
    OperationConflictPolicy retryConflictPolicy = OperationConflictPolicy.ask,
    DateTime? createdAt,
  }) {
    if (reviewedCleanup) throw StateError('Rescan and review cleanup again.');
    if (newId.trim().isEmpty || newId == id) {
      throw ArgumentError(
        'A retry requires a new operation ID.',
      );
    }

    if (retryItems.isEmpty) {
      throw ArgumentError(
        'No retry items were provided.',
      );
    }

    final selectedSources = <String>{};

    for (final item in retryItems) {
      if (!selectedSources.add(item.source)) {
        throw ArgumentError(
          'Duplicate retry source: ${item.source}',
        );
      }

      final belongsToOriginal = items.any(
        (original) =>
            original.source == item.source &&
            original.name == item.name &&
            original.isDirectory == item.isDirectory &&
            original.sizeBytes == item.sizeBytes,
      );

      if (!belongsToOriginal) {
        throw ArgumentError(
          'Retry item does not belong to the '
          'preceding operation: ${item.source}',
        );
      }
    }

    return OperationRequest(
      id: newId,
      type: type,
      backend: backend,
      items: retryItems,
      destination: destination,
      newName: newName,
      conflictPolicy: retryConflictPolicy,
      createdAt: createdAt,
      retryOfOperationId: id,
      retryRootOperationId: rootOperationId,
      retryAttempt: retryAttempt + 1,
    );
  }
}

class OperationProgress {
  final int processedBytes;
  final int? totalBytes;

  final int completedItems;
  final int failedItems;
  final int skippedItems;
  final int recoveryRequiredItems;

  final int totalItems;

  final double bytesPerSecond;
  final String? currentItem;
  final Duration elapsed;

  const OperationProgress({
    this.processedBytes = 0,
    this.totalBytes,
    this.completedItems = 0,
    this.failedItems = 0,
    this.skippedItems = 0,
    this.recoveryRequiredItems = 0,
    this.totalItems = 0,
    this.bytesPerSecond = 0,
    this.currentItem,
    this.elapsed = Duration.zero,
  });

  int get processedItems =>
      completedItems + failedItems + skippedItems + recoveryRequiredItems;

  int get remainingItems {
    final remaining = totalItems - processedItems;

    return remaining > 0 ? remaining : 0;
  }

  bool get hasRecoveryRequiredItems => recoveryRequiredItems > 0;

  double? get byteProgress {
    final total = totalBytes;

    if (total == null || total <= 0) {
      return null;
    }

    return (processedBytes / total).clamp(0.0, 1.0).toDouble();
  }

  double? get itemProgress {
    if (totalItems <= 0) {
      return null;
    }

    return (processedItems / totalItems).clamp(0.0, 1.0).toDouble();
  }

  Duration? get estimatedRemaining {
    final total = totalBytes;

    if (total == null || bytesPerSecond <= 0 || !bytesPerSecond.isFinite) {
      return null;
    }

    final remaining = total - processedBytes;

    if (remaining <= 0) {
      return Duration.zero;
    }

    final seconds = remaining / bytesPerSecond;

    if (!seconds.isFinite) {
      return null;
    }

    return Duration(
      seconds: seconds.ceil(),
    );
  }
}

class OperationFailure {
  final String source;
  final String name;
  final String message;
  final bool retryable;

  const OperationFailure({
    required this.source,
    required this.name,
    required this.message,
    this.retryable = false,
  });
}

class OperationRecoveryItem {
  final String source;
  final String name;

  final String? destination;
  final String? recoveryRecordId;

  final String message;

  final bool destinationPublished;
  final bool destinationVerified;
  final bool sourceRemoved;

  const OperationRecoveryItem({
    required this.source,
    required this.name,
    required this.message,
    this.destination,
    this.recoveryRecordId,
    this.destinationPublished = false,
    this.destinationVerified = false,
    this.sourceRemoved = false,
  });

  bool get hasRecoveryRecord {
    final id = recoveryRecordId;

    return id != null && id.trim().isNotEmpty;
  }

  bool get hasVerifiedDestination =>
      destinationPublished && destinationVerified;
}

class OperationConflict {
  final String operationId;
  final String source;
  final String destination;
  final String name;
  final bool isDirectory;

  const OperationConflict({
    required this.operationId,
    required this.source,
    required this.destination,
    required this.name,
    required this.isDirectory,
  });
}

class OperationCapabilities {
  final bool supportsByteProgress;
  final bool supportsPause;
  final bool supportsCancellation;
  final bool supportsRecovery;

  const OperationCapabilities({
    this.supportsByteProgress = false,
    this.supportsPause = false,
    this.supportsCancellation = false,
    this.supportsRecovery = false,
  });
}

class OperationResult {
  final int successfulItems;
  final int skippedItems;

  final List<OperationFailure> failures;

  final List<OperationRecoveryItem> recoveryItems;

  final bool cancelled;

  // Explicit source-level success information.
  //
  // An empty list does not necessarily mean that
  // no items succeeded. Older executors may only
  // provide aggregate success counts.
  final List<String> successfulSources;

  // Historical failures resolved by a subsequent
  // successful retry.
  //
  // Original failure records remain intact.
  final List<String> resolvedRetrySources;

  OperationResult({
    this.successfulItems = 0,
    this.skippedItems = 0,
    List<OperationFailure> failures = const [],
    List<OperationRecoveryItem> recoveryItems = const [],
    this.cancelled = false,
    Iterable<String> successfulSources = const [],
    Iterable<String> resolvedRetrySources = const [],
  })  : failures = List.unmodifiable(failures),
        recoveryItems = List.unmodifiable(recoveryItems),
        successfulSources = List.unmodifiable(
          successfulSources.toSet(),
        ),
        resolvedRetrySources = List.unmodifiable(
          resolvedRetrySources.toSet(),
        ) {
    _validateSourceTracking();
  }

  void _validateSourceTracking() {
    if (successfulSources.length > successfulItems) {
      throw ArgumentError(
        'Successful source count exceeds the '
        'successful item count.',
      );
    }

    final failedSources = failures
        .map(
          (failure) => failure.source,
        )
        .toSet();

    final recoverySources = recoveryItems
        .map(
          (item) => item.source,
        )
        .toSet();

    for (final source in successfulSources) {
      if (source.trim().isEmpty) {
        throw ArgumentError(
          'A successful source cannot be empty.',
        );
      }

      if (failedSources.contains(source) || recoverySources.contains(source)) {
        throw ArgumentError(
          'A successful source cannot also be '
          'failed or require recovery.',
        );
      }
    }

    final retryableSources = failures
        .where(
          (failure) => failure.retryable,
        )
        .map(
          (failure) => failure.source,
        )
        .toSet();

    for (final source in resolvedRetrySources) {
      if (source.trim().isEmpty || !retryableSources.contains(source)) {
        throw ArgumentError(
          'A resolved retry source must match '
          'an existing retryable failure.',
        );
      }

      if (recoverySources.contains(source)) {
        throw ArgumentError(
          'A source requiring recovery cannot '
          'be marked as retry-resolved.',
        );
      }
    }
  }

  int get failedItems => failures.length;

  int get recoveryRequiredItems => recoveryItems.length;

  int get processedItems =>
      successfulItems + skippedItems + failedItems + recoveryRequiredItems;

  bool get hasErrors => failures.isNotEmpty;

  bool get hasSkippedItems => skippedItems > 0;

  bool get requiresRecovery => recoveryItems.isNotEmpty;

  bool get hasSuccessfulItems => successfulItems > 0;

  bool get hasVerifiedDestinations => recoveryItems.any(
        (item) => item.hasVerifiedDestination,
      );

  bool get isSuccessful => !cancelled && !hasErrors && !requiresRecovery;

  bool get isFullySuccessful => isSuccessful && !hasSkippedItems;

  bool get isPartiallySuccessful =>
      successfulItems > 0 &&
      (cancelled || hasErrors || hasSkippedItems || requiresRecovery);

  bool get hasCompleteSuccessTracking =>
      successfulSources.length == successfulItems;

  bool get hasResolvedRetries => resolvedRetrySources.isNotEmpty;

  int get resolvedRetrySourceCount => resolvedRetrySources.length;

  List<OperationFailure> get originalRetryableFailures {
    return List.unmodifiable(
      failures.where(
        (failure) => failure.retryable,
      ),
    );
  }

  List<OperationFailure> get unresolvedRetryableFailures {
    final resolved = resolvedRetrySources.toSet();

    return List.unmodifiable(
      failures.where(
        (failure) => failure.retryable && !resolved.contains(failure.source),
      ),
    );
  }

  // Preserve the existing public API while
  // excluding failures resolved by later retries.
  List<OperationFailure> get retryableFailures => unresolvedRetryableFailures;

  bool get hasUnresolvedRetryableFailures =>
      unresolvedRetryableFailures.isNotEmpty;

  int get unresolvedRetryableFailureCount => unresolvedRetryableFailures.length;

  bool get allRetryableFailuresResolved =>
      originalRetryableFailures.isNotEmpty &&
      unresolvedRetryableFailures.isEmpty;

  bool isRetrySourceResolved(String source) {
    return resolvedRetrySources.contains(source);
  }

  bool isSourceSuccessful(String source) {
    return successfulSources.contains(source);
  }

  bool canRetrySource(String source) {
    return unresolvedRetryableFailures.any(
      (failure) => failure.source == source,
    );
  }

  // Only call this method after the manager has
  // verified a successful related retry.
  //
  // This method records the resolution. It does
  // not independently verify filesystem contents
  // or retry relationships.
  OperationResult withResolvedRetrySources(
    Iterable<String> sources,
  ) {
    if (requiresRecovery) {
      throw StateError(
        'Retry failures cannot be resolved while '
        'this operation requires recovery.',
      );
    }

    final allowed = originalRetryableFailures
        .map(
          (failure) => failure.source,
        )
        .toSet();

    final updated = <String>{
      ...resolvedRetrySources,
    };

    for (final source in sources) {
      if (!allowed.contains(source)) {
        throw ArgumentError(
          'Source is not an original retryable '
          'failure: $source',
        );
      }

      updated.add(source);
    }

    if (updated.length == resolvedRetrySources.length) {
      return this;
    }

    return OperationResult(
      successfulItems: successfulItems,
      skippedItems: skippedItems,
      failures: failures,
      recoveryItems: recoveryItems,
      cancelled: cancelled,
      successfulSources: successfulSources,
      resolvedRetrySources: updated,
    );
  }

  List<String> get recoveryRecordIds {
    final ids = <String>{};

    for (final item in recoveryItems) {
      final id = item.recoveryRecordId;

      if (id != null && id.trim().isNotEmpty) {
        ids.add(id);
      }
    }

    return List.unmodifiable(ids);
  }
}

class OperationSnapshot {
  final OperationRequest request;

  final OperationStatus status;
  final OperationProgress progress;
  final OperationCapabilities capabilities;

  final OperationResult? result;
  final OperationConflict? conflict;

  final DateTime? startedAt;
  final DateTime? finishedAt;

  final String? errorMessage;

  const OperationSnapshot({
    required this.request,
    this.status = OperationStatus.queued,
    this.progress = const OperationProgress(),
    this.capabilities = const OperationCapabilities(),
    this.result,
    this.conflict,
    this.startedAt,
    this.finishedAt,
    this.errorMessage,
  });

  bool get isTerminal {
    switch (status) {
      case OperationStatus.completed:
      case OperationStatus.partiallyCompleted:
      case OperationStatus.failed:
      case OperationStatus.cancelled:
      case OperationStatus.interrupted:
      case OperationStatus.requiresRecovery:
        return true;

      default:
        return false;
    }
  }

  bool get isActive => !isTerminal;

  bool get isRetry => request.isRetry;

  String? get retryOfOperationId => request.retryOfOperationId;

  String get rootOperationId => request.rootOperationId;

  int get retryAttempt => request.retryAttempt;

  bool get requiresRecovery =>
      status == OperationStatus.requiresRecovery ||
      (result?.requiresRecovery ?? false);

  bool get isInterrupted => status == OperationStatus.interrupted;

  bool get needsAttention => requiresRecovery || isInterrupted;

  bool get hasRecoveryRecords => result?.recoveryRecordIds.isNotEmpty ?? false;

  List<String> get recoveryRecordIds => result?.recoveryRecordIds ?? const [];

  bool get canReviewRecovery =>
      isTerminal && (needsAttention || hasRecoveryRecords);

  List<OperationFailure> get unresolvedRetryableFailures =>
      result?.unresolvedRetryableFailures ?? const [];

  int get unresolvedRetryableFailureCount => unresolvedRetryableFailures.length;

  bool get hasResolvedRetries => result?.hasResolvedRetries ?? false;

  int get resolvedRetrySourceCount => result?.resolvedRetrySourceCount ?? 0;

  bool get allRetryableFailuresResolved =>
      result?.allRetryableFailuresResolved ?? false;

  bool get canRetryFailedItems =>
      !request.reviewedCleanup &&
      request.backend != OperationBackend.conversion &&
      request.backend != OperationBackend.document &&
      request.backend != OperationBackend.zipCreate &&
      request.backend != OperationBackend.zipExtract &&
      isTerminal &&
      !needsAttention &&
      !hasRecoveryRecords &&
      unresolvedRetryableFailures.isNotEmpty;

  bool get canRemoveFromHistory => isTerminal && !needsAttention;

  bool get canPause =>
      capabilities.supportsPause && status == OperationStatus.running;

  bool get canResume =>
      capabilities.supportsPause && status == OperationStatus.paused;

  bool get canCancel =>
      status == OperationStatus.queued ||
      (capabilities.supportsCancellation &&
          !isTerminal &&
          status != OperationStatus.cancelling);

  // Preserve historical operation details while
  // updating only retry resolution information.
  OperationSnapshot withResolvedRetrySources(
    Iterable<String> sources,
  ) {
    final currentResult = result;

    if (!isTerminal ||
        needsAttention ||
        hasRecoveryRecords ||
        currentResult == null) {
      throw StateError(
        'This operation cannot reconcile '
        'retry failures.',
      );
    }

    final updatedResult = currentResult.withResolvedRetrySources(
      sources,
    );

    if (identical(updatedResult, currentResult)) {
      return this;
    }

    return OperationSnapshot(
      request: request,
      status: status,
      progress: progress,
      capabilities: capabilities,
      result: updatedResult,
      conflict: conflict,
      startedAt: startedAt,
      finishedAt: finishedAt,
      errorMessage: errorMessage,
    );
  }

  Duration? get executionDuration {
    final started = startedAt;

    if (started == null) {
      return null;
    }

    final finished = finishedAt;

    if (finished != null) {
      final duration = finished.difference(started);

      return duration.isNegative ? Duration.zero : duration;
    }

    return progress.elapsed;
  }

  String get statusLabel {
    switch (status) {
      case OperationStatus.queued:
        return 'Queued';

      case OperationStatus.preparing:
        return 'Preparing';

      case OperationStatus.running:
        return 'In progress';

      case OperationStatus.paused:
        return 'Paused';

      case OperationStatus.waitingForConflict:
        return 'Action required';

      case OperationStatus.cancelling:
        return 'Cancelling';

      case OperationStatus.completed:
        return 'Completed';

      case OperationStatus.partiallyCompleted:
        return 'Partially completed';

      case OperationStatus.failed:
        return 'Failed';

      case OperationStatus.cancelled:
        return 'Cancelled';

      case OperationStatus.interrupted:
        return 'Interrupted';

      case OperationStatus.requiresRecovery:
        return 'Recovery required';
    }
  }

  String? get retryResolutionLabel {
    if (!hasResolvedRetries) {
      return null;
    }

    if (allRetryableFailuresResolved) {
      return 'All retryable failures resolved';
    }

    return '$resolvedRetrySourceCount source(s) '
        'resolved through retries';
  }
}
