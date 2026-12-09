
import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'operation_models.dart';

class OperationPersistence {
  static const int _schemaVersion = 3;

  static const Set<int> _supportedVersions = {
    1,
    2,
    3,
  };

  Future<void> _pendingWrite = Future<void>.value();

  Future<Directory> _getDirectory() async {
    final support =
        await getApplicationSupportDirectory();

    final directory = Directory(
      '${support.path}${Platform.pathSeparator}'
      'operations',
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
    final snapshots = operations.toList();

    _validateHistory(snapshots);

    final data = jsonEncode({
      'schemaVersion': _schemaVersion,
      'savedAt': DateTime.now().toIso8601String(),
      'operations':
          snapshots.map(_encodeSnapshot).toList(),
    });

    final write = _pendingWrite.then(
      (_) => _write(data),
    );

    _pendingWrite = write.then<void>(
      (_) {},
      onError: (
        Object error,
        StackTrace stackTrace,
      ) {},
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
      if (!await file.exists() &&
          await backup.exists()) {
        await backup.rename(file.path);
      }

      rethrow;
    }
  }

  Future<List<OperationSnapshot>> load() async {
    await _pendingWrite;

    final file = await _getFile();

    final backup = File('${file.path}.bak');
    final temporary = File('${file.path}.tmp');

    Object? lastError;

    for (final candidate in [
      file,
      backup,
      temporary,
    ]) {
      if (!await candidate.exists()) {
        continue;
      }

      try {
        final content =
            await candidate.readAsString();

        final decoded = _asMap(
          jsonDecode(content),
        );

        final version = decoded['schemaVersion'];

        if (version is! int ||
            !_supportedVersions.contains(version)) {
          throw const _UnsupportedHistoryVersion();
        }

        final records = decoded['operations'];

        if (records is! List) {
          throw const FormatException(
            'Invalid operation history records.',
          );
        }

        final restored = <OperationSnapshot>[];

        final operationIds = <String>{};

        for (final value in records) {
          final snapshot = _decodeSnapshot(
            _asMap(value),
            schemaVersion: version,
          );

          if (!operationIds.add(
            snapshot.request.id,
          )) {
            throw const FormatException(
              'Duplicate operation history ID.',
            );
          }

          restored.add(snapshot);
        }

        _validateHistory(restored);

        return List.unmodifiable(restored);
      } on _UnsupportedHistoryVersion {
        // Never silently downgrade history
        // written using an unsupported schema.
        rethrow;
      } catch (error) {
        lastError = error;
      }
    }

    if (lastError != null) {
      throw FormatException(
        'Unable to restore operation history: '
        '$lastError',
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
        'conflictPolicy':
            request.conflictPolicy.name,
        'createdAt':
            request.createdAt.toIso8601String(),

        // Schema version 3 retry information.
        'retryOfOperationId':
            request.retryOfOperationId,
        'retryRootOperationId':
            request.retryRootOperationId,
        'retryAttempt': request.retryAttempt,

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
      'startedAt':
          snapshot.startedAt?.toIso8601String(),
      'finishedAt':
          snapshot.finishedAt?.toIso8601String(),
      'errorMessage': snapshot.errorMessage,
      'progress': {
        'processedBytes': progress.processedBytes,
        'totalBytes': progress.totalBytes,
        'completedItems': progress.completedItems,
        'failedItems': progress.failedItems,
        'skippedItems': progress.skippedItems,
        'recoveryRequiredItems':
            progress.recoveryRequiredItems,
        'totalItems': progress.totalItems,
        'bytesPerSecond':
            progress.bytesPerSecond.isFinite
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
        'result': _encodeResult(result),
    };
  }

  Map<String, dynamic> _encodeResult(
    OperationResult result,
  ) {
    return {
      'successfulItems': result.successfulItems,
      'skippedItems': result.skippedItems,
      'cancelled': result.cancelled,

      // Schema version 3 source tracking.
      'successfulSources':
          result.successfulSources.toList(),

      'resolvedRetrySources':
          result.resolvedRetrySources.toList(),

      'failures': result.failures.map((failure) {
        return {
          'source': failure.source,
          'name': failure.name,
          'message': failure.message,
          'retryable': failure.retryable,
        };
      }).toList(),

      'recoveryItems':
          result.recoveryItems.map((item) {
        return {
          'source': item.source,
          'name': item.name,
          'destination': item.destination,
          'recoveryRecordId':
              item.recoveryRecordId,
          'message': item.message,
          'destinationPublished':
              item.destinationPublished,
          'destinationVerified':
              item.destinationVerified,
          'sourceRemoved': item.sourceRemoved,
        };
      }).toList(),
    };
  }

  OperationSnapshot _decodeSnapshot(
    Map<String, dynamic> data, {
    required int schemaVersion,
  }) {
    final requestData = _asMap(data['request']);

    final progressData = _asMap(data['progress']);

    final capabilityData =
        _asMap(data['capabilities']);

    final items = (requestData['items'] as List)
        .map(
      (value) {
        final item = _asMap(value);

        return OperationItem(
          source: item['source'] as String,
          name: item['name'] as String,
          isDirectory:
              item['isDirectory'] as bool,
          sizeBytes: item['sizeBytes'] as int?,
        );
      },
    ).toList();

    final supportsRetryTracking =
        schemaVersion >= 3;

    if (supportsRetryTracking &&
        (!requestData.containsKey(
              'retryOfOperationId',
            ) ||
            !requestData.containsKey(
              'retryRootOperationId',
            ) ||
            !requestData.containsKey(
              'retryAttempt',
            ))) {
      throw const FormatException(
        'Missing persistent retry information.',
      );
    }

    final request = OperationRequest(
      id: requestData['id'] as String,
      type: OperationType.values.byName(
        requestData['type'] as String,
      ),
      backend: OperationBackend.values.byName(
        requestData['backend'] as String,
      ),
      items: items,
      destination:
          requestData['destination'] as String?,
      newName: requestData['newName'] as String?,
      conflictPolicy:
          OperationConflictPolicy.values.byName(
        requestData['conflictPolicy'] as String,
      ),
      createdAt: DateTime.parse(
        requestData['createdAt'] as String,
      ),

      // Older schemas contain no retry metadata.
      retryOfOperationId: supportsRetryTracking
          ? requestData['retryOfOperationId']
              as String?
          : null,

      retryRootOperationId: supportsRetryTracking
          ? requestData['retryRootOperationId']
              as String?
          : null,

      retryAttempt: supportsRetryTracking
          ? requestData['retryAttempt'] as int
          : 0,
    );

    final result = _decodeResult(
      data['result'],
      schemaVersion: schemaVersion,
    );

    final savedStatus =
        OperationStatus.values.byName(
      data['status'] as String,
    );

    final interrupted =
        !_isTerminal(savedStatus);

    // Recovery information takes priority
    // over ordinary interrupted status.
    final restoredStatus =
        (result?.requiresRecovery ?? false)
            ? OperationStatus.requiresRecovery
            : interrupted
                ? OperationStatus.interrupted
                : savedStatus;

    final progress = OperationProgress(
      processedBytes:
          progressData['processedBytes'] as int? ??
              0,

      totalBytes:
          progressData['totalBytes'] as int?,

      completedItems: result?.successfulItems ??
          (progressData['completedItems'] as int? ??
              0),

      failedItems: result?.failedItems ??
          (progressData['failedItems'] as int? ??
              0),

      skippedItems: result?.skippedItems ??
          (progressData['skippedItems'] as int? ??
              0),

      recoveryRequiredItems:
          result?.recoveryRequiredItems ??
              (progressData['recoveryRequiredItems']
                      as int? ??
                  0),

      totalItems:
          progressData['totalItems'] as int? ??
              request.totalItems,

      bytesPerSecond: 0,

      currentItem: interrupted
          ? progressData['currentItem'] as String?
          : null,

      elapsed: Duration(
        milliseconds:
            progressData['elapsedMilliseconds']
                    as int? ??
                0,
      ),
    );

    final capabilities = OperationCapabilities(
      supportsByteProgress:
          capabilityData['supportsByteProgress']
                  as bool? ??
              false,

      supportsPause:
          capabilityData['supportsPause'] as bool? ??
              false,

      supportsCancellation:
          capabilityData['supportsCancellation']
                  as bool? ??
              false,

      supportsRecovery:
          capabilityData['supportsRecovery']
                  as bool? ??
              false,
    );

    final savedError =
        data['errorMessage'] as String?;

    String? errorMessage = savedError;

    if (interrupted) {
      errorMessage = [
        'The application closed before this '
            'operation finished. Review the source '
            'and destination before attempting '
            'recovery.',
        if (savedError != null &&
            savedError.isNotEmpty)
          savedError,
      ].join('\n');
    } else if (restoredStatus ==
            OperationStatus.requiresRecovery &&
        (savedError == null ||
            savedError.isEmpty)) {
      errorMessage =
          'One or more items require recovery '
          'or additional finalization.';
    }

    return OperationSnapshot(
      request: request,
      status: restoredStatus,
      progress: progress,
      capabilities: capabilities,
      result: result,
      startedAt: _parseDate(data['startedAt']),
      finishedAt: interrupted
          ? DateTime.now()
          : _parseDate(data['finishedAt']),
      errorMessage: errorMessage,
    );
  }

  OperationResult? _decodeResult(
    dynamic value, {
    required int schemaVersion,
  }) {
    if (value == null) {
      return null;
    }

    final data = _asMap(value);

    final failures =
        (data['failures'] as List? ?? [])
            .map((value) {
      final failure = _asMap(value);

      return OperationFailure(
        source: failure['source'] as String,
        name: failure['name'] as String,
        message: failure['message'] as String,
        retryable:
            failure['retryable'] as bool? ?? false,
      );
    }).toList();

    final recoveryItems =
        (data['recoveryItems'] as List? ?? [])
            .map((value) {
      final item = _asMap(value);

      return OperationRecoveryItem(
        source: item['source'] as String,
        name: item['name'] as String,
        destination: item['destination'] as String?,
        recoveryRecordId:
            item['recoveryRecordId'] as String?,
        message: item['message'] as String,
        destinationPublished:
            item['destinationPublished'] as bool? ??
                false,
        destinationVerified:
            item['destinationVerified'] as bool? ??
                false,
        sourceRemoved:
            item['sourceRemoved'] as bool? ?? false,
      );
    }).toList();

    final supportsRetryTracking =
        schemaVersion >= 3;

    final successfulSources =
        supportsRetryTracking
            ? _decodeSourceList(
                data['successfulSources'],
                fieldName: 'successfulSources',
              )
            : const <String>[];

    final resolvedRetrySources =
        supportsRetryTracking
            ? _decodeSourceList(
                data['resolvedRetrySources'],
                fieldName: 'resolvedRetrySources',
              )
            : const <String>[];

    return OperationResult(
      successfulItems:
          data['successfulItems'] as int? ?? 0,
      skippedItems:
          data['skippedItems'] as int? ?? 0,
      cancelled:
          data['cancelled'] as bool? ?? false,
      failures: failures,
      recoveryItems: recoveryItems,
      successfulSources: successfulSources,
      resolvedRetrySources: resolvedRetrySources,
    );
  }

  List<String> _decodeSourceList(
    dynamic value, {
    required String fieldName,
  }) {
    if (value is! List) {
      throw FormatException(
        'Invalid operation history field: '
        '$fieldName',
      );
    }

    final sources = <String>[];

    final seen = <String>{};

    for (final source in value) {
      if (source is! String ||
          source.trim().isEmpty) {
        throw FormatException(
          'Invalid source in $fieldName.',
        );
      }

      if (!seen.add(source)) {
        throw FormatException(
          'Duplicate source in $fieldName.',
        );
      }

      sources.add(source);
    }

    return List.unmodifiable(sources);
  }

  void _validateHistory(
    List<OperationSnapshot> snapshots,
  ) {
    final byId = <String, OperationSnapshot>{};

    for (final snapshot in snapshots) {
      final request = snapshot.request;

      if (request.id.trim().isEmpty) {
        throw const FormatException(
          'Operation history contains an empty ID.',
        );
      }

      if (byId.containsKey(request.id)) {
        throw const FormatException(
          'Duplicate operation history ID.',
        );
      }

      byId[request.id] = snapshot;

      _validateSnapshot(snapshot);
    }

    for (final snapshot in snapshots) {
      final request = snapshot.request;

      if (!request.isRetry) {
        continue;
      }

      final parent =
          byId[request.retryOfOperationId];

      final root =
          byId[request.rootOperationId];

      // Older history entries may have been
      // explicitly removed by the user.
      //
      // Missing parents are retained rather than
      // inventing a new retry relationship.
      // The manager must not reconcile an
      // incomplete chain without further checks.

      if (parent != null) {
        _validateRetryParent(
          child: snapshot,
          parent: parent,
        );
      }

      if (root != null) {
        _validateRetryRoot(
          child: snapshot,
          root: root,
        );
      }

      _validateRetryChain(
        snapshot,
        byId,
      );
    }
  }

  void _validateSnapshot(
    OperationSnapshot snapshot,
  ) {
    final request = snapshot.request;
    final result = snapshot.result;

    if (request.items.isEmpty) {
      throw const FormatException(
        'Operation history contains an empty '
        'operation request.',
      );
    }

    if (result == null) {
      return;
    }

    if (result.successfulItems < 0 ||
        result.skippedItems < 0) {
      throw const FormatException(
        'Operation history contains invalid '
        'result counts.',
      );
    }

    if (result.processedItems >
        request.totalItems) {
      throw const FormatException(
        'Operation result exceeds the '
        'requested item count.',
      );
    }

    final requestedSources = request.items
        .map((item) => item.source)
        .toSet();

    for (final source in result.successfulSources) {
      if (!requestedSources.contains(source)) {
        throw const FormatException(
          'Successful source does not belong '
          'to the operation request.',
        );
      }
    }

    for (final source
        in result.resolvedRetrySources) {
      if (!requestedSources.contains(source)) {
        throw const FormatException(
          'Resolved retry source does not '
          'belong to the operation request.',
        );
      }
    }

    if (result.hasResolvedRetries &&
        (!snapshot.isTerminal ||
            snapshot.needsAttention ||
            snapshot.hasRecoveryRecords)) {
      throw const FormatException(
        'Retry resolution is attached to an '
        'operation that still requires attention.',
      );
    }
  }

  void _validateRetryParent({
    required OperationSnapshot child,
    required OperationSnapshot parent,
  }) {
    final childRequest = child.request;
    final parentRequest = parent.request;

    if (!parent.isTerminal ||
        parent.needsAttention ||
        parent.hasRecoveryRecords) {
      throw const FormatException(
        'Retry references an operation that '
        'is not eligible for retry.',
      );
    }

    if (childRequest.retryOfOperationId !=
        parentRequest.id) {
      throw const FormatException(
        'Invalid retry parent relationship.',
      );
    }

    if (childRequest.rootOperationId !=
        parentRequest.rootOperationId) {
      throw const FormatException(
        'Retry root does not match its parent.',
      );
    }

    if (childRequest.retryAttempt !=
        parentRequest.retryAttempt + 1) {
      throw const FormatException(
        'Invalid retry attempt sequence.',
      );
    }

    _validateRelatedRequests(
      childRequest,
      parentRequest,
    );

    final parentResult = parent.result;

    if (parentResult == null) {
      throw const FormatException(
        'Retry parent has no recorded result.',
      );
    }

    // Use original failures rather than
    // unresolved failures. A successful retry
    // may already have resolved these sources.
    final originalRetryableSources = parentResult
        .originalRetryableFailures
        .map((failure) => failure.source)
        .toSet();

    for (final item in childRequest.items) {
      if (!originalRetryableSources.contains(
        item.source,
      )) {
        throw const FormatException(
          'Retry contains a source that was '
          'not retryable in its parent.',
        );
      }
    }
  }

  void _validateRetryRoot({
    required OperationSnapshot child,
    required OperationSnapshot root,
  }) {
    final childRequest = child.request;
    final rootRequest = root.request;

    if (rootRequest.isRetry ||
        rootRequest.retryAttempt != 0) {
      throw const FormatException(
        'Retry root must be an original operation.',
      );
    }

    if (childRequest.rootOperationId !=
        rootRequest.id) {
      throw const FormatException(
        'Invalid retry root relationship.',
      );
    }

    _validateRelatedRequests(
      childRequest,
      rootRequest,
    );

    final rootResult = root.result;

    if (rootResult == null ||
        !root.isTerminal ||
        root.needsAttention ||
        root.hasRecoveryRecords) {
      throw const FormatException(
        'Retry root has no eligible '
        'historical result.',
      );
    }

    final rootRetryableSources = rootResult
        .originalRetryableFailures
        .map((failure) => failure.source)
        .toSet();

    for (final item in childRequest.items) {
      if (!rootRetryableSources.contains(
        item.source,
      )) {
        throw const FormatException(
          'Retry source does not belong to '
          'the original retryable failures.',
        );
      }
    }
  }

  void _validateRelatedRequests(
    OperationRequest child,
    OperationRequest related,
  ) {
    if (child.type != related.type ||
        child.backend != related.backend ||
        child.destination != related.destination ||
        child.newName != related.newName) {
      throw const FormatException(
        'Retry request does not match '
        'the related operation.',
      );
    }

    final selectedSources = <String>{};

    for (final item in child.items) {
      if (!selectedSources.add(item.source)) {
        throw const FormatException(
          'Retry contains duplicate sources.',
        );
      }

      final matches = related.items.any(
        (original) =>
            original.source == item.source &&
            original.name == item.name &&
            original.isDirectory ==
                item.isDirectory &&
            original.sizeBytes == item.sizeBytes,
      );

      if (!matches) {
        throw const FormatException(
          'Retry item does not belong to '
          'the related operation.',
        );
      }
    }
  }

  void _validateRetryChain(
    OperationSnapshot snapshot,
    Map<String, OperationSnapshot> byId,
  ) {
    final visited = <String>{};

    OperationSnapshot? current = snapshot;

    while (current != null) {
      final request = current.request;

      if (!visited.add(request.id)) {
        throw const FormatException(
          'Circular operation retry relationship.',
        );
      }

      if (!request.isRetry) {
        if (request.id !=
            snapshot.request.rootOperationId) {
          throw const FormatException(
            'Retry chain ends at an '
            'incorrect root operation.',
          );
        }

        return;
      }

      final parentId =
          request.retryOfOperationId;

      // A missing historical entry is not
      // reconstructed or silently replaced.
      current = byId[parentId];
    }
  }

  bool _isTerminal(OperationStatus status) {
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

  DateTime? _parseDate(dynamic value) {
    if (value is! String) {
      return null;
    }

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
    return save(
      const <OperationSnapshot>[],
    );
  }
}

class _UnsupportedHistoryVersion
    implements Exception {
  const _UnsupportedHistoryVersion();

  @override
  String toString() {
    return 'Unsupported operation history version. '
        'The existing history has been preserved.';
  }
}
