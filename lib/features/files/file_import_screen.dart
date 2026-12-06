
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';

import 'file_picker_service.dart';
import 'file_import_service.dart';

class FileImportScreen extends StatefulWidget {
  const FileImportScreen({super.key});

  @override
  State<FileImportScreen> createState() => _FileImportScreenState();
}

class _FileImportScreenState extends State<FileImportScreen> {
  List<PlatformFile> selectedFiles = [];
  bool isImporting = false;
  bool isBrowsing = false;

  Future<void> _browseFiles() async {
    if (isImporting || isBrowsing) return;

    setState(() {
      isBrowsing = true;
    });

    try {
      final result = await FilePickerService.pickFiles(
        allowMultiple: true,
      );

      if (!mounted) return;

      if (result != null) {
        setState(() {
          selectedFiles = result.files;
        });
      }
    } catch (error) {
      if (!mounted) return;
      _showMessage('Unable to select files: $error');
    } finally {
      if (mounted) {
        setState(() {
          isBrowsing = false;
        });
      }
    }
  }

  Future<void> _importFiles() async {
    if (selectedFiles.isEmpty || isImporting || isBrowsing) return;

    setState(() {
      isImporting = true;
    });

    try {
      final imported = await FileImportService.importFiles(
        selectedFiles,
      );

      if (!mounted) return;

      setState(() {
        selectedFiles = [];
        isImporting = false;
      });

      _showMessage(
        '${imported.length} file(s) imported successfully.',
      );
    } catch (error) {
      if (!mounted) return;

      setState(() {
        isImporting = false;
      });

      _showMessage('Import failed: $error');
    }
  }

  void _removeFile(int index) {
    if (isImporting || isBrowsing) return;
    if (index < 0 || index >= selectedFiles.length) return;

    setState(() {
      selectedFiles.removeAt(index);
    });
  }

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';

    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }

    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }

    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message)),
      );
  }

  @override
  Widget build(BuildContext context) {
    final totalSize = selectedFiles.fold<int>(
      0,
      (total, file) => total + file.size,
    );

    return Scaffold(
      backgroundColor: const Color(0xFF101116),
      appBar: AppBar(
        backgroundColor: const Color(0xFF101116),
        foregroundColor: Colors.white,
        title: const Text(
          'Import Files',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  const Icon(
                    Icons.cloud_upload_outlined,
                    size: 65,
                    color: Color(0xFF927CFF),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'Bring your files together',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 23,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Select files from your device and import '
                    'copies into SmartVault.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white54,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 28),
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1B1C24),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: const Color(0xFF343541),
                      ),
                    ),
                    child: Column(
                      children: [
                        const Icon(
                          Icons.folder_open_rounded,
                          size: 42,
                          color: Color(0xFF927CFF),
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Select files to import',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'You can select multiple files.',
                          style: TextStyle(
                            color: Colors.white54,
                          ),
                        ),
                        const SizedBox(height: 18),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: isImporting || isBrowsing
                                ? null
                                : _browseFiles,
                            icon: isBrowsing
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.add),
                            label: Text(
                              isBrowsing
                                  ? 'Opening picker...'
                                  : 'Browse Files',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 25),
                  Row(
                    mainAxisAlignment:
                        MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Selected Files',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        '${selectedFiles.length} files',
                        style: const TextStyle(
                          color: Colors.white54,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (selectedFiles.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 35),
                      child: Text(
                        'No files selected yet.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white38),
                      ),
                    )
                  else
                    ...selectedFiles.asMap().entries.map((entry) {
                      final index = entry.key;
                      final file = entry.value;

                      return Container(
                        margin: const EdgeInsets.only(bottom: 9),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1B1C24),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: ListTile(
                          leading: const Icon(
                            Icons.insert_drive_file_outlined,
                            color: Color(0xFF927CFF),
                            size: 29,
                          ),
                          title: Text(
                            file.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                            ),
                          ),
                          subtitle: Text(
                            _formatSize(file.size),
                            style: const TextStyle(
                              color: Colors.white54,
                            ),
                          ),
                          trailing: IconButton(
                            tooltip: 'Remove',
                            onPressed: isImporting || isBrowsing
                                ? null
                                : () => _removeFile(index),
                            icon: const Icon(
                              Icons.close,
                              color: Colors.white54,
                            ),
                          ),
                        ),
                      );
                    }),
                  if (selectedFiles.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Total size: ${_formatSize(totalSize)}',
                      style: const TextStyle(
                        color: Colors.white54,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: const BoxDecoration(
                color: Color(0xFF171820),
                border: Border(
                  top: BorderSide(color: Color(0xFF292A34)),
                ),
              ),
              child: SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton.icon(
                  onPressed: selectedFiles.isEmpty ||
                          isImporting ||
                          isBrowsing
                      ? null
                      : _importFiles,
                  icon: isImporting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.download_rounded),
                  label: Text(
                    isImporting
                        ? 'Importing...'
                        : 'Import ${selectedFiles.length} Files',
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF927CFF),
                    foregroundColor: Colors.white,
                    disabledBackgroundColor:
                        const Color(0xFF41404D),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
