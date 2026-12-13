# SmartVault

### Your Files. Your Space. Your Control.

![Version](https://img.shields.io/badge/version-0.6.0-5B9CFF)
![Platform](https://img.shields.io/badge/platform-Android%20%7C%20Windows-blue)
![Flutter](https://img.shields.io/badge/Flutter-Dart-02569B)
![Status](https://img.shields.io/badge/status-Active%20Development-success)
![Release](https://img.shields.io/badge/release-Pre--release-orange)

SmartVault is a modern, cross-platform file management and productivity application built with Flutter and Dart.

Designed for Android and Windows, SmartVault combines advanced file management, archive management, intelligent storage optimization and a premium Liquid Glass interface into one unified application.

Our vision is to create an all-in-one file management and productivity ecosystem that gives users complete control over their digital space.

---

## Latest Release

### SmartVault v0.6.0 — Advanced File & Storage Management Update

SmartVault v0.6.0 represents a major milestone in development, combining four development stages into a single release following v0.2.5.

This update introduces:

- Advanced File Manager.
- Integrated ZIP Archive Manager.
- Duplicate Finder.
- Similar Photo Comparison.
- Storage Analyzer.
- Smart Cleanup.
- Advanced navigation and organization.
- Recoverable Trash for supported locations.
- Continued Liquid Glass UI integration.

[Download SmartVault v0.6.0](https://github.com/Devender813/SmartVault/releases/tag/v0.6.0)

SmartVault remains under active development as we work toward the official v1.0.0 release.

---

## Features

### Advanced File Manager

Browse, organize and manage files through a powerful cross-platform file management experience.

- Browse files and folders.
- Access Android internal storage.
- Browse Windows drives and directories.
- Navigate through nested folders.
- Create new folders.
- Open files using compatible applications.
- Copy, move, rename and delete files.
- Select multiple files and folders.
- Perform bulk file operations.
- Folder breadcrumbs.
- Multiple explorer tabs.
- Favorites and bookmarks.
- List and grid views.
- File sorting and filtering.
- File and folder properties.
- Supported file previews.
- Folder-specific view preferences.
- Integrated destination selection.
- Recoverable Trash for supported writable local folders.

### Windows File Manager

A desktop-oriented file management experience designed for productivity.

- Windows filesystem browsing.
- Multiple folder tabs.
- Dual-pane browsing on supported wide layouts.
- Independent folder navigation.
- Windows Explorer drag-and-drop support.
- Ctrl + Click multi-selection.
- Shift + Click range selection.
- Ctrl + A selection.
- Bulk file operations.
- File properties.
- Integrated Operation Manager.
- Automatic file list refresh.

### Android File Manager

A responsive, native-style mobile file management experience.

- Internal storage browsing.
- All-files access permission handling.
- Folder navigation and breadcrumbs.
- List and grid layouts.
- Multiple folder locations.
- File and folder multi-selection.
- Bulk file operations.
- Internal storage destination selection.
- Search and sorting.
- File properties.
- Android Storage Access Framework support.
- Integrated Operation Manager.

Android system restrictions and document provider capabilities may limit access to certain directories and operations.

---

## Archive Manager

Create, browse and extract ZIP archives directly inside SmartVault.

### Archive Creation

- Create ZIP archives.
- Compress selected files and folders.
- Preserve supported directory structures.
- Adjustable compression levels.
- Optional password protection.
- Custom archive names.
- Output destination selection.
- Conflict resolution.

### Archive Extraction

- Extract ZIP archives.
- Extract selected archive entries.
- Batch archive extraction.
- Select extraction destinations.
- Browse nested archive directories.
- Search archive contents.
- Integrated operation progress.
- Operation history.

### Supported Archive Formats

| Format | Browse | Extract | Create |
|--------|--------|---------|--------|
| ZIP | Supported | Supported | Supported |
| RAR | Planned | Planned | Not planned |
| 7Z | Planned | Planned | Planned |
| TAR | Planned | Planned | Planned |
| TAR.GZ | Planned | Planned | Planned |
| GZIP | Planned | Planned | Planned |
| BZIP2 | Planned | Planned | Planned |

ZIP is currently the supported archive format on Android and Windows.

Additional archive formats may be introduced in future updates, depending on platform compatibility and available libraries.

---

## Duplicate Finder

Find redundant files and review potential storage savings.

### Exact Duplicate Detection

- Content-based duplicate detection.
- File size grouping.
- Streamed SHA-256 hashing.
- Verified duplicate groups.
- File name and path comparison.
- Recoverable storage estimation.
- Duplicate group inspection.
- Smart selection of redundant copies.
- Retained-copy protection.
- Favorites protection.

Duplicate detection is based on verified file content rather than filenames alone.

### Similar Photo Comparison

- Optional visual image comparison.
- Identification of potentially similar photographs.
- Manual image review.

Similar images are not treated as verified exact duplicates.

Automatic cleanup is not available for similar-photo comparison results.

### Duplicate Cleanup

- Review duplicate groups.
- Select redundant copies.
- Preserve a retained copy.
- Confirm cleanup operations.
- Recoverable deletion where supported.
- Operation Manager integration.
- Cleanup result reporting.

All cleanup operations require user authorization.

---

## Storage Analyzer

Understand what is occupying your storage.

- Storage capacity overview.
- Used and available storage information.
- Scanned file size totals.
- File category breakdown.
- Largest files.
- Largest folders.
- Storage usage analysis.
- Shared storage scanning engine.
- Persistent scan summaries.
- Scan history containing up to 30 saved summaries.
- Storage cleanup recommendations.

### Storage Categories

- Images.
- Videos.
- Audio.
- Documents.
- Archives.
- Other files.

Storage Analyzer distinguishes device-reported storage usage from accessible scanned-file totals.

Operating system restrictions may prevent SmartVault from accounting for every file occupying device storage.

---

## Smart Cleanup

Discover potentially unnecessary files and safely organize your storage.

### Cleanup Tools

- Verified duplicate file detection.
- Large file detection.
- Old file detection.
- Download cleanup recommendations.
- Installer detection.
- Old archive detection.
- Empty folder detection.
- Eligible closed ZIP preview cleanup.

### Cleanup Experience

- Review cleanup recommendations.
- Inspect individual files.
- Select unwanted items.
- Review potential storage savings.
- Confirm cleanup operations.
- Track operation progress.
- View operation results.

Old-file recommendations are based on available modification dates and do not necessarily indicate when a file was last used.

SmartVault treats cleanup recommendations as suggestions rather than automatically classifying personal files as unnecessary.

---

## Operation Manager

A centralized operation management system for supported file and storage operations.

- Centralized operation queue.
- Dedicated Operation Center.
- Live operation progress.
- Byte-based progress where supported.
- Item-based progress tracking.
- Real-time transfer speed.
- Estimated remaining transfer time.
- Operation duration tracking.
- Pause and resume supported transfers.
- Cancel queued and supported active operations.
- Background operation tracking within the application.
- Operation status indicators.
- Detailed operation results.
- Partial completion reporting.
- Failed operation reporting.
- Archive operation integration.
- Storage scan and cleanup integration.

Operation controls depend on the capabilities of the underlying filesystem, storage provider and operation type.

---

## Conflict Resolution

SmartVault provides controlled handling of conflicting destination files.

- Existing destination file detection.
- Skip conflicting items.
- Keep both files using unique names.
- Replace existing items where supported.
- Apply selected conflict policies to remaining conflicts.
- Backend-specific conflict handling.
- Confirmation dialogs for destructive actions.

---

## Operation History & Recovery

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

Recovery inspection currently remains read-only.

Automatic recovery and temporary import cleanup remain limited to protect user files.

---

## Trash & File Restoration

SmartVault Workspace includes recoverable Trash functionality for supported writable local folders.

- Recoverable file deletion.
- Trash inspection.
- Restore supported items.
- Permanent deletion with confirmation.

### Important

SmartVault Trash uses storage locations beside the original files rather than guaranteeing integration with the operating system's native Recycle Bin.

Files moved to Trash continue to occupy disk space.

Moving or deleting their parent directories may affect recovery.

Classic permanent deletion bypasses Trash and cannot be undone.

---

## File Importing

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

Automatic cleanup of submitted import staging files remains disabled as a conservative file safety measure.

---

## Search & Organization

- Search files and folders.
- Search archive contents.
- Sort files by name.
- Sort files by size.
- Sort files by modification date.
- Folder-first sorting.
- File-type organization.
- Favorites and bookmarks.
- Multiple folder locations.
- Advanced file selection.

More advanced indexed searching and supported content search are planned for future releases.

---

## Liquid Glass User Interface

SmartVault features a premium Apple-inspired design introduced in v0.2.5.

### Design Highlights

- Dark charcoal and navy color palette.
- Soft blue accents.
- Subtle frosted glass surfaces.
- Refined gradients.
- Rounded interface components.
- Responsive desktop and mobile layouts.
- Modern file and folder cards.
- Interactive operation cards.
- Smooth animations and transitions.
- Animated progress indicators.
- Reduced-motion accessibility support.
- Consistent confirmation dialogs.
- Premium navigation experience.

### Dashboard

- Quick Access shortcuts.
- Recent files.
- Storage overview.
- Android storage categories.
- Advanced storage tools.
- Live Operation Center preview.
- Active operation indicators.
- Queued operation indicators.
- Recovery warning indicators.
- Automatic refresh after operations finish.
- Manual dashboard refresh.

SmartVault aims to combine powerful functionality with a clean, intuitive and accessible user experience.

---

## Supported Platforms

| Platform | Status |
|----------|--------|
| Android | Supported |
| Windows | Supported |
| Linux | Not currently supported |
| macOS | Not currently supported |
| iOS | Not currently supported |

Feature availability may vary depending on operating system restrictions and storage provider capabilities.

---

## Downloads

Download SmartVault exclusively from the official GitHub Releases page.

[Download SmartVault](https://github.com/Devender813/SmartVault/releases)

### Android

1. Download the Android APK.
2. Allow installation from the relevant source if required.
3. Install SmartVault.
4. Grant the required storage permissions.
5. Start managing your files.

### Windows

1. Download the Windows release ZIP.
2. Extract the complete package.
3. Open `smartvault.exe`.
4. Keep all accompanying application files together.
5. Start managing your files.

A dedicated Windows installer is planned for the production release.

---

## Release History

| Version | Update |
|---------|--------|
| v0.1.0 | Initial Prototype |
| v0.1.5 | Foundation & Stabilization |
| v0.2.0 | Operation Manager Update |
| v0.2.5 | Liquid Glass UI Overhaul |
| **v0.6.0** | **Advanced File & Storage Management Update** |

Stages 3, 4, 5 and 6 were combined into the v0.6.0 public release. Versions v0.3.0, v0.4.0 and v0.5.0 were not published as separate public releases.

[View all releases](https://github.com/Devender813/SmartVault/releases)

[View complete changelog](CHANGELOG.md)

---

## Development Roadmap

### Stage 1 — Foundation & Stabilization

Status: Completed

- [x] Flutter project initialization.
- [x] Android configuration.
- [x] Windows configuration.
- [x] Project architecture.
- [x] Premium dark theme.
- [x] Responsive navigation.
- [x] Basic file management.
- [x] Android internal storage browsing.
- [x] Storage permission management.
- [x] File importing.
- [x] Dashboard.
- [x] GitHub repository.
- [x] Automated build workflow.
- [x] Cross-platform testing.

### Stage 2 — Operation Manager

Status: Released in v0.2.0

- [x] Centralized operation architecture.
- [x] Operation queue.
- [x] Dedicated Operation Center.
- [x] Live operation progress.
- [x] Transfer speed tracking.
- [x] Estimated remaining time.
- [x] Supported pause and resume controls.
- [x] Operation cancellation.
- [x] Cross-platform multi-selection.
- [x] Cross-platform bulk operations.
- [x] Improved Android destination selection.
- [x] Conflict resolution.
- [x] Persistent operation history.
- [x] Eligible failed-item retries.
- [x] Recovery journal.
- [x] Startup recovery reconciliation.
- [x] Read-only recovery inspection.
- [x] Managed file importing.
- [x] Operation safety safeguards.

### Stage 2.5 — Liquid Glass UI Overhaul

Status: Released in v0.2.5

- [x] Premium Apple-inspired design.
- [x] Dark charcoal and navy theme.
- [x] Soft blue accents.
- [x] Redesigned dashboard.
- [x] Improved Android interface.
- [x] Improved Windows interface.
- [x] Smooth animations.
- [x] Responsive layouts.
- [x] Reduced-motion support.
- [x] Consistent design system.

### Stage 3 — Advanced File Manager

Status: Released in v0.6.0

- [x] Multiple explorer tabs.
- [x] Favorites and bookmarks.
- [x] Advanced navigation.
- [x] List and grid preferences.
- [x] Improved file selection.
- [x] Supported file previews.
- [x] File properties.
- [x] Windows dual-pane browsing.
- [x] Windows Explorer drag-and-drop support.
- [x] Recoverable Trash for supported local folders.

### Stage 4 — Archive Manager

Status: ZIP implementation released in v0.6.0

- [x] ZIP creation.
- [x] ZIP extraction.
- [x] Archive browser.
- [x] Archive search.
- [x] Selective extraction.
- [x] Batch extraction.
- [x] Compression levels.
- [x] Optional ZIP password protection.
- [x] Operation Manager integration.
- [ ] RAR extraction.
- [ ] 7Z support.
- [ ] TAR support.
- [ ] TAR.GZ support.
- [ ] GZIP support.
- [ ] BZIP2 support.

Additional archive format support remains planned.

### Stage 5 — Duplicate Finder

Status: Released in v0.6.0

- [x] Content-based duplicate detection.
- [x] SHA-256 hash verification.
- [x] Duplicate file grouping.
- [x] Smart selection.
- [x] Retained-copy protection.
- [x] Favorites protection.
- [x] Potential storage savings estimation.
- [x] Optional similar-photo comparison.
- [x] User-controlled duplicate cleanup.

### Stage 6 — Storage Analyzer & Cleaner

Status: Released in v0.6.0

- [x] Storage capacity overview.
- [x] Storage usage analysis.
- [x] File category breakdown.
- [x] Largest file detection.
- [x] Largest folder detection.
- [x] Old file detection.
- [x] Download cleanup recommendations.
- [x] Installer detection.
- [x] Empty folder detection.
- [x] Old archive detection.
- [x] Smart Cleanup.
- [x] Scan history.
- [x] Operation Manager integration.

### Stage 7 — Document Studio

Target: v0.7.0

Status: Next development milestone

- [ ] Integrated PDF viewer.
- [ ] Images to PDF.
- [ ] Text to PDF.
- [ ] PDF creation.
- [ ] PDF merging.
- [ ] PDF splitting.
- [ ] PDF compression.
- [ ] PDF page organization.
- [ ] Page rotation and extraction.
- [ ] Supported PDF annotations.
- [ ] PDF password protection where supported.
- [ ] Basic Word document creation.
- [ ] Basic PowerPoint presentation creation.
- [ ] Plain text editor.
- [ ] Document export.
- [ ] Supported document editing.

Advanced Office document capabilities will depend on available cross-platform libraries.

### Stage 8 — File Conversion

Target: v0.8.0

- [ ] Image conversion.
- [ ] Audio conversion.
- [ ] Video conversion.
- [ ] Supported document conversion.
- [ ] Batch conversion.
- [ ] File compression tools.
- [ ] Conversion quality settings.
- [ ] Output destination selection.
- [ ] Conversion progress.
- [ ] Conversion history.

### Stage 9 — Smart Search

Target: v0.9.0

- [ ] Advanced filename search.
- [ ] Extension-based search.
- [ ] Size-based search.
- [ ] Date-based search.
- [ ] File-type filtering.
- [ ] Supported content search.
- [ ] Search suggestions.
- [ ] Search history.
- [ ] File indexing.
- [ ] Improved search performance.

### Stage 10 — SmartVault Drop

Target: v0.10.0

A planned wireless file-sharing experience for supported devices.

- [ ] Nearby device discovery.
- [ ] Android-to-Windows file transfer.
- [ ] Windows-to-Android file transfer.
- [ ] Supported same-platform transfers.
- [ ] Local Wi-Fi file sharing.
- [ ] File transfers without an internet connection where supported.
- [ ] Secure device pairing.
- [ ] Receiver approval.
- [ ] Multiple file transfers.
- [ ] Transfer progress.
- [ ] Transfer cancellation.
- [ ] Transfer integrity verification.
- [ ] Premium animated sharing interface.

### Stage 11 — Privacy & Security

Target: v0.11.0

- [ ] Secure file vault.
- [ ] Application lock.
- [ ] PIN protection.
- [ ] Biometric authentication.
- [ ] File encryption.
- [ ] Secure backup.
- [ ] File restoration.
- [ ] Privacy settings.
- [ ] Improved recovery tools.
- [ ] Security improvements.

### Stage 12 — Customization & Performance

Target: v0.12.0

- [ ] Additional themes.
- [ ] Custom accent colors.
- [ ] Improved animations.
- [ ] Responsive interface improvements.
- [ ] Large folder optimization.
- [ ] Memory optimization.
- [ ] Storage scan optimization.
- [ ] Accessibility improvements.
- [ ] Improved cross-platform consistency.
- [ ] Application customization.

### Stage 13 — Production Release

Target: v1.0.0

- [ ] Full regression testing.
- [ ] Security review.
- [ ] Performance testing.
- [ ] Bug fixes.
- [ ] Improved onboarding.
- [ ] Complete application documentation.
- [ ] Android release preparation.
- [ ] Google Play Store preparation.
- [ ] Windows installer.
- [ ] Application signing.
- [ ] Official website.
- [ ] Production release.

The roadmap may evolve depending on technical feasibility, user feedback and platform requirements.

---

## Development Progress

Seven of fourteen planned development milestones, including the intermediate UI overhaul, have reached public release.

| Milestone | Status |
|-----------|--------|
| Foundation | Completed |
| Operation Manager | Completed |
| Liquid Glass UI | Completed |
| Advanced File Manager | Released |
| Archive Manager | ZIP support released |
| Duplicate Finder | Released |
| Storage Analyzer & Cleaner | Released |
| Document Studio | Next |
| File Conversion | Planned |
| Smart Search | Planned |
| SmartVault Drop | Planned |
| Privacy & Security | Planned |
| Customization & Performance | Planned |
| Production Release | Planned |

Milestone counts represent roadmap progress rather than an estimate of remaining development effort. Additional archive format support remains outstanding.

---

## Technology Stack

| Technology | Purpose |
|------------|---------|
| Flutter | Cross-platform application framework |
| Dart | Application programming language |
| Kotlin | Android native integration |
| C++ | Windows application integration |
| Material Design | User interface foundation |
| Liquid Glass | Custom visual design system |
| SHA-256 | Duplicate content verification |
| ZIP | Archive management |
| GitHub | Source code management |
| GitHub Actions | Automated analysis, testing and builds |

---

## Project Architecture

SmartVault uses a modular architecture designed for maintainability, scalability and cross-platform development.

### Current Application Modules

- Dashboard.
- File Manager.
- Advanced File Workspace.
- Android Storage.
- Windows Storage.
- File Import Manager.
- Operation Manager.
- Operation Executors.
- File Transfer Engine.
- Operation Persistence.
- Operation Center.
- Recovery Journal.
- Favorites.
- Trash.
- Archive Manager.
- Duplicate Finder.
- Similar Photo Comparison.
- Storage Analyzer.
- Smart Cleanup.
- Scan History.
- Liquid Glass Design System.

### Future Modules

- Document Studio.
- File Conversion Engine.
- Smart Search Engine.
- SmartVault Drop.
- Secure Vault.
- Encryption and Backup.
- Advanced Customization.

---

## Build From Source

### Requirements

- Flutter SDK.
- Dart SDK.
- Git.
- Android SDK for Android builds.
- Visual Studio with Desktop development with C++ for Windows builds.

### Clone the Repository

    git clone https://github.com/Devender813/SmartVault.git
    cd SmartVault

### Install Dependencies

    flutter pub get

### Analyze Source Code

    flutter analyze

### Run Automated Tests

    flutter test

### Build Android APK

    flutter build apk --release

### Build Windows Application

    flutter build windows --release

---

## Automated Builds

SmartVault uses GitHub Actions for automated development verification and release builds.

The workflow includes:

- Dart formatting checks.
- Flutter static analysis.
- Automated tests.
- Android release APK compilation.
- Windows release compilation.

[View GitHub Actions](https://github.com/Devender813/SmartVault/actions)

---

## Development Workflow

SmartVault follows an incremental development and verification process.

1. Implement new features.
2. Preserve existing stable functionality.
3. Review source code changes.
4. Run automated analysis and tests.
5. Generate Android and Windows builds.
6. Perform manual platform testing.
7. Resolve identified issues.
8. Update documentation.
9. Publish verified releases.

Experimental changes are evaluated separately before integration into the public repository.

---

## File Safety

SmartVault is designed to prioritize data integrity during file operations.

### Current Safeguards

- File path validation.
- Destination conflict detection.
- Transfer verification.
- Temporary workspace management.
- Protected recovery information.
- Interrupted operation detection.
- Conservative retry eligibility.
- Destructive operation confirmations.
- Read-only storage scanning.
- Content-based duplicate verification.
- Retained-copy protection.
- User-controlled cleanup.
- Recoverable Trash for supported locations.

### Important Safety Information

- Maintain backups of important files.
- Review cleanup selections before confirming.
- Test unfamiliar operations using disposable files.
- Permanent deletion cannot be undone.
- Files moved to Trash continue to occupy storage.
- Some interrupted or partially completed operations may require manual inspection.
- Recovery inspection remains read-only.
- Automatic cleanup of submitted import staging files remains disabled.

SmartVault is actively developing toward a production-quality release. Users should exercise appropriate caution when managing important files.

---

## Privacy

SmartVault performs its core file management, archive management, duplicate detection and storage analysis operations locally on the device.

Storage permissions are required to access and manage supported storage locations.

Users remain in control of the permissions they grant and the file operations they authorize.

Avoid including sensitive file paths, private documents or personal information when submitting public bug reports.

---

## Known Limitations

- Archive management currently supports ZIP only.
- RAR, 7Z, TAR, TAR.GZ, GZIP and BZIP2 support remains planned.
- Android system restrictions may limit access to certain directories.
- Storage Access Framework providers may limit available operations.
- Recoverable Trash is limited to supported writable local locations.
- SmartVault Trash is not guaranteed to use the operating system's native Recycle Bin.
- Recovery inspection remains read-only.
- Pause and resume availability depends on the operation type.
- Similar-image detection is intended for manual comparison.
- Document Studio, File Conversion, SmartVault Drop and Secure Vault are not yet released.

See [FEATURES.md](FEATURES.md) for additional feature details and platform limitations.

---

## Feedback & Bug Reports

Found a bug or have an idea for a new feature?

Open an issue on GitHub.

[Report an Issue](https://github.com/Devender813/SmartVault/issues)

Please include:

- Application version.
- Operating system.
- Device information where relevant.
- Description of the issue.
- Steps to reproduce.
- Expected behavior.
- Actual behavior.
- Screenshots or relevant logs.

Do not include private files, credentials or sensitive personal information.

---

## Project Links

- [Source Code](https://github.com/Devender813/SmartVault)
- [Downloads](https://github.com/Devender813/SmartVault/releases)
- [Changelog](CHANGELOG.md)
- [Development Roadmap](ROADMAP.md)
- [Feature Documentation](FEATURES.md)
- [GitHub Actions](https://github.com/Devender813/SmartVault/actions)
- [Issues & Feedback](https://github.com/Devender813/SmartVault/issues)

---

## Development Status

- Current version: v0.6.0
- Current release: Advanced File & Storage Management Update
- Next update: v0.7.0 — Document Studio
- Target production version: v1.0.0
- Target launch window: January 2027
- Project status: Active Development

The production release target is subject to development progress, testing and security verification.

---

## Developer

Developed and maintained by **[Devender](https://github.com/Devender813)**.

SmartVault is an independent project built with a vision to simplify file management and digital productivity across multiple platforms.

If you like the project, consider starring the repository on GitHub.

---

### SmartVault

**Your Files. Your Space. Your Control.**

One application. Endless possibilities.
