
import 'package:flutter/material.dart';

import '../../main.dart';
import 'operation_manager.dart';
import 'operation_models.dart';

class OperationCenterScreen extends StatefulWidget {
  const OperationCenterScreen({super.key});

  @override
  State<OperationCenterScreen> createState() =>
      _OperationCenterScreenState();
}

class _OperationCenterScreenState
    extends State<OperationCenterScreen> {
  int _selectedTab = 0;

  static const _surface = Color(0xFF1B1C24);
  static const _accent = Color(0xFFAA96FF);
  static const _muted = Color(0xFF9B9CA8);
  static const _warning = Color(0xFFFFC078);
  static const _error = Color(0xFFFF7474);
  static const _success = Color(0xFF69D6A0);

  @override
  Widget build(BuildContext context) {
    final manager = OperationManagerScope.of(context);

    final operations = switch (_selectedTab) {
      0 => manager.activeOperations,
      1 => manager.history,
      _ => manager.attentionRequiredOperations,
    };

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: const Text(
          'Operation Center',
          style: TextStyle(
            fontWeight: FontWeight.w700,
          ),
        ),
        actions: [
          if (_selectedTab == 1)
            IconButton(
              tooltip: 'Clear completed history',
              onPressed: !manager.isPersistenceBlocked &&
                      manager.history.any(
                        (item) => item.canRemoveFromHistory,
                      )
                  ? () => _confirmClearHistory(manager)
                  : null,
              icon: const Icon(
                Icons.delete_sweep_outlined,
              ),
            ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: 1100,
            ),
            child: CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: _buildOverview(manager),
                ),
                if (manager.persistenceError != null)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                      ),
                      child: _buildWarning(
                        'Operation history could not be saved '
                        'or restored. Review storage availability.',
                      ),
                    ),
                  ),
                SliverToBoxAdapter(
                  child: _buildTabs(manager),
                ),
                if (operations.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: _buildEmptyState(),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(
                      16,
                      8,
                      16,
                      24,
                    ),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (context, index) {
                          final operation = operations[index];

                          return _buildOperationCard(
                            manager,
                            operation,
                          );
                        },
                        childCount: operations.length,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildOverview(
    OperationManager manager,
  ) {
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFF29233F),
            Color(0xFF1B1C24),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: _accent.withValues(alpha: 0.15),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.swap_horiz_rounded,
                color: _accent,
                size: 26,
              ),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'File Operations',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'Manage and monitor your file operations '
            'in one place.',
            style: TextStyle(
              color: _muted,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                child: _buildStat(
                  label: 'Active',
                  value: manager.activeCount,
                  color: _accent,
                ),
              ),
              Expanded(
                child: _buildStat(
                  label: 'Queued',
                  value: manager.queuedCount,
                  color: const Color(0xFF78B8FF),
                ),
              ),
              Expanded(
                child: _buildStat(
                  label: 'Attention',
                  value: manager.attentionRequiredCount,
                  color: _warning,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStat({
    required String label,
    required int value,
    required Color color,
  }) {
    return Column(
      children: [
        Text(
          '$value',
          style: TextStyle(
            color: color,
            fontSize: 28,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: const TextStyle(
            color: _muted,
            fontSize: 12,
          ),
        ),
      ],
    );
  }

  Widget _buildTabs(
    OperationManager manager,
  ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        16,
        0,
        16,
        12,
      ),
      child: Row(
        children: [
          _buildTab(
            index: 0,
            label: 'Operations',
            count: manager.activeOperations.length,
          ),
          const SizedBox(width: 6),
          _buildTab(
            index: 1,
            label: 'History',
            count: manager.history.length,
          ),
          const SizedBox(width: 6),
          _buildTab(
            index: 2,
            label: 'Attention',
            count: manager.attentionRequiredCount,
          ),
        ],
      ),
    );
  }

  Widget _buildTab({
    required int index,
    required String label,
    required int count,
  }) {
    final selected = _selectedTab == index;

    return Expanded(
      child: Material(
        color: selected
            ? _accent.withValues(alpha: 0.16)
            : _surface,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () {
            setState(() {
              _selectedTab = index;
            });
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(
              vertical: 12,
              horizontal: 4,
            ),
            child: Column(
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: selected ? _accent : _muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '$count',
                  style: TextStyle(
                    color: selected ? _accent : _muted,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildOperationCard(
    OperationManager manager,
    OperationSnapshot operation,
  ) {
    final request = operation.request;
    final progress = operation.progress;

    final isImport =
        request.backend == OperationBackend.fileImport;

    final statusColor = _statusColor(operation.status);

    final progressValue =
        progress.byteProgress ?? progress.itemProgress;

    final isRunning =
        operation.status == OperationStatus.running;

    final showProgress =
        !operation.isTerminal &&
        operation.status != OperationStatus.queued;

    final isFinalizing =
        request.isTransfer &&
        isRunning &&
        progress.byteProgress == 1.0 &&
        progress.processedItems < progress.totalItems;

    final indeterminate =
        operation.status == OperationStatus.preparing ||
        isFinalizing ||
        (progressValue == null && isRunning);

    final showLiveMetrics =
        operation.capabilities.supportsByteProgress &&
        request.isTransfer &&
        isRunning &&
        !isFinalizing;

    return Container(
      key: ValueKey(request.id),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: Colors.white.withValues(
            alpha: 0.06,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: _accent.withValues(
                    alpha: 0.12,
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  isImport
                      ? Icons.file_download_outlined
                      : _operationIcon(request.type),
                  color: _accent,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment:
                      CrossAxisAlignment.start,
                  children: [
                    Text(
                      _operationTitle(request),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${request.totalItems} '
                      '${request.totalItems == 1 ? 'item' : 'items'}'
                      ' • ${_backendLabel(request.backend)}',
                      style: const TextStyle(
                        color: _muted,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      operation.statusLabel,
                      style: TextStyle(
                        color: statusColor,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Operation details',
                onPressed: () => _showOperationDetails(
                  manager,
                  request.id,
                ),
                icon: const Icon(
                  Icons.info_outline_rounded,
                  size: 20,
                ),
              ),
            ],
          ),
          if (progress.currentItem != null &&
              !operation.isTerminal) ...[
            const SizedBox(height: 14),
            Text(
              progress.currentItem!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: _muted,
                fontSize: 12,
              ),
            ),
          ],
          if (showProgress) ...[
            const SizedBox(height: 16),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                minHeight: 7,
                value: indeterminate
                    ? null
                    : progressValue ?? 0,
                backgroundColor:
                    const Color(0xFF292A35),
                valueColor: AlwaysStoppedAnimation<Color>(
                  statusColor,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    isFinalizing
                        ? 'Finalizing and verifying...'
                        : _progressLabel(progress),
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
                      fontWeight: FontWeight.w700,
                    ),
                  ),
              ],
            ),
            if (operation.capabilities.supportsByteProgress &&
                request.isTransfer) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (showLiveMetrics)
                    _buildMetric(
                      Icons.speed_rounded,
                      progress.bytesPerSecond > 0 &&
                              progress.bytesPerSecond.isFinite
                          ? '${_formatBytes(progress.bytesPerSecond.round())}/s'
                          : 'Speed unavailable',
                    ),
                  if (showLiveMetrics)
                    _buildMetric(
                      Icons.schedule_rounded,
                      progress.estimatedRemaining != null
                          ? '${_formatDuration(progress.estimatedRemaining!)} left'
                          : 'ETA unavailable',
                    ),
                  _buildMetric(
                    Icons.timer_outlined,
                    '${_formatDuration(progress.elapsed)} elapsed',
                  ),
                ],
              ),
            ],
          ],
          if (operation.conflict != null &&
              operation.status ==
                  OperationStatus.waitingForConflict)
            _buildConflict(
              manager,
              operation,
            ),
          if (operation.isTerminal)
            _buildResultSummary(operation),
          if (operation.errorMessage != null)
            _buildWarning(
              operation.errorMessage!,
            ),
          _buildControls(
            manager,
            operation,
          ),
        ],
      ),
    );
  }

  Widget _buildMetric(
    IconData icon,
    String value,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 10,
        vertical: 7,
      ),
      decoration: BoxDecoration(
        color: const Color(0xFF24252E),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            color: _muted,
            size: 14,
          ),
          const SizedBox(width: 6),
          Text(
            value,
            style: const TextStyle(
              color: _muted,
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildControls(
    OperationManager manager,
    OperationSnapshot operation,
  ) {
    final id = operation.request.id;

    final controls = <Widget>[
      if (operation.canPause)
        OutlinedButton.icon(
          onPressed: () => manager.pause(id),
          icon: const Icon(
            Icons.pause_rounded,
            size: 18,
          ),
          label: const Text('Pause'),
        ),
      if (operation.canResume)
        FilledButton.icon(
          onPressed: () => manager.resume(id),
          icon: const Icon(
            Icons.play_arrow_rounded,
            size: 18,
          ),
          label: const Text('Resume'),
        ),
      if (operation.canCancel)
        TextButton.icon(
          onPressed: () => _confirmCancel(
            manager,
            operation,
          ),
          icon: const Icon(
            Icons.close_rounded,
            size: 18,
          ),
          label: const Text('Cancel'),
          style: TextButton.styleFrom(
            foregroundColor: _error,
          ),
        ),
      if (operation.canRetryFailedItems &&
          !manager.isPersistenceBlocked)
        OutlinedButton.icon(
          onPressed: () {
            try {
              manager.retryFailed(id);
            } catch (error) {
              _showMessage(error.toString());
            }
          },
          icon: const Icon(
            Icons.refresh_rounded,
            size: 18,
          ),
          label: const Text('Retry failed'),
        ),
      if (operation.canReviewRecovery)
        OutlinedButton.icon(
          onPressed: () => _showOperationDetails(
            manager,
            id,
          ),
          icon: const Icon(
            Icons.warning_amber_rounded,
            size: 18,
          ),
          label: const Text('Review'),
        ),
      if (operation.canRemoveFromHistory &&
          !manager.isPersistenceBlocked)
        TextButton.icon(
          onPressed: () {
            try {
              manager.removeHistoryItem(id);
            } catch (error) {
              _showMessage(error.toString());
            }
          },
          icon: const Icon(
            Icons.delete_outline_rounded,
            size: 18,
          ),
          label: const Text('Remove'),
        ),
    ];

    if (controls.isEmpty) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: controls,
      ),
    );
  }

  bool _supportsConflictPolicy(
    OperationBackend backend,
    OperationConflictPolicy policy,
  ) {
    if (policy == OperationConflictPolicy.ask) {
      return false;
    }

    return switch (backend) {
      OperationBackend.androidSaf =>
        policy == OperationConflictPolicy.skip,
      OperationBackend.fileImport =>
        policy == OperationConflictPolicy.skip ||
            policy == OperationConflictPolicy.keepBoth,
      OperationBackend.windows ||
      OperationBackend.androidSharedStorage =>
        policy == OperationConflictPolicy.skip ||
            policy == OperationConflictPolicy.keepBoth ||
            policy == OperationConflictPolicy.replace,
    };
  }

  Widget _buildConflict(
    OperationManager manager,
    OperationSnapshot operation,
  ) {
    final conflict = operation.conflict!;
    final backend = operation.request.backend;

    final isSaf =
        backend == OperationBackend.androidSaf;

    final isImport =
        backend == OperationBackend.fileImport;

    final supportsKeepBoth = _supportsConflictPolicy(
      backend,
      OperationConflictPolicy.keepBoth,
    );

    final supportsReplace = _supportsConflictPolicy(
      backend,
      OperationConflictPolicy.replace,
    );

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF302820),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.warning_amber_rounded,
                color: _warning,
                size: 20,
              ),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Destination conflict',
                  style: TextStyle(
                    color: _warning,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'An item named "${conflict.name}" '
            'already exists at the destination.',
            style: const TextStyle(
              fontSize: 13,
            ),
          ),
          if (isSaf || isImport) ...[
            const SizedBox(height: 8),
            Text(
              isSaf
                  ? 'This document provider currently '
                      'supports Skip only.'
                  : 'Choose Skip or Keep both. '
                      'Replacing existing imported files '
                      'is not supported.',
              style: const TextStyle(
                color: _muted,
                fontSize: 12,
              ),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton(
                onPressed: () => _resolveConflict(
                  manager,
                  operation,
                  OperationConflictPolicy.skip,
                ),
                child: const Text('Skip'),
              ),
              if (supportsKeepBoth)
                OutlinedButton(
                  onPressed: () => _resolveConflict(
                    manager,
                    operation,
                    OperationConflictPolicy.keepBoth,
                  ),
                  child: const Text('Keep both'),
                ),
              if (supportsReplace)
                FilledButton(
                  onPressed: () => _resolveConflict(
                    manager,
                    operation,
                    OperationConflictPolicy.replace,
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: _error,
                    foregroundColor: Colors.black,
                  ),
                  child: const Text('Replace'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _resolveConflict(
    OperationManager manager,
    OperationSnapshot operation,
    OperationConflictPolicy policy,
  ) async {
    final backend = operation.request.backend;

    if (!_supportsConflictPolicy(backend, policy)) {
      _showMessage(
        'This conflict policy is not supported '
        'by the selected backend.',
      );

      return;
    }

    bool applyToAll = false;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text(
                switch (policy) {
                  OperationConflictPolicy.skip =>
                    'Skip existing item?',
                  OperationConflictPolicy.keepBoth =>
                    'Keep both items?',
                  OperationConflictPolicy.replace =>
                    'Replace existing item?',
                  OperationConflictPolicy.ask =>
                    'Resolve conflict',
                },
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      switch (policy) {
                        OperationConflictPolicy.skip =>
                          'The existing destination item '
                              'will remain unchanged.',
                        OperationConflictPolicy.keepBoth =>
                          'The transferred item will use '
                              'a different available name.',
                        OperationConflictPolicy.replace =>
                          'The existing destination item '
                              'will be replaced. Review '
                              'the destination carefully.',
                        OperationConflictPolicy.ask =>
                          'Choose a conflict policy.',
                      },
                    ),
                    const SizedBox(height: 12),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: applyToAll,
                      title: const Text(
                        'Apply to remaining conflicts',
                        style: TextStyle(
                          fontSize: 13,
                        ),
                      ),
                      onChanged: (value) {
                        setDialogState(() {
                          applyToAll = value ?? false;
                        });
                      },
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () =>
                      Navigator.pop(context, false),
                  child: const Text('Back'),
                ),
                FilledButton(
                  onPressed: () =>
                      Navigator.pop(context, true),
                  style: policy ==
                          OperationConflictPolicy.replace
                      ? FilledButton.styleFrom(
                          backgroundColor: _error,
                          foregroundColor: Colors.black,
                        )
                      : null,
                  child: const Text('Confirm'),
                ),
              ],
            );
          },
        );
      },
    );

    if (!mounted || confirmed != true) {
      return;
    }

    final current = manager.operationById(
      operation.request.id,
    );

    if (current == null ||
        current.status !=
            OperationStatus.waitingForConflict ||
        !identical(
          current.conflict,
          operation.conflict,
        )) {
      _showMessage(
        'This conflict is no longer active.',
      );

      return;
    }

    if (!_supportsConflictPolicy(
      current.request.backend,
      policy,
    )) {
      _showMessage(
        'This conflict policy is no longer available.',
      );

      return;
    }

    final resolved = manager.resolveConflict(
      operation.request.id,
      policy,
      applyToAll: applyToAll,
    );

    if (!resolved) {
      _showMessage(
        'Unable to resolve this conflict.',
      );
    }
  }

  Widget _buildResultSummary(
    OperationSnapshot operation,
  ) {
    final result = operation.result;

    final isImport =
        operation.request.backend ==
            OperationBackend.fileImport;

    if (result == null) {
      if (operation.needsAttention) {
        return _buildWarning(
          'The operation ended without a confirmed '
          'result. Inspect the source and destination.',
        );
      }

      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          _buildResultChip(
            '${result.successfulItems} '
            '${isImport ? 'imported' : 'completed'}',
            _success,
          ),
          if (result.skippedItems > 0)
            _buildResultChip(
              '${result.skippedItems} skipped',
              _warning,
            ),
          if (result.failedItems > 0)
            _buildResultChip(
              '${result.failedItems} failed',
              _error,
            ),
          if (result.recoveryRequiredItems > 0)
            _buildResultChip(
              '${result.recoveryRequiredItems} need review',
              _warning,
            ),
        ],
      ),
    );
  }

  Widget _buildResultChip(
    String label,
    Color color,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 10,
        vertical: 6,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _buildWarning(String message) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF302820),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.warning_amber_rounded,
            color: _warning,
            size: 19,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: _warning,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    final icon = switch (_selectedTab) {
      0 => Icons.swap_horiz_rounded,
      1 => Icons.history_rounded,
      _ => Icons.verified_outlined,
    };

    final title = switch (_selectedTab) {
      0 => 'No active operations',
      1 => 'No operation history',
      _ => 'Nothing needs attention',
    };

    final description = switch (_selectedTab) {
      0 => 'Your file operations will appear here.',
      1 => 'Completed operations will appear here.',
      _ => 'Interrupted operations and recovery '
          'warnings will appear here.',
    };

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: _accent.withValues(
                  alpha: 0.10,
                ),
                borderRadius: BorderRadius.circular(24),
              ),
              child: Icon(
                icon,
                color: _accent,
                size: 38,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              description,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: _muted,
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmCancel(
    OperationManager manager,
    OperationSnapshot operation,
  ) async {
    final isImport =
        operation.request.backend ==
            OperationBackend.fileImport;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(
            isImport
                ? 'Cancel import?'
                : 'Cancel operation?',
          ),
          content: Text(
            isImport
                ? 'Files that have already been imported '
                    'will remain in SmartVault. Unfinished '
                    'work will stop where possible.'
                : 'Completed items will not be undone. '
                    'The current filesystem or document '
                    'provider action may need to finish '
                    'before cancellation takes effect.',
          ),
          actions: [
            TextButton(
              onPressed: () =>
                  Navigator.pop(context, false),
              child: Text(
                isImport
                    ? 'Continue import'
                    : 'Continue operation',
              ),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.pop(context, true),
              style: FilledButton.styleFrom(
                backgroundColor: _error,
                foregroundColor: Colors.black,
              ),
              child: Text(
                isImport
                    ? 'Cancel import'
                    : 'Cancel operation',
              ),
            ),
          ],
        );
      },
    );

    if (!mounted || confirmed != true) {
      return;
    }

    final current = manager.operationById(
      operation.request.id,
    );

    if (current?.canCancel != true) {
      _showMessage(
        'This operation can no longer be cancelled.',
      );

      return;
    }

    manager.cancel(operation.request.id);
  }

  Future<void> _confirmClearHistory(
    OperationManager manager,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Clear history?'),
          content: const Text(
            'Remove eligible operation records. '
            'Interrupted operations and records '
            'requiring recovery will be preserved. '
            'Your actual files will not be deleted.',
          ),
          actions: [
            TextButton(
              onPressed: () =>
                  Navigator.pop(context, false),
              child: const Text('Back'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.pop(context, true),
              child: const Text('Clear history'),
            ),
          ],
        );
      },
    );

    if (!mounted || confirmed != true) {
      return;
    }

    if (manager.isPersistenceBlocked) {
      _showMessage(
        'Operation history is currently unavailable.',
      );

      return;
    }

    try {
      manager.clearHistory();
    } catch (error) {
      _showMessage(error.toString());
    }
  }

  Future<void> _showOperationDetails(
    OperationManager manager,
    String id,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (context) {
        return ListenableBuilder(
          listenable: manager,
          builder: (context, child) {
            final operation = manager.operationById(id);

            if (operation == null) {
              return AlertDialog(
                title: const Text(
                  'Operation unavailable',
                ),
                content: const Text(
                  'This operation record '
                  'is no longer available.',
                ),
                actions: [
                  TextButton(
                    onPressed: () =>
                        Navigator.pop(context),
                    child: const Text('Close'),
                  ),
                ],
              );
            }

            final request = operation.request;
            final result = operation.result;

            final isImport =
                request.backend ==
                    OperationBackend.fileImport;

            return AlertDialog(
              title: Text(
                _operationTitle(request),
              ),
              content: SizedBox(
                width: 520,
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment:
                        CrossAxisAlignment.start,
                    children: [
                      _buildDetail(
                        'Operation ID',
                        request.id,
                      ),
                      _buildDetail(
                        'Status',
                        operation.statusLabel,
                      ),
                      _buildDetail(
                        'Backend',
                        _backendLabel(
                          request.backend,
                        ),
                      ),
                      _buildDetail(
                        'Created',
                        _formatDate(
                          request.createdAt,
                        ),
                      ),
                      if (operation.startedAt != null)
                        _buildDetail(
                          'Started',
                          _formatDate(
                            operation.startedAt!,
                          ),
                        ),
                      if (operation.finishedAt != null)
                        _buildDetail(
                          'Finished',
                          _formatDate(
                            operation.finishedAt!,
                          ),
                        ),
                      if (operation.executionDuration != null)
                        _buildDetail(
                          'Duration',
                          _formatDuration(
                            operation.executionDuration!,
                          ),
                        ),
                      if (request.destination != null)
                        _buildDetail(
                          'Destination',
                          request.destination!,
                        ),
                      if (request.newName != null)
                        _buildDetail(
                          'New name',
                          request.newName!,
                        ),
                      if (request.isTransfer)
                        _buildDetail(
                          'Conflict policy',
                          _conflictPolicyLabel(
                            request.conflictPolicy,
                          ),
                        ),
                      _buildDetail(
                        'Processed items',
                        '${operation.progress.processedItems}'
                            ' / ${request.totalItems}',
                      ),
                      if (operation.progress.totalBytes != null)
                        _buildDetail(
                          'Transferred bytes',
                          '${_formatBytes(operation.progress.processedBytes)}'
                              ' / '
                              '${_formatBytes(operation.progress.totalBytes!)}',
                        ),
                      if (operation.progress.currentItem != null &&
                          !operation.isTerminal)
                        _buildDetail(
                          'Current activity',
                          operation.progress.currentItem!,
                        ),
                      if (isImport)
                        _buildWarning(
                          'Import source paths refer to '
                          'prepared temporary copies. '
                          'They may no longer exist after '
                          'the operation has finished.',
                        ),
                      if (operation.errorMessage != null)
                        _buildWarning(
                          operation.errorMessage!,
                        ),
                      if (operation.needsAttention)
                        _buildWarning(
                          isImport
                              ? 'Inspect the imported files '
                                  'and temporary sources '
                                  'before repeating this '
                                  'operation. Automatic '
                                  'recovery is not available '
                                  'from this screen.'
                              : 'Inspect the affected files '
                                  'before repeating this '
                                  'operation. Automatic '
                                  'recovery is not available '
                                  'from this screen.',
                        ),
                      if (result != null) ...[
                        _buildResultSummary(operation),
                        for (final failure in result.failures) ...[
                          const Divider(),
                          _buildDetail(
                            'Failed item',
                            failure.name,
                          ),
                          _buildDetail(
                            isImport
                                ? 'Prepared source'
                                : 'Source',
                            failure.source,
                          ),
                          _buildDetail(
                            'Error',
                            failure.message,
                          ),
                          _buildDetail(
                            'Retry eligibility',
                            failure.retryable
                                ? 'Marked as retryable'
                                : 'Not retryable',
                          ),
                        ],
                        for (final recovery in result.recoveryItems) ...[
                          const Divider(),
                          _buildDetail(
                            'Recovery item',
                            recovery.name,
                          ),
                          _buildDetail(
                            isImport
                                ? 'Prepared source'
                                : 'Source',
                            recovery.source,
                          ),
                          if (recovery.destination != null)
                            _buildDetail(
                              'Destination',
                              recovery.destination!,
                            ),
                          if (recovery.recoveryRecordId != null)
                            _buildDetail(
                              'Recovery record',
                              recovery.recoveryRecordId!,
                            ),
                          _buildDetail(
                            'Destination published',
                            recovery.destinationPublished
                                ? 'Reported yes'
                                : 'Not confirmed',
                          ),
                          _buildDetail(
                            'Destination verified',
                            recovery.destinationVerified
                                ? 'Previously verified'
                                : 'Not confirmed',
                          ),
                          if (!isImport)
                            _buildDetail(
                              'Source removed',
                              recovery.sourceRemoved
                                  ? 'Reported yes'
                                  : 'Not confirmed',
                            ),
                          _buildWarning(
                            recovery.message,
                          ),
                        ],
                      ],
                      const SizedBox(height: 16),
                      Text(
                        isImport
                            ? 'Requested import files'
                            : 'Requested items',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      for (final item in request.items)
                        _buildDetail(
                          item.name,
                          item.source,
                        ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () =>
                      Navigator.pop(context),
                  child: const Text('Close'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildDetail(
    String label,
    String value,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: _muted,
              fontSize: 11,
            ),
          ),
          const SizedBox(height: 4),
          SelectableText(
            value,
            style: const TextStyle(
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }

  String _operationTitle(
    OperationRequest request,
  ) {
    if (request.backend ==
        OperationBackend.fileImport) {
      return 'Import files';
    }

    return request.title;
  }

  String _conflictPolicyLabel(
    OperationConflictPolicy policy,
  ) {
    return switch (policy) {
      OperationConflictPolicy.ask => 'Ask every time',
      OperationConflictPolicy.skip => 'Skip',
      OperationConflictPolicy.replace => 'Replace',
      OperationConflictPolicy.keepBoth => 'Keep both',
    };
  }

  String _progressLabel(
    OperationProgress progress,
  ) {
    if (progress.totalBytes != null &&
        progress.totalBytes! > 0) {
      return '${_formatBytes(progress.processedBytes)}'
          ' / ${_formatBytes(progress.totalBytes!)}'
          ' • ${progress.processedItems}'
          '/${progress.totalItems} items';
    }

    return '${progress.processedItems}'
        ' / ${progress.totalItems} items processed';
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) {
      return '$bytes B';
    }

    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }

    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }

    if (bytes < 1024 * 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
    }

    return '${(bytes / (1024 * 1024 * 1024 * 1024)).toStringAsFixed(2)} TB';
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

  String _formatDate(DateTime date) {
    final local = date.toLocal();

    String pad(int value) =>
        value.toString().padLeft(2, '0');

    return '${pad(local.day)}/'
        '${pad(local.month)}/${local.year}'
        ' ${pad(local.hour)}:'
        '${pad(local.minute)}';
  }

  String _backendLabel(
    OperationBackend backend,
  ) {
    return switch (backend) {
      OperationBackend.windows => 'Windows',
      OperationBackend.androidSharedStorage =>
        'Internal storage',
      OperationBackend.androidSaf =>
        'Android documents',
      OperationBackend.fileImport =>
        'SmartVault Import',
    };
  }

  IconData _operationIcon(
    OperationType type,
  ) {
    return switch (type) {
      OperationType.copy =>
        Icons.copy_rounded,
      OperationType.move =>
        Icons.drive_file_move_outline,
      OperationType.delete =>
        Icons.delete_outline_rounded,
      OperationType.rename =>
        Icons.edit_outlined,
      OperationType.createFolder =>
        Icons.create_new_folder_outlined,
    };
  }

  Color _statusColor(
    OperationStatus status,
  ) {
    return switch (status) {
      OperationStatus.completed => _success,
      OperationStatus.failed => _error,
      OperationStatus.paused ||
      OperationStatus.waitingForConflict ||
      OperationStatus.partiallyCompleted ||
      OperationStatus.interrupted ||
      OperationStatus.requiresRecovery =>
        _warning,
      OperationStatus.cancelled ||
      OperationStatus.cancelling =>
        _muted,
      OperationStatus.queued =>
        const Color(0xFF78B8FF),
      OperationStatus.preparing ||
      OperationStatus.running =>
        _accent,
    };
  }

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
        ),
      );
  }
}
