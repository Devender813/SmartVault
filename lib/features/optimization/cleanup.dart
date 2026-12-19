import 'dart:io';
import 'dart:isolate';

import 'package:shared_preferences/shared_preferences.dart';

import '../operations/direct_filesystem_executor.dart';
import '../operations/operation_controller.dart';
import '../operations/operation_manager.dart';
import '../operations/operation_models.dart';
import '../workspace/library.dart';
import 'finder.dart';

Set<String> favoritePaths(SharedPreferences prefs) =>
    Library(prefs).favorites.map((b) => b.path).toSet();

class ReviewItem {
  final ScanFile? file, keeper;
  final String path;
  final String? digest;
  final bool cache;
  int get size => file?.size ?? 0;
  bool get folder => file == null;
  ReviewItem._(this.path, this.file, this.digest, this.keeper, this.cache);
  factory ReviewItem.preview(ScanFile f) =>
      ReviewItem._(f.path, f, null, null, true);
  factory ReviewItem.empty(String path) =>
      ReviewItem._(path, null, null, null, false);
  static Future<ReviewItem> prepare(ScanFile file, {ScanFile? keeper}) async {
    final hash = file.digest ?? await Isolate.run(() => file.hash(() async {}));
    if (keeper != null &&
        (keeper.digest != hash || PathRules.samePath(file.path, keeper.path)))
      throw StateError('Choose a verified retained copy');
    return ReviewItem._(file.path, file, hash, keeper, false);
  }

  Future<void> verify(
    OperationController controller,
    Set<String> favorites,
  ) async {
    await controller.checkpoint();
    if (covered(path, favorites) || protectedPath(path))
      throw StateError('Protected or favorite item');
    if (folder) {
      await checkPath(path);
      if (protectedFolder(path) ||
          !await Directory(path).list(followLinks: false).isEmpty)
        throw StateError('Folder changed or protected');
      return;
    }
    final other = keeper;
    if (other != null) {
      if (await other.hash(controller.checkpoint) != digest ||
          await FileSystemEntity.identical(path, other.path))
        throw StateError('Retained copy changed or linked');
    }
    if (await file!.hash(controller.checkpoint) != digest)
      throw StateError('File contents changed');
    if (other != null) await other.validate();
    await file!.validate();
    controller.throwIfCancelled();
  }
}

class CleanupBatch {
  final jobs = <String, ReviewItem>{};
  final errors = <String>[];
  bool cancelled = false;
  int unsent = 0;
  void cancel(OperationManager manager) {
    cancelled = true;
    for (final id in jobs.keys) {
      if (manager.operationById(id)?.canCancel == true) manager.cancel(id);
    }
  }

  final bool trash;
  CleanupBatch(this.trash);
  int moved(OperationManager manager) => !trash
      ? 0
      : jobs.entries.fold<int>(
          0,
          (n, e) =>
              n +
              (manager.operationById(e.key)?.status == OperationStatus.completed
                  ? e.value.size
                  : 0),
        );
  Future<void> enqueue(
    OperationManager manager,
    List<ReviewItem> items,
    SharedPreferences prefs,
  ) async {
    final paths = items.map((i) => PathRules.normalize(i.path)).toSet();
    if (paths.length != items.length ||
        items.any(
          (i) =>
              i.keeper != null &&
              paths.contains(PathRules.normalize(i.keeper!.path)),
        ))
      throw StateError('A retained copy cannot be selected');
    for (final item in items) {
      if (cancelled) {
        unsent++;
        continue;
      }
      try {
        if (trash && (item.folder || item.cache))
          throw StateError('Review empty folders and cache separately');
        if (covered(item.path, favoritePaths(prefs)))
          throw StateError('Favorite protected');
        if (!item.cache) await checkPath(item.path);
        String? target;
        if (trash) {
          final slot = await File(item.path).parent.createTemp('.sv-trash-');
          await TrashRecord(
            item.path,
            slot.path,
            DateTime.now(),
          ).persist(prefs);
          target = slot.path;
        }
        if (cancelled) {
          unsent++;
          continue;
        }
        final request = OperationRequest(
          id: manager.generateId(),
          reviewedCleanup: true,
          type: trash ? OperationType.move : OperationType.delete,
          backend: item.cache ? OperationBackend.previewCache : localBackend,
          items: [
            OperationItem(
              source: item.path,
              name: PathRules.basename(item.path),
              isDirectory: item.folder,
              sizeBytes: item.size,
            ),
          ],
          destination: target,
          conflictPolicy: OperationConflictPolicy.skip,
        );
        if (!item.cache)
          DirectFilesystemExecutor.cleanupChecks[request] = (controller) async {
            await item.verify(controller, favoritePaths(prefs));
            if (covered(item.path, favoritePaths(prefs)))
              throw StateError('Favorite protected');
          };
        jobs[manager.enqueue(request)] = item;
      } catch (error) {
        errors.add('${item.path} · $error');
      }
    }
  }
}
