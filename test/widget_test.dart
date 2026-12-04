
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartvault/main.dart';

void main() {
  testWidgets('SmartVault app launches', (WidgetTester tester) async {
    await tester.pumpWidget(const SmartVaultApp());

    expect(find.byType(MaterialApp), findsOneWidget);
  });
}
