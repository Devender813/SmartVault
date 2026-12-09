import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:smartvault/features/files/file_import_service.dart';
import 'package:smartvault/features/operations/operation_models.dart';
import 'package:smartvault/features/operations/operation_path_utils.dart';
import 'package:smartvault/features/operations/operation_recovery_journal.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const pathProviderChannel = MethodChannel(
    'plugins.flutter.io/path_provider',
  );

  late Directory testRoot;
  late Directory supportDirectory;
  late Directory documentsDirectory;
  late Directory stagingDirectory;

  var batchCounter = 0;

  setUpAll(() async {
    testRoot = await Directory.systemTemp.createTemp(
      'smartvault_cleanup_test_',
    );

    supportDirectory = await Directory(
      OperationPathUtils.join(testRoot.path, 'support'),
    ).create();

    documentsDirectory = await Directory(
      OperationPathUtils.join(testRoot.path, 'documents'),
    ).create();

    TestDefaultBinaryMessengerBinding.instance
        .defaultBinaryMessenger
        .setMockMethodCallHandler(
      pathProviderChannel,
      (call) async {
        switch (call.method) {
          case 'getApplicationSupportDirectory':
            return supportDirectory.path;

          case 'getApplicationDocumentsDirectory':
            return documentsDirectory.path;

          default:
            throw MissingPluginException(
              'Unsupported method: ${call.method}',
            );
        }
      },
    );

    stagingDirectory =
        await FileImportService.getStagingDirectory();

    await OperationRecoveryJournal.instance.initialize();
  });

  tearDownAll(() async {
    TestDefaultBinaryMessengerBinding.instance
        .defaultBinaryMessenger
        .setMockMethodCallHandler(
      pathProviderChannel,
      null,
    );

    if (await testRoot.exists()) {
      await testRoot.delete(recursive: true);
    }
  });

  Future<OperationItem> createPreparedItem({
    String name = 'sample.txt',
    String content = 'SmartVault test data',
  }) async {
    batchCounter++;

    final workspace = await Directory(
      OperationPathUtils.join(
        stagingDirectory.path,
        'batch_test_$batchCounter',
      ),
    ).create();

    final itemDirectory = await Directory(
      OperationPathUtils.join(
        workspace.path,
        'item_0',
      ),
    ).create();

    final file = File(
      OperationPathUtils.join(
        itemDirectory.path,
        name,
      ),
    );

    await file.writeAsString(content);

    return OperationItem(
      source: file.path,
      name: name,
      isDirectory: false,
      sizeBytes: await file.length(),
    );
  }

  Future<ImportCleanupResult> cleanup(
    Iterable<OperationItem> items, {
    Iterable<String> protectedPaths = const [],
  }) {
    return FileImportService.cleanupPreparedItems(
      candidates: items,
      protectedPathsProvider: () => protectedPaths,
    );
  }

  group('SmartVault import cleanup safety', () {
    test('removes an explicitly selected prepared file', () async {
      final item = await createPreparedItem();

      final result = await cleanup([item]);

      expect(result.hasErrors, isFalse);
      expect(result.removedFiles, 1);
      expect(result.releasedBytes, item.sizeBytes);
      expect(await File(item.source).exists(), isFalse);
    });

    test('preserves a protected prepared file', () async {
      final item = await createPreparedItem();

      final result = await cleanup(
        [item],
        protectedPaths: [item.source],
      );

      expect(result.hasErrors, isFalse);
      expect(result.protectedFiles, 1);
      expect(result.removedFiles, 0);
      expect(await File(item.source).exists(), isTrue);
    });

    test('preserves files inside a protected workspace', () async {
      final item = await createPreparedItem();

      final workspace = File(item.source).parent.parent;

      final result = await cleanup(
        [item],
        protectedPaths: [workspace.path],
      );

      expect(result.protectedFiles, 1);
      expect(result.removedFiles, 0);
      expect(await File(item.source).exists(), isTrue);
    });

    test('handles an already missing prepared file', () async {
      final item = await createPreparedItem();

      await File(item.source).delete();

      final result = await cleanup([item]);

      expect(result.hasErrors, isFalse);
      expect(result.missingFiles, 1);
      expect(result.removedFiles, 0);
    });

    test('does not process duplicate candidates twice', () async {
      final item = await createPreparedItem();

      final result = await cleanup([
        item,
        item,
        item,
      ]);

      expect(result.hasErrors, isFalse);
      expect(result.removedFiles, 1);
      expect(result.missingFiles, 0);
    });

    test('rejects files outside import staging', () async {
      final file = File(
        OperationPathUtils.join(
          documentsDirectory.path,
          'important.txt',
        ),
      );

      await file.writeAsString('Important user data');

      final item = OperationItem(
        source: file.path,
        name: 'important.txt',
        isDirectory: false,
        sizeBytes: await file.length(),
      );

      final result = await cleanup([item]);

      expect(result.hasErrors, isTrue);
      expect(result.removedFiles, 0);
      expect(await file.exists(), isTrue);
      expect(
        await file.readAsString(),
        'Important user data',
      );
    });

    test('rejects directory cleanup candidates', () async {
      final item = await createPreparedItem();

      final directory = File(item.source).parent;

      final directoryItem = OperationItem(
        source: directory.path,
        name: OperationPathUtils.basename(directory.path),
        isDirectory: true,
      );

      final result = await cleanup([directoryItem]);

      expect(result.hasErrors, isTrue);
      expect(result.removedFiles, 0);
      expect(await directory.exists(), isTrue);
      expect(await File(item.source).exists(), isTrue);
    });

    test('preserves unrelated files in the same directory', () async {
      final item = await createPreparedItem();

      final directory = File(item.source).parent;

      final unrelatedFile = File(
        OperationPathUtils.join(
          directory.path,
          'preserve.txt',
        ),
      );

      await unrelatedFile.writeAsString(
        'Do not delete this file',
      );

      final result = await cleanup([item]);

      expect(result.hasErrors, isFalse);
      expect(result.removedFiles, 1);
      expect(await File(item.source).exists(), isFalse);
      expect(await unrelatedFile.exists(), isTrue);
      expect(await directory.exists(), isTrue);
    });

    test('rejects a prepared file whose size changed', () async {
      final item = await createPreparedItem();

      await File(item.source).writeAsString(
        'Modified data with a different file size',
      );

      final result = await cleanup([item]);

      expect(result.hasErrors, isTrue);
      expect(result.removedFiles, 0);
      expect(await File(item.source).exists(), isTrue);
    });

    test('preserves prepared files not selected for cleanup', () async {
      final successfulItem = await createPreparedItem(
        name: 'successful.txt',
      );

      final retainedItem = await createPreparedItem(
        name: 'failed.txt',
      );

      final result = await cleanup([successfulItem]);

      expect(result.hasErrors, isFalse);
      expect(result.removedFiles, 1);
      expect(
        await File(successfulItem.source).exists(),
        isFalse,
      );
      expect(
        await File(retainedItem.source).exists(),
        isTrue,
      );
    });

    test('handles an empty cleanup candidate list', () async {
      final result = await cleanup([]);

      expect(result.hasErrors, isFalse);
      expect(result.removedFiles, 0);
      expect(result.missingFiles, 0);
      expect(result.protectedFiles, 0);
      expect(result.releasedBytes, 0);
    });

    test('reports invalid candidates without deleting valid data',
        () async {
      final item = await createPreparedItem();

      final invalidItem = OperationItem(
        source: item.source,
        name: 'incorrect_name.txt',
        isDirectory: false,
        sizeBytes: item.sizeBytes,
      );

      final result = await cleanup([invalidItem]);

      expect(result.hasErrors, isTrue);
      expect(result.failures, hasLength(1));
      expect(result.removedFiles, 0);
      expect(await File(item.source).exists(), isTrue);
    });

    test('releases cleanup lock after completion', () async {
      final item = await createPreparedItem();

      await cleanup([item]);

      expect(FileImportService.isCleanupRunning, isFalse);
    });
  });
}
