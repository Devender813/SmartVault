import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:smartvault/features/operations/operation_models.dart';
import 'package:smartvault/features/operations/operation_recovery_journal.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const pathProviderChannel = MethodChannel(
    'plugins.flutter.io/path_provider',
  );

  final journal = OperationRecoveryJournal.instance;

  late Directory testRoot;

  var operationCounter = 0;

  setUpAll(() async {
    testRoot = await Directory.systemTemp.createTemp(
      'smartvault_recovery_test_',
    );

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      pathProviderChannel,
      (call) async {
        switch (call.method) {
          case 'getApplicationSupportDirectory':
          case 'getApplicationDocumentsDirectory':
            return testRoot.path;

          default:
            throw MissingPluginException(
              'Unsupported method: ${call.method}',
            );
        }
      },
    );

    await journal.initialize();
  });

  tearDownAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      pathProviderChannel,
      null,
    );

    if (await testRoot.exists()) {
      await testRoot.delete(recursive: true);
    }
  });

  Future<OperationRecoveryRecord> createRecord({
    OperationType type = OperationType.copy,
    bool withBackup = false,
  }) async {
    operationCounter++;

    final directory = await Directory(
      '${testRoot.path}${Platform.pathSeparator}'
      'operation_$operationCounter',
    ).create();

    return journal.begin(
      operationId: 'test_operation_$operationCounter',
      type: type,
      backend: OperationBackend.windows,
      sourcePath: '${directory.path}${Platform.pathSeparator}source.txt',
      destinationPath:
          '${directory.path}${Platform.pathSeparator}destination.txt',
      isDirectory: false,
      backupPath: withBackup
          ? '${directory.path}${Platform.pathSeparator}backup.txt'
          : null,
    );
  }

  Future<void> verifyDestination(String id) async {
    await journal.markDestinationPublished(id);
    await journal.markDestinationVerified(id);
  }

  group('Recovery journal initialization', () {
    test('initializes successfully', () {
      expect(journal.isInitialized, isTrue);
      expect(journal.isWriteBlocked, isFalse);
    });

    test('repeated initialization preserves records', () async {
      final record = await createRecord();

      await journal.initialize();

      expect(journal.recordById(record.id), isNotNull);
    });
  });

  group('Recovery record creation', () {
    test('creates a pending recovery record', () async {
      final record = await createRecord();

      expect(record.phase, RecoveryPhase.prepared);
      expect(record.isTerminal, isFalse);
      expect(record.destinationPublished, isFalse);
      expect(record.destinationVerified, isFalse);
      expect(record.sourceRemoved, isFalse);

      expect(
        journal.pendingForOperation(record.operationId).map((item) => item.id),
        contains(record.id),
      );
    });

    test('generates unique recovery record IDs', () async {
      final first = await createRecord();
      final second = await createRecord();

      expect(first.id, isNot(second.id));
    });

    test('finds records by operation ID', () async {
      final record = await createRecord();

      final records = journal.recordsForOperation(
        record.operationId,
      );

      expect(records, hasLength(1));
      expect(records.first.id, record.id);
    });

    test('returns null for an unknown record', () {
      expect(
        journal.recordById('unknown_record'),
        isNull,
      );
    });
  });

  group('Destination verification safety', () {
    test('records destination publication', () async {
      final record = await createRecord();

      await journal.markDestinationPublished(record.id);

      final updated = journal.recordById(record.id)!;

      expect(updated.destinationPublished, isTrue);
      expect(updated.destinationVerified, isFalse);
      expect(updated.phase, RecoveryPhase.published);
    });

    test('records destination verification', () async {
      final record = await createRecord();

      await verifyDestination(record.id);

      final updated = journal.recordById(record.id)!;

      expect(updated.destinationPublished, isTrue);
      expect(updated.destinationVerified, isTrue);
      expect(updated.hasVerifiedDestination, isTrue);
    });

    test('rejects an unpublished verified destination', () async {
      final record = await createRecord();

      await expectLater(
        journal.update(
          id: record.id,
          phase: RecoveryPhase.verified,
          destinationPublished: false,
          destinationVerified: true,
        ),
        throwsStateError,
      );

      final unchanged = journal.recordById(record.id)!;

      expect(unchanged.destinationVerified, isFalse);
      expect(unchanged.phase, RecoveryPhase.prepared);
      expect(journal.isWriteBlocked, isFalse);
    });

    test('rejects completion before destination verification', () async {
      final record = await createRecord();

      await expectLater(
        journal.complete(record.id),
        throwsStateError,
      );

      expect(
        journal.recordById(record.id)!.isTerminal,
        isFalse,
      );
    });

    test('completes a verified copy operation', () async {
      final record = await createRecord();

      await verifyDestination(record.id);

      await journal.complete(record.id);

      final completed = journal.recordById(record.id)!;

      expect(completed.phase, RecoveryPhase.completed);
      expect(completed.isTerminal, isTrue);
      expect(completed.hasVerifiedDestination, isTrue);

      expect(
        journal.pendingForOperation(record.operationId),
        isEmpty,
      );
    });
  });

  group('Move operation safety', () {
    test('rejects source removal before quarantine', () async {
      final record = await createRecord(
        type: OperationType.move,
      );

      await verifyDestination(record.id);

      await expectLater(
        journal.markSourceRemovalStarted(record.id),
        throwsStateError,
      );

      expect(
        journal.recordById(record.id)!.sourceRemovalStarted,
        isFalse,
      );
    });

    test('rejects source removal without recorded intent', () async {
      final record = await createRecord(
        type: OperationType.move,
      );

      await expectLater(
        journal.markSourceRemoved(record.id),
        throwsStateError,
      );

      expect(
        journal.recordById(record.id)!.sourceRemoved,
        isFalse,
      );
    });

    test('rejects move completion while source remains', () async {
      final record = await createRecord(
        type: OperationType.move,
      );

      await verifyDestination(record.id);

      await expectLater(
        journal.complete(record.id),
        throwsStateError,
      );

      expect(
        journal.recordById(record.id)!.isTerminal,
        isFalse,
      );
    });

    test('records a complete move finalization sequence', () async {
      final record = await createRecord(
        type: OperationType.move,
      );

      await verifyDestination(record.id);

      await journal.prepareSourceRemoval(
        id: record.id,
        quarantinePath: '${record.sourcePath}.quarantine',
        sourceWorkspacePath: '${record.sourcePath}.workspace',
      );

      await journal.markSourceQuarantined(record.id);

      await journal.markSourceRemovalStarted(record.id);

      await journal.markSourceRemoved(record.id);

      await journal.complete(record.id);

      final completed = journal.recordById(record.id)!;

      expect(completed.sourceQuarantined, isTrue);
      expect(completed.sourceRemovalStarted, isTrue);
      expect(completed.sourceRemoved, isTrue);
      expect(completed.hasVerifiedDestination, isTrue);
      expect(completed.phase, RecoveryPhase.completed);
    });

    test('rejects rollback after destructive finalization begins', () async {
      final record = await createRecord(
        type: OperationType.move,
      );

      await verifyDestination(record.id);

      await journal.prepareSourceRemoval(
        id: record.id,
        quarantinePath: '${record.sourcePath}.quarantine',
        sourceWorkspacePath: '${record.sourcePath}.workspace',
      );

      await journal.markSourceQuarantined(record.id);

      await journal.markSourceRemovalStarted(record.id);

      await expectLater(
        journal.markRolledBack(record.id),
        throwsStateError,
      );

      expect(
        journal.recordById(record.id)!.sourceRemovalStarted,
        isTrue,
      );

      expect(
        journal.recordById(record.id)!.isTerminal,
        isFalse,
      );
    });
  });

  group('Replacement backup safety', () {
    test('rejects backup cleanup before verification', () async {
      final record = await createRecord(
        withBackup: true,
      );

      await expectLater(
        journal.markBackupCleanupStarted(record.id),
        throwsStateError,
      );

      expect(
        journal.recordById(record.id)!.backupCleanupStarted,
        isFalse,
      );
    });

    test('rejects backup removal without recorded intent', () async {
      final record = await createRecord(
        withBackup: true,
      );

      await verifyDestination(record.id);

      await expectLater(
        journal.markBackupRemoved(record.id),
        throwsStateError,
      );

      expect(
        journal.recordById(record.id)!.backupRemoved,
        isFalse,
      );
    });

    test('rejects completion while backup remains', () async {
      final record = await createRecord(
        withBackup: true,
      );

      await verifyDestination(record.id);

      await expectLater(
        journal.complete(record.id),
        throwsStateError,
      );

      expect(
        journal.recordById(record.id)!.isTerminal,
        isFalse,
      );
    });

    test('completes verified replacement finalization', () async {
      final record = await createRecord(
        withBackup: true,
      );

      await verifyDestination(record.id);

      await journal.markBackupCleanupStarted(record.id);

      await journal.markBackupRemoved(record.id);

      await journal.complete(record.id);

      final completed = journal.recordById(record.id)!;

      expect(completed.backupCleanupStarted, isTrue);
      expect(completed.backupRemoved, isTrue);
      expect(completed.phase, RecoveryPhase.completed);
    });
  });

  group('Recovery attention and evidence protection', () {
    test('preserves operations requiring attention', () async {
      final record = await createRecord();

      await journal.markNeedsAttention(
        record.id,
        message: 'Interrupted destination publication.',
      );

      final updated = journal.recordById(record.id)!;

      expect(updated.phase, RecoveryPhase.needsAttention);
      expect(updated.requiresAttention, isTrue);
      expect(updated.isTerminal, isFalse);

      expect(
        updated.message,
        'Interrupted destination publication.',
      );

      expect(
        journal.pendingForOperation(record.operationId).map((item) => item.id),
        contains(record.id),
      );
    });

    test('allows rollback before destructive finalization', () async {
      final record = await createRecord();

      await journal.markRolledBack(
        record.id,
        message: 'Cancelled before publication.',
      );

      final updated = journal.recordById(record.id)!;

      expect(updated.phase, RecoveryPhase.rolledBack);
      expect(updated.isTerminal, isTrue);
      expect(updated.sourceRemoved, isFalse);
    });

    test('rejects modification of completed records', () async {
      final record = await createRecord();

      await verifyDestination(record.id);

      await journal.complete(record.id);

      await expectLater(
        journal.markNeedsAttention(
          record.id,
          message: 'Unexpected modification.',
        ),
        throwsStateError,
      );

      expect(
        journal.recordById(record.id)!.phase,
        RecoveryPhase.completed,
      );
    });

    test('retains completed and pending recovery evidence', () async {
      final completed = await createRecord();

      await verifyDestination(completed.id);

      await journal.complete(completed.id);

      final pending = await createRecord();

      final rolledBack = await createRecord();

      await journal.markRolledBack(rolledBack.id);

      await journal.removeCompletedRecords();

      expect(
        journal.recordById(completed.id),
        isNotNull,
      );

      expect(
        journal.recordById(pending.id),
        isNotNull,
      );

      expect(
        journal.recordById(rolledBack.id),
        isNotNull,
      );
    });

    test('validation errors do not block subsequent writes', () async {
      final record = await createRecord();

      await expectLater(
        journal.markSourceRemoved(record.id),
        throwsStateError,
      );

      expect(journal.isWriteBlocked, isFalse);

      await verifyDestination(record.id);

      await journal.complete(record.id);

      expect(
        journal.recordById(record.id)!.phase,
        RecoveryPhase.completed,
      );
    });
  });
}
