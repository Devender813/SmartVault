# SmartVault Drop · protocol 2

**Experimental source update for v0.10.0. Install matching builds on both devices.** Earlier Drop versions use a different handshake. Compatibility, animation quality and native hotspot behavior need verification.

## Animation update for an existing protocol 2 installation

If your repository already has the working protocol 2 update, upload these five files at their existing paths. The first file is new.

- `lib/features/drop/phone_transfer.dart`
- `lib/features/drop/drop_page.dart`
- `lib/features/drop/radar.dart`
- `test/features/drop/drop_test.dart`
- `DROP-UPDATE.md`

Install the updated build on both Android phones to see both sides. After approval, cards travel up on the sender and down on the receiver. Each phone follows its own byte count. Touching the phones together does not initiate a transfer. The existing connection, approval and verification steps are unchanged.

## Phone to PC or another phone

1. Connect both devices to the same trusted Wi-Fi or hotspot. Internet access is unnecessary.
2. On the sending phone choose **Select files** or **Add folder**, then **Share nearby**. This advertises availability only. Files stay local until approval.
3. On the PC or second phone tap **Find devices**, select the phone by its temporary number and choose a receiving folder. This opens the connection from the receiving device. A PC can download this way even when its firewall blocks incoming TCP connections, provided outbound TCP is allowed and the phone is reachable.
4. Compare both lines on both screens. Confirm only if the eight digits and all six groups of the certificate fingerprint match. Review and accept the files on the receiver.

The opposite connection direction also works in source. Choose **Receive** and a folder on one device, then select that device on the sender. Use this path for Windows to Android, or when the phone hosting files cannot accept connections. Both devices must approve every new session. No cloud services, persistent trusted peers or automatic file opening.

## Offline setup

On supported Android 13+ phones tap **Create offline hotspot** and allow Nearby devices. Join the displayed Wi-Fi name and password from Windows or the other phone. Stay connected if the OS reports no internet. Keep the hosting app foregrounded. Reopen Drop on the joining device after changing networks and start the steps above. Use **Stop hotspot** when finished. Leaving the page releases the app's reservation. Another app can hold its own reservation.

The [Android local-only hotspot API](https://developer.android.com/develop/connectivity/wifi/localonlyhotspot) requires Wi-Fi support and can be unavailable during tethering or under device policy. Older Android versions can use a system hotspot or a shared router. This update does not implement Bluetooth or Wi-Fi Direct. Offline still requires a local link.

## Connection problems

- Automatic discovery uses UDP 42681. If the phone is missing on Windows, open **Manual connection** on both devices. Enter the phone IP on Windows and use **Receive from IP**. Drop attempts a direct discovery query. If UDP is blocked, enter the displayed manual key from the phone. Always compare both lines afterwards.
- Both devices must have reachable private IPv4 addresses. Guest isolation and VPN routing can block transfers. Drop prioritizes Wi-Fi and hotspot adapters, uses a matching local address where unambiguous and otherwise lets the OS route the connection. To override, stop sharing availability, select the interface in Manual connection and start sharing again.
- Keep Windows Firewall enabled. Allow SmartVault only on trusted private networks if necessary. Do not forward ports on the router. If both devices are listening to receive, choose files and start sharing on one of them instead.
- The device animation indicates availability and transfer direction. The ring uses actual byte counts. Completion follows the verification and commit exchange. With reduced motion, the interface uses static states. After lost confirmation inspect the destination before retrying.

## Upload from the latest v0.10.0 baseline

For the older baseline without protocol 2, include all 14 files with these paths. The previous search test fix remains separate if the private repository still lacks it. No package, version or workflow change.

- `lib/features/drop/radar.dart`
- `lib/features/drop/phone_transfer.dart`
- `DROP-UPDATE.md`
- `lib/features/drop/protocol.dart`
- `lib/features/drop/session.dart`
- `lib/features/drop/transfer.dart`
- `lib/features/drop/drop_page.dart`
- `test/features/drop/drop_test.dart`
- `android/app/src/main/AndroidManifest.xml`
- `android/app/src/main/kotlin/com/example/smartvault/MainActivity.kt`
- `README.md`
- `FEATURES.md`
- `RELEASE-0.10.0.md`
- `CHANGELOG.md`

## Verification pending

- On two Android phones, send a small photo and a large video. Swap roles and repeat. Pause and resume the video on the sender. Confirm the success check appears only after verification, even at 100%. Test **Done** and **Open folder**. Enable reduced motion and repeat to check the static display.

- Run existing CI, including adapter ranking, advertisement validation, reduced-motion selection, TLS loopback in both directions, refusal, interruption, integrity and cleanup tests.
- Verify Windows → Android, Android → Windows and Android → Android on Wi-Fi and with mobile data disabled on a local-only hotspot. Repeat with Windows inbound TCP blocked and manual IP when broadcast is filtered.
- Exercise hotspot permission denial, wrong interface, Wi-Fi loss, cancellation, screen backgrounding, mismatched fingerprints, receiver decline, large folders and locked destinations. Compare independent file hashes and check for unintended outputs.
- Check that phone and desktop animations remain smooth, selected devices move to the center, the progress ring reflects actual bytes and failed transfers never show the success checkmark.
