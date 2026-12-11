import 'dart:io';

import 'package:flutter/material.dart';

import '../../ui/vault_design.dart';

class WindowsPathBar extends StatelessWidget {
  final String path;
  final ValueChanged<String> onNavigate;

  const WindowsPathBar({
    super.key,
    required this.path,
    required this.onNavigate,
  });

  List<_PathSegment> _getSegments() {
    final normalized = path.replaceAll('/', '\\');
    final parts = normalized
        .split(RegExp(r'\\+'))
        .where((part) => part.isNotEmpty)
        .toList();

    final segments = <_PathSegment>[];
    var currentPath = '';

    for (var i = 0; i < parts.length; i++) {
      if (i == 0 && parts[i].endsWith(':')) {
        currentPath = '${parts[i]}\\';
      } else {
        currentPath = currentPath.isEmpty
            ? parts[i]
            : '$currentPath${Platform.pathSeparator}${parts[i]}';
      }

      segments.add(
        _PathSegment(
          label: parts[i],
          path: currentPath,
        ),
      );
    }

    return segments;
  }

  @override
  Widget build(BuildContext context) {
    final segments = _getSegments();

    if (segments.isEmpty) {
      return const SizedBox.shrink();
    }

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 10),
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
            for (var i = 0; i < segments.length; i++) ...[
              InkWell(
                borderRadius: BorderRadius.circular(5),
                onTap: () => onNavigate(segments[i].path),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 3,
                    vertical: 2,
                  ),
                  child: Text(
                    segments[i].label,
                    style: TextStyle(
                      color: i == segments.length - 1
                          ? Colors.white
                          : Vault.highlight,
                      fontSize: 12,
                      fontWeight: i == segments.length - 1
                          ? FontWeight.w600
                          : FontWeight.normal,
                    ),
                  ),
                ),
              ),
              if (i != segments.length - 1)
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

class _PathSegment {
  final String label;
  final String path;

  const _PathSegment({
    required this.label,
    required this.path,
  });
}
