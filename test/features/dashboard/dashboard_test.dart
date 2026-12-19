import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartvault/features/dashboard/dashboard_screen.dart';
import 'package:smartvault/features/dashboard/dashboard_service.dart';
import 'package:smartvault/features/dashboard/wave_art.dart';
import 'package:smartvault/features/files/android_storage_category_service.dart';
import 'package:smartvault/features/operations/operation_executor.dart';
import 'package:smartvault/features/operations/operation_manager.dart';
import 'package:smartvault/main.dart';
import 'package:smartvault/ui/vault_design.dart';
import 'package:smartvault/ui/vault_page.dart';

void main() {
  test(
    'category totals include files outside the bounded recent list',
    () async {
      final root = await Directory.systemTemp.createTemp(
        'smartvault_dashboard_',
      );
      addTearDown(() => root.delete(recursive: true));
      for (var i = 0; i < 43; i++) {
        final file = File('${root.path}/photo-$i.PNG');
        await file.writeAsBytes([1, 2, 3]);
        await file.setLastModified(
          DateTime.utc(2025, 1, 1).add(Duration(hours: i)),
        );
      }
      final result = await DashboardService.readDocuments(root);
      expect(result.totalFiles, 43);
      expect(result.categoryBytes[AndroidStorageCategory.images], 129);
      expect(result.recentFiles, hasLength(40));
      expect(result.recentFiles.first.name, 'photo-42.PNG');
      expect(
        result.recentByCategory[AndroidStorageCategory.images],
        hasLength(40),
      );
    },
  );

  for (final platform in [TargetPlatform.android, TargetPlatform.windows]) {
    testWidgets('dashboard geometry and native capacity on ${platform.name}', (
      tester,
    ) async {
      final mobile = platform == TargetPlatform.android;
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(mobile ? 360 : 1050, 780);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const channel = MethodChannel('smartvault/storage');
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'getStorageStats');
        return {
          'totalBytes': 1000,
          'availableBytes': 670,
          'usedBytes': 330,
          'volume': 'T:',
        };
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final manager = OperationManager(registry: OperationExecutorRegistry());
      addTearDown(manager.dispose);
      VaultPage? destination;
      await tester.pumpWidget(
        OperationManagerScope(
          manager: manager,
          child: MaterialApp(
            theme: Vault.theme(platform),
            home: DashboardScreen(
              onNavigate: (page) => destination = page,
              loadFiles: () async => const DashboardData(
                totalFiles: 0,
                usedBytes: 0,
                recentFiles: [],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('33%'), findsOneWidget);
      expect(
        find.text(mobile ? 'Internal Storage' : 'This PC (T:)'),
        findsOneWidget,
      );
      final images = tester.getCenter(find.text('Images'));
      final documents = tester.getCenter(find.text('Documents'));
      if (mobile) {
        expect(documents.dx, closeTo(images.dx, 1));
        expect(documents.dy, greaterThan(images.dy));
      } else {
        expect(documents.dy, closeTo(images.dy, 1));
        expect(find.byType(WaveArt), findsOneWidget);
        await tester.tap(find.text('Ctrl + K'));
        expect(destination, VaultPage.search);
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('reduced motion applies the storage value immediately', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: Scaffold(body: VaultProgress(0.72)),
        ),
      ),
    );
    await tester.pump();
    expect(
      tester
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .value,
      0.72,
    );
  });
}
