import 'dart:io';

import '../files/android_file_operations_service.dart';
import '../files/android_storage_service.dart';

import 'operation_controller.dart';
import 'operation_executor.dart';
import 'operation_models.dart';
import 'operation_path_utils.dart';

class AndroidSafExecutor extends OperationExecutor {
  @override
  OperationBackend get backend => OperationBackend.androidSaf;

  @override
  Future<void> validate(
    OperationRequest request,
  ) async {
    if (!Platform.isAndroid) {
      throw const OperationValidationException(
        'SAF operations are only supported on Android.',
      );
    }

    if (!supports(request)) {
      throw const OperationValidationException(
        'Incorrect operation backend.',
      );
    }

    if (request.items.isEmpty) {
      throw const OperationValidationException(
        'No items selected.',
      );
    }

    if ((request.type == OperationType.rename ||
            request.type == OperationType.createFolder) &&
        request.items.length != 1) {
      throw const OperationValidationException(
        'This operation requires exactly one item.',
      );
    }

    for (final item in request.items) {
      _validateUri(item.source);

      if (request.isTransfer) {
        OperationPathUtils.validateName(item.name);
      }
    }

    if (request.isTransfer) {
      final destination = request.destination;

      if (destination == null) {
        throw const OperationValidationException(
          'No destination folder selected.',
        );
      }

      _validateUri(destination);

      if (request.conflictPolicy == OperationConflictPolicy.replace ||
          request.conflictPolicy == OperationConflictPolicy.keepBoth) {
        throw const OperationValidationException(
          'Replace and Keep Both are not currently '
          'supported for SAF transfers.',
        );
      }

      await AndroidStorageService.ensureAccessibleFolder(
        destination,
      );
    }

    if (request.type == OperationType.rename ||
        request.type == OperationType.createFolder) {
      final name = request.newName;

      if (name == null) {
        throw const OperationValidationException(
          'A name is required.',
        );
      }

      OperationPathUtils.validateName(name);
    }
  }

  @override
  OperationCapabilities capabilitiesFor(
    OperationRequest request,
  ) {
    return const OperationCapabilities(
      supportsByteProgress: false,
      supportsPause: false,
      supportsCancellation: true,
      supportsRecovery: false,
    );
  }

  @override
  Future<OperationResult> execute({
    required OperationRequest request,
    required OperationController controller,
    required OperationProgressCallback onProgress,
    required OperationConflictCallback onConflict,
  }) async {
    final context = OperationExecutionContext(
      request: request,
      controller: controller,
      onProgress: onProgress,
      onConflict: onConflict,
    );

    final failures = <OperationFailure>[];

    final recoveryItems = <OperationRecoveryItem>[];

    final items = _removeDuplicateSelections(
      request.items,
    );

    int completedItems = 0;

    int skippedItems = request.items.length - items.length;

    bool cancelled = false;

    context.start();

    void report({
      String? currentItem,
    }) {
      context.reportProgress(
        completedItems: completedItems,
        skippedItems: skippedItems,
        failedItems: failures.length,
        recoveryRequiredItems: recoveryItems.length,
        currentItem: currentItem,
      );
    }

    try {
      report();

      for (final item in items) {
        await context.checkpoint();

        report(
          currentItem: item.name,
        );

        bool nativeOperationStarted = false;

        try {
          _validateUri(item.source);

          if (request.isTransfer) {
            final shouldTransfer = await _prepareTransfer(
              item: item,
              context: context,
            );

            if (!shouldTransfer) {
              skippedItems++;

              report();

              continue;
            }
          }

          if (request.type == OperationType.createFolder) {
            final available = await AndroidStorageService.isNameAvailable(
              parentUri: item.source,
              name: request.newName!,
            );

            if (!available) {
              throw const OperationValidationException(
                'An item with this name already exists.',
              );
            }
          }

          await context.checkpoint();

          nativeOperationStarted = true;

          await _executeItem(
            item: item,
            request: request,
          );

          completedItems++;
        } on OperationCancelledException {
          rethrow;
        } catch (error) {
          if (nativeOperationStarted) {
            recoveryItems.add(
              OperationRecoveryItem(
                source: item.source,
                name: item.name,
                destination: request.destination,
                message: 'The document provider returned an '
                    'error after the operation started. '
                    'Inspect the affected documents '
                    'before retrying. $error',
              ),
            );
          } else {
            failures.add(
              OperationFailure(
                source: item.source,
                name: item.name,
                message: error.toString(),
                retryable: false,
              ),
            );
          }
        }

        report();

        // Cancellation is cooperative between
        // individual native provider calls.
        if (controller.isCancelled) {
          cancelled = true;
          break;
        }
      }
    } on OperationCancelledException {
      cancelled = true;
    } finally {
      context.stop();

      report();
    }

    return OperationResult(
      successfulItems: completedItems,
      skippedItems: skippedItems,
      failures: failures,
      recoveryItems: recoveryItems,
      cancelled: cancelled,
    );
  }

  Future<bool> _prepareTransfer({
    required OperationItem item,
    required OperationExecutionContext context,
  }) async {
    final destination = context.request.destination!;

    await context.checkpoint();

    _validateTransfer(
      sourceUri: item.source,
      destinationUri: destination,
      isDirectory: item.isDirectory,
    );

    OperationPathUtils.validateName(
      item.name,
    );

    final matches = await AndroidStorageService.findChildrenByName(
      parentUri: destination,
      name: item.name,
    );

    await context.checkpoint();

    if (matches.isNotEmpty) {
      final decision = await context.resolveConflict(
        source: item.source,
        destination: destination,
        name: item.name,
        isDirectory: item.isDirectory,
      );

      switch (decision) {
        case OperationConflictPolicy.skip:
          return false;

        case OperationConflictPolicy.replace:
          throw const OperationValidationException(
            'Replacing existing SAF documents '
            'is not currently supported.',
          );

        case OperationConflictPolicy.keepBoth:
          throw const OperationValidationException(
            'Keep Both is not currently supported '
            'by this SAF transfer implementation.',
          );

        case OperationConflictPolicy.ask:
          throw StateError(
            'Conflict was not resolved.',
          );
      }
    }

    await context.checkpoint();

    // Inspect the destination again immediately
    // before invoking the native operation.
    final available = await AndroidStorageService.isNameAvailable(
      parentUri: destination,
      name: item.name,
    );

    if (!available) {
      throw const OperationValidationException(
        'The destination changed during preparation. '
        'Please review the folder before retrying.',
      );
    }

    return true;
  }

  Future<void> _executeItem({
    required OperationItem item,
    required OperationRequest request,
  }) async {
    switch (request.type) {
      case OperationType.delete:
        await AndroidFileOperationsService.delete(
          uri: item.source,
        );

        return;

      case OperationType.rename:
        await AndroidFileOperationsService.rename(
          uri: item.source,
          newName: request.newName!,
        );

        return;

      case OperationType.createFolder:
        final created = await AndroidFileOperationsService.createFolder(
          parentUri: item.source,
          folderName: request.newName!,
        );

        if (!created.isDir || created.name != request.newName) {
          throw StateError(
            'The provider returned an unexpected '
            'folder name or type.',
          );
        }

        return;

      case OperationType.copy:
        final copied = await AndroidFileOperationsService.copy(
          sourceUri: item.source,
          destinationFolderUri: request.destination!,
        );

        if (copied.isDir != item.isDirectory || copied.name != item.name) {
          throw StateError(
            'The provider returned an unexpected '
            'document name or type after copying.',
          );
        }

        return;

      case OperationType.move:
        final moved = await AndroidFileOperationsService.move(
          sourceUri: item.source,
          destinationFolderUri: request.destination!,
        );

        if (moved.isDir != item.isDirectory || moved.name != item.name) {
          throw StateError(
            'The provider returned an unexpected '
            'document name or type after moving.',
          );
        }

        return;
    }
  }

  List<OperationItem> _removeDuplicateSelections(
    Iterable<OperationItem> items,
  ) {
    final unique = <String, OperationItem>{};

    for (final item in items) {
      final uri = Uri.tryParse(item.source);

      final documentId = uri == null ? null : _documentId(uri);

      final key = uri != null && documentId != null
          ? '${uri.authority}|$documentId'
          : item.source;

      unique.putIfAbsent(
        key,
        () => item,
      );
    }

    final candidates = unique.values.toList();

    return candidates.where((item) {
      for (final parent in candidates) {
        if (identical(parent, item) || !parent.isDirectory) {
          continue;
        }

        if (_isExternalStorageDescendant(
          childUri: item.source,
          parentUri: parent.source,
        )) {
          return false;
        }
      }

      return true;
    }).toList();
  }

  bool _isExternalStorageDescendant({
    required String childUri,
    required String parentUri,
  }) {
    final child = Uri.tryParse(childUri);

    final parent = Uri.tryParse(parentUri);

    if (child == null || parent == null) {
      return false;
    }

    const authority = 'com.android.externalstorage.documents';

    if (child.authority != authority || parent.authority != authority) {
      return false;
    }

    final childId = _documentId(child);

    final parentId = _documentId(parent);

    if (childId == null || parentId == null || childId == parentId) {
      return false;
    }

    final prefix = parentId.endsWith('/') || parentId.endsWith(':')
        ? parentId
        : '$parentId/';

    return childId.startsWith(prefix);
  }

  void _validateUri(String value) {
    if (value.trim().isEmpty || value.contains('\u0000')) {
      throw const OperationValidationException(
        'Invalid document URI.',
      );
    }

    final uri = Uri.tryParse(value);

    if (uri == null ||
        uri.scheme != 'content' ||
        uri.authority.isEmpty ||
        uri.pathSegments.isEmpty) {
      throw const OperationValidationException(
        'A valid Android content URI is required.',
      );
    }
  }

  void _validateTransfer({
    required String sourceUri,
    required String destinationUri,
    required bool isDirectory,
  }) {
    _validateUri(sourceUri);

    _validateUri(destinationUri);

    if (sourceUri == destinationUri) {
      throw const OperationValidationException(
        'Source and destination are identical.',
      );
    }

    final source = Uri.parse(sourceUri);

    final destination = Uri.parse(destinationUri);

    if (source.authority != destination.authority) {
      return;
    }

    final sourceId = _documentId(source);

    final destinationId = _documentId(destination);

    if (sourceId == null || destinationId == null) {
      if (isDirectory) {
        throw const OperationValidationException(
          'Unable to verify the folder relationship.',
        );
      }

      return;
    }

    if (sourceId == destinationId) {
      throw const OperationValidationException(
        'Source and destination refer to '
        'the same document.',
      );
    }

    if (isDirectory) {
      if (source.authority != 'com.android.externalstorage.documents') {
        throw const OperationValidationException(
          'Folder ancestry cannot be verified '
          'for this document provider.',
        );
      }

      if (_isExternalStorageDescendant(
        childUri: destinationUri,
        parentUri: sourceUri,
      )) {
        throw const OperationValidationException(
          'A folder cannot be transferred into '
          'one of its own subfolders.',
        );
      }
    }
  }

  String? _documentId(Uri uri) {
    final segments = uri.pathSegments;

    for (int index = segments.length - 2; index >= 0; index--) {
      if (segments[index] == 'document') {
        return segments[index + 1];
      }
    }

    for (int index = segments.length - 2; index >= 0; index--) {
      if (segments[index] == 'tree') {
        return segments[index + 1];
      }
    }

    return null;
  }
}
