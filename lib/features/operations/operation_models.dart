
enum OperationType {
  copy,
  move,
  delete,
  rename,
  createFolder,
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
}

extension OperationBackendDetails on OperationBackend {
  String get label {
    switch (this) {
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

  bool get isImportBackend =>
      this == OperationBackend.fileImport;

  bool get isDirectFilesystemBackend =>
      this == OperationBackend.windows ||
      this == OperationBackend.androidSharedStorage;

  bool get isSafBackend =>
      this == OperationBackend.androidSaf;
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
  final OperationConflictPolicy conflictPolicy;
  final DateTime createdAt;

  OperationRequest({
    required this.id,
    required this.type,
    required this.backend,
    required List<OperationItem> items,
    this.destination,
    this.newName,
    this.conflictPolicy = OperationConflictPolicy.ask,
    DateTime? createdAt,
  })  : items = List.unmodifiable(items),
        createdAt = createdAt ?? DateTime.now();

  int get totalItems => items.length;

  bool get isImport =>
      backend == OperationBackend.fileImport &&
      type == OperationType.copy;

  bool get isTransfer =>
      type == OperationType.copy ||
      type == OperationType.move;

  bool get isBulk => items.length > 1;

  String get backendLabel => backend.label;

  String get title {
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

      case OperationType.createFolder:
        return 'Create folder';
    }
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
      completedItems +
      failedItems +
      skippedItems +
      recoveryRequiredItems;

  int get remainingItems {
    final remaining = totalItems - processedItems;

    return remaining > 0 ? remaining : 0;
  }

  bool get hasRecoveryRequiredItems =>
      recoveryRequiredItems > 0;

  double? get byteProgress {
    final total = totalBytes;

    if (total == null || total <= 0) {
      return null;
    }

    return (processedBytes / total)
        .clamp(0.0, 1.0)
        .toDouble();
  }

  double? get itemProgress {
    if (totalItems <= 0) {
      return null;
    }

    return (processedItems / totalItems)
        .clamp(0.0, 1.0)
        .toDouble();
  }

  Duration? get estimatedRemaining {
    final total = totalBytes;

    if (total == null ||
        bytesPerSecond <= 0 ||
        !bytesPerSecond.isFinite) {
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

  OperationResult({
    this.successfulItems = 0,
    this.skippedItems = 0,
    List<OperationFailure> failures = const [],
    List<OperationRecoveryItem> recoveryItems = const [],
    this.cancelled = false,
  })  : failures = List.unmodifiable(failures),
        recoveryItems = List.unmodifiable(recoveryItems);

  int get failedItems => failures.length;

  int get recoveryRequiredItems =>
      recoveryItems.length;

  int get processedItems =>
      successfulItems +
      skippedItems +
      failedItems +
      recoveryRequiredItems;

  bool get hasErrors => failures.isNotEmpty;

  bool get hasSkippedItems => skippedItems > 0;

  bool get requiresRecovery =>
      recoveryItems.isNotEmpty;

  bool get hasSuccessfulItems =>
      successfulItems > 0;

  bool get hasVerifiedDestinations =>
      recoveryItems.any(
        (item) => item.hasVerifiedDestination,
      );

  bool get isSuccessful =>
      !cancelled &&
      !hasErrors &&
      !requiresRecovery;

  bool get isFullySuccessful =>
      isSuccessful && !hasSkippedItems;

  bool get isPartiallySuccessful =>
      successfulItems > 0 &&
      (cancelled ||
          hasErrors ||
          hasSkippedItems ||
          requiresRecovery);

  List<OperationFailure> get retryableFailures {
    return List.unmodifiable(
      failures.where(
        (failure) => failure.retryable,
      ),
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

  bool get requiresRecovery =>
      status == OperationStatus.requiresRecovery ||
      (result?.requiresRecovery ?? false);

  bool get isInterrupted =>
      status == OperationStatus.interrupted;

  bool get needsAttention =>
      requiresRecovery || isInterrupted;

  bool get hasRecoveryRecords =>
      result?.recoveryRecordIds.isNotEmpty ?? false;

  List<String> get recoveryRecordIds =>
      result?.recoveryRecordIds ?? const [];

  bool get canReviewRecovery =>
      isTerminal &&
      (needsAttention || hasRecoveryRecords);

  bool get canRetryFailedItems =>
      isTerminal &&
      !needsAttention &&
      (result?.retryableFailures.isNotEmpty ?? false);

  bool get canRemoveFromHistory =>
      isTerminal && !needsAttention;

  bool get canPause =>
      capabilities.supportsPause &&
      status == OperationStatus.running;

  bool get canResume =>
      capabilities.supportsPause &&
      status == OperationStatus.paused;

  bool get canCancel =>
      status == OperationStatus.queued ||
      (capabilities.supportsCancellation &&
          !isTerminal &&
          status != OperationStatus.cancelling);

  Duration? get executionDuration {
    final started = startedAt;

    if (started == null) {
      return null;
    }

    final finished = finishedAt;

    if (finished != null) {
      final duration = finished.difference(started);

      return duration.isNegative
          ? Duration.zero
          : duration;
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
}
