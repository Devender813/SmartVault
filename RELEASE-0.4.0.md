# SmartVault v0.4.0 — Advanced File & Archive Manager Update

**Development candidate · 0.4.0+5 · intended tag `v0.4.0`**

This report describes source changes relative to the local v0.2.5 working tree. The baseline included uncommitted Liquid Glass files. A Git comparison with the last commit also shows that earlier work. There is no separate v0.3.0 release. Nothing has been published, tagged or pushed.

## 1. Stage 3 implementation

- Open Workspace from the navigation interface or a classic explorer. Folder-specific settings retain list/grid layout, tile size, folder grouping, direction, name/size/type/modified sort, category filter and dotfile visibility.
- Breadcrumbs, parent, back, forward and refresh operate per tab. Up to ten paths and the active tab are saved. Back and forward stacks live for the session. Unavailable paths are skipped on reload. Use Favorites for persistent files and folders, custom labels, pins and removal.
- Android uses a horizontal tab strip and long press. Windows adds Ctrl and Shift selection, an optional adjustable split above 1,000 logical pixels, drag targets on folders, tabs and panes, and confirmed copies from Explorer. The active pane has a blue outline. For another drive, open it in Files and enter Workspace or choose a destination with the system picker.
- All, clear, invert, counts, asynchronous totals, a Workspace clipboard, bulk transfers, Trash and compression use the current selection. See [shortcuts](FEATURES.md). Quick Access search on Windows covers accessible configured folders. Android searches shared storage. Search skips dotfiles and links and caps results at 500.
- Lazy views, bounded thumbnail decode sizes, debounced search, stale scan checks and background sorting above 800 entries reduce UI work. Each visible folder still keeps an in-memory listing.
- Windows dialogs and Android pages show zoomable common images, text, JSON, XML and source, plus available metadata, image dimensions, folder totals and copy path. Text is limited to 128 KiB. Inline images are limited to 24 MiB and 64 megapixels. PDF and media use explicit external actions where handlers exist. Creation time is omitted when unavailable.
- Workspace Trash saves original path and request time before queueing a move into a unique sibling folder. Restore uses Keep both. Permanent removal and emptying accessible Trash require confirmation. A failed move never triggers a permanent delete. Import staging remains separate.
- New screens reuse the blue glass theme, file glyphs, reduced-motion preferences and existing dialogs and progress surfaces. Individual interactions use a mix of custom transitions and Flutter defaults. Exact animation timings and device layouts need visual review.

## 2. Stage 4 implementation

Archive Manager filters the folder view to ZIP files. File menus also expose ZIP tools. The browser reads directory metadata, shows packed and expanded sizes, supports breadcrumbs, name search, name or size sorting, long-press properties, selection and temporary image/text previews up to 8 MiB.

Create a ZIP from files and folders with a source estimate, destination, name, Store/Fast/Normal/Maximum setting and optional confirmed password. Extract selected entries or everything into the current folder, a new folder or another location. Batch extraction submits one job per ZIP with its own output folder. Cancelling a later prompt leaves previously queued jobs intact.

ZIP jobs use the existing queue, history and conflict handling. The worker reports measured bytes and processed entry counts. Final publication is a separate copy phase with its own counters. Speed and ETA depend on measurable progress. Large entries can run without updates. Jobs can be cancelled at checkpoints. No codec pause, resume or automatic replay is offered. Reopen the ZIP dialog to retry with a password.

## 3. New files

- `lib/features/workspace/library.dart`
- `lib/features/workspace/workspace.dart`
- `lib/features/workspace/preview.dart`
- `lib/features/workspace/location_search.dart`
- `lib/features/archives/archive_ui.dart`
- `lib/features/archives/zip_service.dart`
- `lib/features/archives/zip_executor.dart`
- `test/features/workspace/library_test.dart`
- `test/features/archives/zip_test.dart`
- `RELEASE-0.4.0.md`

## 4. Modified files

- `pubspec.yaml`, `lib/main.dart`
- `lib/ui/vault_shell.dart`, `lib/ui/vault_page.dart`
- `lib/features/dashboard/dashboard_screen.dart`
- `lib/features/files/android_shared_storage_screen.dart`
- `lib/features/files/android_grid_file_tile.dart`
- `lib/features/files/android_selectable_file_tile.dart`
- `lib/features/files/windows_storage_screen.dart`
- `lib/features/files/windows_file_action_menu.dart`
- `lib/features/operations/direct_filesystem_executor.dart`
- `lib/features/operations/operation_center_screen.dart`
- `lib/features/operations/operation_models.dart`
- `lib/features/operations/operation_reconciliation_service.dart`
- `README.md`, `CHANGELOG.md`, `ROADMAP.md`, `FEATURES.md`

## 5. Deleted or renamed files

None. No changes to CI, native permissions or asset registrations were needed for these source changes.

## 6. Dependencies

| Direct dependency | License | Purpose |
|---|---|---|
| [archive 4.7.1](https://pub.dev/packages/archive/versions/4.7.1) | MIT | ZIP directory, streaming input/output, compression and password handling |
| [desktop_drop 0.7.0](https://pub.dev/packages/desktop_drop/versions/0.7.0) | Apache-2.0 | Windows Explorer drop target |

Package manifests, sources and licenses were inspected. Dependency resolution, generated plugin registration and native compatibility remain CI checks. In particular check the Android SDK requirements of desktop_drop even though the drop target is Windows-only. Preserve dependency notices when distributing.

## 7. Compatibility by platform

These are implemented code paths. No platform build or runtime compatibility has been verified for this candidate.

| Format or operation | Android shared filesystem | Windows local drives |
|---|---|---|
| ZIP Store and Deflate | Create, browse, extract, selective and batch | Same |
| Password ZIP | Library-supported encrypted entries, AES writer, retry by reopening | Same |
| ZIP split volumes or unsupported methods | Unsupported | Unsupported |
| RAR | Unsupported | Unsupported |
| 7Z | Unsupported | Unsupported |
| TAR | Unsupported | Unsupported |
| TAR.GZ | Unsupported | Unsupported |
| GZIP single stream | Unsupported | Unsupported |
| BZIP2 single stream | Unsupported | Unsupported |

The archive library includes TAR and compression codecs. They need separate metadata, link, streaming limit and integrity handling before exposure. GZIP and BZIP2 alone compress a stream. TAR supplies the multi-file container in TAR.GZ. No cross-platform RAR or 7Z backend was integrated.

## 8. Limitations

- The new tools require accessible direct paths. No SAF-only, network share or provider-specific Trash integration. Windows hidden attributes are not interpreted. Android has no split view. Search is bounded and has no index.
- [Windows Shell recycling](https://learn.microsoft.com/en-us/windows/win32/api/shobjidl_core/nf-shobjidl_core-ifileoperation-setoperationflags) and [Android MediaStore trash requests](https://developer.android.com/reference/android/provider/MediaStore#createTrashRequest(android.content.ContentResolver,%20java.util.Collection%3Candroid.net.Uri%3E,%20boolean)) use different platform mechanisms. SmartVault manages its own Trash. Classic permanent deletion bypasses it.
- **Keep the parent folder intact.** Moving or deleting it can orphan or destroy trashed items. Clearing app data loses the index. Other file managers may see sibling folders. Empty slots and stale records may remain. Trash consumes disk space and is not a backup.
- ZIP entry names remain visible with password protection. No encryption-strength or third-party interoperability guarantee. Folders and empty entries may be unencrypted. Password strings cannot be guaranteed to be erased from runtime memory.
- Staging and publication require extra space. Disk exhaustion is handled through I/O failures without advance free-space reservation. Batch jobs and top-level outputs can complete partially. A crash may leave staging files for inspection. No automatic cleanup of submitted import staging.
- No native hard-link identity audit, atomic protection against concurrent third-party filesystem changes, or guarantee against all malformed inputs. Use isolated test folders until verified.

## 9. Safeguards

ZIP processing rejects traversal, absolute and invalid names, duplicate case-folded paths, link and special-file entries, unsupported methods and split archives. It never recreates links or recursively opens nested archives. Defaults in ZipLimits are 10,000 entries, 32 path components and 2 GiB expanded data, with a 16 MiB central directory ceiling. The decoder bounds output and verifies integrity, and the service checks actual stream lengths. Preview limits are reapplied during extraction.

A unique destination staging directory isolates incomplete output. The worker checks source and output paths, validates generated ZIPs, and uses exclusive file creation for extraction. The existing filesystem executor publishes staged items with conflict handling and recovery journaling. Keep both is the default. Skip, ask, cancellation and file-only replacement are available. Folder replacement is blocked. Source inputs are retained. Recovery matches the operation ID, backend, staged path and item identity. Passwords stay in transient plans outside history and shell arguments. Preview scratch directories are cleaned on normal exit.

## 10. Automated coverage added

- Workspace tests cover favorite persistence, pinning and labels, independent tab history, sorting, filtering, inversion, folder measurement and a synthetic Trash metadata/restore round trip. The latter exercises filesystem moves directly.
- ZIP tests cover four levels, Unicode, empty directories, content round trips, selection, existing output protection, preview limits, invalid names, corrupt input, link metadata, size/count limits, cancellation and wrong-password retry. A Windows-only queue test covers Keep both, staging cleanup, persisted history, password exclusion and reconciliation.
- Existing regression suites remain enabled. UI gestures, real permission flows, native drops, interruptions and low disk space still need manual checks.

## 11. Verification status

Source inspection and a standalone Dart syntax/format pass only. No local Flutter or Dart SDK installation, package resolution, Flutter analysis, automated test execution, Android or Windows compilation, device testing or release. The unchanged [workflow](.github/workflows/build.yml) explicitly checks out **main** and may push formatting changes there. Upload the complete source tree, including new files and the Liquid Glass baseline, to the private experimental repository's main branch. Exclude Git metadata, local caches and build outputs.

## 12. Manual verification before tagging

Use disposable data on both platforms.

- [ ] Review formatting, analyzer, all test results and both artifacts in Actions. Install the test APK with normal permissions. Extract the entire Windows bundle and start smartvault.exe alongside its DLLs and data.
- [ ] Upgrade a test profile from v0.2.5. Check history, settings, import protection, recovery, existing pause/resume and conflict prompts. Confirm denied access fails cleanly.
- [ ] Exercise tabs, session restore, missing favorites, drive changes, large lists, thumbnails, rapid filtering and navigation. Check narrow Android layouts, Windows resizing, reduced motion and keyboard editing.
- [ ] Compare single and bulk selection totals. Try Explorer drops, pane transfers and tab drops. Cancel before confirmation. Verify duplicate names never silently overwrite data.
- [ ] Trash and restore several synthetic items across restart. Create a name collision, check both copies, simulate unavailable storage, and verify both permanent-delete confirmations.
- [ ] Compare source and extracted bytes for all levels, Unicode, zero-byte files, empty folders and encrypted ZIPs. Verify wrong passwords, retry and interoperability with another reader. Check history for password leakage.
- [ ] Exercise preview cleanup, selective, here, chosen-folder and batch extraction. Check Skip, Keep both, Ask, Replace files and cancellation. Verify rejected links, invalid paths, corrupt files, size limits and insufficient space leave originals intact.
- [ ] Interrupt the worker and publication phases separately. Restart and inspect recovery records, partial output, original data and staging without deleting recovery evidence.

## 13. Suggested commit

`feat: combine tabbed file management and queued ZIP tools for SmartVault v0.4.0`

## 14. Draft release notes

### SmartVault v0.4.0 — Advanced File & Archive Manager Update

Organize files in tabs, pin favorite locations and preview images or text in the Liquid Glass interface. Move items into SmartVault Trash for later restoration. On Windows, work across two panes and copy files in from Explorer.

Browse ZIPs, extract individual entries or batches, and create password-protected ZIPs from selected files and folders. Track jobs and resolve conflicts in Operations.

ZIP is the supported archive format. Trash uses space beside the original item and depends on its parent folder. Keep backups of important files. This draft awaits GitHub Actions and hands-on verification on both platforms.
