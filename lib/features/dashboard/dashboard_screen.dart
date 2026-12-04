
import 'package:flutter/material.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  static const background = Color(0xFF101116);
  static const cardColor = Color(0xFF1B1C24);
  static const accent = Color(0xFF927CFF);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: background,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final desktop = constraints.maxWidth >= 700;

            return Row(
              children: [
                if (desktop) _sidebar(),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _header(),
                        const SizedBox(height: 30),
                        _storageCard(),
                        const SizedBox(height: 28),
                        _sectionTitle('Quick Access'),
                        const SizedBox(height: 16),
                        _quickActions(desktop),
                        const SizedBox(height: 28),
                        _sectionTitle('Recent Files'),
                        const SizedBox(height: 14),
                        _recentFiles(),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _sidebar() {
    return Container(
      width: 230,
      color: cardColor,
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '◆ SmartVault',
            style: TextStyle(
              fontSize: 23,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 45),
          _navItem(Icons.dashboard_rounded, 'Dashboard'),
          _navItem(Icons.folder_rounded, 'My Files'),
          _navItem(Icons.archive_rounded, 'Archives'),
          _navItem(Icons.description_rounded, 'Documents'),
          _navItem(Icons.copy_rounded, 'Duplicates'),
          _navItem(Icons.cleaning_services_rounded, 'Storage Cleaner'),
          const Spacer(),
          _navItem(Icons.settings_rounded, 'Settings'),
        ],
      ),
    );
  }

  Widget _navItem(IconData icon, String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Row(
        children: [
          Icon(icon, color: Colors.white60, size: 20),
          const SizedBox(width: 13),
          Text(title, style: const TextStyle(color: Colors.white70)),
        ],
      ),
    );
  }

  Widget _header() {
    return Row(
      children: [
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Welcome to SmartVault',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 25,
                  fontWeight: FontWeight.bold,
                ),
              ),
              SizedBox(height: 6),
              Text(
                'Manage everything in one place.',
                style: TextStyle(color: Colors.white54),
              ),
            ],
          ),
        ),
        const Icon(Icons.search, color: Colors.white70, size: 25),
        const SizedBox(width: 18),
        const CircleAvatar(
          backgroundColor: accent,
          child: Icon(Icons.person, color: Colors.white),
        ),
      ],
    );
  }

  Widget _storageCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(
          colors: [Color(0xFF5140A9), Color(0xFF25264D)],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'STORAGE OVERVIEW',
            style: TextStyle(
              color: Colors.white70,
              letterSpacing: 1.5,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 15),
          const Text(
            '128 GB',
            style: TextStyle(
              color: Colors.white,
              fontSize: 34,
              fontWeight: FontWeight.bold,
            ),
          ),
          const Text(
            'Demo storage capacity',
            style: TextStyle(color: Colors.white60),
          ),
          const SizedBox(height: 20),
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: const LinearProgressIndicator(
              value: 0.68,
              minHeight: 10,
              backgroundColor: Colors.white24,
              valueColor: AlwaysStoppedAnimation<Color>(
                Colors.white,
              ),
            ),
          ),
          const SizedBox(height: 12),
          const Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('87 GB used', style: TextStyle(color: Colors.white)),
              Text('41 GB free', style: TextStyle(color: Colors.white)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(String title) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 19,
        fontWeight: FontWeight.bold,
        color: Colors.white,
      ),
    );
  }

  Widget _quickActions(bool desktop) {
    final actions = [
      [Icons.folder_open, 'My Files'],
      [Icons.archive, 'Archives'],
      [Icons.description, 'Documents'],
      [Icons.copy, 'Duplicates'],
      [Icons.storage, 'Storage'],
      [Icons.swap_horiz, 'Converter'],
    ];

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: actions.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: desktop ? 3 : 2,
        crossAxisSpacing: 14,
        mainAxisSpacing: 14,
        childAspectRatio: 1.7,
      ),
      itemBuilder: (context, index) {
        return Container(
          decoration: BoxDecoration(
            color: cardColor,
            borderRadius: BorderRadius.circular(17),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                actions[index][0] as IconData,
                color: accent,
                size: 27,
              ),
              const SizedBox(height: 9),
              Text(
                actions[index][1] as String,
                style: const TextStyle(color: Colors.white),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _recentFiles() {
    final files = [
      ['Project_Report.pdf', 'PDF Document', Icons.picture_as_pdf],
      ['Project_Files.zip', 'Compressed Archive', Icons.archive],
      ['Assignment.docx', 'Word Document', Icons.description],
      ['Vacation.jpg', 'Image File', Icons.image],
    ];

    return Column(
      children: files.map((file) {
        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: cardColor,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              Icon(
                file[2] as IconData,
                color: accent,
                size: 25,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      file[0] as String,
                      style: const TextStyle(color: Colors.white),
                    ),
                    Text(
                      file[1] as String,
                      style: const TextStyle(
                        color: Colors.white54,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.more_vert, color: Colors.white54),
            ],
          ),
        );
      }).toList(),
    );
  }
}
