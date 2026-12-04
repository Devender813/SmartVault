
import 'package:flutter/material.dart';
import 'package:saf/saf.dart';

import 'android_file_details.dart';

class AndroidFileActionMenu extends StatelessWidget {
  final SafDocumentFile entry;

  const AndroidFileActionMenu({
    super.key,
    required this.entry,
  });

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      tooltip: 'More options',
      icon: const Icon(
        Icons.more_vert_rounded,
        color: Colors.white54,
      ),
      color: const Color(0xFF242530),
      onSelected: (value) {
        if (value == 'properties') {
          AndroidFileDetails.show(context, entry);
        }
      },
      itemBuilder: (context) => const [
        PopupMenuItem<String>(
          value: 'properties',
          child: Row(
            children: [
              Icon(
                Icons.info_outline_rounded,
                size: 19,
                color: Color(0xFFAA96FF),
              ),
              SizedBox(width: 12),
              Text('Properties'),
            ],
          ),
        ),
      ],
    );
  }
}
