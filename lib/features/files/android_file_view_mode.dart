
import 'package:flutter/material.dart';

enum AndroidFileViewMode {
  list,
  grid,
}

class AndroidFileViewModeButton extends StatelessWidget {
  final AndroidFileViewMode mode;
  final ValueChanged<AndroidFileViewMode> onChanged;

  const AndroidFileViewModeButton({
    super.key,
    required this.mode,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<AndroidFileViewMode>(
      tooltip: 'Change view',
      initialValue: mode,
      color: const Color(0xFF1B1C24),
      icon: Icon(
        mode == AndroidFileViewMode.list
            ? Icons.view_list_rounded
            : Icons.grid_view_rounded,
        color: Colors.white70,
      ),
      onSelected: onChanged,
      itemBuilder: (context) => const [
        PopupMenuItem(
          value: AndroidFileViewMode.list,
          child: Row(
            children: [
              Icon(Icons.view_list_rounded, color: Colors.white70),
              SizedBox(width: 12),
              Text(
                'List view',
                style: TextStyle(color: Colors.white),
              ),
            ],
          ),
        ),
        PopupMenuItem(
          value: AndroidFileViewMode.grid,
          child: Row(
            children: [
              Icon(Icons.grid_view_rounded, color: Colors.white70),
              SizedBox(width: 12),
              Text(
                'Grid view',
                style: TextStyle(color: Colors.white),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
