import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

import 'package:smartvault/features/files/file_import_service.dart';
import 'package:smartvault/features/operations/operation_models.dart';
import 'package:smartvault/features/operations/operation_path_utils.dart';
import 'package:smartvault/features/operations/operation_recovery_journal.dart';

class _TestPathProvider extends PathProviderPlatform {
  final String supportPath;
  final String documentsPath;

  _TestPathProvider({
    required this.supportPath,
    required this.documentsPath,
  });

  @override
  Future<String?> getApplicationSupportPath() async {
    return supportPath;
  }

  @override
  Future<String?> getApplicationDocumentsPath() async {
    return documentsPath;
  }

  @override
  Future<String?> getTemporaryPath() async {
    return supportPath;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory testRoot;
  late Directory supportDirectory;
  late Directory documentsDirectory;
  late Directory stagingDirectory;

  late PathProviderPlatform originalPathProvider;

  final journal = OperationRecoveryJournal.instance;

  String join(String parent, String name) {
    return OperationPathUtils.join(parent, name);
  }

  setUpAll(() async {
    originalPathProvider = PathProviderPlatform.instance;

    final temporaryRoot = await Directory.systemTemp.createTemp(
      'smartvault_import_cleanup_test_',
    );

    testRoot = Directory(
      await temporaryRoot.resolveSymbolicLinks(),
    );

    supportDirectory = await Directory(
      join(testRoot.path, 'support'),
    ).create();

    documentsDirectory = await Directory(
      join(testRoot.path, 'documents'),
    ).create();

    PathProviderPlatform.instance = _TestPathProvider(
      supportPath: supportDirectory.path,
      documentsPath: documentsDirectory.path,
    );

    stagingDirectory = await FileImportService.getStagingDirectory();

    final importDirectory = await FileImportService.getImportDirectory();

    expect(
      OperationPathUtils.samePath(
        stagingDirectory.path,
        join(
          supportDirectory.path,
          'import_staging',
        ),
      ),
      isTrue,
      reason: 'Tests must use isolated staging storage.',
    );

    expect(
      OperationPathUtils.samePath(
        importDirectory.path,
        join(
          documentsDirectory.path,
          'Imported Files',
        ),
      ),
      isTrue,
      reason: 'Tests must use isolated import storage.',
    );

    await journal.initialize();

    expect(
      journal.isInitialized,
      isTrue,
    );

    expect(
      journal.isWriteBlocked,
      isFalse,
    );
  });

  tearDownAll(() async {
    PathProviderPlatform.instance = originalPathProvider;

    if (await testRoot.exists()) {
      await testRoot.delete(recursive: true);
    }
  });

  Future<OperationItem> createPreparedItem({
    String name = 'sample.txt',
    List<int> bytes = const [1, 2, 3, 4, 5],
    Directory? workspace,
    int index = 0,
  }) async {
    final targetWorkspace = workspace ??
        await stagingDirectory.createTemp(
          'batch_test_',
        );

    final itemDirectory = Directory(
      join(
        targetWorkspace.path,
        'item_$index',
      ),
    );

    await itemDirectory.create(
      recursive: true,
    );

    final file = File(
      join(
        itemDirectory.path,
        name,
      ),
    );

    await file.writeAsBytes(
      bytes,
      flush: true,
    );

    final resolvedPath = await file.resolveSymbolicLinks();

    return OperationItem(
      source: resolvedPath,
      name: name,
      isDirectory: false,
      sizeBytes: bytes.length,
    );
  }

  Future<ImportCleanupResult> cleanup(
    Iterable<OperationItem> candidates, {
    Iterable<String> protectedPaths = const [],
  }) {
    return FileImportService.cleanupPreparedItems(
      candidates: candidates,
      protectedPathsProvider: () => protectedPaths,
    );
  }

  String describeFailures(
    ImportCleanupResult result,
  ) {
    if (result.failures.isEmpty) {
      return 'No cleanup failures reported.';
    }

    return result.failures
        .map(
          (failure) => '${failure.path}: ${failure.message}',
        )
        .join('\n');
  }

  void expectSuccessfulCleanup(
    ImportCleanupResult result,
  ) {
    expect(
      result.hasErrors,
      isFalse,
      reason: describeFailures(result),
    );
  }

  group('SmartVault import cleanup safety', () {
    test(
      'removes an explicitly selected prepared file',
      () async {
        final item = await createPreparedItem();

        final source = File(item.source);
        final itemDirectory = source.parent;
        final workspace = itemDirectory.parent;

        expect(await source.exists(), isTrue);

        final result = await cleanup([item]);

        expectSuccessfulCleanup(result);

        expect(result.removedFiles, 1);
        expect(result.releasedBytes, item.sizeBytes);
        expect(result.protectedFiles, 0);
        expect(result.missingFiles, 0);

        expect(await source.exists(), isFalse);
        expect(
          await itemDirectory.exists(),
          isFalse,
        );
        expect(await workspace.exists(), isFalse);
      },
    );

    test(
      'preserves a protected prepared file',
      () async {
        final item = await createPreparedItem();

        final result = await cleanup(
          [item],
          protectedPaths: [item.source],
        );

        expectSuccessfulCleanup(result);

        expect(result.removedFiles, 0);
        expect(result.protectedFiles, 1);

        expect(
          await File(item.source).exists(),
          isTrue,
        );

        expect(
          await File(item.source).readAsBytes(),
          orderedEquals([1, 2, 3, 4, 5]),
        );
      },
    );

    test(
      'preserves files inside a protected workspace',
      () async {
        final item = await createPreparedItem();

        final workspace = File(item.source).parent.parent;

        final result = await cleanup(
          [item],
          protectedPaths: [workspace.path],
        );

        expectSuccessfulCleanup(result);

        expect(result.removedFiles, 0);
        expect(result.protectedFiles, 1);

        expect(
          await File(item.source).exists(),
          isTrue,
        );

        expect(await workspace.exists(), isTrue);
      },
    );

    test(
      'handles an already missing prepared file',
      () async {
        final item = await createPreparedItem();

        final source = File(item.source);

        await source.delete();

        final result = await cleanup([item]);

        expectSuccessfulCleanup(result);

        expect(result.removedFiles, 0);
        expect(result.missingFiles, 1);
        expect(result.protectedFiles, 0);
        expect(result.releasedBytes, 0);
      },
    );

    test(
      'does not process duplicate candidates twice',
      () async {
        final item = await createPreparedItem();

        final result = await cleanup(
          [item, item, item],
        );

        expectSuccessfulCleanup(result);

        expect(result.removedFiles, 1);
        expect(result.missingFiles, 0);
        expect(result.processedFiles, 1);

        expect(
          await File(item.source).exists(),
          isFalse,
        );
      },
    );

    test(
      'rejects files outside the staging directory',
      () async {
        final outsideFile = File(
          join(
            testRoot.path,
            'outside.txt',
          ),
        );

        await outsideFile.writeAsBytes(
          [10, 20, 30],
          flush: true,
        );

        final item = OperationItem(
          source: outsideFile.path,
          name: 'outside.txt',
          isDirectory: false,
          sizeBytes: 3,
        );

        final result = await cleanup([item]);

        expect(result.hasErrors, isTrue);
        expect(result.removedFiles, 0);
        expect(result.failures, hasLength(1));

        expect(
          await outsideFile.exists(),
          isTrue,
        );

        expect(
          await outsideFile.readAsBytes(),
          orderedEquals([10, 20, 30]),
        );
      },
    );

    test(
      'rejects directory cleanup candidates',
      () async {
        final item = await createPreparedItem();

        final source = File(item.source);
        final directory = source.parent;

        final directoryItem = OperationItem(
          source: directory.path,
          name: 'item_0',
          isDirectory: true,
        );

        final result = await cleanup(
          [directoryItem],
        );

        expect(result.hasErrors, isTrue);
        expect(result.removedFiles, 0);

        expect(await directory.exists(), isTrue);
        expect(await source.exists(), isTrue);
      },
    );

    test(
      'preserves unrelated files in the same directory',
      () async {
        final item = await createPreparedItem();

        final source = File(item.source);

        final unrelatedFile = File(
          join(
            source.parent.path,
            'unrelated.txt',
          ),
        );

        await unrelatedFile.writeAsBytes(
          [7, 8, 9],
          flush: true,
        );

        final result = await cleanup([item]);

        expectSuccessfulCleanup(result);

        expect(result.removedFiles, 1);
        expect(await source.exists(), isFalse);

        expect(
          await unrelatedFile.exists(),
          isTrue,
        );

        expect(
          await unrelatedFile.readAsBytes(),
          orderedEquals([7, 8, 9]),
        );

        expect(
          await unrelatedFile.parent.exists(),
          isTrue,
        );
      },
    );

    test(
      'rejects prepared files whose size has changed',
      () async {
        final item = await createPreparedItem(
          bytes: [1, 2, 3],
        );

        final source = File(item.source);

        await source.writeAsBytes(
          [1, 2, 3, 4, 5, 6],
          flush: true,
        );

        final result = await cleanup([item]);

        expect(result.hasErrors, isTrue);
        expect(result.removedFiles, 0);

        expect(await source.exists(), isTrue);
        expect(await source.length(), 6);
      },
    );

    test(
      'preserves prepared files not selected for cleanup',
      () async {
        final workspace = await stagingDirectory.createTemp(
          'batch_test_',
        );

        final selected = await createPreparedItem(
          workspace: workspace,
          index: 0,
          name: 'selected.txt',
        );

        final retained = await createPreparedItem(
          workspace: workspace,
          index: 1,
          name: 'retained.txt',
          bytes: [11, 22, 33],
        );

        final result = await cleanup(
          [selected],
        );

        expectSuccessfulCleanup(result);

        expect(result.removedFiles, 1);

        expect(
          await File(selected.source).exists(),
          isFalse,
        );

        expect(
          await File(retained.source).exists(),
          isTrue,
        );

        expect(
          await File(retained.source).readAsBytes(),
          orderedEquals([11, 22, 33]),
        );

        expect(await workspace.exists(), isTrue);
      },
    );

    test(
      'handles an empty cleanup candidate list',
      () async {
        final result = await cleanup(
          <OperationItem>[],
        );

        expectSuccessfulCleanup(result);

        expect(result.removedFiles, 0);
        expect(result.missingFiles, 0);
        expect(result.protectedFiles, 0);
        expect(result.removedDirectories, 0);
        expect(result.releasedBytes, 0);
      },
    );

    test(
      'rejects candidates with an incorrect file name',
      () async {
        final item = await createPreparedItem(
          name: 'original.txt',
        );

        final incorrectItem = OperationItem(
          source: item.source,
          name: 'incorrect.txt',
          isDirectory: false,
          sizeBytes: item.sizeBytes,
        );

        final result = await cleanup(
          [incorrectItem],
        );

        expect(result.hasErrors, isTrue);
        expect(result.removedFiles, 0);

        expect(
          await File(item.source).exists(),
          isTrue,
        );
      },
    );

    test(
      'releases the cleanup lock after processing failures',
      () async {
        final invalidFile = File(
          join(
            testRoot.path,
            'invalid_candidate.txt',
          ),
        );

        await invalidFile.writeAsBytes(
          [1, 2, 3],
          flush: true,
        );

        final invalidItem = OperationItem(
          source: invalidFile.path,
          name: 'invalid_candidate.txt',
          isDirectory: false,
          sizeBytes: 3,
        );

        final failedResult = await cleanup(
          [invalidItem],
        );

        expect(failedResult.hasErrors, isTrue);

        expect(
          FileImportService.isCleanupRunning,
          isFalse,
        );

        final validItem = await createPreparedItem();

        final successfulResult = await cleanup(
          [validItem],
        );

        expectSuccessfulCleanup(successfulResult);

        expect(
          successfulResult.removedFiles,
          1,
        );

        expect(
          FileImportService.isCleanupRunning,
          isFalse,
        );

        expect(
          await invalidFile.exists(),
          isTrue,
        );

        expect(
          await File(validItem.source).exists(),
          isFalse,
        );
      },
    );
  });
}
