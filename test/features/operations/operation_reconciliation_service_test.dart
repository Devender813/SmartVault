import 'package:flutter_test/flutter_test.dart';

import 'package:smartvault/features/operations/operation_models.dart';
import 'package:smartvault/features/operations/operation_reconciliation_service.dart';
import 'package:smartvault/features/operations/operation_recovery_journal.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Startup reconciliation safety', () {
    test(
      'rejects reconciliation with an uninitialized recovery journal',
      () {
        final journal = OperationRecoveryJournal.instance;

        expect(
          journal.isInitialized,
          isFalse,
        );

        expect(
          () => OperationReconciliationService.reconcile(
            operations: <OperationSnapshot>[],
            journal: journal,
          ),
          throwsA(
            isA<StateError>().having(
              (error) => error.message,
              'message',
              contains('recovery journal'),
            ),
          ),
        );

        expect(
          journal.isInitialized,
          isFalse,
        );
      },
    );
  });
}
