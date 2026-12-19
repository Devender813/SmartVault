import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../ui/vault_design.dart';
import 'protocol.dart';
import 'session.dart';

class DropRadar extends StatefulWidget {
  final DropSession session;
  final ValueChanged<Peer> select;
  const DropRadar(this.session, this.select, {super.key});
  @override
  State<DropRadar> createState() => _RadarState();
}

class _RadarState extends State<DropRadar> with SingleTickerProviderStateMixin {
  late final AnimationController pulse = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 2800));
  bool reduced = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    reduced = MediaQuery.disableAnimationsOf(context);
    sync();
  }

  @override
  void didUpdateWidget(DropRadar old) {
    super.didUpdateWidget(old);
    sync();
  }

  void sync() {
    final s = widget.session;
    if (reduced || s.complete || !s.enabled || s.token?.paused == true) {
      pulse.stop();
    } else if (!pulse.isAnimating) {
      pulse.repeat();
    }
  }

  @override
  void dispose() {
    pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session, focused = s.busy || s.complete;
    final duration =
        reduced ? Duration.zero : const Duration(milliseconds: 420);
    final progress =
        s.total == 0 ? 0.0 : (s.done / s.total).clamp(0.0, 1.0).toDouble();
    final peers = s.nearby.peers.values.take(5).toList();
    return Center(
        child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: LayoutBuilder(builder: (context, box) {
              final w = box.maxWidth;
              final count = math.min(peers.length, w < 320 ? 3 : 5);
              final h = focused || count == 0 ? 164.0 : 296.0;
              final center = Offset(w / 2, h / 2);
              Widget badge(String id, String os, Offset point, String label,
                  VoidCallback? action, bool main) {
                final icon = os == 'Android'
                    ? Icons.phone_android_rounded
                    : os == 'Windows'
                        ? Icons.desktop_windows_rounded
                        : Icons.wifi_tethering_rounded;
                return AnimatedPositioned(
                    key: ValueKey(id),
                    duration: duration,
                    curve: Curves.easeInOutCubic,
                    left: point.dx - 43,
                    top: point.dy - 30,
                    width: 86,
                    height: 92,
                    child: TweenAnimationBuilder<double>(
                        duration: duration,
                        tween: Tween(begin: 0.0, end: 1.0),
                        curve: Curves.easeOutCubic,
                        builder: (_, v, child) => Opacity(
                            opacity: v,
                            child: Transform.translate(
                                offset: (center - point) * (.45 * (1 - v)),
                                child: Transform.scale(
                                    scale: .72 + .28 * v, child: child))),
                        child: Semantics(
                            button: action != null,
                            label: label,
                            child: InkWell(
                                borderRadius: BorderRadius.circular(24),
                                onTap: action,
                                child: Column(children: [
                                  Container(
                                      width: 60,
                                      height: 60,
                                      decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          gradient: LinearGradient(
                                              begin: Alignment.topLeft,
                                              end: Alignment.bottomRight,
                                              colors: main
                                                  ? [
                                                      Vault.accent,
                                                      Vault.selected
                                                    ]
                                                  : [
                                                      Vault.selected,
                                                      Vault.background
                                                    ]),
                                          border: Border.all(
                                              color: Vault.highlight
                                                  .withValues(alpha: .45)),
                                          boxShadow: const [
                                            BoxShadow(
                                                color: Color(0x331B72DF),
                                                blurRadius: 18)
                                          ]),
                                      child: s.complete && main
                                          ? TweenAnimationBuilder<double>(
                                              duration: duration,
                                              tween:
                                                  Tween(begin: 0.0, end: 1.0),
                                              builder: (_, v, child) =>
                                                  CustomPaint(painter: _Check(v)))
                                          : Icon(icon, color: Vault.ink, size: 28)),
                                  if (label.isNotEmpty)
                                    Padding(
                                        padding: const EdgeInsets.only(top: 4),
                                        child: FittedBox(
                                            fit: BoxFit.scaleDown,
                                            child: Text(label,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: Vault.caption)))
                                ])))));
              }

              return AnimatedSize(
                  duration: duration,
                  child: SizedBox(
                      height: h,
                      width: w,
                      child: Stack(clipBehavior: Clip.hardEdge, children: [
                        Positioned.fill(
                            child: RepaintBoundary(
                                child: TweenAnimationBuilder<double>(
                                    duration: reduced
                                        ? Duration.zero
                                        : const Duration(milliseconds: 180),
                                    tween: Tween(end: progress),
                                    builder: (_, v, child) => CustomPaint(
                                        painter: _Field(
                                            pulse,
                                            v,
                                            s.clock.isRunning,
                                            s.receiving,
                                            s.enabled && !s.complete,
                                            reduced))))),
                        if (!focused)
                          badge('local', '', center, '', null, true),
                        if (focused)
                          badge(s.peer ?? 'active', s.peerPlatform, center, '',
                              null, true)
                        else
                          for (int i = 0; i < count; i++)
                            badge(
                                peers[i].ip,
                                peers[i].platform,
                                center +
                                    Offset(
                                        math.cos(-math.pi / 2 +
                                                2 * math.pi * i / count) *
                                            (w / 2 - 47),
                                        math.sin(-math.pi / 2 +
                                                2 * math.pi * i / count) *
                                            90),
                                peers[i].busy
                                    ? 'Busy'
                                    : peers[i]
                                        .name
                                        .replaceFirst('SmartVault ', '#'),
                                peers[i].busy
                                    ? null
                                    : () => widget.select(peers[i]),
                                false)
                      ])));
            })));
  }
}

class _Check extends CustomPainter {
  final double value;
  _Check(this.value);
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(16, 30)
      ..lineTo(26, 40)
      ..lineTo(44, 20);
    final m = path.computeMetrics().first;
    canvas.drawPath(
        m.extractPath(0, value * m.length),
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = 4);
  }

  @override
  bool shouldRepaint(_Check old) => old.value != value;
}

class _Field extends CustomPainter {
  final Animation<double> pulse;
  final double fraction;
  final bool moving, incoming, live, reduced;
  _Field(this.pulse, this.fraction, this.moving, this.incoming, this.live,
      this.reduced)
      : super(repaint: pulse);
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    for (int i = 0; i < 3; i++) {
      final t = ((reduced || !live ? 0.0 : pulse.value) + i / 3) % 1.0;
      canvas.drawCircle(c, 35 + t * (size.shortestSide * .57 - 35),
          p..color = Vault.highlight.withValues(alpha: .34 * (1 - t)));
    }
    if (live && !moving && !reduced) {
      final orbit = size.shortestSide * .4;
      for (int i = 0; i < 3; i++) {
        final a = (pulse.value / 2 + i / 3) * math.pi * 2;
        final strength =
            math.pow(math.sin(pulse.value * math.pi), 2).toDouble();
        canvas.drawArc(
            Rect.fromCircle(center: c, radius: orbit),
            a,
            .42,
            false,
            p
              ..strokeWidth = 1.7
              ..strokeCap = StrokeCap.round
              ..color = Vault.highlight.withValues(alpha: .36 * strength));
      }
    }
    if (moving) {
      final ring = Rect.fromCircle(center: c, radius: 39);
      canvas.drawCircle(
          c,
          39,
          p
            ..color = Vault.border
            ..strokeWidth = 4);
      canvas.drawArc(
          ring,
          -math.pi / 2,
          math.pi * 2 * fraction,
          false,
          p
            ..strokeCap = StrokeCap.round
            ..color = Vault.highlight);
      if (!reduced && live) {
        for (int i = 0; i < 4; i++) {
          final t = (pulse.value * 2 + i / 4) % 1.0;
          final x = 48 + (incoming ? 1 - t : t) * math.max(0.0, c.dx - 60);
          canvas.drawRRect(
              RRect.fromRectAndRadius(
                  Rect.fromCenter(
                      center: c +
                          Offset(incoming ? -x : x, -9 * math.sin(t * math.pi)),
                      width: 10,
                      height: 13),
                  const Radius.circular(3)),
              Paint()
                ..color = Vault.highlight
                    .withValues(alpha: .9 * math.sin(t * math.pi)));
        }
      }
    }
  }

  @override
  bool shouldRepaint(_Field old) => true;
}
