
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
}

enum OperationBackend {
  windows,
  androidSharedStorage,
  androidSaf,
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

  bool get isTransfer =>
      type == OperationType.copy ||
      type == OperationType.move;

  bool get isBulk => items.length > 1;

  String get title {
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
    this.totalItems = 0,
    this.bytesPerSecond = 0,
    this.currentItem,
    this.elapsed = Duration.zero,
  });

  int get processedItems =>
      completedItems + failedItems + skippedItems;

  double? get byteProgress {
    final total = totalBytes;

    if (total == null || total <= 0) return null;

    return (processedBytes / total)
        .clamp(0.0, 1.0)
        .toDouble();
  }

  double? get itemProgress {
    if (totalItems <= 0) return null;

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

    if (remaining <= 0) return Duration.zero;

    final seconds = remaining / bytesPerSecond;

    if (!seconds.isFinite) return null;

    return Duration(seconds: seconds.ceil());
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
  final bool cancelled;

  OperationResult({
    this.successfulItems = 0,
    this.skippedItems = 0,
    List<OperationFailure> failures = const [],
    this.cancelled = false,
  }) : failures = List.unmodifiable(failures);

  int get failedItems => failures.length;

  bool get hasErrors => failures.isNotEmpty;

  bool get isSuccessful =>
      !cancelled && failures.isEmpty;

  List<OperationFailure> get retryableFailures =>
      List.unmodifiable(
        failures.where((failure) => failure.retryable),
      );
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
        return true;

      default:
        return false;
    }
  }

  bool get isActive => !isTerminal;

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
    }
  }
}
