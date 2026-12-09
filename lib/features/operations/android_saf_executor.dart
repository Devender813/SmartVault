
import 'dart:io';

import '../files/android_file_operations_service.dart';

import 'operation_controller.dart';
import 'operation_executor.dart';
import 'operation_models.dart';
import 'operation_path_utils.dart';

class AndroidSafExecutor extends OperationExecutor {
  @override
  OperationBackend get backend =>
      OperationBackend.androidSaf;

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
    }

    if (request.isTransfer) {
      final destination = request.destination;

      if (destination == null) {
        throw const OperationValidationException(
          'No destination folder selected.',
        );
      }

      _validateUri(destination);

      if (request.conflictPolicy ==
              OperationConflictPolicy.replace ||
          request.conflictPolicy ==
              OperationConflictPolicy.keepBoth) {
        throw const OperationValidationException(
          'Explicit replacement and Keep Both are '
          'not supported by the SAF executor yet.',
        );
      }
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

    final uniqueItems = <String, OperationItem>{};

    for (final item in request.items) {
      uniqueItems.putIfAbsent(
        item.source,
        () => item,
      );
    }

    final items = uniqueItems.values.toList();

    int completedItems = 0;

    int skippedItems =
        request.items.length - items.length;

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
            final destination = request.destination!;

            _validateTransfer(
              sourceUri: item.source,
              destinationUri: destination,
              isDirectory: item.isDirectory,
            );

            // The existing SAF service does not expose
            // reliable destination conflict inspection.
            // Do not silently assume overwrite behavior.
            throw const OperationValidationException(
              'SAF transfer conflict inspection is '
              'not available yet. Use the internal '
              'storage browser for copy or move.',
            );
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
            // A provider may modify a document before
            // returning an error. Avoid automatic retry
            // when the resulting state is uncertain.
            recoveryItems.add(
              OperationRecoveryItem(
                source: item.source,
                name: item.name,
                destination: request.destination,
                message:
                    'The document provider returned an '
                    'error. Inspect the affected item '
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

        // Native SAF calls cannot be interrupted
        // reliably. Cancellation takes effect after
        // the current provider call returns.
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
        await AndroidFileOperationsService.createFolder(
          parentUri: item.source,
          folderName: request.newName!,
        );

        return;

      case OperationType.copy:
      case OperationType.move:
        throw const OperationValidationException(
          'SAF transfers require destination '
          'conflict inspection before execution.',
        );
    }
  }

  void _validateUri(String value) {
    if (value.trim().isEmpty ||
        value.contains('\u0000')) {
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

    if (sourceId == null ||
        destinationId == null) {
      return;
    }

    if (sourceId == destinationId) {
      throw const OperationValidationException(
        'Source and destination refer to '
        'the same document.',
      );
    }

    // ExternalStorageProvider document IDs use
    // volume-relative filesystem paths.
    // Other providers may use opaque identifiers.
    if (source.authority ==
            'com.android.externalstorage.documents' &&
        isDirectory) {
      final prefix = sourceId.endsWith('/')
          ? sourceId
          : '$sourceId/';

      if (destinationId.startsWith(prefix)) {
        throw const OperationValidationException(
          'A folder cannot be transferred into '
          'one of its own subfolders.',
        );
      }
    }
  }

  String? _documentId(Uri uri) {
    final segments = uri.pathSegments;

    for (int index = segments.length - 2;
        index >= 0;
        index--) {
      if (segments[index] == 'document') {
        return segments[index + 1];
      }
    }

    for (int index = segments.length - 2;
        index >= 0;
        index--) {
      if (segments[index] == 'tree') {
        return segments[index + 1];
      }
    }

    return null;
  }
}
