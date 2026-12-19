# SmartVault v0.10.0 · Advanced Search and SmartVault Drop

**Local experimental candidate · 0.10.0+10 · awaiting CI, security review and device checks**

## 1. Implemented features

### Advanced Search

Open Home search, the Windows sidebar, Ctrl+K or the advanced icon beside Workspace's existing quick filter. The global scope uses Windows drive letters A–Z or Android internal shared storage. Choose a folder to limit recursive scanning. Use combined case-insensitive name and content filters, category, extension list, file or folder type, byte limits and inclusive local modification dates. A blank name is allowed when a filter is active.

An isolated worker streams matches after a 340 ms debounce. Stop cancels the worker. Results highlight the filename match. Sort by relevance, name, size or date. Switch between list and grid, preview a file, open its location or select multiple entries for Copy, Move or Drop. Copy and Move use the existing Operation Manager. Actions recheck file metadata.

Search reads UTF-8 TXT, MD, CSV, JSON, XML, LOG, YAML, YML, INI, Dart, TSV and SRT. Document Studio supplies bounded DOCX and PPTX text extraction. Contents are read only when requested. File input limit for content search is 1 MiB. No persistent file contents or full disk index. A saved metadata query can prioritize up to 12 parent folders and scans them again. Up to 30 recent and 30 saved criteria are retained locally, including typed content queries. Remove a suggestion with its delete control.

### SmartVault Drop

**SmartVault Drop** requires the updated build on both devices. On the sender choose **Select files** and **Share nearby**. On the receiving phone or PC tap **Find devices**, select the sender and choose a folder. Compare both verification lines on the two screens before confirming. Review the file list and accept on the receiver. Keep both devices awake. See the [Drop update](DROP-UPDATE.md) for offline setup, manual IP and alternate directions.

Transfers preserve the selected tree, including empty directories. The progress ring shows bytes, average throughput and estimated time. Sender pause operates between chunks with automatic resume after 45 seconds. Cancel is available before final commit. Retry repeats the selection with fresh verification. Transfer history holds up to 50 local entries including time, IP, byte count, outcome and successful receiving path. Clear history does not remove files.

Drop checks Operation Manager startup, outstanding recovery and active work before starting. The live connection has its own progress and history because it cannot be replayed from a persisted operation after the peer leaves. New pages reuse the existing glass panels, color palette and system or app reduced-motion setting. Native Windows controls remain unchanged.

## 2. Upload inventory

The baseline was the local 0.8.0+8 tree. If your private repository already contains that baseline, upload the following **23 files** with their relative paths intact. Earlier local edits also appear in Git status. Do not upload .dart_tool, build outputs, credentials or the .git folder.

### Added

- `DROP-UPDATE.md`
- `lib/features/drop/radar.dart`
- `lib/features/search/search_engine.dart`
- `lib/features/drop/protocol.dart`
- `lib/features/drop/transfer.dart`
- `lib/features/drop/session.dart`
- `lib/features/drop/drop_page.dart`
- `test/features/search/search_test.dart`
- `test/features/drop/drop_test.dart`
- `RELEASE-0.10.0.md`

### Modified

- `lib/features/workspace/location_search.dart`
- `lib/features/workspace/workspace.dart`
- `lib/features/dashboard/dashboard_screen.dart`
- `lib/ui/vault_shell.dart`
- `lib/ui/vault_page.dart`
- `android/app/src/main/AndroidManifest.xml`
- `android/app/src/main/kotlin/com/example/smartvault/MainActivity.kt`
- `pubspec.yaml`
- `README.md`
- `CHANGELOG.md`
- `ROADMAP.md`
- `FEATURES.md`
- `THIRD_PARTY_NOTICES.md`

No files were removed or renamed from the existing application. No workflow changes, commit, push or release. The old Stage 10 Privacy and Security checklist remains in the roadmap as unscheduled future work.

## 3. Dependencies and platform requirements

Added [basic_utils 5.8.2](https://pub.dev/packages/basic_utils/versions/5.8.2) under MIT for ephemeral RSA key pairs and X.509 certificate creation. It brings Pointy Castle transitively. Existing crypto handles SHA-256. Existing file_picker, desktop_drop, shared_preferences and path_provider support selection, preferences and cache paths. Flutter resolves the final transitive dependency graph in CI. No additional native binaries or development tools.

Use a trusted private IPv4 LAN with direct client communication. Automatic discovery uses UDP broadcast on 42681. Transfers use TCP 42681. Manual IP bypasses blocked broadcast only. No account, cloud relay, internet service or router port forwarding is needed. Guest isolation, VPNs, routed firewalls and restrictive access points may prevent communication.

- **Windows** may request firewall access. Allow SmartVault on a trusted Private network only. Keep public access disabled. No automatic firewall edits. Choose the correct interface when several adapters are present.
- **Android** uses INTERNET for LAN sockets and requests [local network access](https://developer.android.com/privacy-and-security/local-network-permission) on Android 17+ when targeting API 37+. Android 13+ can request Nearby devices for an optional local-only hotspot. Shared folders use existing storage authorization. The picker may return a temporary copy. Optional low-priority completion or stop notifications use a channel on API 26+ and [notification permission](https://developer.android.com/develop/ui/views/notifications/notification-permission) on API 33+. No foreground service, location permission or background receiving mode.

## 4. Security architecture

1. Sharing or receiving enables a TCP listener on a selected private interface. Discovery broadcasts temporary alias, platform, availability, direction and a public certificate fingerprint prefix. Treat advertisements as untrusted. They expire after about ten seconds. No file list or directory access is advertised.
2. The listening device creates a temporary RSA-2048 key and self-signed certificate. The connecting device checks a 96-bit SHA-256 fingerprint prefix during and after the [TLS handshake](https://api.dart.dev/dart-io/SecureSocket/secure.html). Discovery supplies a candidate fingerprint. Without discovery enter it manually. Both users must independently compare the full displayed fingerprint prefix and the eight-digit session code before confirming. Discovery alone cannot authenticate a device.
3. Only after pairing does the sender disclose relative names and sizes. The receiver must separately accept the manifest. Limits include one live session, six inbound attempts per 30 seconds, bounded control messages, 75-second prompts, 90-second socket inactivity limits, 2,000 entries, 32 levels, a 256 KiB control frame and 64 GiB aggregate file data.
4. Reject traversal, absolute paths, alternate streams, Windows reserved names, conflicting names, invalid parents, hidden items and links. A new destination-side staging directory contains exclusively created files. Receiver and sender compare streaming SHA-256 values. The receiver hashes staged bytes again and checks for unexpected entries. It requests a final commit before renaming to a unique **SmartVault Drop** folder. Existing same-named files remain separate. No automatic opening or execution.
5. Cleanup targets tracked files with matching digests and empty directories only. It leaves changed or unexpected contents for inspection. Disk checks use Android stats or a matching Windows volume where available. Other drives rely on write errors. No checks can prevent all races with another process changing files or permissions. Use a trusted destination.

## 5. Known limitations

- Search displays the first 2,000 matches, sorted within that set. The skipped count can include missing drive letters. Name matching uses lowercase substrings. Protected and dot-prefixed trees, other standard Windows user profiles, links and inaccessible entries are excluded. Mapped drive letters may depend on network access. UNC paths, SAF-only locations, PDF text, OCR, encrypted Office content and macros are unsupported. Results are snapshots. Refresh after external changes.
- Drop supports RFC 1918 IPv4 addresses. No IPv6, public-IP relay, Wi-Fi Direct or automatic device trust. A private address alone cannot establish identity. Discovery names may be spoofed. Check both screens. Local preferences contain history and are not a secure vault. The protocol has not undergone independent security review.
- Keep both pages open and devices awake. Leaving the page or backgrounding the app can terminate an unfinished session. Wi-Fi changes, storage revocation and app termination may require retry. No resumable partial downloads after disconnection. A lost final acknowledgment may mean the receiver already saved the batch. Inspect it before retrying.
- No merge into existing directories. Duplicate relative paths, selected roots with matching names, overly long Windows paths, hidden files or unsupported names require changing the selection. Unclean termination or unverifiable partial writes may leave a hidden .sv-drop- directory. Inspect it before manual removal.
- Neither platform build, Flutter analysis, automated tests nor live network behavior has been verified locally. The standalone Dart formatter checks parsing only. Check all previous tests, including the previously reported Studio queue failures.

## 6. Automated tests added

- **Search** covers combined criteria, case folding, inclusive boundaries, saved query round-trip, ranking, protected locations, content limits, unsupported types, cancellation before and during work, missing folders, malformed UTF-8, real DOCX extraction, hidden entries and deleted files.
- **Drop** covers private advertisements and expiry, certificate pin and code rejection, unsafe manifests, conflicts, byte limits, tampered digests, live sender pause and cancellation, preservation of unrelated files and cleanup. The Windows suite includes local TLS handshake rejection, folder streaming, invalid message order and an interrupted upload.
- Tests use synthetic inputs. Windows filesystem and loopback cases are platform-gated. Existing tests remain in place.

## 7. Manual checklist

- [ ] Run private CI including dependency resolution, formatting, analysis, full Flutter tests, Android APK and Windows release builds. Confirm existing Studio, conversion, archive, operation recovery and widget suites.
- [ ] On both platforms test empty and denied locations, one folder, several drives where available, Unicode names, date boundaries, text filters, malformed files, Office documents, cancellation, rapid typing, deleted hits, saved filters after restart and the 2,000-hit cap.
- [ ] Check list and grid at large text scales, multi-selection, copy and move conflicts, previews, Ctrl+K, touch navigation and reduced motion.
- [ ] Test Android → Windows, Windows → Android, Windows → Windows and Android → Android. Test multiple adapters, blocked broadcast with manual IP, device expiry, Windows firewall denial and Android network, storage and notification denials.
- [ ] Test wrong keys, mismatched verification lines, decline, timeouts, unexpected connections and cancellation. Verify no output appears before acceptance. Check that disabling discovery closes the listener.
- [ ] Send a zero-byte file, Unicode trees, empty folders, multiple files and a multi-gigabyte sample. Compare independent SHA-256 values. Verify originals and unrelated same-name targets remain unchanged.
- [ ] Exercise pause, automatic resume, low space, locked files, cancellation mid-stream, Wi-Fi loss, backgrounding, forced app closure and retry after lost acknowledgment. Check staging, history clearing, notifications and absence of automatic execution.
- [ ] Recheck Home, Workspace, favorites, Trash, ZIP, Document Studio, File Converter, Storage Analyzer, Duplicate Finder and existing Windows title bar controls before public transfer.
