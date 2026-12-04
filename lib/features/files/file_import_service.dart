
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
      final target = await _createUniqueTarget(
        destination,
        selectedFile.name,
      );

      try {
        final sourcePath = selectedFile.path;

        if (sourcePath != null && sourcePath.isNotEmpty) {
          final source = File(sourcePath);

          if (await source.exists()) {
            final copiedFile = await source.copy(target.path);
            importedFiles.add(copiedFile);
            continue;
          }
        }

        final stream = selectedFile.readStream;

        if (stream != null) {
          final sink = target.openWrite();

          try {
            await for (final chunk in stream) {
              sink.add(chunk);
            }

            await sink.flush();
          } catch (_) {
            await sink.close();

            if (await target.exists()) {
              await target.delete();
            }

            rethrow;
          }

          await sink.close();
          importedFiles.add(target);
          continue;
        }

        final bytes = selectedFile.bytes;

        if (bytes != null) {
          await target.writeAsBytes(bytes);
          importedFiles.add(target);
          continue;
        }

        throw Exception(
          'Cannot read ${selectedFile.name}. '
          'Please select the file again.',
        );
      } catch (error) {
        if (await target.exists()) {
          await target.delete();
        }

        throw Exception(
          'Could not import ${selectedFile.name}: $error',
        );
      }
    }

    return importedFiles;
  }

  static Future<File> _createUniqueTarget(
    Directory destination,
    String originalName,
  ) async {
    final extensionIndex = originalName.lastIndexOf('.');

    final hasExtension =
        extensionIndex > 0 && extensionIndex < originalName.length - 1;

    final baseName = hasExtension
        ? originalName.substring(0, extensionIndex)
        : originalName;

    final extension = hasExtension
        ? originalName.substring(extensionIndex)
        : '';

    var targetName = originalName;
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

    return target;
  }
}
