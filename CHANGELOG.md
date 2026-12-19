# Changelog

All notable changes to SmartVault will be documented in this file.

SmartVault is actively developed for Android and Windows using Flutter and Dart.

---

## [0.10.0] — Advanced Search and SmartVault Drop (unreleased)

- Updated Drop to protocol 2. Both devices need this update. Added receiver-initiated downloads, route selection, offline Android hotspots, visual matching and an animated nearby device view. See [Drop update](DROP-UPDATE.md).

- Combined Stages 9 and 10 in one candidate. Search now streams filtered results from accessible drives or a selected folder. Added saved queries, supported text matching and multi-select actions.
- Added optional LAN discovery, manual IP connection, mutual device verification, receiver approval and SHA-256 checked folder transfers.
- Added Android network permission handling and optional completion notifications. Windows uses the existing desktop drop integration.
- Added synthetic search and transfer tests, including a Windows loopback TLS case. Verification is pending. See [known limitations and checklist](RELEASE-0.10.0.md).

## [0.8.0] — Universal File Conversion Update (unreleased)

- Added local image conversion, preview, resizing, compression and frame selection.
- Added text, Office and PDF exports through Document Studio services.
- Added PCM WAV processing, Android track copying and optional Windows FFmpeg support.
- Added batch name review, conflict handling, reusable presets and conversion history linked to Operations.
- CI and device verification remain pending. See the [candidate report](RELEASE-0.8.0.md).

## [0.7.0] — Document Studio Update (unreleased)

- Added a local PDF reader, creation from text and photos, page assembly, splitting, rotation and extraction. Compression and watermarking require acceptance of an image-only preview.
- Added authorized export of unprotected copies when the PDF handler grants full permissions. Password creation remains unavailable.
- Added a UTF-8 editor, DOCX and PPTX creation, editable templates, local drafts, and read-only Office text extraction.
- Routed file exports through Operations and added synthetic and fixture-based tests. Raised the minimum Flutter and Dart versions for the PDF backend.
- See [candidate report](RELEASE-0.7.0.md) for unsupported cases and pending checks.

## [0.6.0] — Storage Optimization Update (unreleased)

- Combined Duplicate Finder and Storage Analyzer in build 6. Added configurable read-only scans, streamed SHA-256 verification, protected retention choices, optional visual photo comparisons and scan summaries.
- Added interactive category and folder charts, large and old file filters, downloads, installers, archives, empty-folder review and closed preview cleanup.
- Routed scans and reviewed actions through Operations. Recheck protected paths, retained copies, file contents and folder emptiness before removal. Report Trash bytes separately from available space.
- Added synthetic regression tests. CI, Android and Windows verification remain pending. See [candidate report](RELEASE-0.6.0.md).

## [0.4.0] — Advanced File & Archive Manager Update (unreleased)

- Combined Stages 3 and 4 in build 5. Added Workspace tabs, favorites, folder preferences, previews, selection tools, Quick Access search and app-managed Trash.
- Added adjustable Windows panes and confirmed Explorer drops.
- Added ZIP browsing, password prompts, selective and batch extraction, and staged creation through Operations.
- Added synthetic tests and [release checks](RELEASE-0.4.0.md). CI, device tests and publication remain pending.

## [0.2.5] — Liquid Glass UI (unreleased)

- Added a Windows sidebar, Android bottom navigation, responsive dashboard and time-based greeting.
- Connected storage cards to native capacity readings and category summaries to accessible files. Windows category totals cover Documents.
- Restyled browsing, selection, properties, import, Operation Center, history, recovery inspection and permissions. Added keyboard search access and reduced-motion settings.
- Preserved Stage 2 operation controls and recovery safeguards.

## [0.2.0] — Operation Manager Update

Planned release: 11 December 2026

### Overview

This major development milestone introduces a centralized
Operation Manager, advanced file transfer controls,
cross-platform bulk operations, persistent operation
history and improved file safety.

### Added

#### Operation Manager

- Centralized file operation architecture.
- Dedicated Operation Center.
- Sequential operation queue.
- Active and queued operation tracking.
- Live transfer progress.
- Byte-based progress where supported.
- Item-based progress tracking.
- Real-time transfer speed.
- Estimated remaining transfer time.
- Operation duration tracking.
- Pause and resume supported transfers.
- Cancellation of queued and supported active operations.
- Operation status indicators.
- Detailed operation results.
- Partial completion reporting.

#### Windows File Management

- Multiple file and folder selection.
- Ctrl + Click selection.
- Shift + Click range selection.
- Ctrl + A selection.
- Bulk copy operations.
- Bulk move operations.
- Bulk delete operations.
- Destination folder selection.
- Operation Manager integration.
- Automatic file list refresh.

#### Android File Management

- Improved copy and move destination selection.
- Destination navigation starting from internal storage.
- Centralized single-file operations.
- Centralized bulk operations.
- Shared storage executor integration.
- Storage Access Framework executor integration.
- Automatic file list refresh.
- Backend-specific operation controls.

#### Conflict Resolution

- Destination conflict detection.
- Skip existing items.
- Keep both items with unique names.
- Replace existing items where supported.
- Apply conflict decisions to remaining conflicts.
- Conflict confirmation dialogs.
- Backend-specific conflict policies.

#### Operation History

- Persistent operation history.
- Detailed operation inspection.
- Operation timestamps.
- Completed, skipped and failed item counts.
- Eligible failed-item retries.
- Retry attempt tracking.
- Retry lineage tracking.
- Resolved retry source tracking.
- Protected history records.
- Safe removal of eligible history entries.

#### File Safety and Recovery

- Persistent recovery journal.
- Startup recovery reconciliation.
- Interrupted operation detection.
- Recovery-required operation status.
- Read-only recovery record inspection.
- Unmatched recovery record inspection.
- Temporary transfer workspaces.
- File and folder transfer verification.
- Destination publication tracking.
- Source removal tracking.
- Backup cleanup tracking.
- Recovery evidence protection.
- Conservative retry eligibility checks.
- Protected filesystem path validation.

#### File Import Manager

- Managed file import preparation.
- Multiple file import support.
- Centralized import execution.
- Import progress tracking.
- Import cancellation.
- Import conflict resolution.
- Temporary source validation.
- Import recovery journal integration.
- Selective staging cleanup infrastructure.
- Protection of temporary files required for retries
  or recovery.

#### Dashboard

- Live Operation Center preview.
- Active operation counter.
- Queued operation counter.
- Attention-required operation indicators.
- Live transfer progress preview.
- Transfer speed and ETA display.
- Startup recovery warning indicators.
- Retry attempt indicators.
- Automatic dashboard refresh after operations finish.
- Android storage overview refresh.
- Recent files refresh.

### Improved

- Cross-platform file management architecture.
- Windows file selection experience.
- Android destination folder navigation.
- File transfer reliability.
- Operation error reporting.
- File operation confirmations.
- Cancellation handling.
- Conflict handling.
- Operation progress accuracy.
- Dashboard refresh coordination.
- Premium dark user interface.
- File operation status presentation.
- Recovery information presentation.
- Modular application architecture.

### Fixed

- Import cleanup test isolation on Windows.
- Startup reconciliation test expectations.
- Import staging validation issues.
- Operation history protection inconsistencies.
- Dashboard refresh integration issues.
- Various development and integration issues.

### Testing

- Added import cleanup safety tests.
- Added recovery journal tests.
- Added startup reconciliation safety testing.
- Improved temporary filesystem isolation in tests.
- Android application manually tested.
- Windows application manually tested.

### Known Limitations

- Automatic cleanup of submitted import staging files
  is intentionally disabled.
- Recovery inspection is currently read-only.
- Some interrupted or partially completed transfers
  require manual inspection.
- Certain folder moves and replacement operations
  may require manual finalization.
- Android document provider capabilities may limit
  pause, resume, cancellation and conflict policies.
- Android protected directories remain subject to
  operating system restrictions.
- File operations are managed within the application;
  continuous execution after application termination
  is not guaranteed.

### Development Milestone

Stage 2 — Operation Manager completed.

Next milestone: Stage 3 — Advanced File Manager.

---

## [0.1.5] — Stability Update

Released: 6 December 2026

### Overview

This release focuses on improving application stability,
fixing Android functionality and strengthening
cross-platform file management.

### Added

- Native-style Android shared storage browsing.
- Android All files access permission handling.
- Android internal storage navigation.
- Android folder breadcrumbs.
- Android file and folder search.
- Android file sorting.
- Android multi-selection.
- Android bulk file operations.
- Android list and grid layouts.
- Android storage overview.
- Storage category analysis.
- Improved destination folder selection.

### Improved

- Android storage permission flow.
- File and folder navigation.
- File operation reliability.
- File opening functionality.
- Error handling.
- Dashboard functionality.
- User interface consistency.
- Cross-platform stability.

### Fixed

- Android internal storage access issues.
- Repeated folder selection requirements.
- Android storage permission handling issues.
- File and folder navigation issues.
- Documents browsing functionality.
- Various Android functionality and stability issues.

### Testing

- Dart formatting passed.
- Flutter static analysis passed.
- Automated Flutter tests passed.
- Android release APK built successfully.
- Windows release build completed successfully.
- Android application manually tested.
- Windows application manually tested.

### Development Milestone

Stage 1 — Foundation and Stabilization completed.

---

## [0.1.0] — Initial Prototype

Released: 5 December 2026

### Overview

The first public SmartVault prototype introduced the
foundation of a modern cross-platform file manager.

### Added

- Flutter project foundation.
- Android application support.
- Windows application support.
- Premium dark theme.
- Purple accent styling.
- Initial SmartVault dashboard.
- Quick Access shortcuts.
- Basic file explorer.
- File and folder browsing.
- File importing.
- Recent files section.
- Basic file management functionality.
- GitHub repository.
- GitHub Actions build workflow.
- Android APK builds.
- Windows application builds.

### Known Limitations

- Early Android storage access implementation.
- Limited Android filesystem browsing.
- Initial file management functionality.
- Limited cross-platform feature consistency.
- Additional stability improvements required.

---

## Verification pending

See the [v0.6.0 candidate](RELEASE-0.6.0.md).

For downloadable builds and release notes, visit:

https://github.com/Devender813/SmartVault/releases

For the complete development roadmap, see:

[ROADMAP.md](ROADMAP.md)

---

SmartVault — Your Files. Your Space. Your Control.
