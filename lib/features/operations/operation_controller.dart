import 'dart:async';

import 'operation_models.dart';

class OperationCancelledException implements Exception {
  const OperationCancelledException();

  @override
  String toString() => 'Operation cancelled.';
}

class OperationController {
  final OperationCapabilities capabilities;

  bool _paused = false;
  bool _cancelled = false;
  bool _disposed = false;

  Completer<void>? _resumeCompleter;
  Completer<OperationConflictPolicy>? _conflictCompleter;

  OperationConflict? _pendingConflict;
  OperationConflictPolicy? _rememberedConflictPolicy;

  OperationController({
    required this.capabilities,
  });

  bool get isPaused => _paused;

  bool get isCancelled => _cancelled;

  bool get isDisposed => _disposed;

  bool get isWaitingForConflict => _conflictCompleter != null;

  OperationConflict? get pendingConflict => _pendingConflict;

  bool get canPause =>
      !_disposed &&
      !_cancelled &&
      !_paused &&
      !isWaitingForConflict &&
      capabilities.supportsPause;

  bool get canResume =>
      !_disposed && !_cancelled && _paused && capabilities.supportsPause;

  bool get canCancel =>
      !_disposed && !_cancelled && capabilities.supportsCancellation;

  bool pause() {
    if (!canPause) return false;

    _paused = true;
    _resumeCompleter = Completer<void>();

    return true;
  }

  bool resume() {
    if (!canResume) return false;

    _paused = false;

    final completer = _resumeCompleter;
    _resumeCompleter = null;

    if (completer != null && !completer.isCompleted) {
      completer.complete();
    }

    return true;
  }

  bool cancel() {
    if (!canCancel) return false;

    _cancelled = true;
    _releaseWaiters();

    return true;
  }

  void throwIfCancelled() {
    if (_cancelled || _disposed) {
      throw const OperationCancelledException();
    }
  }

  Future<void> checkpoint() async {
    throwIfCancelled();

    while (_paused) {
      final completer = _resumeCompleter;

      if (completer == null) break;

      await completer.future;

      throwIfCancelled();
    }

    throwIfCancelled();
  }

  Future<OperationConflictPolicy> requestConflictResolution({
    required OperationConflict conflict,
    required void Function(OperationConflict conflict) onConflict,
  }) async {
    await checkpoint();

    final rememberedPolicy = _rememberedConflictPolicy;

    if (rememberedPolicy != null) {
      return rememberedPolicy;
    }

    if (_conflictCompleter != null) {
      throw StateError(
        'Another conflict is already awaiting resolution.',
      );
    }

    final completer = Completer<OperationConflictPolicy>();

    _pendingConflict = conflict;
    _conflictCompleter = completer;

    try {
      onConflict(conflict);

      final policy = await completer.future;

      throwIfCancelled();

      return policy;
    } finally {
      _pendingConflict = null;
      _conflictCompleter = null;
    }
  }

  bool resolveConflict(
    OperationConflictPolicy policy, {
    bool applyToAll = false,
  }) {
    if (_disposed || _cancelled) return false;

    if (policy == OperationConflictPolicy.ask) {
      return false;
    }

    final completer = _conflictCompleter;

    if (completer == null || completer.isCompleted) {
      return false;
    }

    if (applyToAll) {
      _rememberedConflictPolicy = policy;
    }

    completer.complete(policy);

    return true;
  }

  void clearRememberedConflictPolicy() {
    _rememberedConflictPolicy = null;
  }

  void _releaseWaiters() {
    _paused = false;

    final resumeCompleter = _resumeCompleter;
    _resumeCompleter = null;

    if (resumeCompleter != null && !resumeCompleter.isCompleted) {
      resumeCompleter.complete();
    }

    final conflictCompleter = _conflictCompleter;

    if (conflictCompleter != null && !conflictCompleter.isCompleted) {
      conflictCompleter.complete(
        OperationConflictPolicy.skip,
      );
    }
  }

  void dispose() {
    if (_disposed) return;

    _disposed = true;
    _cancelled = true;

    _releaseWaiters();

    _pendingConflict = null;
    _rememberedConflictPolicy = null;
  }
}
