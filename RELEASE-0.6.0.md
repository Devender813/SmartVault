# SmartVault v0.6.0 — Storage Optimization Update

**Development candidate · 0.6.0+6 · intended tag `v0.6.0`**

This report compares the local v0.4.0+5 working tree with the current source. The checkout contains earlier uncommitted Liquid Glass and ZIP work. The last supplied v0.4.0 CI log showed nine ZIP failures and omitted the newer regression test. The local corrections are present. Their CI result is unresolved. No stage is declared verified by this report.

## 1. Stage 5 — Duplicate Finder

Choose Quick scan, Full storage, Selected folder or Multiple folders. Set a minimum in MiB, categories, dotfile visibility and exclusions. To scan only photos, for example, clear categories and select Images. Scan jobs enter Operations with cooperative pause, resume and cancellation. The UI shows the location, active time, file and folder counts, skipped entries, candidate size groups, verified groups and potential bytes. Timing estimates cover hashing only.

The worker compares sizes, streams complete SHA-256 digests for candidate files, checks metadata around reads and groups matching files. There is no partial-hash shortcut. Group sorting covers potential savings, size, count, modification date and category. Expand for filenames, paths, dates, previews and selection. Pick a retention rule, use Select redundant copies, then adjust the proposed set. Retained copies and favorites stay locked. Dates do not establish provenance.

The optional Similar photos screen compares an 8 × 8 grid of horizontal luminance differences from a 9 × 8 decode. It lists pairs differing in up to six gradient bits. It shows side-by-side previews and the number of matching bits. No file can be selected for removal on that screen. This bounded comparison was chosen over frequency-domain pHash and average-brightness aHash for its small sample and inexpensive comparison. No accuracy benchmark was performed.

Up to 30 local summaries retain the date, locations, status, counts and potential savings. Actual reclaimed space remains unknown. Clear removes these summaries without touching Operations history. Only the current session has actionable results. A new scan replaces them.

## 2. Stage 6 — Storage Analyzer and Smart Cleanup

- The analyzer separates the platform volume reading from accessible logical file sizes. It shows an animated usage bar, donut, clickable categories, root totals, a proportional map of up to eight immediate subfolders, ten largest subfolders and six largest files. Ancestor and child totals overlap.
- Smart Cleanup separates exact groups from optional suggestions. Duplicate paths stay locked in ordinary file lists. Other paths contribute once to the combined candidate size, even when they fit multiple reasons. A candidate may still be a protected favorite.
- Large Files supports decimal 100 MB, 500 MB, 1 GB and custom cutoffs. Old Files compares modification dates with 30, 90, 180 and 365 days. Inspect downloads, installers and older archives by category and size. Tap for details, open the parent folder or exclude an item from the review.
- Empty-folder review checks actual listing emptiness, including hidden entries. It excludes selected roots and protected locations. Deletion is nonrecursive.
- Memory cleanup clears SmartVault’s Flutter image cache after confirmation. Disk cleanup considers only fingerprinted, closed ZIP previews that failed disposal. It does not sweep arbitrary temp directories.
- Cleanup lists paths and the selection size before confirmation. File cleanup defaults to SmartVault Trash. The completion view tracks job outcomes, pending cancellation, moved bytes, volume readings when available and access to operation history.

## 3. New files

- `lib/features/optimization/finder.dart`
- `lib/features/optimization/scan_job.dart`
- `lib/features/optimization/options.dart`
- `lib/features/optimization/review.dart`
- `lib/features/optimization/cleanup.dart`
- `lib/features/optimization/similar.dart`
- `lib/features/optimization/analysis.dart`
- `lib/features/optimization/candidates.dart`
- `lib/features/optimization/storage_tools.dart`
- `lib/features/optimization/preview_cache.dart`
- `test/features/optimization/optimization_test.dart`
- `RELEASE-0.6.0.md`

## 4. Modified files

- `pubspec.yaml`, `lib/main.dart`
- `lib/ui/vault_page.dart`, `lib/ui/vault_shell.dart`
- `lib/features/dashboard/dashboard_screen.dart`
- `lib/features/archives/archive_ui.dart`, `lib/features/archives/zip_service.dart`
- `lib/features/operations/operation_models.dart`
- `lib/features/operations/operation_persistence.dart`
- `lib/features/operations/operation_center_screen.dart`
- `lib/features/operations/android_saf_executor.dart`
- `lib/features/operations/direct_filesystem_executor.dart`
- `lib/features/operations/operation_transfer_transaction.dart`
- `README.md`, `CHANGELOG.md`, `ROADMAP.md`, `FEATURES.md`

## 5. Deleted or renamed files

None. Existing assets, permissions, native platform code and GitHub Actions remain unchanged.

## 6. Dependencies

Added [crypto ^3.0.6](https://pub.dev/packages/crypto/versions/3.0.6/license) for streaming SHA-256 under the BSD 3-Clause license. Confirm the resolved version and retain notices in distribution. Charts and photo sampling use Flutter. No chart package, native scanner or new asset is required.

## 7. Platform scope

| Capability | Android | Windows |
|---|---|---|
| Quick scan | Accessible shared Download, DCIM, Pictures, Documents, Movies and Music | Existing Quick Access folders |
| Full scan | Accessible shared internal storage | One explicitly selected drive root per full scan |
| Custom roots | Folder picker within permitted shared storage | Local and mounted removable drive paths |
| UI | Home menu, touch controls and existing preview pages | Sidebar, mouse controls, tab navigation and F5 capacity refresh |
| Capacity | Internal storage reading | Existing native volume reading, which may differ from the scan drive |
| Trash | Writable direct paths only | Writable direct paths only |

SAF-only provider scans, UNC paths, native system recycling, administrator/root escalation, other apps’ caches and registry cleaning are unsupported. Android requests a pause for a running scan when the app enters the paused lifecycle state. Resume from the scan or Operations. Process termination does not preserve a running worker.

## 8. Safety

The scanner only reads source data. Queue history and summary metadata are separate app writes. It collapses nested roots, excludes protected system names, app support, known staging locations and pending recovery paths, skips links and checks resolved paths. It uses filesystem identity checks for matching files where supported.

Each confirmed cleanup target gets a separate queue request. During execution, checks compare target metadata and a fresh digest against the reviewed file. Exact duplicate removal also rechecks the designated retained file’s digest, accessibility and identity. The existing move transaction repeats the guard before source quarantine. No recoverable deletion failure converts into a permanent delete. Empty folders are removed with a nonrecursive filesystem call. The recovery journal, original conflict protections and disabled automatic import cleanup remain in place. History records a cleanup marker with a backward-compatible default. Cleanup approvals are runtime-only and cannot be replayed from saved summaries.

## 9. Performance

One scan worker runs off the UI isolate. Directory streams and file reads are sequential. Progress messages are throttled to about 150 ms plus a final update. Results use lazy lists and size-limited thumbnails. Candidate filtering runs off the main isolate. Hashing, repeated identity checks and retention rechecks can be expensive. Device energy use and peak memory have not been measured.

## 10. Automated tests added

The optimization suite uses isolated synthetic fixtures. It covers Unicode and empty files, matching and mismatched content, SHA-256 vectors, overlapping roots, streamed reads, favorites, retention, stale content, cancellation, protected and missing paths, link handling where supported, category totals, suggestion deduplication, large and old thresholds, newly populated folders, visual hash distance and a Windows queue/Trash/history scenario. Existing ZIP and other suites remain enabled. Link creation depends on host support.

## 11. Known limitations

- Results are snapshots. Refresh capacity and rescan after changes. Unique-size files receive a digest during review. Date and size checks cannot detect every same-metadata change before the first digest.
- Protected path checks are conservative and can exclude legitimate similarly named folders. Hard-link identity varies by filesystem. Checks are path-based. Concurrent third-party replacement between verification and a filesystem action remains a risk.
- Potential bytes are logical estimates. Hard links, compression, sparse allocation, open handles and concurrent writes make actual reclaimed bytes uncertain. Trash continues to consume space and relies on its sibling folder. Empty Trash slots or metadata may remain after interrupted moves.
- The photo pass examines up to 200 supported samples of at most 12 MB and 24 megapixels, with up to 100 matching pairs. Results can include false matches and miss crops, rotations or edits. There is no similar-video detector.
- Scan memory scales with file and directory counts. Large identical groups can require many identity checks. Pause and cancellation take effect at checkpoints. There is no permanent scan index or automatic background service.
- Summaries contain local paths. Queued cancellation before execution appears in Operations. An interrupted scan may have no summary. Clearing summary history does not clear the separate operation records.
- Closed preview cleanup skips unknown leftovers, interrupted sessions without ownership records and changed files. There is no system-wide temporary file cleanup.

## 12. Checks and outstanding verification

Source inspection, standalone Dart parsing and formatting, local import checks and Git whitespace checks only. No Flutter SDK or toolchain installation, dependency resolution, Flutter analysis, test execution, compilation, app launch, platform profiling or device testing locally. No push, tag or release. The retained workflow checks out main and may commit formatting changes there. Upload the complete local source to the private experimental repository’s main branch, including the corrected ZIP tests. Exclude Git metadata, build outputs and local caches.

## 13. Manual checklist

Use disposable fixtures and test copies of settings on both platforms.

- [ ] Check dependency resolution, formatting, analyzer, every automated test and both build artifacts. Confirm the ZIP preview regression test is present. Investigate any remaining ZIP failures before release.
- [ ] Upgrade a v0.4.0 profile. Check tabs, bookmarks, permissions, imports, ZIP password handling, staging and recovery records. Verify previous operations still load.
- [ ] Check quick, full, selected and overlapping custom scopes. Try Unicode, zero-byte files, same-size different bytes, links, unavailable drives, revoked permissions and protected folders.
- [ ] Exercise pause, resume, cancellation, app backgrounding and process restart. Check history clearing and ensure old summaries cannot authorize cleanup.
- [ ] Preview identical groups, override retention, protect bookmarked folders and change the target or keeper while queued. Verify changed items fail safely and at least one copy remains.
- [ ] Compare originals, resized and recompressed photos and unrelated images. Confirm visual results never offer deletion.
- [ ] Check category and folder totals against a known fixture, exclusions, large/old boundaries and a file matching multiple suggestions. Resize Windows and test small Android screens, keyboard navigation, scaling and reduced motion.
- [ ] Test Trash, restore conflicts, failed moves, explicit permanent deletion, partial completion and cancellation. Add a child to a previously empty directory and verify it survives.
- [ ] Test closed ZIP preview cleanup with active, unrecognized and modified files alongside it. Confirm import staging and recovery data remain untouched. Check memory, responsiveness and battery use before claiming performance.

## 14. Recommended commit

`feat: add verified duplicate review and storage analysis for SmartVault v0.6.0`

## 15. Draft release notes

### SmartVault v0.6.0 — Storage Optimization Update

Find matching files, choose the copy to keep and review cleanup in Operations. Explore your storage by category and folder, inspect large or older files and compare visually similar photos side by side.

SmartVault asks before cleanup and defaults to Trash for regular files. Moving files to Trash still uses storage. Keep the parent folder intact for restoration. Similar photos are suggestions only. Availability depends on storage permissions.

This draft is awaiting GitHub Actions and manual verification on Windows and Android.
