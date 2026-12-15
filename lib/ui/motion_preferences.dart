import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class MotionPreferences extends StatefulWidget {
  const MotionPreferences({super.key, required this.child});
  final Widget child;
  static MotionPreferencesState of(BuildContext context) =>
      context.findAncestorStateOfType<MotionPreferencesState>()!;
  @override
  State<MotionPreferences> createState() => MotionPreferencesState();
}

class MotionPreferencesState extends State<MotionPreferences> {
  static const _key = 'ui.reduceMotion';
  bool reduced = false;
  bool _edited = false;
  @override
  void initState() {
    super.initState();
    _restore();
  }

  Future<void> _restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (mounted && !_edited)
        setState(() => reduced = prefs.getBool(_key) ?? false);
    } catch (_) {
      // System motion preferences still apply when settings storage is unavailable.
    }
  }

  Future<bool> setReduced(bool value) async {
    _edited = true;
    setState(() => reduced = value);
    try {
      return await (await SharedPreferences.getInstance()).setBool(_key, value);
    } catch (_) {
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return MediaQuery(
      data: media.copyWith(
        disableAnimations: reduced || media.disableAnimations,
      ),
      child: widget.child,
    );
  }
}
