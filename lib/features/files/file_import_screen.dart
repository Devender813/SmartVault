
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';

import '../../main.dart';

import '../operations/operation_center_screen.dart';
import '../operations/operation_manager.dart';
import '../operations/operation_models.dart';

import 'file_picker_service.dart';
import 'file_import_service.dart';

class FileImportScreen extends StatefulWidget {
  const FileImportScreen({super.key});

  @override
  State<FileImportScreen> createState() =>
      _FileImportScreenState();
}

class _FileImportScreenState
    extends State<FileImportScreen> {
  static const _background = Color(0xFF101116);
  static const _surface = Color(0xFF1B1C24);
  static const _primary = Color(0xFF927CFF);
  static const _accent = Color(0xFFAA96FF);
  static const _muted = Color(0xFF9B9CA8);
  static const _warning = Color(0xFFFFC078);

  List<PlatformFile> _selectedFiles = [];

  bool _isBrowsing = false;
  bool _isPreparing = false;
  bool _cancelPreparation = false;

  int _preparedItems = 0;
  int _preparationTotal = 0;

  String? _currentPreparingFile;
  String? _lastOperationId;

  OperationConflictPolicy _conflictPolicy =
      OperationConflictPolicy.keepBoth;

  bool get _isBusy =>
      _isBrowsing || _isPreparing;

  Future<void> _browseFiles() async {
    if (_isBusy) return;

    setState(() {
      _isBrowsing = true;
    });

    try {
      final result =
          await FilePickerService.pickFiles(
        allowMultiple: true,
      );

      if (!mounted) return;

      if (result != null) {
        setState(() {
          _selectedFiles =
              List<PlatformFile>.of(result.files);
        });
      }
    } catch (error) {
      if (!mounted) return;

      _showMessage(
        'Unable to select files: $error',
      );
    } finally {
      if (mounted) {
        setState(() {
          _isBrowsing = false;
        });
      }
    }
  }

  Future<void> _importFiles() async {
    if (_selectedFiles.isEmpty || _isBusy) {
      return;
    }

    final manager =
        OperationManagerScope.read(context);

    if (!manager.isInitialized ||
        manager.isPersistenceBlocked) {
      _showMessage(
        'Operation Manager is unavailable.',
      );

      return;
    }

    final files =
        List<PlatformFile>.of(_selectedFiles);

    final conflictPolicy = _conflictPolicy;

    PreparedImportBatch? preparedBatch;

    var submitted = false;

    setState(() {
      _isPreparing = true;
      _cancelPreparation = false;
      _preparedItems = 0;
      _preparationTotal = files.length;
      _currentPreparingFile = null;
    });

    try {
      preparedBatch =
          await FileImportService.prepareFiles(
        files,
        isCancelled: () =>
            _cancelPreparation || !mounted,
        onProgress: (
          completedItems,
          totalItems,
          currentFile,
        ) {
          if (!mounted) return;

          setState(() {
            _preparedItems = completedItems;
            _preparationTotal = totalItems;
            _currentPreparingFile =
                currentFile;
          });
        },
      );

      if (!mounted || _cancelPreparation) {
        return;
      }

      if (!manager.isInitialized ||
          manager.isPersistenceBlocked) {
        throw StateError(
          'Operation Manager is unavailable.',
        );
      }

      if (preparedBatch.isEmpty) {
        throw StateError(
          'No files were prepared for import.',
        );
      }

      final operationId =
          manager.generateId();

      final request = OperationRequest(
        id: operationId,
        type: OperationType.copy,
        backend: OperationBackend.fileImport,
        items: preparedBatch.items,
        destination:
            preparedBatch.destinationPath,
        conflictPolicy: conflictPolicy,
      );

      manager.enqueue(request);

      submitted = true;

      if (!mounted) return;

      setState(() {
        _lastOperationId = operationId;
        _selectedFiles = [];
      });

      _showMessage(
        '${request.totalItems} file(s) '
        'added to the import queue.',
        showOperations: true,
      );
    } catch (error) {
      if (!mounted) return;

      if (_cancelPreparation) {
        _showMessage(
          'Import preparation cancelled.',
        );
      } else {
        _showMessage(
          'Unable to prepare import: $error',
        );
      }
    } finally {
      if (!submitted &&
          preparedBatch != null) {
        try {
          await FileImportService
              .discardPreparedBatch(
            preparedBatch.workspacePath,
          );
        } catch (error) {
          if (mounted) {
            _showMessage(
              'Temporary import cleanup '
              'requires attention: $error',
            );
          }
        }
      }

      if (mounted) {
        setState(() {
          _isPreparing = false;
          _cancelPreparation = false;
          _preparedItems = 0;
          _preparationTotal = 0;
          _currentPreparingFile = null;
        });
      }
    }
  }

  void _removeFile(int index) {
    if (_isBusy) return;

    if (index < 0 ||
        index >= _selectedFiles.length) {
      return;
    }

    setState(() {
      _selectedFiles.removeAt(index);
    });
  }

  void _clearSelection() {
    if (_isBusy) return;

    setState(() {
      _selectedFiles = [];
    });
  }

  void _requestPreparationCancellation() {
    if (!_isPreparing ||
        _cancelPreparation) {
      return;
    }

    setState(() {
      _cancelPreparation = true;
    });
  }

  Future<void> _openOperationCenter() async {
    if (!mounted) return;

    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            const OperationCenterScreen(),
      ),
    );
  }

  void _showMessage(
    String message, {
    bool showOperations = false,
  }) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          action: showOperations
              ? SnackBarAction(
                  label: 'View',
                  onPressed:
                      _openOperationCenter,
                )
              : null,
        ),
      );
  }

  String _formatSize(int bytes) {
    if (bytes < 1024) {
      return '$bytes B';
    }

    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }

    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }

    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  String _formatDuration(Duration duration) {
    final hours = duration.inHours;

    final minutes =
        duration.inMinutes.remainder(60);

    final seconds =
        duration.inSeconds.remainder(60);

    if (hours > 0) {
      return '${hours}h ${minutes}m';
    }

    if (minutes > 0) {
      return '${minutes}m ${seconds}s';
    }

    return '${seconds}s';
  }

  Color _statusColor(
    OperationStatus status,
  ) {
    switch (status) {
      case OperationStatus.completed:
        return const Color(0xFF69D6A0);

      case OperationStatus.failed:
        return const Color(0xFFFF7474);

      case OperationStatus.partiallyCompleted:
      case OperationStatus.requiresRecovery:
      case OperationStatus.interrupted:
      case OperationStatus.waitingForConflict:
      case OperationStatus.paused:
        return _warning;

      case OperationStatus.cancelled:
      case OperationStatus.cancelling:
        return _muted;

      case OperationStatus.queued:
        return const Color(0xFF78B8FF);

      case OperationStatus.preparing:
      case OperationStatus.running:
        return _accent;
    }
  }

  IconData _fileIcon(String name) {
    final extension =
        name.split('.').last.toLowerCase();

    switch (extension) {
      case 'jpg':
      case 'jpeg':
      case 'png':
      case 'webp':
      case 'gif':
      case 'heic':
        return Icons.image_outlined;

      case 'mp4':
      case 'mkv':
      case 'mov':
      case 'avi':
        return Icons.video_file_outlined;

      case 'mp3':
      case 'wav':
      case 'flac':
      case 'aac':
        return Icons.audio_file_outlined;

      case 'pdf':
        return Icons.picture_as_pdf_outlined;

      case 'zip':
      case 'rar':
      case '7z':
      case 'tar':
      case 'gz':
        return Icons.folder_zip_outlined;

      case 'doc':
      case 'docx':
      case 'txt':
        return Icons.description_outlined;

      case 'xls':
      case 'xlsx':
      case 'csv':
        return Icons.table_chart_outlined;

      case 'ppt':
      case 'pptx':
        return Icons.slideshow_outlined;

      default:
        return Icons.insert_drive_file_outlined;
    }
  }

  Widget _panel({
    required Widget child,
    EdgeInsetsGeometry padding =
        const EdgeInsets.all(18),
  }) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: _surface,
        borderRadius:
            BorderRadius.circular(18),
        border: Border.all(
          color: Colors.white.withValues(
            alpha: 0.06,
          ),
        ),
      ),
      child: child,
    );
  }

  Widget _buildHeader() {
    return Column(
      children: [
        Container(
          width: 90,
          height: 90,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                _primary.withValues(
                  alpha: 0.22,
                ),
                _primary.withValues(
                  alpha: 0.06,
                ),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius:
                BorderRadius.circular(26),
            border: Border.all(
              color: _primary.withValues(
                alpha: 0.18,
              ),
            ),
          ),
          child: const Icon(
            Icons.file_download_outlined,
            size: 46,
            color: _accent,
          ),
        ),
        const SizedBox(height: 20),
        const Text(
          'Bring your files together',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Colors.white,
            fontSize: 24,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 9),
        const Text(
          'Import copies of your files into '
          'SmartVault. Your original files '
          'remain unchanged.',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: _muted,
            fontSize: 13,
            height: 1.5,
          ),
        ),
      ],
    );
  }

  Widget _buildBrowseCard() {
    return _panel(
      child: Column(
        children: [
          const Icon(
            Icons.folder_open_rounded,
            size: 38,
            color: _accent,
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
          const SizedBox(height: 7),
          const Text(
            'Select one or multiple files '
            'from your device.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: _muted,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: OutlinedButton.icon(
              onPressed:
                  _isBusy ? null : _browseFiles,
              icon: _isBrowsing
                  ? const SizedBox(
                      width: 17,
                      height: 17,
                      child:
                          CircularProgressIndicator(
                        strokeWidth: 2,
                      ),
                    )
                  : const Icon(
                      Icons.add_rounded,
                    ),
              label: Text(
                _isBrowsing
                    ? 'Opening picker...'
                    : 'Browse Files',
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: _accent,
                side: BorderSide(
                  color: _primary.withValues(
                    alpha: 0.45,
                  ),
                ),
                shape: RoundedRectangleBorder(
                  borderRadius:
                      BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDestinationCard() {
    return _panel(
      padding: const EdgeInsets.all(15),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: _primary.withValues(
                alpha: 0.13,
              ),
              borderRadius:
                  BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.folder_special_outlined,
              color: _accent,
              size: 24,
            ),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment:
                  CrossAxisAlignment.start,
              children: [
                Text(
                  'Import destination',
                  style: TextStyle(
                    color: _muted,
                    fontSize: 11,
                  ),
                ),
                SizedBox(height: 5),
                Text(
                  'SmartVault / Imported Files',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight:
                        FontWeight.w600,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'Application storage',
                  style: TextStyle(
                    color: _muted,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          const Icon(
            Icons.lock_outline_rounded,
            color: _muted,
            size: 18,
          ),
        ],
      ),
    );
  }

  Widget _buildConflictSettings() {
    return _panel(
      child: Column(
        crossAxisAlignment:
            CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.copy_all_outlined,
                color: _accent,
                size: 21,
              ),
              SizedBox(width: 9),
              Expanded(
                child: Text(
                  'Duplicate file handling',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight:
                        FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _buildPolicyOption(
            policy:
                OperationConflictPolicy.keepBoth,
            title: 'Keep both',
            description:
                'Import with a unique file name.',
            icon: Icons.control_point_duplicate,
          ),
          const SizedBox(height: 8),
          _buildPolicyOption(
            policy:
                OperationConflictPolicy.skip,
            title: 'Skip existing files',
            description:
                'Do not import conflicting files.',
            icon: Icons.skip_next_rounded,
          ),
          const SizedBox(height: 8),
          _buildPolicyOption(
            policy:
                OperationConflictPolicy.ask,
            title: 'Ask every time',
            description:
                'Resolve conflicts in '
                'Operation Center.',
            icon: Icons.help_outline_rounded,
          ),
          const SizedBox(height: 12),
          const Text(
            'Existing files are not overwritten '
            'by the import system.',
            style: TextStyle(
              color: _muted,
              fontSize: 11,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPolicyOption({
    required OperationConflictPolicy policy,
    required String title,
    required String description,
    required IconData icon,
  }) {
    final selected =
        _conflictPolicy == policy;

    return Material(
      color: selected
          ? _primary.withValues(alpha: 0.10)
          : _background.withValues(alpha: 0.5),
      borderRadius:
          BorderRadius.circular(12),
      child: InkWell(
        borderRadius:
            BorderRadius.circular(12),
        onTap: _isBusy
            ? null
            : () {
                setState(() {
                  _conflictPolicy = policy;
                });
              },
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius:
                BorderRadius.circular(12),
            border: Border.all(
              color: selected
                  ? _primary.withValues(
                      alpha: 0.5,
                    )
                  : Colors.transparent,
            ),
          ),
          child: Row(
            children: [
              Icon(
                icon,
                color:
                    selected ? _accent : _muted,
                size: 21,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment:
                      CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight:
                            FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      description,
                      style: const TextStyle(
                        color: _muted,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                selected
                    ? Icons.check_circle_rounded
                    : Icons.circle_outlined,
                color:
                    selected ? _accent : _muted,
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSelectionHeader() {
    return Row(
      children: [
        const Expanded(
          child: Text(
            'Selected Files',
            style: TextStyle(
              color: Colors.white,
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Text(
          '${_selectedFiles.length} files',
          style: const TextStyle(
            color: _muted,
            fontSize: 12,
          ),
        ),
        if (_selectedFiles.isNotEmpty)
          TextButton(
            onPressed: _isBusy
                ? null
                : _clearSelection,
            child: const Text('Clear'),
          ),
      ],
    );
  }

  Widget _buildEmptySelection() {
    return _panel(
      child: const Padding(
        padding: EdgeInsets.symmetric(
          vertical: 18,
        ),
        child: Column(
          children: [
            Icon(
              Icons.insert_drive_file_outlined,
              color: _muted,
              size: 36,
            ),
            SizedBox(height: 12),
            Text(
              'No files selected',
              style: TextStyle(
                color: Colors.white70,
                fontSize: 13,
              ),
            ),
            SizedBox(height: 6),
            Text(
              'Browse your device to get started.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: _muted,
                fontSize: 11,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSelectedFile(
    PlatformFile file,
    int index,
  ) {
    return Container(
      margin: const EdgeInsets.only(
        bottom: 9,
      ),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius:
            BorderRadius.circular(13),
        border: Border.all(
          color: Colors.white.withValues(
            alpha: 0.04,
          ),
        ),
      ),
      child: ListTile(
        contentPadding:
            const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 4,
        ),
        leading: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: _primary.withValues(
              alpha: 0.12,
            ),
            borderRadius:
                BorderRadius.circular(11),
          ),
          child: Icon(
            _fileIcon(file.name),
            color: _accent,
            size: 23,
          ),
        ),
        title: Text(
          file.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
        ),
        subtitle: Text(
          _formatSize(file.size),
          style: const TextStyle(
            color: _muted,
            fontSize: 11,
          ),
        ),
        trailing: IconButton(
          tooltip: 'Remove file',
          onPressed: _isBusy
              ? null
              : () => _removeFile(index),
          icon: const Icon(
            Icons.close_rounded,
            color: _muted,
            size: 20,
          ),
        ),
      ),
    );
  }

  Widget _buildPreparationCard() {
    final progress = _preparationTotal > 0
        ? (_preparedItems /
                _preparationTotal)
            .clamp(0.0, 1.0)
            .toDouble()
        : null;

    return _panel(
      child: Column(
        crossAxisAlignment:
            CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const SizedBox(
                width: 21,
                height: 21,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: _accent,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  _cancelPreparation
                      ? 'Cancelling preparation...'
                      : 'Preparing import files',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight:
                        FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (_currentPreparingFile != null)
            Text(
              _currentPreparingFile!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: _muted,
                fontSize: 12,
              ),
            ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius:
                BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 6,
              backgroundColor:
                  const Color(0xFF30313B),
              color: _primary,
            ),
          ),
          const SizedBox(height: 9),
          Text(
            '$_preparedItems of '
            '$_preparationTotal files prepared',
            style: const TextStyle(
              color: _muted,
              fontSize: 11,
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Creating temporary copies so '
            'your import can continue safely '
            'after leaving this screen.',
            style: TextStyle(
              color: _muted,
              fontSize: 11,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: _cancelPreparation
                  ? null
                  : _requestPreparationCancellation,
              icon: const Icon(
                Icons.close_rounded,
                size: 18,
              ),
              label: const Text(
                'Cancel preparation',
              ),
              style: TextButton.styleFrom(
                foregroundColor: _warning,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOperationCard(
    OperationSnapshot operation,
    OperationManager manager,
  ) {
    final progress = operation.progress;

    final progressValue =
        progress.byteProgress ??
        progress.itemProgress;

    final statusColor =
        _statusColor(operation.status);

    final isRunning =
        operation.status ==
            OperationStatus.running;

    final isPreparing =
        operation.status ==
            OperationStatus.preparing;

    final isFinalizing =
        isRunning &&
        progress.byteProgress == 1.0 &&
        progress.processedItems <
            progress.totalItems;

    final indeterminate =
        isPreparing ||
        isFinalizing ||
        (isRunning && progressValue == null);

    final result = operation.result;

    return _panel(
      child: Column(
        crossAxisAlignment:
            CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: statusColor.withValues(
                    alpha: 0.12,
                  ),
                  borderRadius:
                      BorderRadius.circular(12),
                ),
                child: Icon(
                  operation.isTerminal
                      ? operation.status ==
                              OperationStatus.completed
                          ? Icons.check_circle_outline
                          : Icons.info_outline_rounded
                      : Icons.swap_horiz_rounded,
                  color: statusColor,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment:
                      CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Import operation',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight:
                            FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      operation.statusLabel,
                      style: TextStyle(
                        color: statusColor,
                        fontSize: 12,
                        fontWeight:
                            FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                '${operation.request.totalItems} files',
                style: const TextStyle(
                  color: _muted,
                  fontSize: 11,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          if (progress.currentItem != null &&
              !operation.isTerminal) ...[
            Text(
              progress.currentItem!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: _muted,
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (!operation.isTerminal) ...[
            ClipRRect(
              borderRadius:
                  BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: indeterminate
                    ? null
                    : progressValue ?? 0,
                minHeight: 7,
                color: statusColor,
                backgroundColor:
                    const Color(0xFF30313B),
              ),
            ),
            const SizedBox(height: 9),
            Row(
              children: [
                Expanded(
                  child: Text(
                    isFinalizing
                        ? 'Finalizing and verifying'
                        : progress.totalBytes != null
                            ? '${_formatSize(progress.processedBytes)}'
                                ' / '
                                '${_formatSize(progress.totalBytes!)}'
                            : '${progress.processedItems}'
                                ' / '
                                '${progress.totalItems} files',
                    style: const TextStyle(
                      color: _muted,
                      fontSize: 11,
                    ),
                  ),
                ),
                if (!indeterminate &&
                    progressValue != null)
                  Text(
                    '${(progressValue * 100).toStringAsFixed(0)}%',
                    style: TextStyle(
                      color: statusColor,
                      fontSize: 12,
                      fontWeight:
                          FontWeight.w700,
                    ),
                  ),
              ],
            ),
          ],
          if (isRunning &&
              !isFinalizing) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 14,
              runSpacing: 8,
              children: [
                if (progress.bytesPerSecond > 0 &&
                    progress.bytesPerSecond
                        .isFinite)
                  _buildMetric(
                    Icons.speed_rounded,
                    '${_formatSize(progress.bytesPerSecond.round())}/s',
                  ),
                if (progress.estimatedRemaining !=
                    null)
                  _buildMetric(
                    Icons.schedule_rounded,
                    '${_formatDuration(progress.estimatedRemaining!)} left',
                  ),
              ],
            ),
          ],
          if (result != null) ...[
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                _buildMetric(
                  Icons.check_circle_outline,
                  '${result.successfulItems} imported',
                ),
                if (result.skippedItems > 0)
                  _buildMetric(
                    Icons.skip_next_rounded,
                    '${result.skippedItems} skipped',
                  ),
                if (result.failedItems > 0)
                  _buildMetric(
                    Icons.error_outline_rounded,
                    '${result.failedItems} failed',
                  ),
                if (result.recoveryRequiredItems >
                    0)
                  _buildMetric(
                    Icons.warning_amber_rounded,
                    '${result.recoveryRequiredItems} need attention',
                  ),
              ],
            ),
          ],
          if (operation.status ==
              OperationStatus.waitingForConflict)
            _buildWarning(
              'A duplicate file needs your '
              'decision. Open Operation Center.',
            ),
          if (operation.needsAttention)
            _buildWarning(
              'This import requires inspection. '
              'Open Operation Center for details.',
            ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (operation.canPause)
                OutlinedButton.icon(
                  onPressed: () {
                    manager.pause(
                      operation.request.id,
                    );
                  },
                  icon: const Icon(
                    Icons.pause_rounded,
                    size: 18,
                  ),
                  label: const Text('Pause'),
                ),
              if (operation.canResume)
                OutlinedButton.icon(
                  onPressed: () {
                    manager.resume(
                      operation.request.id,
                    );
                  },
                  icon: const Icon(
                    Icons.play_arrow_rounded,
                    size: 18,
                  ),
                  label: const Text('Resume'),
                ),
              if (operation.canCancel)
                TextButton.icon(
                  onPressed: () =>
                      _confirmCancellation(
                    manager,
                    operation.request.id,
                  ),
                  icon: const Icon(
                    Icons.close_rounded,
                    size: 18,
                  ),
                  label: const Text('Cancel'),
                  style: TextButton.styleFrom(
                    foregroundColor: _warning,
                  ),
                ),
              TextButton.icon(
                onPressed: _openOperationCenter,
                icon: const Icon(
                  Icons.open_in_new_rounded,
                  size: 16,
                ),
                label: const Text(
                  'Operation Center',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _confirmCancellation(
    OperationManager manager,
    String operationId,
  ) async {
    final confirmed =
        await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: _surface,
          title: const Text(
            'Cancel import?',
          ),
          content: const Text(
            'Files that have already been '
            'imported will remain in SmartVault. '
            'Unfinished work will be stopped '
            'where possible.',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(dialogContext)
                    .pop(false);
              },
              child: const Text(
                'Continue import',
              ),
            ),
            TextButton(
              onPressed: () {
                Navigator.of(dialogContext)
                    .pop(true);
              },
              style: TextButton.styleFrom(
                foregroundColor: _warning,
              ),
              child: const Text(
                'Cancel import',
              ),
            ),
          ],
        );
      },
    );

    if (!mounted || confirmed != true) {
      return;
    }

    final current =
        manager.operationById(operationId);

    if (current?.canCancel == true) {
      manager.cancel(operationId);
    }
  }

  Widget _buildMetric(
    IconData icon,
    String label,
  ) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          icon,
          color: _muted,
          size: 15,
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(
            color: _muted,
            fontSize: 11,
          ),
        ),
      ],
    );
  }

  Widget _buildWarning(String message) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _warning.withValues(
          alpha: 0.09,
        ),
        borderRadius:
            BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment:
            CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.warning_amber_rounded,
            color: _warning,
            size: 19,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: _warning,
                fontSize: 11,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomBar({
    required int totalSize,
    required bool managerAvailable,
  }) {
    final canImport =
        _selectedFiles.isNotEmpty &&
        !_isBusy &&
        managerAvailable;

    return Container(
      padding: const EdgeInsets.fromLTRB(
        20,
        15,
        20,
        18,
      ),
      decoration: const BoxDecoration(
        color: Color(0xFF171820),
        border: Border(
          top: BorderSide(
            color: Color(0xFF292A34),
          ),
        ),
      ),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints:
              const BoxConstraints(
            maxWidth: 850,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_selectedFiles.isNotEmpty)
                Padding(
                  padding:
                      const EdgeInsets.only(
                    bottom: 13,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${_selectedFiles.length} files selected',
                          style:
                              const TextStyle(
                            color: _muted,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      Text(
                        _formatSize(totalSize),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight:
                              FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton.icon(
                  onPressed:
                      canImport ? _importFiles : null,
                  icon: _isPreparing
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child:
                              CircularProgressIndicator(
                            strokeWidth: 2,
                          ),
                        )
                      : const Icon(
                          Icons.download_rounded,
                        ),
                  label: Text(
                    _isPreparing
                        ? 'Preparing files...'
                        : 'Import ${_selectedFiles.length} '
                            '${_selectedFiles.length == 1 ? 'File' : 'Files'}',
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: _primary,
                    foregroundColor:
                        Colors.white,
                    disabledBackgroundColor:
                        const Color(0xFF41404D),
                    shape:
                        RoundedRectangleBorder(
                      borderRadius:
                          BorderRadius.circular(13),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _cancelPreparation = true;

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final manager =
        OperationManagerScope.maybeOf(context);

    final managerAvailable =
        manager != null &&
        manager.isInitialized &&
        !manager.isPersistenceBlocked;

    final totalSize =
        _selectedFiles.fold<int>(
      0,
      (total, file) =>
          total + file.size,
    );

    final operation = _lastOperationId == null
        ? null
        : manager?.operationById(
            _lastOperationId!,
          );

    return PopScope(
      canPop: !_isPreparing,
      child: Scaffold(
        backgroundColor: _background,
        appBar: AppBar(
          backgroundColor: _background,
          foregroundColor: Colors.white,
          title: const Text(
            'Import Files',
            style: TextStyle(
              fontWeight: FontWeight.w700,
            ),
          ),
          actions: [
            IconButton(
              onPressed: manager == null
                  ? null
                  : _openOperationCenter,
              tooltip: 'Operation Center',
              icon: const Icon(
                Icons.swap_horiz_rounded,
                color: _accent,
                size: 26,
              ),
            ),
            const SizedBox(width: 6),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints:
                        const BoxConstraints(
                      maxWidth: 850,
                    ),
                    child: ListView(
                      padding:
                          const EdgeInsets.all(20),
                      children: [
                        _buildHeader(),
                        const SizedBox(height: 26),
                        if (!managerAvailable)
                          _buildWarning(
                            'Operation Manager '
                            'is unavailable. '
                            'Imports cannot be '
                            'submitted right now.',
                          ),
                        if (_isPreparing) ...[
                          _buildPreparationCard(),
                          const SizedBox(height: 18),
                        ],
                        if (operation != null &&
                            manager != null) ...[
                          _buildOperationCard(
                            operation,
                            manager,
                          ),
                          const SizedBox(height: 18),
                        ],
                        _buildBrowseCard(),
                        const SizedBox(height: 16),
                        _buildDestinationCard(),
                        const SizedBox(height: 16),
                        _buildConflictSettings(),
                        const SizedBox(height: 24),
                        _buildSelectionHeader(),
                        const SizedBox(height: 12),
                        if (_selectedFiles.isEmpty)
                          _buildEmptySelection()
                        else
                          ..._selectedFiles
                              .asMap()
                              .entries
                              .map(
                                (entry) =>
                                    _buildSelectedFile(
                                  entry.value,
                                  entry.key,
                                ),
                              ),
                        if (_selectedFiles.isNotEmpty)
                          Padding(
                            padding:
                                const EdgeInsets.only(
                              top: 8,
                            ),
                            child: Text(
                              'Temporary preparation '
                              'requires additional '
                              'available storage.',
                              style:
                                  const TextStyle(
                                color: _muted,
                                fontSize: 11,
                                height: 1.4,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              _buildBottomBar(
                totalSize: totalSize,
                managerAvailable:
                    managerAvailable,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
