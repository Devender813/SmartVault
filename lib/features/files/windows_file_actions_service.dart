
import 'dart:io';

import 'file_operations_service.dart';
import 'file_picker_service.dart';

class WindowsFileActionsService {
  WindowsFileActionsService._();

  static Future<void> rename(
    FileSystemEntity entity,
    String newName,
  ) async {
    final name = newName.trim();

    if (name.isEmpty) {
      throw ArgumentError('File name cannot be empty.');
    }

    if (name.contains(RegExp(r'[<>:"/\\|?*]'))) {
      throw ArgumentError('File name contains invalid characters.');
    }

    await FileOperationsService.rename(entity, name);
  }

  static Future<void> delete(FileSystemEntity entity) async {
    await FileOperationsService.delete(entity);
  }

  static Future<bool> copy(FileSystemEntity entity) async {
    final destinationPath =
        await FilePickerService.pickDirectory();

    if (destinationPath == null) return false;

    final destination = Directory(destinationPath);

    await FileOperationsService.copyEntity(
      entity,
      destination,
    );

    return true;
  }

  static Future<bool> move(FileSystemEntity entity) async {
    final destinationPath =
        await FilePickerService.pickDirectory();

    if (destinationPath == null) return false;

    final destination = Directory(destinationPath);

    await FileOperationsService.moveEntity(
      entity,
      destination,
    );

    return true;
  }
}
