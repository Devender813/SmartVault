# SmartVault v0.7.0 — Document Studio Update

**Unreleased local candidate · 0.7.0+7 · target tag v0.7.0**
Implementation status describes source code only. CI, Windows and Android testing are pending. No release, commit or tag was created.

## 1. Implementation summary

Document Studio adds local PDF creation, reading and page tools, a UTF-8 text editor and basic Word and PowerPoint authoring. Use Home, Tools or Workspace to enter. Recent documents come from existing paths. The file manager remains responsible for copying, moving, renaming, favorites and trash. Output publication uses the existing local transfer transaction. This update covers Stage 7 only.

## 2. New files

Relative to the local v0.6.0 working folder, include all of these in the private upload.

- `lib/features/studio/studio.dart` — dashboard, recent documents, local picker and routing
- `lib/features/studio/reader.dart` — reader, password entry and authorized removal
- `lib/features/studio/composer.dart` — creation and rendered proof
- `lib/features/studio/pages.dart` — page organization, splitting, merging and rendering
- `lib/features/studio/formats.dart` — range parsing, PDF generation, text and image limits
- `lib/features/studio/editors.dart` — drafts, text, Office templates and presentation mode
- `lib/features/studio/office.dart` — Office Open XML packages and limited importer
- `lib/features/studio/save.dart` — output names, conflicts and job progress
- `lib/features/studio/document_job.dart` — executor, validation, verification and staging
- `assets/studio/NotoSans-Regular.ttf` and `assets/studio/OFL.txt`
- `test/features/studio/studio_test.dart`
- `test/features/studio/fixtures/encrypted.pdf` and `test/features/studio/fixtures/LICENSE`
- `RELEASE-0.7.0.md`

## 3. Modified files

- `pubspec.yaml`, `lib/main.dart`
- `lib/ui/vault_page.dart`, `lib/ui/vault_shell.dart`
- `lib/features/dashboard/dashboard_screen.dart`
- `lib/features/files/android_shared_storage_screen.dart`, `lib/features/files/file_explorer_screen.dart`, `lib/features/files/windows_storage_screen.dart`
- `lib/features/workspace/workspace.dart`, `lib/features/workspace/preview.dart`
- `lib/features/operations/operation_models.dart`, `lib/features/operations/operation_center_screen.dart`, `lib/features/operations/operation_reconciliation_service.dart`
- `README.md`, `CHANGELOG.md`, `ROADMAP.md`, `FEATURES.md`

Git also shows earlier local development work. This inventory assumes the private repository already contains that same v0.6.0 baseline. If it differs, upload the complete source tree including assets and tests. Keep generated build and tool caches, private configuration and signing keys out of the upload. The workflow is unchanged.

## 4. Deleted or renamed files

None in the source tree.

## 5. Dependencies and licenses

| Component | Purpose and license |
|---|---|
| [pdfrx 3.7.0](https://pub.dev/packages/pdfrx/versions/3.7.0) | MIT reader and PDFium frontend |
| [pdfrx_engine](https://pub.dev/documentation/pdfrx_engine/latest/index.html), [pdfium_flutter](https://pub.dev/packages/pdfium_flutter), [pdfium_dart](https://pub.dev/packages/pdfium_dart) | MIT transitive packages. Reviewed engine 0.10.7 and wrappers 0.4.4. Confirm actual resolved versions in CI. The encrypted test fixture comes from the engine package with its license beside it. |
| [PDFium](https://pdfium.googlesource.com/pdfium/+/main/LICENSE) | Native BSD-style license with additional third-party notices. Before distribution inspect the exact native binaries and include all applicable notices. |
| [pdf 3.13.1](https://pub.dev/packages/pdf/versions/3.13.1) | Apache 2.0, PDF generation |
| [image 4.13.1](https://pub.dev/packages/image/versions/4.13.1) | MIT, image processing |
| [xml 7.2.0](https://pub.dev/packages/xml/versions/7.2.0) | MIT, Office XML parsing |
| [Noto Sans](https://github.com/notofonts/noto-fonts/tree/main/hinted/ttf/NotoSans) | SIL Open Font License 1.1, bundled regular font |
| Existing dependencies | archive 4.7.1 (MIT), crypto (BSD-3-Clause), shared preferences, platform file pickers, desktop drop and external opening reused |

The minimums are now Flutter 3.50 and Dart 3.14 to meet the new packages' constraints. [Native build hooks](https://pub.dev/packages/pdfium_flutter) need a platform C toolchain and download PDFium artifacts during builds. Test the resulting binaries offline. No commercial SDK or cloud document API was added.

## 6. Supported formats

PDF, UTF-8 TXT, DOCX and PPTX. Still JPEG, PNG, WebP and BMP are input formats for images. Legacy DOC and PPT, macro-enabled formats, encrypted Office packages and arbitrary conversions are unsupported. Keep originals for comparison.

## 7. PDF compatibility

| Task | Implementation | Limits |
|---|---|---|
| Read | Continuous viewer, single-page taps, zoom, thumbnails, fit, jump, text search, page memory, fullscreen, external opener | Selection in unencrypted continuous view, existing text only. No OCR. Up to 100 MiB and 3,000 pages. |
| Properties | Path, name, encryption indicator, size, page count and filesystem modification time | No embedded metadata editing or full metadata inspector |
| Create | Blank page, text with title, numbers, alignment, margins and fonts, ordered images with EXIF orientation normalization, turns and center-square cropping | Preview before saving. Check complex scripts manually. Missing glyphs are rejected. Custom size in mm, original image dimensions use pixels as points plus margins. |
| Merge and organize | Native page assembly, source order and ranges, insert PDFs, select, reorder, remove, duplicate, rotate and undo | Thumbnail list. Reapplying original source ranges resets edits for that source. Document-level bookmarks, signatures and form behavior may change. |
| Split and extract | Individual pages, fixed intervals, groups, selections and odd or even pages | Up to 100 outputs, 1,000 total output pages. A batch may partially complete. |
| Compress | Three JPEG quality and size settings, actual preview size and percentage reduction | Flattened copy only. Accept the preview explicitly. Size may increase. |
| Watermark | Text or image, size, opacity, position, angle, text color and selected pages | The entire copy is flattened, including unmarked pages. |
| Passwords | PDFium opens supported protected documents with retry. Export an unprotected copy only after nonempty password acceptance, full permissions and affirmative authorization | Standard security revisions 2–6 are eligible for removal subject to PDFium support. Specific RC4 and AES combinations are unverified. No password creation, guessing or restriction bypass. |
| Annotations | Unsupported | No persistent highlights, drawings, notes or PDF text editing |

## 8. Office compatibility

| Capability | DOCX | PPTX |
|---|---|---|
| Creation | Editable WordprocessingML paragraphs and tables | PresentationML slides with editable text boxes, master, layout and theme |
| Controls | Heading, emphasis, alignment, size, color, spacing, paragraph breaks, page breaks, typed bullet or number prefixes, image, plain table | Title, content, columns, image and text, blank layout, background, text size and color, insert, duplicate, delete and reorder |
| Templates | Blank, assignment, notes, report, resume, letter | Minimal, student, academic, business |
| Preview | Current paragraph and image, external layout check | Approximate thumbnails and presentation view with arrows, swipe and count |
| Editing | Matching Studio packages only | Matching Studio packages only |
| External content | Read-only text or external application | Read-only text in slide filename order or external application |

The package stores a duplicate editing model in custom XML. All regenerated parts must match the loaded package before editing. This comparison checks consistency only. It does not authenticate the creator. User-selected pictures are re-encoded. Tall images can be constrained in Office output. Manual checks in Word, PowerPoint and LibreOffice remain mandatory.

## 9. Android and Windows

Windows supports dropped photos and keyboard navigation. Android uses touch, file selection and writable shared-storage directories. Android providers can supply temporary cache copies. Reopen an original from its provider if the cached entry expires. Studio cannot write to every SAF URI, infer the original backing path of a picker copy or access protected system directories. Free-space checks use Android shared storage or the reported Windows system volume. Other volumes rely on filesystem write errors.

## 10. Security and file safety

- Local processing, no automatic link following, document scripting, macro execution or remote XML resources. External opening is user initiated and subject to the chosen application.
- Archive path, size and entry checks, rejection of embedded binary packages, XML declaration restrictions and bounded import. Only a limited set of text and image parts is interpreted.
- Credentials are passed to the native opener in memory. They are absent from job plans, logs written by Studio, draft data and history. Do not treat ordinary exports, drafts, recent paths or page positions as encrypted storage.
- Export names are validated. Direct source paths are protected. Single-file replacement of another file requires explicit consent, followed by size and modification-time checks. Batch naming keeps both. Paths cannot detect every alias, provider copy or concurrent filesystem race.
- Stage in a job-specific directory, flush, hash, reopen, check expected page counts when supplied and recheck before the existing verified transfer transaction. Failures and partial publication are reported through Operations. Changed or recovery-dependent staging may remain. Automatic import staging cleanup stays disabled.

## 11. Performance

The reader uses file-backed opening and on-demand page rendering. Recent covers are serialized and limited to small PDFs. The page tools limit source count to 24 and combined size to 120 MiB. Creation accepts up to 40 still images, 16 megapixels each and 80 megapixels total. Flattening renders sequentially with a 70-megapixel total cap. Image work, PDF composition and Office generation or inspection use isolates. Some encoded documents and image buffers are held in memory. Exports have a 100 MiB per-file and 300 MiB batch limit. Office inspection allows 800 entries and 24 MiB expanded content. Undo keeps up to 24 editor snapshots or 30 page arrangements.

## 12. Automated tests added

The Studio tests cover page bounds, range groups, intervals, parity, Unicode TXT, bad encodings, filenames and size limits. They inspect DOCX and PPTX ZIP members and XML, round trips, tables, changed packages, malformed documents and unsafe XML. Windows tests exercise native PDF creation, merge, rotation, duplicated pages, JPEG and watermark output, wrong-password retry and cancellation. An Operations test covers queue publication, protected originals, failed replacement, cancellation and staging cleanup. Existing tests remain in place. No test results are claimed.

## 13. Partial or unsupported areas

- PDF creation and flattening compute previews before the queue. Final publication, Office generation and page assembly run through Operations. Cancellation is cooperative and can wait for one native call or file. No pause, resume or automatic retry for document generation.
- The TXT editor uses a 1 MiB limit and Save As. TXT, DOCX and PPTX have one local draft slot per format up to 1.5 MB with a short debounce. Restore through Create. Last unsaved keystrokes may be lost. PDF layouts and page edits have no restart recovery.
- Office editing is block-based. Complex formatting, precise pagination, free positioning, charts, animations and full-fidelity external editing are unsupported. List prefixes are literal text. Tables use simple plain cells.
- File export, font handling, mobile permissions, touch interactions, native dependency packaging and third-party Office interoperability require verification.

## 14. Checks performed and outstanding

Local work included source and dependency inspection, a standalone Dart formatting and syntax pass, and Git whitespace checks. No local Flutter installation, dependency resolution, Dart analyzer, Flutter test, APK build, Windows build, runtime check or external Office validation was performed. CI remains unchanged. Earlier ZIP-related failures must also be checked on the new CI run.

## 15. Manual verification checklist

- [ ] Upload the listed source, assets, tests and documents to the private experimental repository. Confirm the branch actually checked out by the existing workflow.
- [ ] Verify Flutter and Dart versions, dependency resolution and PDFium downloads. Review formatting, analyzer output and every test, including earlier ZIP publication tests.
- [ ] Inspect Android and Windows release artifacts, native loading, font packaging and third-party notices. Launch offline.
- [ ] Open damaged, encrypted, scanned and text PDFs. Test cancellation, wrong and correct passwords, restricted permissions, authorized removal, reopening and source hashes.
- [ ] Try small windows, high DPI, rotation, keyboard navigation, touch zoom, search, selection, thumbnails and reopening at the previous page.
- [ ] Compare EXIF-rotated photos, crop, margins, paper sizes and Unicode text against preview. Try missing glyphs and limits.
- [ ] Merge mixed page sizes, reorder sources, select ranges, undo edits and reopen every split. Check page order and rotation independently.
- [ ] Compare compression sizes and watermark placement. Verify the warning, cancellation and loss of selectable text in the copy.
- [ ] Reopen TXT, DOCX and PPTX. Test tables, images, every template and slideshow. Open in Microsoft Office and LibreOffice and check for repair prompts. Confirm external edits become read-only.
- [ ] Exercise discard, restore after termination, existing draft slots and oversized drafts. Test invalid names, source conflicts, keep both, explicit replacement, low storage, denied permissions, changed files and interrupted multi-output jobs.
- [ ] Recheck browsing, favorites, trash and restore, file imports, ZIP operations, storage scans, duplicate review, cleanup, operation history and recovery after restart.

## 16. Recommended commit

`feat(studio): add local PDF tools, UTF-8 editing and basic Office authoring for v0.7.0`

## 17. Draft release notes

**SmartVault v0.7.0 — Document Studio Update**

Create PDFs from photos and text, organize pages and split or merge files inside SmartVault. Read PDFs, write UTF-8 notes and build basic Word documents and PowerPoint presentations from editable templates. Review flattened copies before saving and follow exports in Operations. Advanced Office documents open in a limited text view or an external application. This candidate is awaiting verification.

