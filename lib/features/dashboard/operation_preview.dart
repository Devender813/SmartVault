import 'package:flutter/material.dart';

import '../../main.dart';
import '../../ui/vault_design.dart';
import '../operations/operation_cancel_dialog.dart';
import '../operations/operation_models.dart';
import 'dashboard_service.dart';

class OperationPreview extends StatelessWidget {
  const OperationPreview({
    super.key,
    required this.onOpen,
    this.hideWhenIdle = false,
  });
  final bool hideWhenIdle;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final manager = OperationManagerScope.of(context);
    final active = manager.activeOperation;
    final progress = active?.progress;
    final fraction = progress?.byteProgress ?? progress?.itemProgress;
    final queued = manager.queuedCount;
    final finalizing =
        active != null &&
        progress != null &&
        active.request.isTransfer &&
        active.status == OperationStatus.running &&
        progress.byteProgress == 1 &&
        progress.processedItems < progress.totalItems;
    final showMetrics =
        active != null &&
        active.capabilities.supportsByteProgress &&
        active.request.isTransfer &&
        active.status == OperationStatus.running &&
        !finalizing;
    final eta = progress?.estimatedRemaining;
    final warning =
        manager.hasStartupRecoveryIssues ||
        manager.attentionRequiredCount > 0 ||
        manager.orphanedRecoveryRecords.isNotEmpty ||
        manager.isPersistenceBlocked ||
        manager.persistenceError != null;
    if (hideWhenIdle && active == null && queued == 0 && !warning)
      return const SizedBox.shrink();
    return GlassPanel(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text('Active Operations', style: Vault.heading),
              ),
              TextButton(onPressed: onOpen, child: const Text('View All ›')),
            ],
          ),
          if (active == null || progress == null)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(
                Icons.swap_vert_rounded,
                color: Vault.highlight,
              ),
              title: Text(
                queued > 0 ? '$queued queued' : 'No active operations',
              ),
              subtitle: const Text(
                'File transfers appear here.',
                style: Vault.caption,
              ),
            )
          else ...[
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.folder_rounded, color: Vault.highlight),
              title: Text(
                active.request.backend == OperationBackend.fileImport
                    ? 'Import files'
                    : active.request.title,
              ),
              subtitle: Text(
                active.request.destination ?? active.statusLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: fraction == null || finalizing
                  ? null
                  : Text('${(fraction * 100).round()}%'),
            ),
            if (fraction == null ||
                finalizing ||
                active.status == OperationStatus.preparing)
              const LinearProgressIndicator()
            else
              VaultProgress(fraction, duration: VaultMotion.selection),
            const SizedBox(height: 8),
            Text(
              finalizing
                  ? 'Verifying transfer…'
                  : [
                      active.statusLabel,
                      if (queued > 0) '$queued queued',
                    ].join(' · '),
              style: Vault.caption,
            ),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: [
                if (showMetrics &&
                    progress.bytesPerSecond.isFinite &&
                    progress.bytesPerSecond > 0)
                  Text(
                    '${DashboardService.formatBytes(progress.bytesPerSecond.round())}/s',
                    style: Vault.caption,
                  ),
                if (showMetrics && eta != null)
                  Text(
                    eta.inMinutes > 0
                        ? '~ ${eta.inMinutes} min left'
                        : '~ ${eta.inSeconds} sec left',
                    style: Vault.caption,
                  ),
                if (active.canPause)
                  IconButton(
                    tooltip: 'Pause',
                    onPressed: () => manager.pause(active.request.id),
                    icon: const Icon(Icons.pause),
                  ),
                if (active.canResume)
                  IconButton(
                    tooltip: 'Resume',
                    onPressed: () => manager.resume(active.request.id),
                    icon: const Icon(Icons.play_arrow),
                  ),
                if (active.canCancel)
                  IconButton(
                    tooltip: 'Cancel',
                    onPressed: () =>
                        confirmOperationCancel(context, manager, active),
                    icon: const Icon(Icons.close),
                  ),
              ],
            ),
          ],
          if (warning || active?.status == OperationStatus.waitingForConflict)
            TextButton.icon(
              onPressed: onOpen,
              icon: const Icon(
                Icons.warning_amber_rounded,
                color: Vault.warning,
              ),
              label: Text(
                active?.status == OperationStatus.waitingForConflict
                    ? 'Resolve file conflict'
                    : 'Review operation warnings',
              ),
            ),
        ],
      ),
    );
  }
}
