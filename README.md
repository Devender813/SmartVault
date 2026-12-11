# SmartVault

### Your Files. Your Space. Your Control.

![Version](https://img.shields.io/badge/version-0.2.5--dev-5B9CFF)
![Platform](https://img.shields.io/badge/platform-Android%20%7C%20Windows-blue)
![Flutter](https://img.shields.io/badge/Flutter-Dart-02569B)
![Status](https://img.shields.io/badge/status-Active%20Development-success)

SmartVault is a modern, cross-platform file management application built with Flutter and Dart.

Designed for Android and Windows, SmartVault combines powerful file management, intelligent organization and a premium user interface into one unified application.

Our vision is to transform SmartVault into an all-in-one file management and productivity solution.

---

## Development Version

**v0.2.5 — Liquid Glass UI (unreleased)**

The development branch adds a responsive dashboard, Windows sidebar, Android bottom navigation and a shared blue glass theme. The latest stable release is v0.2.0.

---

## Features

### File Management

- Browse files and folders.
- Access Android internal storage.
- Browse Windows directories.
- Navigate through nested folders.
- Create new folders.
- Open files using compatible applications.
- Rename files and folders.
- Copy and move files.
- Delete files and folders.
- View file and folder information.
- Select multiple files and folders.
- Perform bulk file operations.
- Navigate to destination folders.

### Operation Manager

- Centralized file operation queue.
- Dedicated Operation Center.
- Live transfer progress.
- Byte-based progress where supported.
- Item-based progress tracking.
- Real-time transfer speed.
- Estimated remaining transfer time.
- Operation duration tracking.
- Pause and resume supported transfers.
- Cancel queued and supported active operations.
- Background operation tracking within the app.
- Operation status indicators.
- Detailed operation results.
- Partial completion reporting.
- Failed operation reporting.

### Conflict Resolution

- Detect existing destination files.
- Skip conflicting items.
- Keep both files with unique names.
- Replace existing items where supported.
- Apply selected conflict policies to remaining conflicts.
- Backend-specific conflict handling.
- Confirmation dialogs for destructive actions.

### Operation History and Recovery

- Persistent operation history.
- Detailed operation inspection.
- Retry eligible failed operations.
- Retry attempt tracking.
- Retry resolution tracking.
- Interrupted operation detection.
- Persistent recovery journal.
- Startup recovery reconciliation.
- Recovery information inspection.
- Protected operation history.
- Unmatched recovery record inspection.
- File transfer verification.
- Conservative recovery safeguards.

Recovery inspection is currently read-only.
Automatic recovery and temporary import cleanup
remain limited to protect user files.

### Windows File Manager

- Windows filesystem browsing.
- File and folder navigation.
- Multiple file and folder selection.
- Ctrl + Click selection.
- Shift + Click range selection.
- Ctrl + A selection.
- Bulk copy, move and delete.
- Folder destination selection.
- File properties.
- Integrated Operation Manager.
- Automatic file list refresh.

### Android File Manager

- Native-style internal storage browsing.
- All-files access permission handling.
- Folder navigation and breadcrumbs.
- List and grid layouts.
- Multiple file and folder selection.
- Bulk file operations.
- Internal storage destination selection.
- Search and sorting.
- File properties.
- Android Storage Access Framework support.
- Integrated Operation Manager.
- Automatic file list refresh.

Android system restrictions and document provider
capabilities may limit access to certain directories
and operation controls.

### File Importing

- Import files into SmartVault.
- Multiple file importing.
- Managed import preparation.
- Centralized import execution.
- Import progress tracking.
- Import conflict resolution.
- Import cancellation.
- Temporary source validation.
- Recovery journal integration.
- Safe staging directory management.

### Search and Organization

- Search for files and folders.
- Sort files by name.
- Sort files by size.
- Sort files by modification date.
- Folder-first sorting.
- File organization tools.

### Dashboard

- Premium SmartVault dashboard.
- Quick Access shortcuts.
- Recent files.
- Storage overview.
- Android storage categories.
- Live Operation Center preview.
- Active operation indicators.
- Queued operation indicators.
- Recovery warning indicators.
- Automatic refresh after operations finish.
- Manual dashboard refresh.

### User Interface

- Premium dark appearance.
- Blue highlights, frosted storage surfaces and reduced-motion support.
- Responsive layouts.
- Android and Windows support.
- Modern file cards.
- Interactive operation cards.
- Progress indicators.
- Empty states.
- Confirmation dialogs.
- Consistent navigation.

---

## Supported Platforms

| Platform | Status |
|----------|--------|
| Android | Supported |
| Windows | Supported |
| Linux | Not currently supported |
| macOS | Not currently supported |
| iOS | Not currently supported |

---

## Downloads

Download SmartVault from the official GitHub Releases page.

[Download SmartVault](https://github.com/Devender813/SmartVault/releases/latest)

### Android

1. Download the Android APK.
2. Allow installation from the relevant source if required.
3. Install SmartVault.
4. Grant the required storage permissions.
5. Start managing your files.

### Windows

1. Download the Windows release package.
2. Extract the complete package.
3. Open `smartvault.exe`.
4. Keep the accompanying application files together.
5. Start managing your files.

---

## Development Roadmap

### Stage 1 — Foundation and Stabilization

Status: Completed

- [x] Flutter project initialization
- [x] Android configuration
- [x] Windows configuration
- [x] Project architecture
- [x] Premium dark theme
- [x] Responsive navigation
- [x] Basic file management
- [x] Android internal storage browsing
- [x] Storage permission management
- [x] File importing
- [x] Dashboard
- [x] GitHub repository
- [x] Automated build workflow
- [x] Cross-platform testing

### Stage 2 — Operation Manager

Status: Completed for v0.2.0

- [x] Centralized operation architecture
- [x] Operation queue
- [x] Dedicated Operation Center
- [x] Live operation progress
- [x] Transfer speed tracking
- [x] Estimated remaining time
- [x] Supported pause and resume controls
- [x] Operation cancellation
- [x] Windows multi-file selection
- [x] Cross-platform bulk operations
- [x] Improved Android destination selection
- [x] Conflict resolution
- [x] Persistent operation history
- [x] Eligible failed-item retries
- [x] Retry lineage tracking
- [x] Recovery journal
- [x] Startup recovery reconciliation
- [x] Read-only recovery inspection
- [x] Protected history records
- [x] Managed file importing
- [x] Dashboard refresh integration
- [x] Operation safety safeguards
- [x] Manual platform testing

### Stage 3 — Advanced File Manager

Status: Upcoming

- [ ] Favorite files and folders
- [ ] Pinned locations
- [ ] Hidden file visibility
- [ ] File thumbnails
- [ ] File previews
- [ ] Advanced sorting
- [ ] Advanced filtering
- [ ] Improved file properties
- [ ] Improved navigation
- [ ] Additional keyboard shortcuts
- [ ] Cross-platform feature improvements

### Stage 4 — Archive Manager

- [ ] ZIP archive creation
- [ ] ZIP archive extraction
- [ ] RAR extraction
- [ ] 7Z archive support
- [ ] TAR archive support
- [ ] GZIP archive support
- [ ] BZIP2 archive support
- [ ] Browse archive contents
- [ ] Selective extraction
- [ ] Batch extraction
- [ ] Compression levels
- [ ] Password-protected archives
- [ ] Archive progress tracking
- [ ] Corrupted archive handling

Archive compatibility will depend on available
libraries and licensing requirements.

### Stage 5 — Duplicate Manager

- [ ] Duplicate file detection
- [ ] Hash-based comparison
- [ ] File name and size comparison
- [ ] Similar image detection
- [ ] Similar video detection
- [ ] Duplicate grouping
- [ ] Duplicate previews
- [ ] Safe duplicate removal
- [ ] Bulk duplicate management

### Stage 6 — Storage Analyzer and Cleaner

- [ ] Storage usage analysis
- [ ] Storage visualization
- [ ] Category-based storage statistics
- [ ] Large file detection
- [ ] Empty folder detection
- [ ] Old file detection
- [ ] Storage cleanup recommendations
- [ ] Safe storage cleanup
- [ ] Storage reports
- [ ] Scan progress and cancellation
- [ ] Cached scan results

### Stage 7 — Document Studio

- [ ] PDF viewing
- [ ] Image to PDF
- [ ] Text to PDF
- [ ] PDF merging
- [ ] PDF splitting
- [ ] PDF compression
- [ ] PDF page organization
- [ ] Word document creation
- [ ] PowerPoint presentation creation
- [ ] Document export
- [ ] Supported document editing

### Stage 8 — File Conversion

- [ ] Image conversion
- [ ] Audio conversion
- [ ] Video conversion
- [ ] Document conversion
- [ ] Batch conversion
- [ ] File compression tools
- [ ] Conversion quality settings
- [ ] Output destination selection
- [ ] Conversion progress
- [ ] Conversion history

### Stage 9 — Smart Search

- [ ] Advanced file name search
- [ ] Extension-based search
- [ ] Size-based search
- [ ] Date-based search
- [ ] File type filtering
- [ ] Supported content search
- [ ] Search suggestions
- [ ] Search history
- [ ] File indexing

### Stage 10 — Privacy and Security

- [ ] Secure folders
- [ ] Application lock
- [ ] PIN protection
- [ ] Biometric authentication
- [ ] File encryption
- [ ] Secure backup
- [ ] File restoration
- [ ] Privacy settings
- [ ] Improved recovery tools

### Stage 11 — UI and Performance

- [ ] Additional themes
- [ ] Custom accent colors
- [ ] Improved animations
- [ ] Responsive interface improvements
- [ ] Large folder optimization
- [ ] Memory optimization
- [ ] Accessibility improvements
- [ ] Improved cross-platform consistency

### Stage 12 — Production Release

- [ ] Full regression testing
- [ ] Security review
- [ ] Performance testing
- [ ] Bug fixes
- [ ] Improved onboarding
- [ ] Application documentation
- [ ] Android release preparation
- [ ] Windows installer
- [ ] Application signing
- [ ] Production release

Target: SmartVault v1.0.0

---

## Technology Stack

| Technology | Purpose |
|------------|---------|
| Flutter | Cross-platform application framework |
| Dart | Application programming language |
| Kotlin | Android native integration |
| C++ | Windows application integration |
| Material Design | User interface |
| GitHub | Source code management |
| GitHub Actions | Automated testing and builds |

---

## Project Architecture

SmartVault uses a modular architecture designed
for maintainability, scalability and cross-platform
development.

Major application modules include:

- Dashboard
- File Manager
- Android Storage
- Windows Storage
- File Import Manager
- Operation Manager
- Operation Executors
- File Transfer Engine
- Recovery Journal
- Operation Persistence
- Operation Center

Future modules will include archive management,
document creation, file conversion, duplicate
detection and storage optimization.

---

## Build from Source

### Requirements

- Flutter SDK
- Dart SDK
- Git
- Android SDK for Android builds
- Visual Studio with Desktop development
  with C++ for Windows builds

### Clone the Repository

    git clone https://github.com/Devender813/SmartVault.git
    cd SmartVault

### Install Dependencies

    flutter pub get

### Analyze and Test

    flutter analyze
    flutter test

### Build Android APK

    flutter build apk --release

### Build Windows Application

    flutter build windows --release

---

## Automated Builds

SmartVault uses GitHub Actions for automated
development verification.

The workflow includes:

- Dart formatting
- Flutter static analysis
- Automated tests
- Android release APK compilation
- Windows release compilation

[View GitHub Actions](https://github.com/Devender813/SmartVault/actions)

---

## File Safety

SmartVault is designed to prioritize file safety
during file operations.

Current safeguards include:

- File path validation
- Destination conflict detection
- Transfer verification
- Temporary workspace management
- Protected recovery information
- Interrupted operation detection
- Conservative retry eligibility
- Destructive operation confirmations

SmartVault is still under active development.
Users should maintain backups of important files.

Automatic cleanup of submitted import staging files
is intentionally disabled in v0.2.0.

Some interrupted or partially completed operations
may require manual inspection.

---

## Privacy

SmartVault performs its core file management
operations locally on the device.

Storage permissions are required to access and
manage user-selected files and supported storage
locations.

Users remain responsible for the permissions
they grant and the file operations they authorize.

---

## Feedback and Bug Reports

Found a bug or have a feature suggestion?

Open an issue on GitHub.

[Report an Issue](https://github.com/Devender813/SmartVault/issues)

Please include:

- Application version
- Operating system
- Description of the issue
- Steps to reproduce
- Expected behavior
- Actual behavior
- Screenshots or relevant logs, if available

Avoid including private files or sensitive paths
in public bug reports.

---

## Development Status

SmartVault is under active development.

- Stage 1: Foundation and Stabilization — Completed
- Stage 2: Operation Manager — Completed
- Stage 3: Advanced File Manager — Upcoming

The roadmap may evolve as development continues.

---

## Developer

Developed and maintained by
[Devender](https://github.com/Devender813).

---

**SmartVault — Your Files. Your Space. Your Control.**
