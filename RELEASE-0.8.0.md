# SmartVault v0.8.0 · Universal File Conversion Update

**Experimental source candidate · 0.8.0+8 · unreleased · CI and device checks pending**

## 1. Implementation summary

Stage 8 adds a File Converter with shared format detection, per-file capabilities, validation, image preview, settings, presets and a batch planner. Home, Tools, Workspace, Favorites, Recent Files and Document Studio provide entry points. The existing Operation Manager runs individual exports through the document publication service. There is no second queue.

The core image and batch paths are implemented in source. Media and document coverage is partial. All runtime behavior below needs verification. A listed format means a code path exists, subject to file contents and available codecs.

**Manual upload** to the private experimental repository requires the 28 files below if it already matches the local v0.7.0 baseline. Preserve relative paths, including the Kotlin folder. If the previous Studio fixes are absent there, synchronize that baseline too. Exclude build directories, .dart_tool and media executables. Git status includes older work and does not isolate this update.

## 2. Newly created files

- `lib/features/conversion/model.dart`
- `lib/features/conversion/engine.dart`
- `lib/features/conversion/pictures.dart`
- `lib/features/conversion/batch.dart`
- `lib/features/conversion/converter.dart`
- `lib/features/conversion/configure.dart`
- `lib/features/conversion/media.dart`
- `lib/features/conversion/wave.dart`
- `android/app/src/main/kotlin/com/example/smartvault/LocalMedia.kt`
- `test/features/conversion/conversion_test.dart`
- `THIRD_PARTY_NOTICES.md`
- `RELEASE-0.8.0.md`

## 3. Modified files

- `pubspec.yaml`
- `lib/main.dart`
- `lib/ui/vault_page.dart`
- `lib/ui/vault_shell.dart`
- `lib/features/workspace/workspace.dart`
- `lib/features/studio/document_job.dart`
- `lib/features/studio/studio.dart`
- `lib/features/dashboard/dashboard_screen.dart`
- `lib/features/operations/operation_models.dart`
- `lib/features/operations/operation_center_screen.dart`
- `lib/features/operations/operation_reconciliation_service.dart`
- `android/app/src/main/kotlin/com/example/smartvault/MainActivity.kt`
- `README.md`
- `CHANGELOG.md`
- `ROADMAP.md`
- `FEATURES.md`

## 4. Deleted or renamed files

None in the Stage 8 source changes.

## 5. Dependencies and licenses

No new packages or assets. Existing image, archive and xml use MIT, pdf uses Apache-2.0, pdfrx uses MIT, crypto uses BSD-3-Clause and Noto Sans uses OFL 1.1. Review [third-party notices](THIRD_PARTY_NOTICES.md) for the native engine and optional multimedia programs.

## 6. Native libraries and build requirements

Retain the existing Flutter 3.50+ and Dart 3.14+ setup, Android JDK 17 and Kotlin toolchain, Windows C++ desktop toolchain, Studio fonts and PDFium native build hooks. CI needs artifact access for those hooks. No new shared library, Windows plugin, ABI split or build-time FFmpeg requirement. Android uses a Kotlin method channel and platform media APIs. Test each shipped architecture.

For optional Windows media, place only a trusted, independently maintained installation at `%ProgramFiles%\FFmpeg\bin` with ffmpeg.exe and ffprobe.exe. Use **Check installed FFmpeg** each session. Version and capability checks do not authenticate binaries. No downloads, PATH search or commercial activation. Review the actual build's LGPL, GPL or nonfree configuration before redistribution. SmartVault ships none of these programs.

## 7. Image conversion compatibility matrix

| Input on both platforms | Available output | Limitations |
|---|---|---|
| JPEG/JPG, PNG, BMP, still WebP | JPEG, PNG, BMP, WebP, GIF, TIFF, ICO or PDF | PDF uses Studio's photo layout and bypasses pixel settings |
| GIF and animated WebP | Same seven still image types | One selected frame, no animation preservation |
| Single TIFF/TIF or ICO | Same seven still image types | One page or size only |
| HEIC, AVIF, RAW, multi-page TIFF, multi-size ICO, animated PNG | Unsupported | No automatic fallback |

Images are limited to 32 MiB and 16 million pixels across at most 250 frames. ICO output is limited to 256 pixels per side. Pixel conversions apply EXIF orientation and remove metadata and profiles. Alpha is retained where supported. JPEG, BMP and palette GIF flatten against white, navy or black. WebP supports lossy or lossless encoding. JPEG quality and PNG compression effort are separate. Resize options include fit, percent, custom dimensions, thumbnail and resolution presets. Enlargement is opt-in. Preview encodes only the first image. Size savings vary.

## 8. Audio conversion compatibility matrix

| Input | Output | Runtime |
|---|---|---|
| PCM16 little-endian WAV, mono or stereo, 8–192 kHz | PCM16 WAV | Both platforms, trim, mix and linear resampling |
| AAC in compatible local MP4, MOV, M4A or AAC files | M4A | Android stream copy if the device can read the track |
| Supported WAV, MP3, AAC, M4A, FLAC, Ogg Vorbis, Opus or video audio track | MP3 via libmp3lame, AAC/ADTS or M4A via AAC, FLAC, Ogg via libvorbis, Opus via libopus, WAV via pcm_s16le | Optional Windows FFmpeg with matching decoder, encoder and container support |

Bitrate applies to lossy encoders. Opus controls omit sample rate. Lossless output cannot restore information lost in the source. Unsupported channel layouts and bitrate combinations may fail.

## 9. Video conversion compatibility matrix

| Input | Output | Controls |
|---|---|---|
| Android MP4 or MOV with AVC and optional AAC | MP4 with copied streams or M4A from AAC | Trim from a preceding sync sample, mute or extract audio |
| Windows MP4, MOV, MKV, WebM or AVI with a detected decoder | MP4 with libx264 and optional AAC, WebM with libvpx-vp9 and optional libopus | Optional FFmpeg, scale, bitrate, FPS, trim and mute |
| Same Windows sources | One PNG or a supported audio output | Frame at selected start time or audio extraction |

Only the first applicable tracks are used. No subtitles or chapter preservation. Container names alone cannot guarantee decoding. The Windows process has a one-hour timeout. No exact output size guarantee.

## 10. Document conversion compatibility matrix

| Input | Output | Limits |
|---|---|---|
| UTF-8 TXT or Markdown up to 1 MiB | A4 PDF or editable DOCX, Markdown also to TXT | Literal syntax, supported font glyphs only for PDF, 30,000 characters in one DOCX block |
| Supported still photos | PDF | One photo per export. Use Studio for combining pages |
| Unencrypted PDF up to 100 MiB and 1,000 pages | JPEG or PNG of one selected page, or TXT of existing text | 72–300 DPI choices, 12 MP render limit, no OCR |
| DOCX or PPTX up to 24 MiB | TXT | Studio's supported text subset, no fidelity guarantee |

Text exports are limited to 1 MiB. No HTML rendering, macro execution, PDF unlocking, Office-to-PDF layout conversion or scanned-text recognition.

## 11. Android and Windows differences

Android uses the picker or accessible shared storage. Picker cache copies can expire and require a separate writable output folder. Keep the app in the foreground. Windows also accepts dropped files. Its optional processes unlock additional formats only after opt-in. Without them Windows retains images, documents and PCM WAV.

## 12. Hardware acceleration

No dedicated GPU or hardware codec path. Android copies compressed samples. Windows requests software encoders. There is no hardware detection claim or acceleration switch.

## 13. File safety mechanisms

The planner checks signatures, normalizes names, protects input paths, detects duplicate targets and requires explicit replacement review. It rechecks source size and modification time, stages in an exclusive destination-side workspace, checks output structure and uses hashes and the existing guarded publication path. Space checks use the reported Android or matching Windows volume when available. Other volumes rely on filesystem errors. Media is capped at 2 GiB and generated non-media files at 100 MiB. Temporary file cleanup is conservative when ownership cannot be confirmed.

Android opens local file descriptors. Windows uses structured process arguments, fixed demuxers, a [local file protocol restriction](https://ffmpeg.org/ffmpeg-protocols.html) and disabled MOV external references. No conversion upload service. Local preferences contain paths and settings. Treat untrusted files and third-party decoders with care. Timestamp and path checks cannot eliminate every concurrent filesystem race.

## 14. Performance optimizations

Inspect prefixes before full processing. Run pixel work in isolates, process PCM in 4,096-frame chunks and stream video through native tools. Queue one job per file. Progress uses stages, available frame counts or encoder time. Full image decodes, previews, document rendering and hashing can still be expensive. Cancellation may wait for a synchronous codec call.

## 15. Automated tests added

The new test file covers synthetic signatures and corruption, Unicode and unsafe names, common outputs, invalid options, seven image round trips, alpha, EXIF orientation, input preservation, PCM conversion and cancellation, Windows argument construction, editable DOCX, stored presets and history, conflict handling and a queued low-space failure after success. The Windows filesystem cases use disposable directories. These tests have not run locally.

## 16. Unsupported or partially implemented features

- Batches support up to 50 files with common settings. Folder selection is direct only. Saving beside originals maintains their locations. A separate destination is flat. No recursive tree mirror or single atomic batch rollback.
- Up to 40 named presets and 100 recent conversion records. Operations supplies status and timing while its entries remain available. No automatic resume of interrupted encoders, batch-wide pause or guaranteed background processing.
- No animation re-encoding, arbitrary crop editor, high-bit-depth or color-profile preservation, exact target-size mode, audio normalization, track merging, subtitle conversion, advanced video editing or Android video transcoding.
- No end-to-end native media, cross-device, accessibility, performance or visual regression verification yet.

## 17. Checks not performed locally

No Flutter or Dart SDK analysis, Flutter tests, Kotlin compilation, APK, Windows build, application launch or installed media backend execution. The standalone parser and formatter checks syntax only. Existing CI workflows are unchanged. The five previously reported Windows Studio queue failures still need a fresh CI result.

## 18. Manual testing checklist

- [ ] Upload the candidate privately. Require formatting, analysis, full tests including Studio and conversion, APK and Windows release builds to succeed.
- [ ] Launch on Android and Windows. Check compact and wide screens, keyboard focus, large text, navigation, picker cancellation and Windows drops.
- [ ] Convert transparent, rotated, animated, malformed, oversized and Unicode-named samples. Inspect dimensions, orientation, alpha, frame choice, metadata and original hashes in independent viewers.
- [ ] Review multi-file names, skip, keep both, confirmed replacement, locked targets, low space, denied access, changed inputs and cancellation. Confirm no unintended publication or leftover owned staging files.
- [ ] Reopen PDF and DOCX exports independently. Check scanned, encrypted, unsupported glyph and damaged inputs. Compare extracted text.
- [ ] Play WAV and native Android track copies. Check sync, rotation and trim boundaries. Test Windows with absent, incomplete and trusted compatible FFmpeg installations. Check codecs, duration, mute, audio extraction and PNG export.
- [ ] Interrupt work, reopen the app and check Operations recovery, remaining files, retry, history clearing and saved presets. Monitor memory, heat and responsiveness.
- [ ] Recheck browsing, favorites, archives, copy and move, Trash, recovery, storage scanning, duplicate finding and Document Studio before public transfer.

## 19. Recommended Git commit message

`feat: add local File Converter and queued batch exports for SmartVault v0.8.0`

## 20. Draft v0.8.0 release notes

SmartVault adds a local File Converter for resizing and compressing photos, exporting document text and PDF pages, and processing PCM WAV audio. Review batch names, save presets and follow exports in Operations. Android can copy supported AVC and AAC tracks. Additional Windows audio and video conversions depend on a separate compatible FFmpeg installation. This experimental candidate is awaiting build and device verification.
