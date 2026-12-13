# SmartVault — Feature Specification

SmartVault is a cross-platform file management and productivity application for Android and Windows.

## 1. Advanced File Manager

In the v0.4.0 baseline, open Workspace from navigation or the current file browser. Choose a folder menu to open a tab, preview properties, add a favorite or create a ZIP. Pin and relabel bookmarks in Favorites. Each folder remembers grid size, layout, sorting, category and dotfile visibility.

- Windows supports Ctrl-click, Shift-click, draggable selections, confirmed Explorer imports and adjustable split view above 1,000 logical pixels.
- Android uses long press, horizontal tabs and full-screen previews. Existing shared storage permissions apply. The new tools require direct filesystem access.
- Use Ctrl+F for the current folder and Ctrl+K for Quick Access search. Ctrl+T/W manage tabs. Alt+Left/Right navigate. Ctrl+A/C/X/V select and transfer within Workspace. F2 renames, F5 refreshes and Ctrl+Shift+N creates a folder.
- Preview common images or read the first 128 KiB of text, JSON, XML or source. Use an installed handler for PDF and media. Properties show available metadata, folder totals and a copy-path button.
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

### PDF Creator
- Convert multiple images into a single PDF.
- Convert TXT files into PDF.
- Reorder PDF pages.
- Merge PDF files.
- Compress PDF documents.
- Select page size and orientation.

### Word Creator
- Generate DOCX documents from text.
- Insert selected images into documents.
- Support headings, paragraphs and basic formatting.
- Add page numbers.

### PowerPoint Creator
- Generate PPTX presentations from selected images.
- Generate slides from text files.
- Add titles and descriptions.
- Choose presentation layouts.
- Reorder slides.
- Export presentations as PPTX.

## 4. File Conversion Studio

- JPG to PNG and PNG to JPG.
- Image resizing.
- Image compression.
- PDF merging.
- PDF compression.
- Batch file conversion.
- Text document conversion.

## 5. Smart Search

- Search by file name.
- Filter by extension.
- Filter by size.
- Filter by modification date.
- Search within supported document formats.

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
