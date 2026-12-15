# SmartVault

### Your Files. Your Space. Your Control.

![Version](https://img.shields.io/badge/version-0.7.0-5B9CFF)
![Platform](https://img.shields.io/badge/platform-Android%20%7C%20Windows-blue)
![Flutter](https://img.shields.io/badge/Flutter-Dart-02569B)
![Status](https://img.shields.io/badge/status-Active%20Development-success)

SmartVault is a modern, cross-platform file management application built with Flutter and Dart.

Designed for Android and Windows, SmartVault combines powerful file management, intelligent organization, archive management, storage optimization and document productivity into one unified application.

Our vision is to transform SmartVault into an all-in-one file management and productivity solution.

---

## Latest Release

### SmartVault v0.7.0 — Document Studio Update

**Create. Edit. Organize. All in one place.**

SmartVault introduces an integrated document workspace, building on the advanced file, ZIP archive and storage management tools released in v0.6.0.

[Download SmartVault v0.7.0](https://github.com/Devender813/SmartVault/releases/tag/v0.7.0)

Open **Document Studio** from Tools or Home. Use **Open** to read PDF, TXT, DOCX and PPTX files, or use **New document** inside Workspace to start in a specific folder.

Document Studio creates local PDFs, editable Office packages and UTF-8 notes.

Review [format limits and safeguards](FEATURES.md#3-document-studio) before using personal documents.

### Build Requirements

- Flutter 3.50 or newer.
- Dart 3.14 or newer.
- Complete `assets/studio/` directory.
- Access to native PDFium artifacts during CI builds.

No cloud processing is required to use the document tools.

SmartVault remains under active development as we work toward the official v1.0.0 release.

---

## Features

### Document Studio — New in v0.7.0

An integrated document productivity workspace designed to simplify everyday document management.

- Integrated Document Studio workspace.
- PDF viewing.
- Local PDF creation.
- Supported PDF document tools.
- TXT document reading.
- UTF-8 plain text notes.
- DOCX document reading within supported format limits.
- Basic editable Word-compatible document creation.
- PPTX presentation reading within supported format limits.
- Basic editable PowerPoint-compatible presentation creation.
- New document creation from the current Workspace folder.
- Local document processing.
- Integrated document saving and export.

Document Studio operates locally without requiring cloud conversion services.

See [Document Studio format limits and safeguards](FEATURES.md#3-document-studio) for exact PDF processing, document editing and Office format capabilities.

Full Microsoft Office compatibility is not claimed.

---

### Advanced File Manager

Browse, organize and manage files through a powerful cross-platform file management experience.

- Browse files and folders.
- Access Android internal storage.
- Browse Windows drives and directories.
- Navigate through nested folders.
- Create new folders.
- Open files using compatible applications.
- Copy and move files.
- Rename files and folders.
- Delete files and folders.
- View file and folder information.
- Select multiple files and folders.
- Perform bulk file operations.
- Folder breadcrumbs.
- Multiple folder tabs.
- Favorites and bookmarks.
- List and grid views.
- Folder-specific view preferences.
- Advanced sorting and selection.
- Supported file previews.
- Integrated destination selection.
- Recoverable Trash for supported writable local folders.

Classic file browsing remains available alongside the Advanced File Workspace.

---

### Windows File Manager

A desktop-oriented file management experience designed for productivity.

- Windows filesystem browsing.
- File and folder navigation.
- Multiple folder tabs.
- Dual-pane browsing on supported wide layouts.
- Independent folder navigation.
- Windows Explorer drag-and-drop support.
- Multiple file and folder selection.
- Ctrl + Click selection.
- Shift + Click range selection.
- Ctrl + A selection.
- Bulk copy, move and delete.
- Folder destination selection.
- File properties.
- Integrated Operation Manager.
- Automatic file list refresh.

---

### Android File Manager

A responsive, native-style mobile file management experience.

- Native-style internal storage browsing.
- All-files access permission handling.
- Folder navigation and breadcrumbs.
- List and grid layouts.
- Multiple folder locations.
- Multiple file and folder selection.
- Bulk file operations.
- Internal storage destination selection.
- Search and sorting.
- File properties.
- Android Storage Access Framework support.
- Integrated Operation Manager.
- Automatic file list refresh.

Android system restrictions and document provider capabilities may limit access to certain directories and operation controls.

---

## Archive Manager

Create, browse and extract supported archives directly inside SmartVault.

### Archive Creation

- Create ZIP archives.
- Compress selected files and folders.
- Adjustable compression levels.
- Optional password protection.
- Output destination selection.
- Conflict resolution.
- Integrated operation tracking.

### Archive Extraction

- Extract ZIP archives.
- Selective archive extraction.
- Batch archive extraction.
- Browse archive contents.
- Search archive contents.
- Select extraction destinations.
- Operation progress.
- Operation history.

### Supported Archive Formats

| Format | Browse | Extract | Create |
|--------|--------|---------|--------|
| ZIP | Supported | Supported | Supported |
| RAR | Unsupported | Planned | Not planned |
| 7Z | Unsupported | Planned | Planned |
| TAR | Unsupported | Planned | Planned |
| TAR.GZ | Unsupported | Planned | Planned |
| GZIP | Unsupported | Planned | Planned |
| BZIP2 | Unsupported | Planned | Planned |

ZIP is currently the supported archive format on Android and Windows.

Additional archive formats may be introduced in future updates, depending on platform compatibility and available libraries.

---

## Duplicate Finder

Find redundant files and review potential storage savings.

### Exact Duplicate Detection

- Content-based duplicate file detection.
- File size grouping.
- Streamed SHA-256 hashing.
- Verified duplicate groups.
- Recoverable storage estimation.
- Duplicate group inspection.
- Smart selection of redundant copies.
- Retained-copy protection.
- Favorites protection.

Duplicate detection uses verified file content rather than filenames alone.

### Similar Photo Comparison

- Optional visual image comparison.
- Identification of potentially similar photographs.
- Manual comparison of images.

Similar photographs are not treated as verified exact duplicates.

Automatic cleanup is not available for similar-photo comparison results.

### Duplicate Cleanup

- Review duplicate groups.
- Select redundant files.
- Preserve a retained copy.
- Confirm cleanup operations.
- Integrated Operation Manager.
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
- Up to 30 saved scan summaries.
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

- Verified duplicate files.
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

Storage scanning is read-only until the user explicitly authorizes a cleanup operation.

---

## Operation Manager

A centralized operation management system for supported file and productivity operations.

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
- Archive operation integration.
- Storage scanning and cleanup integration.

Operation controls depend on the capabilities of the underlying filesystem, storage provider and operation type.

---

## Conflict Resolution

SmartVault provides controlled handling of conflicting destination files.

- Detect existing destination files.
- Skip conflicting items.
- Keep both files with unique names.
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

### Important Information

SmartVault Trash uses storage locations beside the original files rather than guaranteeing integration with the operating system's native Recycle Bin.

Files moved to Trash continue to occupy disk space.

Moving or deleting their parent directories may make recovery impossible.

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

- Search for files and folders.
- Search archive contents.
- Sort files by name.
- Sort files by size.
- Sort files by modification date.
- Folder-first sorting.
- File organization tools.
- Favorites and bookmarks.
- Multiple folder locations.
- Advanced file selection.

More advanced indexed searching and supported content search are planned for future releases.

---

## Liquid Glass User Interface

SmartVault features a premium Apple-inspired design introduced in v0.2.5.

### Design Highlights

- Premium dark charcoal and navy appearance.
- Soft blue accents.
- Subtle frosted glass surfaces.
- Refined gradients.
- Rounded interface components.
- Responsive Android and Windows layouts.
- Modern file and folder cards.
- Interactive operation cards.
- Smooth animations and transitions.
- Progress indicators.
- Reduced-motion accessibility support.
- Consistent confirmation dialogs.
- Premium navigation experience.
- Integrated productivity workspaces.

### Dashboard

- Premium SmartVault dashboard.
- Quick Access shortcuts.
- Recent files.
- Storage overview.
- Android storage categories.
- Storage optimization tools.
- Document Studio access.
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

Download SmartVault from the official GitHub Releases page.

[Download SmartVault v0.7.0](https://github.com/Devender813/SmartVault/releases/tag/v0.7.0)

[View All Releases](https://github.com/Devender813/SmartVault/releases)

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
| v0.6.0 | Advanced File & Storage Management Update |
| **v0.7.0** | **Document Studio Update** |

Stages 3, 4, 5 and 6 were combined into the v0.6.0 public release.

Versions v0.3.0, v0.4.0 and v0.5.0 were not published as separate public releases.

[View Complete Changelog](CHANGELOG.md)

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
- [x] Retry lineage tracking.
- [x] Recovery journal.
- [x] Startup recovery reconciliation.
- [x] Read-only recovery inspection.
- [x] Protected history records.
- [x] Managed file importing.
- [x] Dashboard refresh integration.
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

See [feature details](FEATURES.md) and [verification checklist and limitations](RELEASE-0.4.0.md).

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

Status: Included in v0.7.0

- [x] Integrated Document Studio workspace.
- [x] PDF viewing.
- [x] Local PDF creation.
- [x] Supported TXT document reading.
- [x] Supported DOCX document reading.
- [x] Supported PPTX presentation reading.
- [x] Basic editable Word-compatible document creation.
- [x] Basic editable PowerPoint-compatible presentation creation.
- [x] UTF-8 plain text notes.
- [x] New document creation from Workspace.

Refer to [FEATURES.md](FEATURES.md#3-document-studio) and [RELEASE-0.7.0.md](RELEASE-0.7.0.md) for exact PDF manipulation capabilities, supported editing tools, format limitations and verification details.

Advanced PDF manipulation and full-fidelity Microsoft Office editing are not implied by this milestone.

### Stage 8 — File Conversion

Target: v0.8.0

Status: In Development

- [ ] Centralized file conversion engine.
- [ ] Image conversion.
- [ ] Audio conversion.
- [ ] Video conversion.
- [ ] Supported document conversion.
- [ ] Batch conversion.
- [ ] Image resizing.
- [ ] Image compression.
- [ ] Audio compression.
- [ ] Video compression.
- [ ] Supported media processing.
- [ ] Conversion quality settings.
- [ ] Output destination selection.
- [ ] Conversion presets.
- [ ] Conversion progress.
- [ ] Conversion history.
- [ ] Operation Manager integration.

Actual multimedia format and codec availability will depend on platform compatibility, library support and licensing requirements.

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

A planned wireless file-sharing experience inspired by the simplicity of modern nearby device sharing.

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

Eight of fourteen planned development milestones, including the intermediate UI overhaul, have reached their intended release versions with v0.7.0.

| Milestone | Status |
|-----------|--------|
| Foundation | Completed |
| Operation Manager | Released |
| Liquid Glass UI Overhaul | Released |
| Advanced File Manager | Released |
| Archive Manager | ZIP support released |
| Duplicate Finder | Released |
| Storage Analyzer & Cleaner | Released |
| Document Studio | Included in v0.7.0 |
| File Conversion | In Development |
| Smart Search | Planned |
| SmartVault Drop | Planned |
| Privacy & Security | Planned |
| Customization & Performance | Planned |
| Production Release | Planned |

Roadmap milestone progress: approximately 57.1%.

Milestone counts represent roadmap progress rather than an estimate of remaining development effort.

Deferred features and additional format compatibility remain subject to future implementation and verification.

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
| PDFium | PDF rendering |
| Office Open XML | Supported DOCX and PPTX document packages |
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
- ZIP Archive Manager.
- Duplicate Finder.
- Similar Photo Comparison.
- Storage Analyzer.
- Smart Cleanup.
- Scan History.
- Document Studio.
- Liquid Glass Design System.

### Future Application Modules

- File Conversion Engine.
- Smart Search Engine.
- SmartVault Drop.
- Secure Vault.
- Encryption and Backup.
- Advanced Customization.

---

## Build From Source

### Requirements

- Flutter SDK 3.50 or newer.
- Dart SDK 3.14 or newer.
- Git.
- Android SDK for Android builds.
- Visual Studio with Desktop development with C++ for Windows builds.

Include the complete `assets/studio/` directory.

PDFium build hooks require access to native artifacts during CI.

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
- Review document format limitations before editing important documents.
- Permanent deletion cannot be undone.
- Files moved to Trash continue to occupy storage.
- Some interrupted or partially completed operations may require manual inspection.
- Recovery inspection remains read-only.
- Automatic cleanup of submitted import staging files remains disabled.

SmartVault is actively developing toward a production-quality release.

Users should exercise appropriate caution when managing important files.

See [v0.7.0 Verification Checklist and Limitations](RELEASE-0.7.0.md).

---

## Privacy

SmartVault performs its core file management, archive management, duplicate detection, storage analysis and supported document processing operations locally on the device.

Document Studio does not require cloud processing for its supported tools.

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
- Advanced PDF manipulation depends on implemented library capabilities.
- Full Microsoft Word and PowerPoint editing compatibility is not currently provided.
- Document Studio may not preserve unsupported formatting in complex Office documents.
- File Conversion is currently in development.
- Smart Search, SmartVault Drop and Secure Vault are not yet released.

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
- [Latest Release — v0.7.0](https://github.com/Devender813/SmartVault/releases/tag/v0.7.0)
- [Changelog](CHANGELOG.md)
- [Development Roadmap](ROADMAP.md)
- [Feature Documentation](FEATURES.md)
- [GitHub Actions](https://github.com/Devender813/SmartVault/actions)
- [Issues & Feedback](https://github.com/Devender813/SmartVault/issues)

---

## Development Status

- **Current release:** v0.7.0
- **Current update:** Document Studio Update
- **Version in development:** v0.8.0
- **Next update:** Universal File Conversion Update
- **Target production version:** v1.0.0
- **Target launch window:** January 2027
- **Project status:** Active Development

The production release target is subject to development progress, testing and security verification.

---

## Developer

Developed and maintained by **[Devender](https://github.com/Devender813)**.

SmartVault is an independent project built with a vision to simplify file management and digital productivity across multiple platforms.

If you like the project, consider starring the repository on GitHub.

---

# SmartVault

**Your Files. Your Space. Your Control.**

One application. Endless possibilities.
