import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

abstract final class Vault {
  static const background = Color(0xFF10151E);
  static const surface = Color(0xFF1B222D);
  static const elevated = Color(0xFF252D39);
  static const border = Color(0xFF303C4E);
  static const accent = Color(0xFF5B9CFF);
  static const highlight = Color(0xFF87B9FF);
  static const ink = Color(0xFFF5F7FA);
  static const muted = Color(0xFFA7B0BF);
  static const selected = Color(0xFF32445F);
  static const success = Color(0xFF74C995);
  static const warning = Color(0xFFEABA74);
  static const danger = Color(0xFFEB8989);
  static const cautionSurface = Color(0xFF332C25);
  static const errorSurface = Color(0xFF35272E);
  static const gap = 12.0;
  static const padding = 20.0;
  static const radius = 16.0;
  static const heading =
      TextStyle(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -0.6);
  static const caption = TextStyle(fontSize: 13, color: muted);
  static const panelGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [elevated, surface, Color(0xFF171E29)],
  );
  static final shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(radius),
    side: const BorderSide(color: border),
  );

  static ThemeData theme(TargetPlatform platform) {
    const scheme = ColorScheme.dark(
      primary: accent,
      onPrimary: background,
      secondary: highlight,
      surface: surface,
      onSurface: ink,
      onSurfaceVariant: muted,
      outline: border,
      error: danger,
      surfaceContainerHighest: elevated,
    );
    return ThemeData(
      platform: platform,
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      fontFamily: platform == TargetPlatform.windows ? 'Segoe UI' : 'Roboto',
      scaffoldBackgroundColor: background,
      canvasColor: background,
      hoverColor: highlight.withValues(alpha: 0.08),
      focusColor: highlight.withValues(alpha: 0.18),
      appBarTheme: const AppBarThemeData(
        backgroundColor: background,
        foregroundColor: ink,
        centerTitle: false,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        titleTextStyle: heading,
        systemOverlayStyle: SystemUiOverlayStyle.light,
      ),
      cardTheme: CardThemeData(color: surface, shape: shape, elevation: 0),
      dividerTheme: const DividerThemeData(color: border, thickness: 1),
      dialogTheme: DialogThemeData(
          backgroundColor: surface, shape: shape, titleTextStyle: heading),
      popupMenuTheme: PopupMenuThemeData(color: elevated, shape: shape),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: surface,
        modalBackgroundColor: surface,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: elevated,
        hintStyle: caption,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: border)),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: highlight)),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
          color: accent, linearTrackColor: border),
      snackBarTheme: SnackBarThemeData(
          backgroundColor: elevated,
          contentTextStyle: const TextStyle(color: ink),
          actionTextColor: highlight,
          behavior: SnackBarBehavior.floating,
          shape: shape),
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android: _VaultTransitions(),
        TargetPlatform.windows: _VaultTransitions(),
      }),
    );
  }
}

abstract final class VaultMotion {
  static const press = Duration(milliseconds: 100);
  static const hover = Duration(milliseconds: 150);
  static const selection = Duration(milliseconds: 180);
  static const menu = Duration(milliseconds: 200);
  static const page = Duration(milliseconds: 280);
  static const sheet = Duration(milliseconds: 300);
  static const complete = Duration(milliseconds: 500);
  static const storage = Duration(milliseconds: 600);

  static Duration of(BuildContext context, Duration duration) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : duration;
  static AnimationStyle style(BuildContext context, Duration duration) =>
      AnimationStyle(
          duration: of(context, duration),
          reverseDuration: of(context, duration));
}

class _VaultTransitions extends PageTransitionsBuilder {
  const _VaultTransitions();
  @override
  Duration get transitionDuration => VaultMotion.page;
  @override
  Widget buildTransitions<T>(
      PageRoute<T> route,
      BuildContext context,
      Animation<double> animation,
      Animation<double> secondaryAnimation,
      Widget child) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return FadeTransition(
        opacity: animation.drive(CurveTween(curve: Curves.easeOut)),
        child: child);
  }
}

class GlassPanel extends StatelessWidget {
  const GlassPanel(
      {super.key,
      required this.child,
      this.padding = const EdgeInsets.all(Vault.padding),
      this.frosted = false});
  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool frosted;
  @override
  Widget build(BuildContext context) {
    final panel = DecoratedBox(
      decoration: BoxDecoration(
        gradient: frosted
            ? const LinearGradient(
                colors: [Color(0xDC35465D), Color(0xE81B2635)])
            : Vault.panelGradient,
        borderRadius: BorderRadius.circular(Vault.radius),
        border: Border.all(color: Vault.border),
      ),
      child: Material(
          type: MaterialType.transparency,
          child: Padding(padding: padding, child: child)),
    );
    if (!frosted) return panel;
    return ClipRRect(
        borderRadius: BorderRadius.circular(Vault.radius),
        child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 7, sigmaY: 7), child: panel));
  }
}

class VaultGlyph extends StatelessWidget {
  const VaultGlyph(this.icon,
      {super.key, this.color = Vault.accent, this.size = 32});
  final IconData icon;
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(size * 0.24),
          gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color.lerp(color, Colors.white, 0.16)!,
                Color.lerp(color, Vault.background, 0.35)!
              ]),
        ),
        child: Icon(icon, size: size * 0.70, color: Vault.ink),
      );
}

class VaultAction extends StatefulWidget {
  const VaultAction(
      {super.key,
      required this.child,
      required this.onTap,
      this.selected = false});
  final Widget child;
  final VoidCallback? onTap;
  final bool selected;
  @override
  State<VaultAction> createState() => _VaultActionState();
}

class _VaultActionState extends State<VaultAction> {
  bool _pressed = false;
  bool _hovered = false;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: widget.selected,
        child: AnimatedScale(
          scale: _pressed ? 0.98 : 1,
          duration: VaultMotion.of(context, VaultMotion.press),
          child: AnimatedContainer(
            duration: VaultMotion.of(context, VaultMotion.hover),
            decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                color: widget.selected
                    ? Vault.selected
                    : _hovered
                        ? Vault.elevated
                        : Colors.transparent),
            child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: widget.onTap,
                    onHover: (value) => setState(() => _hovered = value),
                    onHighlightChanged: (value) =>
                        setState(() => _pressed = value),
                    child: widget.child)),
          ),
        ),
      );
}

class VaultProgress extends StatelessWidget {
  const VaultProgress(this.value,
      {super.key,
      this.duration = VaultMotion.storage,
      this.color = Vault.accent});
  final double value;
  final Duration duration;
  final Color color;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value.clamp(0.0, 1.0).toDouble()),
        duration: VaultMotion.of(context, duration),
        curve: Curves.easeOutCubic,
        builder: (context, fraction, _) => ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
                value: fraction, minHeight: 8, color: color)),
      );
}
