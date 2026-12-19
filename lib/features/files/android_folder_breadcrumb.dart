import 'package:flutter/material.dart';

import '../../ui/vault_design.dart';

class AndroidFolderBreadcrumb extends StatelessWidget {
  final List<String> folderNames;
  final ValueChanged<int> onNavigate;

  const AndroidFolderBreadcrumb({
    super.key,
    required this.folderNames,
    required this.onNavigate,
  });

  @override
  Widget build(BuildContext context) {
    if (folderNames.isEmpty) {
      return const SizedBox.shrink();
    }

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      padding: const EdgeInsets.symmetric(
        horizontal: 12,
        vertical: 11,
      ),
      decoration: BoxDecoration(
        gradient: Vault.panelGradient,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.06),
        ),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            const Icon(
              Icons.folder_open_rounded,
              color: Vault.highlight,
              size: 17,
            ),
            const SizedBox(width: 9),
            for (var i = 0; i < folderNames.length; i++) ...[
              InkWell(
                borderRadius: BorderRadius.circular(5),
                onTap: () => onNavigate(i),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 3,
                    vertical: 2,
                  ),
                  child: Text(
                    folderNames[i],
                    style: TextStyle(
                      color: i == folderNames.length - 1
                          ? Colors.white
                          : Vault.highlight,
                      fontSize: 12,
                      fontWeight: i == folderNames.length - 1
                          ? FontWeight.w600
                          : FontWeight.normal,
                    ),
                  ),
                ),
              ),
              if (i != folderNames.length - 1)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 3),
                  child: Icon(
                    Icons.chevron_right_rounded,
                    color: Colors.white38,
                    size: 16,
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
