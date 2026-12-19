# SmartVault — Feature Specification

SmartVault is a cross-platform file management and productivity application for Android and Windows.

## 1. Advanced File Manager

In the v0.4.0 baseline, open Workspace from navigation or the current file browser. Choose a folder menu to open a tab, preview properties, add a favorite or create a ZIP. Pin and relabel bookmarks in Favorites. Each folder remembers grid size, layout, sorting, category and dotfile visibility.

- Windows supports Ctrl-click, Shift-click, draggable selections, confirmed Explorer imports and adjustable split view above 1,000 logical pixels.
- Android uses long press, horizontal tabs and full-screen previews. Existing shared storage permissions apply. The new tools require direct filesystem access.
- Use Ctrl+F for the current folder and Ctrl+K for Quick Access search. Ctrl+T/W manage tabs. Alt+Left/Right navigate. Ctrl+A/C/X/V select and transfer within Workspace. F2 renames, F5 refreshes and Ctrl+Shift+N creates a folder.
- Preview common images or read the first 128 KiB of text, JSON, XML or source. Read PDFs in Studio and use an installed handler for media. Properties show available metadata, folder totals and a copy-path button.
- Delete in Workspace offers SmartVault Trash. A writable sibling folder holds each item. Keep its parent intact. Restore keeps both copies on conflict. Permanent removal and emptying require confirmation. Classic permanent deletion remains separate.

## 2. Archive Manager

Open a ZIP to search, sort or navigate folders. Long press for properties. Select entries or extract everything. Turn off new-folder creation to extract directly into the chosen folder. Select multiple ZIPs in Workspace for batch extraction. Choose Store, Fast, Normal or Maximum when creating a ZIP. Enter and confirm a password to protect contents. Reopen the dialog to retry.

Both platforms support the ZIP subset described in the [compatibility matrix](RELEASE-0.4.0.md). No other archive format is enabled. Keep both is the default. Replacing entire folders is blocked. Monitor jobs and answer conflict prompts in Operations.

## Storage Optimization in v0.6.0

These features are implemented in the candidate and await verification.

### Choose a scan

Use Storage Analyzer or Duplicate Finder. Quick scan checks common user folders. Full storage scans accessible Android shared storage or one Windows drive root you select. Choose Selected folder or Multiple folders to restrict work. Set a minimum in MiB, exclude folders and choose categories. Clear categories and choose one for an images, videos, audio or documents scan. Including dotfiles leaves protected locations excluded.

Pause, resume or cancel from the scan or Operations. Full scans can use considerable time, memory and battery. The worker streams one file at a time. A time estimate appears only while hashing at a measurable speed. The history clock shows summaries. Clear removes summaries only. Rescan after file changes.

### Review duplicates

Matching sizes trigger SHA-256 comparison. Choose a retention rule, select redundant copies and inspect each group. Oldest and newest refer to modification dates. Neither identifies authorship. Favorites and their descendants stay protected. Similar photos compares gradients in small image samples, with side-by-side previews only. Crops, rotations, compression and lighting can give missed or false matches.

### Understand storage and review cleanup

Device capacity is the platform reading for the reported volume. The scan reports logical bytes under accessible roots. Category totals, a donut, a map of top immediate subfolders and ranked lists support inspection. Folder rankings include descendants. Tap a chart tile or category to browse files.

Smart Cleanup counts each optional file once in the combined estimate. Individual categories may overlap. Large Files uses decimal MB. Old Files uses 30, 90, 180 or 365 days since modification, which cannot establish last use. Downloads, installers and old archives require manual review. Open a result for properties or use the menu to exclude it or open its location.

File cleanup defaults to SmartVault Trash. Review every path before confirming. Empty folder removal is permanent and nonrecursive. Memory cache clearing affects the app’s image cache. Disk preview cleanup is limited to fingerprinted closed ZIP previews left behind by failed disposal. System caches, import staging and recovery workspaces are outside its scope. Android SAF-only locations and Windows network shares are unsupported. See [release checks and limitations](RELEASE-0.6.0.md).

## Remaining specification

The sections below describe longer-term product goals. They do not establish availability in v0.4.0.

## 3. Document Studio

The v0.7.0 candidate is awaiting CI and device checks. Open **Document Studio** from Tools or Home, or choose **New document** inside Workspace. Workspace also supports folder actions, favorites, properties, multi-image PDF creation and merging selected PDFs. The Studio history shows up to 16 available paths. A file picker cache copy on Android can expire.

### PDF

Read with continuously scrolling pages or switch to a single page. Use page numbers, thumbnails, keyboard Page Up and Page Down, F11 and Ctrl+F. In continuous mode, search existing text or select text from unencrypted PDFs. Single-page mode supports pinch zoom and edge taps. Use Open externally when another reader is needed.

Create blank pages or import still images or UTF-8 text. Choose paper size, margins and orientation. Preview the actual PDF and check glyph coverage. Noto Sans covers part of Unicode. Times and Courier accept ASCII. Choose a different font or edit unsupported characters. Use Fit to preserve the full image, Fill for a crop, or Center to avoid upscaling.

Merge lets you group source files and choose ranges. Organize, duplicate, insert, rotate and reorder pages. Split by interval, page, parity, selection or groups. For example, entering `1-3;4,6` in Ranges produces two files. Compress and Watermark create flattened image copies. Text selection, signatures, form fields, links and other interactive features can be lost. Compare the actual sizes before accepting. Keep the original for any signed or interactive PDF.

Open protected files with the password. Remove password requires full permissions and confirmation and creates a separate unprotected file. Adding encryption, editing metadata and saving annotations are unsupported.

### Text and Office

Edit UTF-8 notes under the 1 MiB limit with undo, redo, find, replace all, wrap and counts. Office creation produces genuine ZIP/XML packages. Word controls apply to entire paragraphs. Insert a simple table with one row per line and a vertical bar between cells. Slides contain title, body and optional second column or photo. Swipe or use the arrow keys to present. Verify final layout externally.

Only matching Studio packages reopen for editing. Modified or external packages use a limited read-only text view or an explicit external opener. Studio ignores document links and does not run macros, scripts or embedded programs. Opening externally hands the file to a separate application.

### Saving

Save As creates a copy. The original path is protected. A single unrelated file can be replaced after confirmation. Batch outputs keep both copies. Review the names, progress and any incomplete files in Operations. The export queue has cancellation checkpoints. Preview rendering occurs before submission. TXT, Word and presentation drafts use local app preferences with one recovery slot per format. Return to Create for that format to restore or discard the draft. Drafts and recent paths are local and unencrypted. Use disposable files during testing.

Windows accepts dropped photos. Android uses the file picker and shared storage. Direct writes to arbitrary Android content URIs are unsupported. See the [release report](RELEASE-0.7.0.md) for library licenses, caps and platform testing.

## 4. File Conversion Studio

**v0.8.0 candidate, pending verification.** Open File Converter from Home or Tools, or select compatible files in Workspace. Windows also accepts dropped files. Add up to 50 items from the same category. Folder selection takes up to 50 matching direct entries. Check the list before continuing.

1. Choose an output shared by the selected files. The app checks signatures, filename extensions and decoder support. An incompatible file may be excluded with a warning.
2. Choose a preset or adjust settings. For photos, use Preview to encode the first result and compare its dimensions and byte count. Some formats lack inline previews. A larger output is possible.
3. Choose a folder or save beside each original where writable. Use `{name}` for the original stem and `{n}` for a padded number. Keep both adds a suffix. Skip omits conflicts. Replace requires review and cannot target a selected input.
4. Review the full list and queue the exports. Each file has its own Operations entry. Cancellation can wait for the current codec call. Check results individually and retry failed files after reviewing the destination again. Clearing conversion history leaves files and the Operations log intact.

**Images** support JPEG, PNG, WebP, BMP, GIF, TIFF and ICO, with restrictions on animation and multiple images. Choose one animation frame. Pixel exports remove metadata, apply orientation and can rotate, crop to a center square or resize. JPEG and WebP have quality controls. PNG compression changes encoding effort. JPEG, BMP and GIF flatten transparency.

**Documents** use Studio services for photo or UTF-8 text to PDF, plain text to DOCX, PDF page to PNG or JPEG and existing PDF or Office text to TXT. Use Studio for PDF merging and compression. Markdown syntax stays literal. No OCR or Office layout conversion.

**Media** includes PCM16 WAV trimming, channel mixing and resampling on both platforms. Android copies compatible AVC and AAC tracks without re-encoding. On Windows, only enable **Check installed FFmpeg** if you trust both executables in `%ProgramFiles%\FFmpeg\bin`. Optional formats depend on local codec support. No hardware encoding mode is provided.

Conversion is local. History includes paths and settings. Keep the app open and use disposable files during testing. See [format limits and platform requirements](RELEASE-0.8.0.md).

## 5. Advanced Search and SmartVault Drop

**Advanced Search** scans shared Android storage or drive-letter paths on Windows, with a selectable folder scope. Combine a partial name, category, comma-separated extensions, byte range, inclusive local dates and file or folder type. Sort by relevance, name, size or date. Use the result menu for location or selection. Selected files and folders can be copied, moved or sent through Drop.

Content matching is case-insensitive and limited to 1 MiB inputs. UTF-8 TXT, MD, CSV, JSON, XML, LOG, YAML, YML, INI, Dart, TSV and SRT are supported. DOCX and PPTX use the bounded Studio text reader. PDF, OCR, encrypted documents and arbitrary binary formats are excluded. The first 2,000 matches are displayed. Narrow the folder or filters for larger result sets.

Submit a query or use a result to remember it. Bookmark a search to save its criteria. Tap a suggestion to restore it or use its remove button to delete it. Local history stores up to 30 recent and 30 saved searches. One saved metadata query can prioritize up to 12 previously matched folders. Results are always read again.

**SmartVault Drop** transfers selected files and folders over a trusted private IPv4 network. Discovery does not grant access. Either device can initiate the connection. Check both verification lines directly on the two devices. Android 13+ can host a local-only hotspot on supported devices. See [Drop update](DROP-UPDATE.md). Only accept expected files. Each accepted batch goes into its own new folder. Use the progress controls to cancel or pause a live sender briefly. If confirmation is lost, check the destination before retrying. Clearing history leaves files intact.

See the [network requirements, transfer limits and test checklist](RELEASE-0.10.0.md). Both features are awaiting CI and device verification.

## 6. User Interface

- Premium dark interface.
- Modern dashboard.
- Smooth animations.
- Storage overview.
- Quick action shortcuts.
- Recent files.
- Favorites.
- Responsive mobile and desktop layouts.
- Customizable settings.

## 7. Platform Support

### Android
- Android storage permissions.
- Scoped storage support.
- Document picker integration.
- Share sheet integration.
- Mobile-friendly interface.

### Windows
- File Explorer-style navigation.
- Keyboard shortcuts.
- Drag and drop.
- Multiple file selection.
- Desktop-friendly layouts.

## 8. Data Safety

- Never silently delete user files.
- Confirm destructive actions.
- Handle interrupted operations.
- Protect against accidental overwrites.
- Avoid uploading private files to external servers.
- Perform file processing locally wherever possible.

---

**SmartVault — Your files. Your space. Your control.**
