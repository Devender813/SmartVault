
import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'operation_models.dart';

class OperationPersistence {
  static const int _schemaVersion = 1;

  Future<void> _pendingWrite = Future<void>.value();

  Future<Directory> _getDirectory() async {
    final support = await getApplicationSupportDirectory();

    final directory = Directory(
      '${support.path}${Platform.pathSeparator}operations',
    );

    await directory.create(recursive: true);

    return directory;
  }

  Future<File> _getFile() async {
    final directory = await _getDirectory();

    return File(
      '${directory.path}${Platform.pathSeparator}'
      'operation_history.json',
    );
  }

  Future<void> save(
    Iterable<OperationSnapshot> operations,
  ) {
    final data = jsonEncode({
      'schemaVersion': _schemaVersion,
      'savedAt': DateTime.now().toIso8601String(),
      'operations': operations.map(_encodeSnapshot).toList(),
    });

    final write = _pendingWrite.then(
      (_) => _write(data),
    );

    _pendingWrite = write.then<void>(
      (_) {},
      onError: (Object error, StackTrace stackTrace) {},
    );

    return write;
  }

  Future<void> _write(String data) async {
    final file = await _getFile();
    final temporary = File('${file.path}.tmp');
    final backup = File('${file.path}.bak');

    await temporary.writeAsString(
      data,
      flush: true,
    );

    try {
      if (await file.exists()) {
        if (await backup.exists()) {
          await backup.delete();
        }

        await file.rename(backup.path);
      }

      await temporary.rename(file.path);
    } catch (_) {
      if (!await file.exists() && await backup.exists()) {
        await backup.rename(file.path);
      }

      rethrow;
    }
  }

  Future<List<OperationSnapshot>> load() async {
    await _pendingWrite;

    final file = await _getFile();
    final backup = File('${file.path}.bak');

    Object? lastError;

    for (final candidate in [file, backup]) {
      if (!await candidate.exists()) continue;

      try {
        final content = await candidate.readAsString();

        final decoded = _asMap(
          jsonDecode(content),
        );

        if (decoded['schemaVersion'] != _schemaVersion) {
          throw const FormatException(
            'Unsupported operation history version.',
          );
        }

        final records = decoded['operations'] as List;

        return List.unmodifiable(
          records.map(
            (record) => _decodeSnapshot(
              _asMap(record),
            ),
          ),
        );
      } catch (error) {
        lastError = error;
      }
    }

    if (lastError != null) {
      throw FormatException(
        'Unable to restore operation history: $lastError',
      );
    }

    return const [];
  }

  Map<String, dynamic> _encodeSnapshot(
    OperationSnapshot snapshot,
  ) {
    final request = snapshot.request;
    final progress = snapshot.progress;
    final result = snapshot.result;

    return {
      'request': {
        'id': request.id,
        'type': request.type.name,
        'backend': request.backend.name,
        'destination': request.destination,
        'newName': request.newName,
        'conflictPolicy': request.conflictPolicy.name,
        'createdAt': request.createdAt.toIso8601String(),
        'items': request.items.map((item) {
          return {
            'source': item.source,
            'name': item.name,
            'isDirectory': item.isDirectory,
            'sizeBytes': item.sizeBytes,
          };
        }).toList(),
      },
      'status': snapshot.status.name,
      'startedAt': snapshot.startedAt?.toIso8601String(),
      'finishedAt': snapshot.finishedAt?.toIso8601String(),
      'errorMessage': snapshot.errorMessage,
      'progress': {
        'processedBytes': progress.processedBytes,
        'totalBytes': progress.totalBytes,
        'completedItems': progress.completedItems,
        'failedItems': progress.failedItems,
        'skippedItems': progress.skippedItems,
        'totalItems': progress.totalItems,
        'bytesPerSecond': progress.bytesPerSecond.isFinite
            ? progress.bytesPerSecond
            : 0,
        'currentItem': progress.currentItem,
        'elapsedMilliseconds':
            progress.elapsed.inMilliseconds,
      },
      'capabilities': {
        'supportsByteProgress':
            snapshot.capabilities.supportsByteProgress,
        'supportsPause':
            snapshot.capabilities.supportsPause,
        'supportsCancellation':
            snapshot.capabilities.supportsCancellation,
        'supportsRecovery':
            snapshot.capabilities.supportsRecovery,
      },
      if (result != null)
        'result': {
          'successfulItems': result.successfulItems,
          'skippedItems': result.skippedItems,
          'cancelled': result.cancelled,
          'failures': result.failures.map((failure) {
            return {
              'source': failure.source,
              'name': failure.name,
              'message': failure.message,
              'retryable': failure.retryable,
            };
          }).toList(),
        },
    };
  }

  OperationSnapshot _decodeSnapshot(
    Map<String, dynamic> data,
  ) {
    final requestData = _asMap(data['request']);
    final progressData = _asMap(data['progress']);
    final capabilityData = _asMap(data['capabilities']);

    final items = (requestData['items'] as List).map(
      (value) {
        final item = _asMap(value);

        return OperationItem(
          source: item['source'] as String,
          name: item['name'] as String,
          isDirectory: item['isDirectory'] as bool,
          sizeBytes: item['sizeBytes'] as int?,
        );
      },
    ).toList();

    final request = OperationRequest(
      id: requestData['id'] as String,
      type: OperationType.values.byName(
        requestData['type'] as String,
      ),
      backend: OperationBackend.values.byName(
        requestData['backend'] as String,
      ),
      items: items,
      destination: requestData['destination'] as String?,
      newName: requestData['newName'] as String?,
      conflictPolicy: OperationConflictPolicy.values.byName(
        requestData['conflictPolicy'] as String,
      ),
      createdAt: DateTime.parse(
        requestData['createdAt'] as String,
      ),
    );

    final progress = OperationProgress(
      processedBytes:
          progressData['processedBytes'] as int? ?? 0,
      totalBytes: progressData['totalBytes'] as int?,
      completedItems:
          progressData['completedItems'] as int? ?? 0,
      failedItems:
          progressData['failedItems'] as int? ?? 0,
      skippedItems:
          progressData['skippedItems'] as int? ?? 0,
      totalItems:
          progressData['totalItems'] as int? ??
              request.totalItems,
      bytesPerSecond: 0,
      currentItem: progressData['currentItem'] as String?,
      elapsed: Duration(
        milliseconds:
            progressData['elapsedMilliseconds'] as int? ?? 0,
      ),
    );

    final capabilities = OperationCapabilities(
      supportsByteProgress:
          capabilityData['supportsByteProgress'] as bool? ??
              false,
      supportsPause:
          capabilityData['supportsPause'] as bool? ?? false,
      supportsCancellation:
          capabilityData['supportsCancellation'] as bool? ??
              false,
      supportsRecovery:
          capabilityData['supportsRecovery'] as bool? ??
              false,
    );

    final savedStatus = OperationStatus.values.byName(
      data['status'] as String,
    );

    final interrupted = !_isTerminal(savedStatus);

    return OperationSnapshot(
      request: request,
      status: interrupted
          ? OperationStatus.interrupted
          : savedStatus,
      progress: progress,
      capabilities: capabilities,
      result: _decodeResult(data['result']),
      startedAt: _parseDate(data['startedAt']),
      finishedAt: interrupted
          ? DateTime.now()
          : _parseDate(data['finishedAt']),
      errorMessage: interrupted
          ? 'The application closed before this operation '
              'finished. Review the source and destination '
              'before attempting recovery.'
          : data['errorMessage'] as String?,
    );
  }

  OperationResult? _decodeResult(dynamic value) {
    if (value == null) return null;

    final data = _asMap(value);

    final failures = (data['failures'] as List? ?? [])
        .map((value) {
      final failure = _asMap(value);

      return OperationFailure(
        source: failure['source'] as String,
        name: failure['name'] as String,
        message: failure['message'] as String,
        retryable: failure['retryable'] as bool? ?? false,
      );
    }).toList();

    return OperationResult(
      successfulItems:
          data['successfulItems'] as int? ?? 0,
      skippedItems:
          data['skippedItems'] as int? ?? 0,
      cancelled: data['cancelled'] as bool? ?? false,
      failures: failures,
    );
  }

  bool _isTerminal(OperationStatus status) {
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

  DateTime? _parseDate(dynamic value) {
    if (value is! String) return null;

    return DateTime.tryParse(value);
  }

  Map<String, dynamic> _asMap(dynamic value) {
    if (value is! Map) {
      throw const FormatException(
        'Invalid operation history record.',
      );
    }

    return Map<String, dynamic>.from(value);
  }

  Future<void> clear() {
    return save(const <OperationSnapshot>[]);
  }
}
