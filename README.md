# SmartVault

### Your Files. Your Space. Your Control.

![Version](https://img.shields.io/badge/version-v0.10.0-5B9CFF)
![Status](https://img.shields.io/badge/status-Pre--release-orange)
![Platform](https://img.shields.io/badge/platform-Android%20%7C%20Windows-blue)
![Flutter](https://img.shields.io/badge/Flutter-Dart-02569B)
![Development](https://img.shields.io/badge/Development-Active-success)

SmartVault is a modern, cross-platform file management and productivity application built with Flutter and Dart.

Designed for Android and Windows, SmartVault combines advanced file management, document creation, archive management, storage optimization, file conversion, intelligent search and wireless file sharing into one unified application.

Our vision is to make SmartVault an all-in-one productivity and file management solution while keeping users in control of their files.

**[Download SmartVault](https://github.com/Devender813/SmartVault/releases)** · **[Roadmap](ROADMAP.md)** · **[Changelog](CHANGELOG.md)** · **[Report an Issue](https://github.com/Devender813/SmartVault/issues)**

---

## 🚀 Latest Pre-release

# SmartVault v0.10.0
### The Power & Connectivity Update

**Release Date:** 19 December 2026

This update combines three major development milestones into a single public pre-release, following v0.7.0.

- Stage 8 — Universal File Conversion
- Stage 9 — Advanced Search
- Stage 10 — SmartVault Drop

SmartVault now brings file conversion, advanced file discovery and local wireless file sharing together within the existing SmartVault experience.

### What's New

- File Conversion Studio.
- Batch file conversion.
- Supported image and document conversion.
- Platform-dependent media conversion.
- Advanced global search.
- Combined search filters.
- Supported document content search.
- Saved searches.
- SmartVault Drop.
- Local wireless file sharing.
- Nearby device discovery.
- Transfer approval and verification.
- Transfer integrity checking.
- Local transfer history.

> SmartVault v0.10.0 is a pre-release. Some functionality remains subject to platform limitations, device compatibility and further testing.

**[Download SmartVault v0.10.0](https://github.com/Devender813/SmartVault/releases)**

---

# ✨ Features

## 📁 Advanced File Manager

- Browse files and folders.
- Access Android shared internal storage.
- Browse Windows drives and directories.
- Navigate through nested folders.
- Folder breadcrumbs.
- Create new folders.
- Open files using compatible applications.
- Rename files and folders.
- Copy and move files.
- Delete files and folders.
- View file and folder information.
- Multiple file and folder selection.
- Bulk file operations.
- Destination folder selection.
- Favorites and pinned locations.
- Folder tabs.
- File previews where supported.
- List and grid layouts.
- Sorting preferences.
- Recoverable Workspace Trash for supported locations.
- Dual-pane workspace on supported Windows layouts.
- Windows Explorer drag-and-drop support.

---

## ⚡ Operation Manager

A centralized operation management system for monitoring and controlling supported file operations.

### Operation Tracking

- Centralized operation queue.
- Dedicated Operation Center.
- Live operation progress.
- Byte-based progress where supported.
- Item-based progress tracking.
- Real-time transfer speed.
- Estimated remaining time.
- Operation duration tracking.
- Active operation indicators.
- Queued operation indicators.
- Detailed operation results.

### Operation Controls

- Pause supported operations.
- Resume supported operations.
- Cancel queued operations.
- Cancel supported active operations.
- Retry eligible failed operations.
- Partial completion reporting.
- Failed operation reporting.

### Conflict Resolution

- Detect existing destination files.
- Skip conflicting items.
- Keep both files with unique names.
- Replace existing items where supported.
- Apply conflict policies to remaining items.
- Confirmation dialogs for destructive actions.

### History and Recovery

- Persistent operation history.
- Detailed operation inspection.
- Retry attempt tracking.
- Retry resolution tracking.
- Interrupted operation detection.
- Persistent recovery journal.
- Startup recovery reconciliation.
- Recovery information inspection.
- Protected operation history.
- File transfer verification.
- Conservative recovery safeguards.

Recovery inspection is currently read-only. Automatic recovery and temporary import cleanup remain limited to protect user files.

---

## 🗜️ Archive Manager

Manage supported archives directly within SmartVault.

- Create ZIP archives.
- Extract ZIP archives.
- Browse archive contents.
- Search inside archives.
- Extract selected files.
- Multiple archive processing.
- Compression level selection.
- Optional password protection where supported.
- Destination folder selection.
- File conflict handling.
- Archive operation progress.
- Operation history integration.

### Archive Format Support

| Format | Status |
|---|---|
| ZIP | Supported |
| RAR | Planned |
| 7Z | Planned |
| TAR | Planned |
| TAR.GZ | Planned |
| GZIP | Planned |
| BZIP2 | Planned |

Additional archive formats are planned for future development.

---

## 📄 Document Studio

An integrated workspace for reading, creating and exporting supported documents.

### Document Reading

- PDF viewing.
- TXT file reading.
- DOCX document reading.
- PPTX presentation reading.
- Supported document previews.
- Local document access.

### Document Creation

- PDF creation.
- Supported image-to-PDF workflows.
- Supported text-to-PDF workflows.
- Editable DOCX document creation.
- Editable PPTX presentation creation.
- UTF-8 text notes.
- Local document saving.
- Document export where supported.

Document Studio supports selected document structures and formatting. Advanced Microsoft Office compatibility and complex document layouts remain limited.

**[View Document Studio Features and Limitations](FEATURES.md#3-document-studio)**

---

## 🔍 Duplicate Finder

Identify duplicate files and review unnecessary copies before removing them.

- Duplicate file detection.
- File size comparison.
- SHA-256 hash verification.
- Streamed file hashing.
- Duplicate grouping.
- Retained copy selection.
- Favorite file protection.
- Manual duplicate selection.
- Optional similar-photo comparison.
- Cleanup review.
- Operation Manager integration.

Similar-photo comparisons are currently review-only.

SmartVault allows users to inspect duplicate groups before confirming supported cleanup actions.

---

## 📊 Storage Analyzer

Understand how your storage is being used.

- Storage capacity overview.
- Used and available storage information.
- Category-wise storage breakdown.
- Large file detection.
- Large folder detection.
- File age analysis.
- Download folder analysis.
- Installer detection.
- Old archive detection.
- Empty folder detection.
- Saved scan summaries.
- Shared scanning results with Duplicate Finder.

Storage Analyzer distinguishes reported storage capacity from files that SmartVault can actually access and scan.

---

## 🧹 Smart Cleanup

Review potential cleanup opportunities without automatically deleting personal files.

- Large file recommendations.
- Old download detection.
- Duplicate file review.
- Unused installer review.
- Old archive review.
- Empty folder identification.
- Eligible temporary ZIP preview cleanup.
- Manual cleanup selection.
- Confirmation before removal.
- Operation Manager integration.

Storage scans are read-only. Cleanup requires user confirmation.

---

## 🔄 File Conversion Studio

**Introduced in v0.10.0**

Convert supported files directly within SmartVault.

### Conversion Features

- Individual file conversion.
- Batch file conversion.
- Supported image format conversion.
- Selected document exports.
- PCM WAV audio processing.
- Compatible Android media track copying.
- Destination folder selection.
- Available output format selection.
- Local file processing.
- Platform-specific conversion support.

### Platform Support

| Conversion Feature | Android | Windows |
|---|---|---|
| Supported still images | Supported | Supported |
| Selected document exports | Supported | Supported |
| PCM WAV processing | Supported | Supported |
| Compatible media track copying | Platform-dependent | Backend-dependent |
| Additional audio and video formats | Limited | External FFmpeg required |

### Windows Media Conversion

Additional media conversion formats require a trusted, separately installed copy of:

- FFmpeg
- ffprobe

SmartVault does not bundle media executables.

Available conversion formats depend on the input file, platform and installed conversion backend.

**[View File Conversion Guide](FEATURES.md#4-file-conversion-studio)**

**[View Third-Party Notices](THIRD_PARTY_NOTICES.md)**

---

## 🔎 Advanced Search

**Introduced in v0.10.0**

Find files across accessible storage using advanced search filters.

### Search Capabilities

- Global file search.
- Folder-specific search.
- Filename search.
- File extension search.
- File category filters.
- File size filters.
- Modification date filters.
- Supported document content search.
- Multiple combined filters.
- Recent searches.
- Saved searches.
- Search result view preferences.
- Multiple result selection.
- Operation Manager integration.

### Access Advanced Search

- Open Advanced Search from Home.
- Use the Workspace search icon.
- Press `Ctrl + K` on Windows.

Search currently uses fresh scans and limited folder hints. Persistent background indexing is planned for future improvements.

Large searches may take additional time depending on storage size, device performance and available permissions.

---

## 📡 SmartVault Drop

**Introduced in v0.10.0**

SmartVault Drop introduces local wireless file sharing between compatible SmartVault devices.

Share files over a supported local network without requiring cloud storage.

### Features

- Nearby device discovery.
- Local network file sharing.
- Manual IP connection.
- Multiple file transfers.
- Folder streaming.
- Transfer approval.
- Transfer verification.
- TLS-protected transfer sessions.
- File integrity checking.
- Transfer cancellation.
- Destination folder selection.
- Local transfer history.
- User-controlled discoverability.

### How to Use SmartVault Drop

#### Step 1 — Connect Your Devices

- Install the updated SmartVault build on both devices.
- Connect both devices to the same trusted local network.
- Open SmartVault Drop.

#### Step 2 — Select Files

On the sending device:

1. Select **Select files**.
2. Choose the files you want to transfer.
3. Select **Share nearby**.

#### Step 3 — Discover the Sender

On the receiving device:

1. Select **Find devices**.
2. Choose the sending device.
3. Select a receiving folder.

#### Step 4 — Verify and Accept

- Compare both verification lines displayed on the devices.
- Confirm only when both lines match.
- Review the incoming file list.
- Accept the transfer.

#### Step 5 — Complete the Transfer

Keep both devices awake until the transfer finishes. Verify that the received files open correctly.

### Network Requirements

- Compatible private IPv4 network.
- TCP port 42681.
- UDP port 42681.
- Required local network permissions.
- Appropriate storage permissions.

Windows Firewall may require permission to allow SmartVault on private networks.

Android may request local network and storage access. Notifications are optional.

Device discovery, transfer directions and network compatibility may vary across devices and remain subject to further verification during the pre-release period.

**[SmartVault Drop Setup Guide](DROP-UPDATE.md)**

**[Network and Verification Guide](RELEASE-0.10.0.md)**

---

## 🏠 Dashboard and Quick Access

- Dedicated SmartVault dashboard.
- Quick Access shortcuts.
- Recent files.
- Storage overview.
- Storage categories.
- File importing.
- Access to integrated productivity tools.
- Live Operation Center preview.
- Active operation indicators.
- Queued operation indicators.
- Recovery warning indicators.
- Automatic refresh after supported operations.
- Manual dashboard refresh.

---

## 📥 File Importing

- Import files into SmartVault.
- Multiple file importing.
- Managed import preparation.
- Centralized import execution.
- Import progress tracking.
- Import conflict resolution.
- Import cancellation.
- Temporary source validation.
- Recovery journal integration.
- Managed staging directory handling.

Automatic cleanup of submitted import staging files remains disabled to protect user data.

---

## 🎨 User Interface

SmartVault features a premium dark interface designed for consistency across desktop and mobile devices.

- Dark charcoal and navy appearance.
- Soft blue accent styling.
- Frosted glass-inspired surfaces.
- Responsive layouts.
- Modern file cards.
- Interactive operation cards.
- Smooth transitions.
- Reduced-motion support.
- Progress indicators.
- Empty states.
- Confirmation dialogs.
- Consistent navigation.
- Platform-adaptive controls.

Additional personalization and customization options are planned for future releases.

---

# 📱 Android

SmartVault provides native-style shared storage management on Android.

- Shared internal storage browsing.
- Storage permission management.
- Nested directory navigation.
- Folder breadcrumbs.
- List and grid layouts.
- Multiple file selection.
- Bulk file operations.
- Internal storage destination selection.
- File search and sorting.
- File properties.
- Storage analysis.
- Android Storage Access Framework integration.
- Operation Manager integration.
- Automatic file list refresh.

### Android Storage Access

SmartVault uses Android's All files access permission for broad shared-storage file management.

Android system restrictions continue to apply to certain protected directories, other applications' private data and protected system locations.

SmartVault does not claim unrestricted access to Android's protected storage.

---

# 🖥️ Windows

SmartVault provides a desktop file management experience for Windows.

- Windows filesystem browsing.
- Drive and directory navigation.
- Multiple file and folder selection.
- Dual-pane Workspace support.
- Folder tabs.
- Favorites and shortcuts.
- Windows Explorer drag-and-drop.
- Bulk copy, move and delete.
- Folder destination selection.
- File properties.
- Integrated Operation Manager.
- Automatic file list refresh.

### Keyboard Shortcuts

| Shortcut | Function |
|---|---|
| Ctrl + Click | Select multiple items |
| Shift + Click | Select a range of items |
| Ctrl + A | Select all items |
| Ctrl + K | Open Advanced Search |

---

# 🌐 Supported Platforms

| Platform | Status |
|---|---|
| Android | Supported |
| Windows | Supported |
| Linux | Not currently supported |
| macOS | Not currently supported |
| iOS | Not currently supported |

---

# 📦 Downloads and Installation

Download SmartVault from the official GitHub Releases page.

## [Download SmartVault](https://github.com/Devender813/SmartVault/releases)

Locate **v0.10.0** under Pre-releases and expand the Assets section.

### Android Installation

1. Download the Android APK.
2. Allow installation from the relevant source if required.
3. Install SmartVault.
4. Grant the required storage permissions.
5. Start managing your files.

### Windows Installation

1. Download the Windows release package.
2. Extract the complete package.
3. Open `smartvault.exe`.
4. Keep all accompanying application files together.
5. Start managing your files.

---

# 🗺️ Development Roadmap

## Completed Public Releases

| Version | Update | Status |
|---|---|---|
| v0.1.0 | Initial Prototype | ✅ Released |
| v0.1.5 | Stability Update | ✅ Released |
| v0.2.0 | Operation Manager | ✅ Released |
| v0.2.5 | Complete UI Overhaul | ✅ Released |
| v0.6.0 | Advanced File Management, Archives and Storage Tools | ✅ Released |
| v0.7.0 | Document Studio | ✅ Released |
| v0.10.0 | Power & Connectivity Update | 🚀 Pre-release |

---

## Stage 1 — Foundation and Stabilization

- [x] Flutter project initialization.
- [x] Android and Windows configuration.
- [x] Project architecture.
- [x] Responsive navigation.
- [x] Basic file management.
- [x] Android shared storage integration.
- [x] Storage permissions.
- [x] Automated build pipelines.
- [x] Initial public release.
- [x] Cross-platform stabilization.

## Stage 2 — Operation Manager

- [x] Centralized operation architecture.
- [x] Operation queue.
- [x] Operation Center.
- [x] Progress tracking.
- [x] Supported pause and resume.
- [x] Operation cancellation.
- [x] Conflict resolution.
- [x] Operation history.
- [x] Recovery journal.
- [x] Multi-selection and bulk operations.

## Stage 2.5 — Complete UI Overhaul

- [x] Redesigned dashboard.
- [x] Premium dark interface.
- [x] Blue accent styling.
- [x] Responsive desktop layouts.
- [x] Responsive mobile layouts.
- [x] Improved navigation.
- [x] Refined visual experience.

## Stage 3 — Advanced File Manager

- [x] Advanced Workspace.
- [x] Folder tabs.
- [x] Favorites.
- [x] Sorting preferences.
- [x] File previews.
- [x] Recoverable Workspace Trash.
- [x] Windows dual-pane layouts.
- [x] Windows drag-and-drop support.

## Stage 4 — Archive Manager

- [x] ZIP creation.
- [x] ZIP extraction.
- [x] Archive browsing.
- [x] Selected file extraction.
- [x] Compression level selection.
- [x] Archive operation tracking.
- [ ] Additional archive format support.

## Stage 5 — Duplicate Finder

- [x] Duplicate file detection.
- [x] SHA-256 file comparison.
- [x] Duplicate grouping.
- [x] Manual duplicate review.
- [x] Similar-photo review.
- [x] Cleanup confirmation.

## Stage 6 — Storage Analyzer and Smart Cleanup

- [x] Storage analysis.
- [x] Category breakdown.
- [x] Large file detection.
- [x] Empty folder detection.
- [x] Old file recommendations.
- [x] Storage cleanup review.
- [x] Scan history.

## Stage 7 — Document Studio

- [x] Supported document viewing.
- [x] PDF creation.
- [x] DOCX creation.
- [x] PPTX creation.
- [x] Text notes.
- [x] Supported document exports.
- [ ] Advanced PDF editing and processing enhancements.
- [ ] Extended Office compatibility.

## Stage 8 — Universal File Conversion

**Included in v0.10.0 Pre-release**

- [x] File Conversion Studio.
- [x] Supported image conversion.
- [x] Selected document exports.
- [x] Batch conversion.
- [x] Supported audio processing.
- [x] Platform-specific media conversion.
- [ ] Extended media format compatibility.

## Stage 9 — Advanced Search

**Included in v0.10.0 Pre-release**

- [x] Global search.
- [x] Folder-specific search.
- [x] Advanced filters.
- [x] Supported content search.
- [x] Saved searches.
- [x] Search history.
- [x] Multiple result selection.
- [ ] Persistent background indexing.

## Stage 10 — SmartVault Drop

**Included in v0.10.0 Pre-release**

- [x] Local wireless file sharing implementation.
- [x] Nearby device discovery.
- [x] Manual connection support.
- [x] Transfer approval.
- [x] Transfer verification.
- [x] File integrity checking.
- [x] Transfer cancellation.
- [x] Transfer history.
- [ ] Extended cross-device compatibility verification.
- [ ] Additional connectivity and reliability improvements.

---

# 🔮 Upcoming Features

## Stage 11 — App Manager and Advanced Uninstaller

**Target Version: v0.11.0**

### Windows

- [ ] Installed application management.
- [ ] Third-party software detection.
- [ ] EXE and MSI application support.
- [ ] Supported Microsoft Store application management.
- [ ] Application size and publisher information.
- [ ] Standard software uninstallation.
- [ ] Batch uninstallation.
- [ ] Leftover file detection.
- [ ] Broken uninstall entry detection.
- [ ] Application storage analysis.
- [ ] Protected system component safeguards.
- [ ] Uninstallation history.

### Android

- [ ] Supported installed application management.
- [ ] Application information.
- [ ] Application storage details.
- [ ] System-confirmed application uninstallation.

---

## Stage 12 — Privacy and Security

**Target Version: v0.12.0**

- [ ] Secure folders.
- [ ] Application lock.
- [ ] PIN protection.
- [ ] Biometric authentication.
- [ ] Private file storage.
- [ ] File encryption.
- [ ] Secure backup and restoration.
- [ ] Privacy controls.
- [ ] Improved recovery tools.

---

## Stage 13 — Customization and Performance

**Target Version: v0.13.0**

### Appearance

- [ ] Light mode.
- [ ] Dark mode enhancements.
- [ ] AMOLED black mode.
- [ ] System theme synchronization.
- [ ] Custom accent colors.
- [ ] Adjustable transparency and blur.
- [ ] Custom backgrounds.
- [ ] Theme presets.
- [ ] Live customization previews.

### Functional Dashboard

- [ ] Interactive dashboard widgets.
- [ ] Drag-and-drop widget rearrangement.
- [ ] Resizable dashboard widgets.
- [ ] Custom Quick Access shortcuts.
- [ ] Personalized dashboard layouts.
- [ ] Multiple dashboard presets.
- [ ] Direct access to productivity tools.
- [ ] Active transfer monitoring.
- [ ] Interactive storage visualization.
- [ ] User-controlled recommendations.

### File Explorer Personalization

- [ ] Custom folder colors.
- [ ] Custom folder icons.
- [ ] Adjustable icon sizes.
- [ ] Adjustable text sizes.
- [ ] Customizable sidebar.
- [ ] Individual folder preferences.
- [ ] Theme import and export.

### Performance

- [ ] Large directory optimization.
- [ ] Memory optimization.
- [ ] Cache management.
- [ ] Adjustable animation preferences.
- [ ] Low-power mode.
- [ ] Accessibility improvements.
- [ ] Improved cross-platform consistency.

---

## Stage 14 — SmartVault AI

**Target Version: v0.14.0**

An optional AI-assisted experience designed to simplify file management and productivity.

### AI Integration

- [ ] Direct ChatGPT account connection where supported.
- [ ] Google Gemini integration feasibility testing.
- [ ] AI provider selection.
- [ ] Account connection and disconnection.
- [ ] Simplified authentication without manual API key entry where supported.
- [ ] Offline AI feasibility evaluation.

### AI File Management

- [ ] Natural-language file search.
- [ ] Intelligent file organization.
- [ ] AI-assisted file renaming.
- [ ] Storage recommendations.
- [ ] File categorization.
- [ ] Intelligent cleanup suggestions.

### AI Document Studio

- [ ] Document summarization.
- [ ] Document-based questions and answers.
- [ ] AI-assisted document creation.
- [ ] Presentation generation.
- [ ] Document translation.
- [ ] Study notes generation.
- [ ] Writing assistance.

### AI Privacy

- [ ] Optional AI functionality.
- [ ] Explicit permission before sharing file contents.
- [ ] Secure account authentication.
- [ ] Confirmation before destructive operations.
- [ ] User-controlled AI history.

AI integrations are planned features and depend on provider availability, authorization requirements, usage limits and technical feasibility.

---

## Final Stage — Production Release

**Target Version: v1.0.0**

- [ ] Complete regression testing.
- [ ] Security review.
- [ ] Performance optimization.
- [ ] File safety verification.
- [ ] Cross-platform compatibility testing.
- [ ] Bug fixes.
- [ ] Improved onboarding.
- [ ] Complete application documentation.
- [ ] Android production preparation.
- [ ] Windows installer.
- [ ] Application signing.
- [ ] Production release.

### 🎯 Target Launch — January 2027

Release targets may change based on testing, reliability and development progress.

**[View the Complete Development Roadmap](ROADMAP.md)**

---

# 🛠️ Technology Stack

| Technology | Purpose |
|---|---|
| Flutter | Cross-platform application development |
| Dart | Application programming language |
| Kotlin | Android native integration |
| C++ | Windows native integration |
| Material Design | User interface components |
| Android Storage APIs | Shared storage management |
| Storage Access Framework | User-controlled document access |
| SharedPreferences | Local preference storage |
| PDFium | PDF rendering |
| FFmpeg | Optional external media processing |
| SHA-256 | File integrity and duplicate verification |
| TLS | Protected local transfer sessions |
| GitHub | Source code management |
| GitHub Actions | Automated testing and builds |

---

# 🏗️ Project Architecture

SmartVault uses a modular architecture designed for maintainability, scalability and cross-platform development.

Major application modules include:

- Dashboard
- Workspace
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
- Archive Manager
- Duplicate Finder
- Storage Analyzer
- Smart Cleanup
- Document Studio
- File Conversion Studio
- Advanced Search
- SmartVault Drop

---

# 💻 Build from Source

## Requirements

- Flutter 3.50 or newer.
- Dart 3.14 or newer.
- Git.
- Android SDK for Android builds.
- Visual Studio with Desktop development with C++ for Windows builds.
- Complete `assets/studio/` directory.
- Access to required native PDFium artifacts during builds.

## Clone the Repository

```bash
git clone https://github.com/Devender813/SmartVault.git
cd SmartVault
```

## Install Dependencies

```bash
flutter pub get
```

## Analyze and Test

```bash
flutter analyze
flutter test
```

## Build Android APK

```bash
flutter build apk --release
```

## Build Windows Application

```bash
flutter build windows --release
```

---

# ⚙️ Automated Builds

SmartVault uses GitHub Actions for automated development verification.

The workflows include:

- Dart formatting.
- Flutter static analysis.
- Automated Flutter tests.
- Android release APK compilation.
- Windows release compilation.

**[View GitHub Actions](https://github.com/Devender813/SmartVault/actions)**

---

# 🛡️ File Safety

SmartVault prioritizes file safety during file management operations.

Current safeguards include:

- File path validation.
- Destination conflict detection.
- Transfer verification.
- Temporary workspace management.
- Protected recovery information.
- Interrupted operation detection.
- Conservative retry eligibility.
- Destructive operation confirmations.
- Duplicate file verification.
- User-controlled cleanup operations.

### Important Information

- SmartVault is still under active development.
- Users should maintain backups of important files.
- Workspace Trash keeps files beside their original location and continues to occupy storage space.
- Moving or deleting a parent directory may prevent recovery of associated Trash items.
- Classic permanent deletion bypasses Trash.
- Automatic cleanup of submitted import staging files remains disabled.
- Some interrupted operations may require manual inspection.
- Users should verify converted and transferred files before deleting originals.

---

# 🔒 Privacy

SmartVault aims to keep users in control of their files and personal information.

- Core file management operations are performed locally.
- Storage analysis and duplicate scanning operate locally.
- Document processing supports local workflows.
- File conversion does not require cloud processing.
- SmartVault Drop uses local network communication.
- Storage access is used for file management functionality.
- Users control supported file sharing and cleanup operations.

### SmartVault Drop Privacy

While discoverable, SmartVault Drop advertises a temporary device alias, platform, transfer role, public certificate fingerprint prefix and availability over the local network.

Pair only with devices you control or trust.

### Local History

Recent searches, saved searches, folder hints, transfer dates, file paths and peer IP addresses may be stored locally.

Users can clear unwanted history through the relevant tools.

Future AI features will remain optional and will require appropriate user authorization before sharing file contents with external providers.

---

# 📚 Documentation

| Document | Description |
|---|---|
| [README.md](README.md) | Project overview |
| [ROADMAP.md](ROADMAP.md) | Development roadmap |
| [CHANGELOG.md](CHANGELOG.md) | Version history |
| [FEATURES.md](FEATURES.md) | Feature documentation and limitations |
| [DROP-UPDATE.md](DROP-UPDATE.md) | SmartVault Drop setup |
| [RELEASE-0.10.0.md](RELEASE-0.10.0.md) | Release verification and technical details |
| [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) | Third-party software notices |

---

# 🐛 Feedback and Bug Reports

Found a bug or have a feature suggestion?

**[Open a GitHub Issue](https://github.com/Devender813/SmartVault/issues)**

Please include:

- Application version.
- Operating system.
- Device information.
- Description of the issue.
- Steps to reproduce.
- Expected behavior.
- Actual behavior.
- Screenshots or relevant logs, if available.

For SmartVault Drop issues, include the sending and receiving platforms, transfer direction and the step where the problem occurred.

Avoid including private files, sensitive paths, IP addresses or verification details in public bug reports.

---

# 📈 Development Status

| Milestone | Status |
|---|---|
| Foundation and Stabilization | ✅ Completed |
| Operation Manager | ✅ Completed |
| Complete UI Overhaul | ✅ Completed |
| Advanced File Manager | ✅ Released |
| Archive Manager | ✅ ZIP support released |
| Duplicate Finder | ✅ Released |
| Storage Analyzer | ✅ Released |
| Document Studio | ✅ Released |
| Universal File Conversion | 🚀 Pre-release |
| Advanced Search | 🚀 Pre-release |
| SmartVault Drop | 🚀 Pre-release |
| App Manager and Uninstaller | ⏳ Planned |
| Privacy and Security | ⏳ Planned |
| Customization and Performance | ⏳ Planned |
| SmartVault AI | ⏳ Planned |
| Production Release | 🎯 January 2027 target |

---

# 👨‍💻 Developer

**Devender**

GitHub: [@Devender813](https://github.com/Devender813)

SmartVault is an independently developed project built with the goal of creating a powerful, polished and accessible file management and productivity experience.

---

## ⭐ Support SmartVault

If you find SmartVault useful, consider starring the repository, reporting bugs or sharing your feedback.

Your support helps improve SmartVault.

---

# SmartVault

### Your Files. Your Space. Your Control.

**Android & Windows | Coming January 2027**
