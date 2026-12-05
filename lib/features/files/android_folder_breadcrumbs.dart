
import 'package:flutter/material.dart';

class AndroidFolderBreadcrumbs extends StatelessWidget {
  final String currentPath;
  final String storageRoot;
  final ValueChanged<String> onNavigate;

  const AndroidFolderBreadcrumbs({
    super.key,
    required this.currentPath,
    required this.storageRoot,
    required this.onNavigate,
  });

  List<MapEntry<String, String>> _buildSegments() {
    final root = storageRoot.replaceAll('\\', '/');
    final current = currentPath.replaceAll('\\', '/');

    if (current != root && !current.startsWith('$root/')) {
      return [MapEntry('Internal storage', root)];
    }

    final segments = <MapEntry<String, String>>[
      MapEntry('Internal storage', root),
    ];

    if (current == root) return segments;

    final relativePath = current.substring(root.length + 1);
    var accumulatedPath = root;

    for (final part in relativePath.split('/')) {
      if (part.isEmpty) continue;

      accumulatedPath = '$accumulatedPath/$part';

      segments.add(MapEntry(part, accumulatedPath));
    }

    return segments;
  }

  @override
  Widget build(BuildContext context) {
    final segments = _buildSegments();

    return SizedBox(
      height: 52,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: segments.length,
        separatorBuilder: (_, __) => const Padding(
          padding: EdgeInsets.symmetric(horizontal: 5),
          child: Icon(
            Icons.chevron_right,
            size: 18,
            color: Colors.white38,
          ),
        ),
        itemBuilder: (context, index) {
          final segment = segments[index];
          final isCurrent = index == segments.length - 1;

          return Center(
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: isCurrent
                  ? null
                  : () => onNavigate(segment.value),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 7,
                  vertical: 8,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (index == 0) ...[
                      const Icon(
                        Icons.storage_rounded,
                        size: 17,
                        color: Color(0xFFB6A5FF),
                      ),
                      const SizedBox(width: 6),
                    ],
                    Text(
                      segment.key,
                      style: TextStyle(
                        color: isCurrent
                            ? Colors.white
                            : Colors.white60,
                        fontSize: 13,
                        fontWeight: isCurrent
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
