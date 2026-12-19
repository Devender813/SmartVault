import 'dart:async';

import 'package:flutter/services.dart';

import 'phone_transfer.dart';
import 'protocol.dart';
import 'radar.dart';

import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';

import '../../main.dart';
import '../../ui/vault_design.dart';
import '../dashboard/dashboard_service.dart';
import '../files/file_picker_service.dart';
import '../files/android_storage_permission.dart';
import '../workspace/workspace.dart' show destination, Workspace;
import '../search/search_engine.dart';
import 'session.dart';

Future<void> openDrop(BuildContext c, List<String> paths) async {
  await Navigator.push<void>(
    c,
    MaterialPageRoute(builder: (_) => DropPage(paths: paths)),
  );
}

class DropPage extends StatefulWidget {
  final List<String> paths;
  const DropPage({super.key, this.paths = const []});
  @override
  State<DropPage> createState() => _DropPageState();
}

class _DropPageState extends State<DropPage> with WidgetsBindingObserver {
  late final DropSession session;
  late final selection = widget.paths.toSet();
  final ip = TextEditingController(), keyField = TextEditingController();
  final scroll = ScrollController();
  bool picking = false;
  bool wasMoving = false, wasComplete = false;
  bool get phonePeer => Platform.isAndroid && session.peerPlatform == 'Android';
  bool get showingFlight =>
      phonePeer && (session.clock.isRunning || session.complete);
  Future<void> feedback(bool success) async {
    try {
      if (success) {
        await HapticFeedback.mediumImpact();
      } else {
        await HapticFeedback.lightImpact();
      }
    } on PlatformException {
      /* Optional on this device. */
    } on MissingPluginException {
      /* No haptic engine. */
    }
  }

  void openReceived() {
    final path = session.output;
    if (path == null) return;
    session.off();
    Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => Workspace(initial: path)),
    );
  }

  void finishTransfer() {
    if (!session.receiving) selection.clear();
    session.say(session.enabled ? 'Ready' : 'Offline');
  }

  String lastPrompt = '';
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    session = DropSession(OperationManagerScope.read(context))
      ..addListener(changed)
      ..load();
  }

  void changed() {
    if (!mounted) return;
    final moving = session.clock.isRunning;
    final success = session.complete;
    if (phonePeer && ((moving && !wasMoving) || (success && !wasComplete))) {
      if (scroll.hasClients) scroll.jumpTo(0);
      if (!MediaQuery.disableAnimationsOf(context))
        unawaited(feedback(success));
    }
    wasMoving = moving;
    wasComplete = success;
    if (lastPrompt != session.prompt) {
      lastPrompt = session.prompt;
      keyField.clear();
      if (scroll.hasClients) scroll.jumpTo(0);
    }
    setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if ((state == AppLifecycleState.paused ||
            state == AppLifecycleState.detached ||
            state == AppLifecycleState.hidden) &&
        !picking) {
      session.off();
      if (session.hotspotName != null || session.creatingHotspot)
        session.stopHotspot();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    session.dispose();
    keyField.dispose();
    ip.dispose();
    scroll.dispose();
    super.dispose();
  }

  void info(String text) {
    if (mounted)
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> choose(String kind) async {
    if (picking || session.busy) return;
    if (kind == 'Receive') session.folder = null;
    picking = true;
    if (session.visible) session.hide();
    if (session.enabled) session.say('Ready');
    try {
      if (kind == 'Files') {
        final list = await FilePickerService.pickFiles();
        if (mounted && list != null)
          setState(() => selection.addAll(list.paths.whereType<String>()));
      } else {
        if (Platform.isAndroid &&
            !await AndroidStoragePermission.hasAllFilesAccess()) {
          info('Enable shared storage access, then choose the folder again.');
          await AndroidStoragePermission.openSettings();
          return;
        }
        if (!mounted) return;
        final dir = await destination(
          context,
          session.folder ?? PathGuard.androidStorageRoot,
        );
        if (mounted && dir != null)
          setState(() {
            if (kind == 'Receive') {
              session.folder = dir;
            } else {
              selection.add(dir);
            }
          });
      }
    } catch (_) {
      info('Could not access this selection.');
    } finally {
      picking = false;
      if (mounted &&
          !session.enabled &&
          (selection.isNotEmpty || session.folder != null))
        await session.network();
    }
  }

  Future<void> notices(bool enable) async {
    try {
      final ok = await platformDrop.invokeMethod<bool>(
        'dropNotifications',
        enable,
      );
      info(
        ok != true
            ? 'Notifications unavailable'
            : enable
            ? 'Transfer notifications enabled'
            : 'Transfer notifications off',
      );
    } catch (_) {
      info('Notifications unavailable');
    }
  }

  String size(int n) => DashboardService.formatBytes(n);
  Widget panel(String title, List<Widget> items) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: GlassPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: Vault.heading),
          const SizedBox(height: 10),
          ...items,
        ],
      ),
    ),
  );

  Future<void> selectPeer(Peer p) async {
    if (p.busy || session.busy) return;
    if (p.sharing && session.folder == null) await choose('Receive');
    if (!mounted || p.sharing && session.folder == null) return;
    if (!p.sharing && selection.isEmpty) await choose('Files');
    if (!mounted || !p.sharing && selection.isEmpty) return;
    await session.connect(p.ip, selection.toList(), pull: p.sharing, device: p);
  }

  Future<void> receive() async {
    await choose('Receive');
    if (mounted && session.folder != null && !session.busy)
      await session.listen();
  }

  Widget overview() {
    final s = session;
    if (showingFlight)
      return PhoneTransfer(s, onDone: finishTransfer, onOpen: openReceived);
    return panel(s.status, [
      DropRadar(s, selectPeer),
      Text(
        s.clock.isRunning
            ? '${size(s.done)} of ${size(s.total)} · ${s.total == 0 ? 0 : (s.done * 100 / s.total).floor()}% · ${size(s.speed.round())}/s${s.speed > 0 ? " · ~${((s.total - s.done) / s.speed).ceil()} s left" : ""}'
            : s.busy
            ? '${s.peerPlatform} · ${s.peer}'
            : s.enabled
            ? '${s.alias} · ${s.local}'
            : 'Same Wi-Fi or hotspot. No internet needed.',
        textAlign: TextAlign.center,
        style: Vault.caption,
      ),
      if (s.hint.isNotEmpty) Text(s.hint, style: Vault.caption),
      if (s.code.isNotEmpty) ...[
        const SizedBox(height: 10),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            s.code,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'monospace',
              fontWeight: FontWeight.bold,
              color: Vault.highlight,
              fontSize: 16,
              height: 1.5,
            ),
          ),
        ),
        const Text(
          'Check both lines on the other screen. Decline if anything differs.',
          textAlign: TextAlign.center,
        ),
      ],
      if (s.prompt.isNotEmpty) ...[
        if (s.prompt == 'accept' || s.prompt == 'match' && !s.receiving) ...[
          Text(
            '${s.offer.length} entries · ${size(s.total)}${s.receiving ? "\nSave inside ${s.folder}" : ""}',
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 148),
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: s.offer.length,
              itemBuilder: (_, i) {
                final item = s.offer[i];
                return Text(
                  '${item.folder ? "Folder" : size(item.size)}   ${item.name}',
                  textDirection: TextDirection.ltr,
                );
              },
            ),
          ),
        ],
        if (s.prompt == 'manual')
          TextField(
            controller: keyField,
            autocorrect: false,
            enableSuggestions: false,
            decoration: const InputDecoration(
              labelText: 'Manual key from the other device',
            ),
          ),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 10,
          children: [
            FilledButton(
              onPressed: () =>
                  s.reply(s.prompt == 'manual' ? keyField.text.trim() : 'yes'),
              child: Text(
                s.prompt == 'accept'
                    ? 'Accept files'
                    : s.prompt == 'manual'
                    ? 'Connect'
                    : s.receiving
                    ? 'Codes match'
                    : 'Codes match · Send',
              ),
            ),
            TextButton(
              onPressed: () => s.reply(''),
              child: const Text('Decline'),
            ),
          ],
        ),
      ] else if (s.busy && !s.committing)
        TextButton(onPressed: s.cancel, child: const Text('Cancel transfer')),
      if (s.busy && s.status == 'Sending' && !s.receiving)
        TextButton(
          onPressed: s.togglePause,
          child: Text(
            s.token?.paused == true
                ? 'Resume · automatic after 45 s'
                : 'Pause sending',
          ),
        ),
      if (s.output != null)
        TextButton(
          onPressed: openReceived,
          child: const Text('Open receiving folder'),
        ),
      if (!s.busy && !s.starting && !s.creatingHotspot) ...[
        const SizedBox(height: 12),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 6,
          children: [
            if (Platform.isAndroid && selection.isNotEmpty && !s.sharing)
              FilledButton.icon(
                onPressed: () => s.listen(selection.toList()),
                icon: const Icon(Icons.near_me_outlined),
                label: Text('Share nearby (${selection.length})'),
              ),
            FilledButton.icon(
              onPressed: () => choose('Files'),
              icon: const Icon(Icons.add),
              label: Text(
                Platform.isAndroid && selection.isNotEmpty
                    ? 'Add files'
                    : 'Select files',
              ),
            ),
            OutlinedButton.icon(
              onPressed: receive,
              icon: const Icon(Icons.south),
              label: const Text('Receive'),
            ),
            if (!s.enabled)
              TextButton(
                onPressed: s.network,
                child: const Text('Find devices'),
              ),
            if (s.enabled)
              TextButton(onPressed: s.off, child: const Text('Disconnect')),
          ],
        ),
        if (Platform.isAndroid) ...[
          if (s.hotspotName != null)
            SelectableText(
              'Join this Wi-Fi on the other device\n${s.hotspotName}\nPassword · ${s.hotspotPassword}',
              textAlign: TextAlign.center,
            ),
          Wrap(
            alignment: WrapAlignment.center,
            children: [
              TextButton.icon(
                onPressed: s.hotspot,
                icon: const Icon(Icons.wifi_tethering),
                label: Text(
                  s.hotspotName == null
                      ? 'Create offline hotspot'
                      : 'Stop hotspot',
                ),
              ),
              if (s.hotspotName == null)
                TextButton(
                  onPressed: () async {
                    try {
                      await platformDrop.invokeMethod<bool>('dropWifi');
                    } catch (_) {
                      info('Open Wi-Fi in Settings.');
                    }
                  },
                  child: const Text('Join Wi-Fi'),
                ),
            ],
          ),
        ] else
          const Text(
            'Offline? Join the phone’s hotspot in Windows Wi-Fi settings.',
            style: Vault.caption,
            textAlign: TextAlign.center,
          ),
      ],
      if (s.starting || s.creatingHotspot) const LinearProgressIndicator(),
    ]);
  }

  Widget receivePanel() {
    final s = session;
    return panel('Nearby devices', [
      if (s.nearby.peers.isEmpty)
        const Text(
          'Select files and tap Share nearby on one device. Tap its name on the other to receive.',
          style: Vault.caption,
        ),
      for (final p in s.nearby.peers.values)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(
            p.platform == 'Android'
                ? Icons.phone_android
                : Icons.desktop_windows,
          ),
          title: Text(p.name),
          subtitle: Text('${p.platform} · ${p.ip}'),
          trailing: Text(
            p.busy
                ? 'Busy'
                : p.sharing
                ? 'Receive'
                : 'Send',
          ),
          onTap: p.busy ? null : () => selectPeer(p),
        ),
      if (s.folder != null)
        Text('Receiving in ${s.folder}', style: Vault.caption),
      if (s.visible)
        TextButton(
          onPressed: () {
            s.hide();
            s.say('Ready');
          },
          child: const Text('Stop sharing availability'),
        ),
      if (s.enabled)
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: const Text('Manual connection'),
          children: [
            if (s.visible)
              SelectableText(
                'My IP · ${s.local}\nManual key · ${groupedKey(s.pin)}',
              ),
            if (s.addresses.length > 1 && !s.visible)
              DropdownButton<String>(
                isExpanded: true,
                value: s.local,
                items: [
                  for (final a in s.addresses)
                    DropdownMenuItem(value: a, child: Text('Interface $a')),
                ],
                onChanged: (v) => setState(() {
                  s.local = v;
                  s.preferred = v;
                }),
              ),
            TextField(
              controller: ip,
              decoration: const InputDecoration(
                labelText: 'Other device IPv4 address',
              ),
            ),
            Wrap(
              children: [
                TextButton(
                  onPressed: () =>
                      s.connect(ip.text.trim(), selection.toList()),
                  child: const Text('Send to IP'),
                ),
                TextButton(
                  onPressed: () async {
                    if (s.folder == null) await choose('Receive');
                    if (mounted && s.folder != null)
                      await s.connect(ip.text.trim(), [], pull: true);
                  },
                  child: const Text('Receive from IP'),
                ),
              ],
            ),
          ],
        ),
      if (!s.complete &&
          s.peer != null &&
          s.enabled &&
          (s.lastPull || selection.isNotEmpty && !s.receiving))
        TextButton(
          onPressed: () =>
              s.connect(s.peer!, selection.toList(), pull: s.lastPull),
          child: Text('Retry ${s.peer}'),
        ),
      if (Platform.isAndroid)
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: const Text('Notifications'),
          children: [
            for (final enable in [true, false])
              TextButton(
                onPressed: () => notices(enable),
                child: Text(
                  enable ? 'Enable notifications' : 'Disable notifications',
                ),
              ),
          ],
        ),
    ]);
  }

  Widget sendPanel() {
    final s = session;
    return panel('Send', [
      Text(
        Platform.isWindows
            ? 'Drag files or folders here.'
            : 'Tap Share nearby, then choose this phone on the other device.',
        style: Vault.caption,
      ),
      if (selection.isNotEmpty && !Platform.isAndroid)
        FilledButton.icon(
          onPressed: () => s.listen(selection.toList()),
          icon: const Icon(Icons.near_me_outlined),
          label: Text('Share nearby (${selection.length})'),
        ),
      Wrap(
        spacing: 6,
        children: [
          ActionChip(
            label: const Text('Add folder'),
            onPressed: () => choose('Folder'),
          ),
          if (selection.isNotEmpty)
            TextButton(
              onPressed: () {
                if (s.sharing) s.hide();
                setState(selection.clear);
              },
              child: const Text('Clear'),
            ),
        ],
      ),
      for (final path in selection.take(6))
        ListTile(
          dense: true,
          title: Text(PathGuard.basename(path)),
          subtitle: Text(path, maxLines: 1, overflow: TextOverflow.ellipsis),
          trailing: IconButton(
            onPressed: () {
              if (s.sharing) s.hide();
              setState(() => selection.remove(path));
            },
            icon: const Icon(Icons.close),
          ),
        ),
      if (selection.length > 6)
        const Text('Review the full list before sending.'),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final s = session;
    return Scaffold(
      appBar: AppBar(title: const Text('SmartVault Drop')),
      body: SafeArea(
        child: DropTarget(
          enable: Platform.isWindows && !s.busy && !s.starting,
          onDragDone: (e) {
            if (s.sharing) s.hide();
            if (s.enabled) s.say('Ready');
            setState(() => selection.addAll(e.files.map((f) => f.path)));
          },
          child: LayoutBuilder(
            builder: (_, b) => ListView(
              controller: scroll,
              padding: showingFlight
                  ? const EdgeInsets.only(bottom: 18)
                  : const EdgeInsets.all(18),
              children: [
                overview(),
                if (!showingFlight &&
                    !s.busy &&
                    !s.starting &&
                    !s.creatingHotspot) ...[
                  if (b.maxWidth >= 760)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: sendPanel()),
                        const SizedBox(width: 14),
                        Expanded(child: receivePanel()),
                      ],
                    )
                  else ...[
                    sendPanel(),
                    receivePanel(),
                  ],
                  if (s.history.isNotEmpty)
                    panel('Transfer history', [
                      TextButton(
                        onPressed: s.clear,
                        child: const Text('Clear history'),
                      ),
                      for (final h in s.history)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(h, style: Vault.caption),
                        ),
                    ]),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
