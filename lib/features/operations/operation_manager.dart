
import 'dart:async';

import 'package:flutter/foundation.dart';

import 'operation_controller.dart';
import 'operation_executor.dart';
import 'operation_models.dart';
import 'operation_persistence.dart';

class OperationManager extends ChangeNotifier {
  OperationManager({
    required OperationExecutorRegistry registry,
    OperationPersistence? persistence,
  })  : _registry = registry,
        _persistence =
            persistence ?? OperationPersistence();

  final OperationExecutorRegistry _registry;
  final OperationPersistence _persistence;

  final Map<String, OperationSnapshot>
      _operations = {};

  final List<String> _queue = [];

  OperationController? _activeController;
  String? _activeOperationId;

  bool _processing = false;
  bool _disposed = false;
  bool _initialized = false;
  bool _initializing = false;
  bool _persistenceBlocked = false;

  Future<void>? _initializationFuture;

  String? _persistenceError;

  Timer? _saveTimer;

  int _idCounter = 0;

  bool get isInitialized => _initialized;

  bool get isInitializing => _initializing;

  bool get isPersistenceBlocked =>
      _persistenceBlocked;

  String? get persistenceError =>
      _persistenceError;

  List<OperationSnapshot> get operations =>
      List.unmodifiable(_operations.values);

  List<OperationSnapshot> get activeOperations =>
      List.unmodifiable(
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
      (a, b) =>
          (b.finishedAt ?? b.request.createdAt)
              .compareTo(
        a.finishedAt ?? a.request.createdAt,
      ),
    );

    return List.unmodifiable(items);
  }

  List<OperationSnapshot>
      get interruptedOperations =>
          List.unmodifiable(
            history.where(
              (operation) =>
                  operation.isInterrupted,
            ),
          );

  List<OperationSnapshot>
      get recoveryRequiredOperations =>
          List.unmodifiable(
            history.where(
              (operation) =>
                  operation.requiresRecovery,
            ),
          );

  List<OperationSnapshot>
      get attentionRequiredOperations =>
          List.unmodifiable(
            history.where(
              (operation) =>
                  operation.needsAttention,
            ),
          );

  List<OperationSnapshot> get queuedOperations =>
      List.unmodifiable(
        _queue
            .map((id) => _operations[id])
            .whereType<OperationSnapshot>(),
      );

  OperationSnapshot? get activeOperation =>
      _operations[_activeOperationId];

  int get activeCount => activeOperations.length;

  int get queuedCount => _queue.length;

  int get recoveryRequiredCount =>
      recoveryRequiredOperations.length;

  int get interruptedCount =>
      interruptedOperations.length;

  int get attentionRequiredCount =>
      attentionRequiredOperations.length;

  bool get hasRecoveryRequiredOperations =>
      recoveryRequiredCount > 0;

  bool get hasAttentionRequiredOperations =>
      attentionRequiredCount > 0;

  bool get isProcessing => _processing;

  OperationSnapshot? operationById(String id) =>
      _operations[id];

  Future<void> initialize() {
    _ensureAvailable();

    if (_initialized) {
      return Future<void>.value();
    }

    return _initializationFuture ??=
        _restoreOperations();
  }

  Future<void> _restoreOperations() async {
    _initializing = true;

    _notify();

    try {
      final restored = await _persistence.load();

      if (_disposed) return;

      for (final operation in restored) {
        _operations[operation.request.id] =
            operation;
      }

      _persistenceBlocked = false;
      _persistenceError = null;
      _initialized = true;

      if (restored.isNotEmpty) {
        await flushPersistence();
      }
    } catch (error) {
      if (_disposed) return;

      _persistenceBlocked = true;

      _persistenceError =
          'Unable to restore operation history: '
          '$error';

      // Preserve potentially recoverable history
      // instead of overwriting unreadable records.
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

  String enqueue(OperationRequest request) {
    _ensureReady();

    if (_persistenceBlocked) {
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
        'Operation ID already exists: '
        '${request.id}',
      );
    }

    if (request.items.isEmpty) {
      throw const OperationValidationException(
        'No items were selected.',
      );
    }

    final executor =
        _registry.executorFor(request);

    final capabilities =
        executor.capabilitiesFor(request);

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

  Future<void> _processQueue() async {
    if (_processing ||
        _disposed ||
        !_initialized ||
        _persistenceBlocked) {
      return;
    }

    _processing = true;

    try {
      while (_queue.isNotEmpty && !_disposed) {
        final id = _queue.removeAt(0);

        final operation = _operations[id];

        if (operation == null ||
            operation.status !=
                OperationStatus.queued) {
          continue;
        }

        await _executeOperation(operation);
      }
    } finally {
      _processing = false;

      _notify();

      if (_queue.isNotEmpty &&
          !_disposed &&
          !_persistenceBlocked) {
        unawaited(_processQueue());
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

      final executor =
          _registry.executorFor(request);

      await executor.validate(request);

      await controller.checkpoint();

      _update(
        id,
        status: OperationStatus.running,
      );

      // Persist the operation before allowing
      // the executor to modify filesystem data.
      await flushPersistence();

      await controller.checkpoint();

      if (_persistenceError != null ||
          _persistenceBlocked) {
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
          if (_disposed ||
              _activeOperationId != id) {
            return;
          }

          _update(
            id,
            progress: progress,
          );
        },
        onConflict: (conflict) {
          if (_disposed ||
              _activeOperationId != id ||
              controller.isCancelled) {
            return;
          }

          _update(
            id,
            status:
                OperationStatus.waitingForConflict,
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
      // Once execution has started, an unexpected
      // cancellation exception may not contain the
      // full item results. Preserve the last known
      // progress instead of inventing a result.
      _finish(
        id,
        status: executionStarted
            ? OperationStatus.interrupted
            : OperationStatus.cancelled,
        result: executionStarted
            ? null
            : OperationResult(cancelled: true),
        errorMessage: executionStarted
            ? 'Cancellation interrupted execution '
                'before a complete result was returned. '
                'Review the operation before retrying.'
            : null,
      );
    } catch (error) {
      // Unexpected exceptions during execution
      // may leave filesystem changes behind.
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

      await flushPersistence();

      _notify();
    }
  }

  OperationStatus _statusForResult(
    OperationResult result,
    int totalItems,
  ) {
    // Recovery takes priority over cancellation
    // and ordinary failure so unresolved data
    // remains visible to the user.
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
      if (result.hasSuccessfulItems ||
          result.hasSkippedItems) {
        return OperationStatus.partiallyCompleted;
      }

      return OperationStatus.failed;
    }

    if (result.hasSkippedItems) {
      return OperationStatus.partiallyCompleted;
    }

    return OperationStatus.completed;
  }

  bool pause(String id) {
    if (_disposed ||
        _activeOperationId != id) {
      return false;
    }

    final operation = _operations[id];

    if (operation == null ||
        !operation.canPause) {
      return false;
    }

    if (_activeController?.pause() != true) {
      return false;
    }

    _update(
      id,
      status: OperationStatus.paused,
      progress: _withoutSpeed(
        operation.progress,
      ),
    );

    return true;
  }

  bool resume(String id) {
    if (_disposed ||
        _activeOperationId != id) {
      return false;
    }

    final operation = _operations[id];

    if (operation == null ||
        !operation.canResume) {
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
    if (_disposed) return false;

    final operation = _operations[id];

    if (operation == null ||
        !operation.canCancel) {
      return false;
    }

    if (operation.status ==
        OperationStatus.queued) {
      _queue.remove(id);

      _finish(
        id,
        status: OperationStatus.cancelled,
        result: OperationResult(
          cancelled: true,
        ),
      );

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
      progress: _withoutSpeed(
        operation.progress,
      ),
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
        operation.status !=
            OperationStatus.waitingForConflict) {
      return false;
    }

    final resolved =
        _activeController?.resolveConflict(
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

  String? retryFailed(String id) {
    _ensureReady();

    if (_persistenceBlocked) {
      return null;
    }

    final operation = _operations[id];

    if (operation == null ||
        !operation.canRetryFailedItems ||
        _activeOperationId == id) {
      return null;
    }

    final result = operation.result;

    if (result == null ||
        result.requiresRecovery) {
      return null;
    }

    final retryableSources = result
        .retryableFailures
        .map(
          (failure) => failure.source,
        )
        .toSet();

    if (retryableSources.isEmpty) {
      return null;
    }

    final original = operation.request;

    final items = original.items
        .where(
          (item) => retryableSources.contains(
            item.source,
          ),
        )
        .toList();

    if (items.isEmpty) {
      return null;
    }

    return enqueue(
      OperationRequest(
        id: generateId(),
        type: original.type,
        backend: original.backend,
        items: items,
        destination: original.destination,
        newName: original.newName,
        conflictPolicy:
            OperationConflictPolicy.ask,
      ),
    );
  }

  bool removeHistoryItem(String id) {
    if (_disposed ||
        !_initialized ||
        _persistenceBlocked) {
      return false;
    }

    final operation = _operations[id];

    if (operation == null ||
        !operation.canRemoveFromHistory ||
        _activeOperationId == id) {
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
        _persistenceBlocked) {
      return;
    }

    // Preserve interrupted operations and
    // operations requiring recovery.
    _operations.removeWhere(
      (id, operation) =>
          operation.canRemoveFromHistory &&
          id != _activeOperationId,
    );

    _notify();

    _scheduleSave(immediate: true);
  }

  OperationProgress _withoutSpeed(
    OperationProgress progress,
  ) {
    return OperationProgress(
      processedBytes: progress.processedBytes,
      totalBytes: progress.totalBytes,
      completedItems: progress.completedItems,
      failedItems: progress.failedItems,
      skippedItems: progress.skippedItems,
      recoveryRequiredItems:
          progress.recoveryRequiredItems,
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
    final previous = _operations[id];

    if (previous == null ||
        previous.isTerminal) {
      return;
    }

    final oldProgress = previous.progress;

    final finalProgress = OperationProgress(
      processedBytes:
          oldProgress.processedBytes,
      totalBytes: oldProgress.totalBytes,
      completedItems:
          result?.successfulItems ??
              oldProgress.completedItems,
      failedItems:
          result?.failedItems ??
              oldProgress.failedItems,
      skippedItems:
          result?.skippedItems ??
              oldProgress.skippedItems,
      recoveryRequiredItems:
          result?.recoveryRequiredItems ??
              oldProgress.recoveryRequiredItems,
      totalItems: previous.request.totalItems,
      bytesPerSecond: 0,
      currentItem: null,
      elapsed: oldProgress.elapsed,
    );

    _update(
      id,
      status: status,
      progress: finalProgress,
      result: result,
      finishedAt: DateTime.now(),
      errorMessage: errorMessage,
      clearConflict: true,
    );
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

    if (previous == null ||
        previous.isTerminal) {
      return;
    }

    final nextStatus =
        status ?? previous.status;

    var nextProgress =
        progress ?? previous.progress;

    if (nextStatus == OperationStatus.paused ||
        nextStatus ==
            OperationStatus.cancelling ||
        nextStatus ==
            OperationStatus.waitingForConflict) {
      nextProgress =
          _withoutSpeed(nextProgress);
    }

    _operations[id] = OperationSnapshot(
      request: previous.request,
      status: nextStatus,
      progress: nextProgress,
      capabilities: previous.capabilities,
      result: result ?? previous.result,
      conflict: clearConflict
          ? null
          : conflict ?? previous.conflict,
      startedAt:
          startedAt ?? previous.startedAt,
      finishedAt:
          finishedAt ?? previous.finishedAt,
      errorMessage:
          errorMessage ?? previous.errorMessage,
    );

    _notify();

    _scheduleSave(
      immediate:
          status != null &&
              status != previous.status,
    );
  }

  void _scheduleSave({
    bool immediate = false,
  }) {
    if (_disposed ||
        !_initialized ||
        _persistenceBlocked) {
      return;
    }

    if (immediate) {
      _saveTimer?.cancel();
      _saveTimer = null;

      unawaited(flushPersistence());

      return;
    }

    // Avoid writing history for every transfer
    // progress callback.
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

    if (_disposed ||
        !_initialized ||
        _persistenceBlocked) {
      return;
    }

    final snapshot = operations;

    try {
      await _persistence.save(snapshot);

      if (_disposed) return;

      if (_persistenceError != null) {
        _persistenceError = null;

        _notify();
      }
    } catch (error) {
      if (_disposed) return;

      _persistenceError =
          'Unable to save operation history: '
          '$error';

      _notify();
    }
  }

  void _ensureAvailable() {
    if (_disposed) {
      throw StateError(
        'Operation Manager has been disposed.',
      );
    }
  }

  void _ensureReady() {
    _ensureAvailable();

    if (!_initialized) {
      throw StateError(
        'Operation Manager has not '
        'been initialized.',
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

    if (_initialized &&
        !_persistenceBlocked) {
      final snapshot = operations;

      unawaited(
        _persistence.save(snapshot).catchError(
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

    _activeController?.dispose();

    _queue.clear();

    super.dispose();
  }
}
