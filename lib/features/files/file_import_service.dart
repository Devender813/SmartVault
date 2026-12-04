
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';

class FileImportService {
  FileImportService._();

  static Future<Directory> getImportDirectory() async {
    final appDirectory = await getApplicationDocumentsDirectory();

    final importDirectory = Directory(
      '${appDirectory.path}${Platform.pathSeparator}Imported Files',
    );

    if (!await importDirectory.exists()) {
      await importDirectory.create(recursive: true);
    }

    return importDirectory;
  }

  static Future<List<File>> importFiles(
    List<PlatformFile> selectedFiles,
  ) async {
    final destination = await getImportDirectory();
    final importedFiles = <File>[];

    for (final selectedFile in selectedFiles) {
      final sourcePath = selectedFile.path;

      if (sourcePath == null || sourcePath.isEmpty) {
        throw Exception(
          'Cannot access ${selectedFile.name}. Please select it again.',
        );
      }

      final source = File(sourcePath);

      if (!await source.exists()) {
        throw Exception(
          '${selectedFile.name} could not be found.',
        );
      }

      final extension = _getExtension(selectedFile.name);
      final baseName = _getBaseName(selectedFile.name);

      var targetName = selectedFile.name;
      var counter = 1;

      var target = File(
        '${destination.path}${Platform.pathSeparator}$targetName',
      );

      while (await target.exists()) {
        targetName = '$baseName ($counter)$extension';

        target = File(
          '${destination.path}${Platform.pathSeparator}$targetName',
        );

        counter++;
      }

      final copiedFile = await source.copy(target.path);
      importedFiles.add(copiedFile);
    }

    return importedFiles;
  }

  static String _getExtension(String name) {
    final index = name.lastIndexOf('.');

    if (index <= 0) return '';

    return name.substring(index);
  }

  static String _getBaseName(String name) {
    final index = name.lastIndexOf('.');

    if (index <= 0) return name;

    return name.substring(0, index);
  }
}
