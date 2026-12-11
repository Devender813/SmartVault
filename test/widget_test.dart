import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartvault/main.dart';

void main() {
  group('SmartVault application tests', () {
    testWidgets(
      'SmartVault app launches successfully',
      (WidgetTester tester) async {
        await tester.pumpWidget(const SmartVaultApp());

        expect(find.byType(MaterialApp), findsOneWidget);
        expect(find.byType(Scaffold), findsWidgets);
      },
    );

    testWidgets(
      'SmartVault uses Material Design',
      (WidgetTester tester) async {
        await tester.pumpWidget(const SmartVaultApp());

        final materialApp = tester.widget<MaterialApp>(
          find.byType(MaterialApp),
        );

        expect(materialApp.theme, isNotNull);
        expect(materialApp.darkTheme, isNull);
      },
    );

    testWidgets(
      'SmartVault renders without an immediate framework exception',
      (WidgetTester tester) async {
        await tester.pumpWidget(const SmartVaultApp());
        await tester.pump();

        expect(tester.takeException(), isNull);
      },
    );
  });
}
