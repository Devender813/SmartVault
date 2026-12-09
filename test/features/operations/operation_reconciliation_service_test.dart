import 'package:flutter_test/flutter_test.dart';

import 'package:smartvault/features/operations/operation_models.dart';
import 'package:smartvault/features/operations/operation_reconciliation_service.dart';
import 'package:smartvault/features/operations/operation_recovery_journal.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('uninitialized recovery journal cannot authorize cleanup', () {
    final journal = OperationRecoveryJournal.instance;

    expect(journal.isInitialized, isFalse);

    final result = OperationReconciliationService.reconcile(
      operations: <OperationSnapshot>[],
      journal: journal,
    );

    expect(result.requiresInspection, isTrue);
  });
}
