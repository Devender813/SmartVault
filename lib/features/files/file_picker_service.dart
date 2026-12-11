import 'package:file_picker/file_picker.dart';

class FilePickerService {
  FilePickerService._();

  static Future<FilePickerResult?> pickFiles({
    bool allowMultiple = true,
  }) async {
    try {
      return await FilePicker.platform.pickFiles(
        type: FileType.any,
        allowMultiple: allowMultiple,
        withReadStream: true,
      );
    } catch (error) {
      throw Exception('Unable to select files: $error');
    }
  }

  static Future<String?> pickDirectory() async {
    try {
      return await FilePicker.platform.getDirectoryPath(
        dialogTitle: 'Choose a folder for SmartVault',
      );
    } catch (error) {
      throw Exception('Unable to select folder: $error');
    }
  }
}
