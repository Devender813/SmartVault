
import 'operation_controller.dart';
import 'operation_models.dart';

typedef OperationProgressCallback = void Function(
  OperationProgress progress,
);

typedef OperationConflictCallback = void Function(
  OperationConflict conflict,
);

abstract class OperationExecutor {
  OperationBackend get backend;

  bool supports(OperationRequest request) {
    return request.backend == backend;
  }

  OperationCapabilities capabilitiesFor(
    OperationRequest request,
  );

  Future<void> validate(
    OperationRequest request,
  );

  Future<OperationResult> execute({
    required OperationRequest request,
    required OperationController controller,
    required OperationProgressCallback onProgress,
    required OperationConflictCallback onConflict,
  });
}

class OperationExecutionContext {
  final OperationRequest request;
  final OperationController controller;
  final OperationProgressCallback onProgress;
  final OperationConflictCallback onConflict;

  final Stopwatch _stopwatch = Stopwatch();

  OperationExecutionContext({
    required this.request,
    required this.controller,
    required this.onProgress,
    required this.onConflict,
  });

  Duration get elapsed => _stopwatch.elapsed;

  bool get isCancelled => controller.isCancelled;

  bool get isPaused => controller.isPaused;

  void start() {
    _stopwatch.start();
  }

  void stop() {
    _stopwatch.stop();
  }

  Future<void> checkpoint() async {
    await controller.checkpoint();
  }

  void throwIfCancelled() {
    controller.throwIfCancelled();
  }

  void reportProgress({
    int processedBytes = 0,
    int? totalBytes,
    int completedItems = 0,
    int failedItems = 0,
    int skippedItems = 0,
    double bytesPerSecond = 0,
    String? currentItem,
  }) {
    onProgress(
      OperationProgress(
        processedBytes: processedBytes,
        totalBytes: totalBytes,
        completedItems: completedItems,
        failedItems: failedItems,
        skippedItems: skippedItems,
        totalItems: request.totalItems,
        bytesPerSecond: bytesPerSecond,
        currentItem: currentItem,
        elapsed: elapsed,
      ),
    );
  }

  Future<OperationConflictPolicy> resolveConflict({
    required String source,
    required String destination,
    required String name,
    required bool isDirectory,
  }) async {
    await checkpoint();

    final policy = request.conflictPolicy;

    if (policy != OperationConflictPolicy.ask) {
      return policy;
    }

    return controller.requestConflictResolution(
      conflict: OperationConflict(
        operationId: request.id,
        source: source,
        destination: destination,
        name: name,
        isDirectory: isDirectory,
      ),
      onConflict: onConflict,
    );
  }
}

class OperationExecutorRegistry {
  final Map<OperationBackend, OperationExecutor>
      _executors = {};

  void register(OperationExecutor executor) {
    if (_executors.containsKey(executor.backend)) {
      throw StateError(
        'An executor is already registered for '
        '${executor.backend.name}.',
      );
    }

    _executors[executor.backend] = executor;
  }

  bool isRegistered(OperationBackend backend) {
    return _executors.containsKey(backend);
  }

  OperationExecutor executorFor(
    OperationRequest request,
  ) {
    final executor = _executors[request.backend];

    if (executor == null) {
      throw StateError(
        'No operation executor is registered for '
        '${request.backend.name}.',
      );
    }

    if (!executor.supports(request)) {
      throw UnsupportedError(
        '${request.type.name} is not supported by '
        '${request.backend.name}.',
      );
    }

    return executor;
  }

  List<OperationBackend> get registeredBackends =>
      List.unmodifiable(_executors.keys);
}

class OperationValidationException implements Exception {
  final String message;

  const OperationValidationException(this.message);

  @override
  String toString() => message;
}
