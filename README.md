# SmartVault

### Your Files. Your Space. Your Control.

![Version](https://img.shields.io/badge/version-0.10.0--dev-5B9CFF)
![Platform](https://img.shields.io/badge/platform-Android%20%7C%20Windows-blue)
![Flutter](https://img.shields.io/badge/Flutter-Dart-02569B)
![Status](https://img.shields.io/badge/status-Active%20Development-success)

SmartVault is a modern, cross-platform file management application built with Flutter and Dart.

Designed for Android and Windows, SmartVault combines powerful file management, intelligent organization and a premium user interface into one unified application.

Our vision is to transform SmartVault into an all-in-one file management and productivity solution.

---

## Development Version

**v0.10.0 — Advanced Search and SmartVault Drop (unreleased, verification pending)**

Open **Advanced Search** from Home, Ctrl+K or the Workspace search icon. Find files across accessible storage or choose one folder. Combine name, extension, category, size, date and content filters. See [supported formats and limits](FEATURES.md#5-advanced-search-and-smartvault-drop).

**SmartVault Drop** requires the updated build on both devices. On the sender choose **Select files** and **Share nearby**. On the receiving phone or PC tap **Find devices**, select the sender and choose a folder. Compare both verification lines on the two screens before confirming. Review the file list and accept on the receiver. Keep both devices awake. See the [Drop update](DROP-UPDATE.md) for offline setup, manual IP and alternate directions.

Drop uses TCP and UDP port 42681. Allow the app on private Windows networks only. Android may prompt for local network and storage access. Notifications are optional. See the [network and verification guide](RELEASE-0.10.0.md).

Open **File Converter** from Home or Tools. Choose local files, review the available outputs and select a destination. The converter supports still images, selected document exports and PCM WAV. Android can copy compatible media tracks. Additional Windows formats require a trusted, separately installed FFmpeg and ffprobe. No media executables ship with SmartVault. See the [conversion guide](FEATURES.md#4-file-conversion-studio) and [third-party notices](THIRD_PARTY_NOTICES.md).

Open **Document Studio** from Tools or Home. Use **Open** to read PDF, TXT, DOCX and PPTX files, or use **New document** inside Workspace to start in a specific folder. The Studio creates local PDFs, editable Office packages and UTF-8 notes. Review [format limits and safeguards](FEATURES.md#3-document-studio) before using personal documents.

**Build requirements** include Flutter 3.50 or newer with Dart 3.14 or newer. Include the entire `assets/studio/` directory. The PDFium build hooks need access to native artifacts during CI. No cloud processing is required to use the tools.


Open **Storage Analyzer** or **Duplicate Finder** in the Windows Tools section or the Android Home menu. Choose New scan, review its scope and start the scan. Both tools use the same results. The scan reads files without modifying them. View suggestions in Smart Cleanup, inspect each selection and confirm before any removal.

**Before testing** use disposable folders. SmartVault Trash keeps files beside their original location and still occupies disk space. Permanent deletion cannot be undone. See the [candidate report and verification checklist](RELEASE-0.10.0.md). The public download link refers to previously published builds.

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

Workspace adds folder tabs, favorites, list and grid preferences, sorting, selection, previews, properties and recoverable Trash for writable local folders. Wide layouts on Windows can show two panes and receive drops from Explorer. Classic file browsing remains available.

### Stage 4 — Archive Manager

Browse, search, create and extract ZIPs on both platforms. Select entries or queue multiple archives. Choose a compression level, optional password, destination and conflict policy. Operations shows progress and history. RAR, 7Z, TAR, TAR.GZ, GZIP and BZIP2 are unsupported in this build.

Stages 3 and 4 form the local v0.4.0 baseline. See [feature details](FEATURES.md) and [verification checklist and limitations](RELEASE-0.4.0.md).

### Stage 5 — Duplicate Finder

The v0.6.0 candidate groups files by size and verifies potential matches with streamed SHA-256. Expand a group to review the retained copy, select redundant copies or protect favorites. Similar photos uses an optional visual comparison with no cleanup actions.

### Stage 6 — Storage Analyzer and Cleaner

Compare reported capacity with the files actually scanned. Explore categories, largest folders and files, then review large files, modification dates, downloads, installers, old archives, empty folders and eligible closed ZIP previews. Operation Manager tracks scans and cleanup. The clock button opens up to 30 saved summaries.

Both stages await CI and device testing. [Read about platform limits and safeguards](FEATURES.md).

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

### Stage 8 — Universal File Conversion

Source implementation available for review. [Format coverage, remaining gaps and platform checks](RELEASE-0.8.0.md) are documented separately. Both builds and manual testing are pending.

### Stage 9 — Advanced Search

Search by name, type, extension, size, modification date and supported document text. Save filters, change the result view or select several items for Operations. This candidate uses fresh scans and limited folder hints. Background indexing remains open.

### Stage 10 — SmartVault Drop

Opt-in private IPv4 discovery, verified TLS sessions, approval, folder streaming, integrity checks, cancellation and local history are implemented in source. Real devices and firewall behavior still require testing. See the [candidate report](RELEASE-0.10.0.md).

### Future — Privacy and Security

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

Advanced Search and SmartVault Drop extend Workspace and use the existing file safety and Operations services.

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
remains disabled. Workspace Trash uses sibling folders. Moving or deleting their parent may make recovery impossible. Classic permanent deletion bypasses Trash.

Some interrupted or partially completed operations
may require manual inspection.

---

## Privacy

Drop sends a temporary device alias, platform, transfer role, public certificate fingerprint prefix and availability over the LAN while discoverable. Pair only with a device you control or trust. Recent searches may contain sensitive queries. Saved searches, folder hints, transfer dates, paths and peer IP addresses are local preferences. Clear unwanted history in each tool.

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
- Stages 3 and 4 — Local v0.4.0 baseline, ZIP regression verification pending
- Stages 5 and 6 — Combined v0.6.0 candidate awaiting verification

The roadmap may evolve as development continues.

---

## Developer

Developed and maintained by
[Devender](https://github.com/Devender813).

---

**SmartVault — Your Files. Your Space. Your Control.**
