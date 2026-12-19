import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../ui/vault_design.dart';
import '../dashboard/dashboard_service.dart';
import 'session.dart';

/// Both peers render their own direction from the same approved transfer.
/// A full byte counter is not a confirmation of publication.
class PhoneTransfer extends StatefulWidget {
  final DropSession session;
  final VoidCallback onDone;
  final VoidCallback onOpen;
  const PhoneTransfer(
    this.session, {
    required this.onDone,
    required this.onOpen,
    super.key,
  });
  @override
  State<PhoneTransfer> createState() => _PhoneTransferState();
}

class _PhoneTransferState extends State<PhoneTransfer>
    with TickerProviderStateMixin {
  late final motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2100),
  );
  late final finish = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 980),
  );
  bool reduced = false;
  bool get paused => widget.session.token?.paused == true;
  bool get checking =>
      !widget.session.complete && widget.session.done >= widget.session.total;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    reduced = MediaQuery.disableAnimationsOf(context);
    sync();
  }

  @override
  void didUpdateWidget(PhoneTransfer old) {
    super.didUpdateWidget(old);
    sync();
  }

  void sync() {
    if (widget.session.complete) {
      motion.stop();
      if (reduced) {
        finish.value = 1;
      } else if (!finish.isAnimating && !finish.isCompleted) {
        finish.forward();
      }
    } else {
      if (!finish.isDismissed) finish.reset();
      if (reduced || paused) {
        motion.stop();
      } else if (!motion.isAnimating) {
        motion.repeat();
      }
    }
  }

  @override
  void dispose() {
    motion.dispose();
    finish.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    final value = s.complete
        ? 1.0
        : s.total == 0
        ? 0.0
        : (s.done / s.total).clamp(0.0, 1.0).toDouble();
    final label = s.complete
        ? s.receiving
              ? 'Received and verified'
              : 'Sent and verified'
        : paused
        ? 'Paused'
        : checking
        ? 'Verifying files'
        : s.receiving
        ? 'Receiving'
        : 'Sending';
    final size = DashboardService.formatBytes;
    final seconds = s.speed > 0 ? ((s.total - s.done) / s.speed).ceil() : 0;
    final name = s.offer.isEmpty
        ? ''
        : s.offer.length == 1
        ? s.offer.first.name
        : '${s.offer.length} items';
    final duration = reduced
        ? Duration.zero
        : const Duration(milliseconds: 220);
    return Column(
      children: [
        RepaintBoundary(
          child: Semantics(
            label: label,
            value: '${(value * 100).floor()}%',
            child: ExcludeSemantics(
              child: SizedBox(
                height: MediaQuery.sizeOf(context).height < 650 ? 240 : 314,
                width: double.infinity,
                child: TweenAnimationBuilder<double>(
                  duration: duration,
                  tween: Tween<double>(begin: value, end: value),
                  curve: Curves.easeOut,
                  builder: (context, p, child) => CustomPaint(
                    painter: _Flight(
                      motion,
                      finish,
                      p,
                      s.receiving,
                      checking,
                      paused,
                      reduced,
                      s.complete,
                    ),
                    child: Align(
                      alignment: const Alignment(0, .39),
                      child: s.complete
                          ? const SizedBox.shrink()
                          : _Reading(value, paused, checking, s.receiving),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        Semantics(
          liveRegion: true,
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.w600),
          ),
        ),
        const SizedBox(height: 6),
        if (name.isNotEmpty)
          Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Vault.caption,
          ),
        Text('Android  ·  ${s.peer ?? ""}', style: Vault.caption),
        const SizedBox(height: 20),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: GlassPanel(
            frosted: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  s.complete
                      ? '${size(s.done)} transferred'
                      : '${size(s.done)} of ${size(s.total)}',
                  textAlign: TextAlign.center,
                  style: Vault.heading,
                ),
                if (!s.complete && !checking && !paused)
                  Text(
                    '${size(s.speed.round())}/s${seconds > 0 ? "  ·  ~$seconds s left" : ""}',
                    textAlign: TextAlign.center,
                    style: Vault.caption,
                  ),
                if (paused)
                  const Text(
                    'Sending resumes automatically after 45 seconds.',
                    style: Vault.caption,
                    textAlign: TextAlign.center,
                  ),
                if (checking)
                  const Text(
                    'Waiting for integrity and save confirmation.',
                    textAlign: TextAlign.center,
                    style: Vault.caption,
                  ),
                if (s.hint.isNotEmpty) Text(s.hint, style: Vault.caption),
                const SizedBox(height: 12),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 10,
                  runSpacing: 6,
                  children: [
                    if (s.complete) ...[
                      if (s.output != null)
                        OutlinedButton(
                          onPressed: widget.onOpen,
                          child: const Text('Open folder'),
                        ),
                      FilledButton(
                        onPressed: widget.onDone,
                        child: const Text('Done'),
                      ),
                    ] else if (!s.committing) ...[
                      if (!s.receiving && !checking)
                        FilledButton.icon(
                          onPressed: s.togglePause,
                          icon: Icon(paused ? Icons.play_arrow : Icons.pause),
                          label: Text(paused ? 'Resume' : 'Pause'),
                        ),
                      OutlinedButton(
                        onPressed: s.cancel,
                        child: const Text('Cancel transfer'),
                      ),
                    ] else
                      const Text('Finishing transfer…', style: Vault.caption),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Reading extends StatelessWidget {
  final double value;
  final bool paused, checking, receiving;
  const _Reading(this.value, this.paused, this.checking, this.receiving);
  @override
  Widget build(BuildContext context) => MediaQuery.withNoTextScaling(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          paused
              ? Icons.pause_rounded
              : checking
              ? Icons.verified_user_outlined
              : receiving
              ? Icons.south_rounded
              : Icons.north_rounded,
          color: Vault.highlight,
          size: 21,
        ),
        Text(
          '${(value * 100).floor()}%',
          style: const TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 24,
            color: Colors.white,
            letterSpacing: -.8,
          ),
        ),
      ],
    ),
  );
}

class _Flight extends CustomPainter {
  final Animation<double> motion, finish;
  final double progress;
  final bool receiving, checking, paused, reduced, complete;
  _Flight(
    this.motion,
    this.finish,
    this.progress,
    this.receiving,
    this.checking,
    this.paused,
    this.reduced,
    this.complete,
  ) : super(repaint: Listenable.merge([motion, finish]));
  static const ice = Color(0xffa6eaff),
      blue = Color(0xff448bff),
      mint = Color(0xff77efc2);
  static const tau = 2 * math.pi;
  @override
  void paint(Canvas canvas, Size size) {
    final t = reduced ? 0.0 : motion.value;
    final f = finish.value;
    final c = Offset(size.width / 2, size.height * .695);
    final r = math.min(63.0, math.min(size.width * .25, size.height * .23));
    final edge = Offset(c.dx, -4);
    final tint = Color.lerp(blue, mint, f)!;
    final paint = Paint();
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    // Light gathers at the top edge as the files leave or arrive.
    final flare = Rect.fromCenter(
      center: edge,
      width: size.width * 1.34,
      height: size.height * .8,
    );
    canvas.drawRect(
      Offset.zero & size,
      paint
        ..shader = RadialGradient(
          colors: [
            ice.withValues(alpha: .85),
            tint.withValues(alpha: .44),
            tint.withValues(alpha: 0),
          ],
          stops: const [0, .27, 1],
        ).createShader(flare),
    );
    paint.shader = null;
    for (int i = 0; i < 4; i++) {
      final phase = (t + i / 4) % 1.0;
      final u = receiving ? phase : 1 - phase;
      final wave = Rect.fromCenter(
        center: edge,
        width: size.width * (.24 + 1.28 * u),
        height: 18 + u * c.dy * 1.12,
      );
      canvas.drawOval(
        wave,
        paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.3
          ..color = ice.withValues(
            alpha: .38 * math.sin(math.pi * u) * (1 - f),
          ),
      );
    }
    // A single light sweep bridges even transfers too short for a full cycle.
    if (complete && !reduced && f < .75) {
      final phase = Curves.easeInOut.transform(f / .75);
      final anchor = Offset.lerp(edge, c, receiving ? phase : 1 - phase)!;
      final beam = Rect.fromCenter(
        center: anchor,
        width: size.width * .74,
        height: 82,
      );
      canvas.drawRect(
        beam,
        Paint()
          ..shader = RadialGradient(
            colors: [
              mint.withValues(alpha: .65 * math.sin(math.pi * phase)),
              mint.withValues(alpha: 0),
            ],
          ).createShader(beam),
      );
      canvas.drawOval(
        Rect.fromCenter(
          center: anchor,
          width: size.width * .5 * math.sin(math.pi * phase),
          height: 3,
        ),
        Paint()..color = ice.withValues(alpha: math.sin(math.pi * phase)),
      );
    }
    final line = Rect.fromCenter(
      center: Offset(c.dx, 2),
      width: size.width * .77,
      height: 4,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(line, const Radius.circular(3)),
      paint
        ..style = PaintingStyle.fill
        ..color = Colors.white
        ..shader = const LinearGradient(
          colors: [
            Colors.transparent,
            ice,
            Colors.white,
            ice,
            Colors.transparent,
          ],
        ).createShader(line),
    );
    paint.shader = null;
    if (!checking && !reduced && !complete) {
      for (int i = 0; i < 3; i++) {
        final phase = (t + progress + i / 3) % 1.0;
        final u = receiving ? phase : 1 - phase;
        final offset = math.sin(math.pi * u);
        final x = c.dx + offset * (i - 1) * size.width * .19;
        final y = 8 + u * (c.dy - r - 4);
        canvas.save();
        canvas.translate(x, y);
        canvas.rotate((i - 1) * .32 * offset);
        canvas.scale(.5 + .65 * u);
        final card = RRect.fromRectAndRadius(
          const Rect.fromLTWH(-11, -14, 22, 28),
          const Radius.circular(4),
        );
        canvas.drawRRect(
          card,
          paint..color = ice.withValues(alpha: .9 * offset),
        );
        for (final dy in [-5.0, 0.0, 5.0]) {
          canvas.drawLine(
            Offset(-6, dy),
            Offset(dy == 5 ? 1 : 6, dy),
            paint
              ..strokeWidth = 2
              ..color = blue.withValues(alpha: offset),
          );
        }
        canvas.restore();
      }
    }
    paint.color = Colors.white;
    final ring = Rect.fromCircle(center: c, radius: r);
    canvas.drawCircle(
      c,
      r * 1.6,
      paint
        ..shader = RadialGradient(
          colors: [tint.withValues(alpha: .55), tint.withValues(alpha: 0)],
        ).createShader(Rect.fromCircle(center: c, radius: r * 1.6)),
    );
    canvas.drawCircle(
      c,
      r - 6,
      paint
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(const Color(0xff284777), const Color(0xff15574f), f)!,
            Vault.background,
          ],
        ).createShader(ring),
    );
    paint
      ..shader = null
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..color = Vault.border;
    canvas.drawCircle(c, r, paint);
    canvas.drawArc(
      ring,
      -math.pi / 2,
      progress * tau,
      false,
      paint
        ..shader = SweepGradient(
          transform: const GradientRotation(-math.pi / 2),
          colors: [tint, ice, tint],
        ).createShader(ring),
    );
    paint.shader = null;
    if (checking && !paused && !reduced)
      canvas.drawArc(ring, t * tau, .55, false, paint..color = Colors.white);
    if (complete) {
      if (!reduced)
        canvas.drawCircle(
          c,
          r + 22 * f,
          paint
            ..strokeWidth = 2
            ..color = mint.withValues(alpha: 1 - f),
        );
      final check = Path()
        ..moveTo(c.dx - r * .37, c.dy)
        ..lineTo(c.dx - r * .1, c.dy + r * .26)
        ..lineTo(c.dx + r * .4, c.dy - r * .26);
      final m = check.computeMetrics().first;
      canvas.drawPath(
        m.extractPath(
          0,
          m.length * Curves.easeOut.transform(math.min(1.0, f * 1.6)),
        ),
        paint
          ..strokeWidth = 5
          ..color = Colors.white,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Flight old) =>
      old.progress != progress ||
      old.receiving != receiving ||
      old.paused != paused ||
      old.checking != checking ||
      old.complete != complete ||
      old.reduced != reduced ||
      old.motion != motion ||
      old.finish != finish;
}
