// A design oldal "telefon" palettája: mindig sötét, éjszakai felület.
import 'package:flutter/material.dart';

class C {
  static const bg = Color(0xFF0D181C);
  static const bg2 = Color(0xFF132227);
  static const surf = Color(0xFF18292F);
  static const surf2 = Color(0xFF1F343B);
  static const line = Color(0xFF26403F);
  static const fg = Color(0xFFE4ECE8);
  static const muted = Color(0xFF88A09D);
  static const moon = Color(0xFFA9D6BF); // holdfény-menta kiemelés
  static const lamp = Color(0xFFE9C59D); // meleg lámpafény (ritka események)
  static const dusk = Color(0xFF9FB4D6);
}

ThemeData buildTheme() {
  final base = ThemeData(useMaterial3: true, brightness: Brightness.dark);
  return base.copyWith(
    scaffoldBackgroundColor: C.bg,
    colorScheme: const ColorScheme.dark(
      surface: C.bg,
      primary: C.moon,
      onPrimary: C.bg,
      secondary: C.lamp,
      onSurface: C.fg,
      outline: C.line,
    ),
    textTheme: base.textTheme.apply(bodyColor: C.fg, displayColor: C.fg).copyWith(
          headlineMedium: const TextStyle(fontSize: 28, fontWeight: FontWeight.w300, letterSpacing: -0.3, color: C.fg),
          titleLarge: const TextStyle(fontSize: 22, fontWeight: FontWeight.w300, color: C.fg),
          titleMedium: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: C.fg),
          bodySmall: const TextStyle(fontSize: 13, color: C.muted),
          labelSmall: const TextStyle(fontSize: 11, letterSpacing: 1.6, fontWeight: FontWeight.w600, color: C.muted),
        ),
    sliderTheme: const SliderThemeData(
      trackHeight: 4,
      activeTrackColor: C.moon,
      inactiveTrackColor: C.surf2,
      thumbColor: C.fg,
      overlayColor: Color(0x22A9D6BF),
      thumbShape: RoundSliderThumbShape(enabledThumbRadius: 9),
    ),
    appBarTheme: const AppBarTheme(backgroundColor: Colors.transparent, elevation: 0, foregroundColor: C.fg),
    bottomSheetTheme: const BottomSheetThemeData(backgroundColor: C.bg2, showDragHandle: true, dragHandleColor: C.line),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: C.moon,
        foregroundColor: C.bg,
        minimumSize: const Size.fromHeight(52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? C.bg : C.muted),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? C.moon : C.surf2),
    ),
  );
}

class Section extends StatelessWidget {
  final String text;
  const Section(this.text, {super.key});
  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.only(top: 18, bottom: 8), child: Text(text.toUpperCase(), style: Theme.of(context).textTheme.labelSmall));
}

/// Másodlagos (sötét) gomb.
class SoftButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  const SoftButton(this.label, {super.key, this.onPressed});
  @override
  Widget build(BuildContext context) => FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(backgroundColor: C.surf2, foregroundColor: C.fg),
        child: Text(label),
      );
}

String fmtDuration(Duration d) {
  final h = d.inHours, m = d.inMinutes % 60, s = d.inSeconds % 60;
  final mm = m.toString().padLeft(2, '0'), ss = s.toString().padLeft(2, '0');
  return h > 0 ? '$h:$mm:$ss' : '$mm:$ss';
}

String fmtClock(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
