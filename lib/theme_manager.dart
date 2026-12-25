import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

class VolnaThemePreset {
  final String id;
  final String name;
  final bool isDark;
  final Color scaffoldBg;
  final Color surfaceBg;
  final Color primary;
  final Color secondary;
  final List<Color> myBubbleGradient;
  final List<Color> peerBubbleGradient;

  const VolnaThemePreset({
    required this.id,
    required this.name,
    required this.isDark,
    required this.scaffoldBg,
    required this.surfaceBg,
    required this.primary,
    required this.secondary,
    required this.myBubbleGradient,
    required this.peerBubbleGradient,
  });
}

class VolnaThemeManager extends ChangeNotifier {
  static final VolnaThemeManager instance = VolnaThemeManager._();
  VolnaThemeManager._();

  static const List<VolnaThemePreset> presets = [
    VolnaThemePreset(
      id: 'cyber_neon',
      name: 'Неоновый киберпанк',
      isDark: true,
      scaffoldBg: Color(0xFF070810),
      surfaceBg: Color(0xFF10121E),
      primary: Color(0xFF00F5D4),
      secondary: Color(0xFFB5179E),
      myBubbleGradient: [Color(0xFF0C2428), Color(0xFF121826)],
      peerBubbleGradient: [Color(0xFF131621), Color(0xFF1A1326)],
    ),
    VolnaThemePreset(
      id: 'tg_dark',
      name: 'Классический Telegram',
      isDark: true,
      scaffoldBg: Color(0xFF0B111C),
      surfaceBg: Color(0xFF131C26),
      primary: Color(0xFF5288C1),
      secondary: Color(0xFF2B5278),
      myBubbleGradient: [Color(0xFF274C73), Color(0xFF20405F)],
      peerBubbleGradient: [Color(0xFF15202C), Color(0xFF15202C)],
    ),
    VolnaThemePreset(
      id: 'emerald_night',
      name: 'Изумрудная ночь',
      isDark: true,
      scaffoldBg: Color(0xFF060E0C),
      surfaceBg: Color(0xFF0E1B18),
      primary: Color(0xFF2EC4B6),
      secondary: Color(0xFF1B9AAA),
      myBubbleGradient: [Color(0xFF10302B), Color(0xFF0D2420)],
      peerBubbleGradient: [Color(0xFF10201C), Color(0xFF132622)],
    ),
    VolnaThemePreset(
      id: 'warm_sunset',
      name: 'Тёплый закат',
      isDark: true,
      scaffoldBg: Color(0xFF0F090E),
      surfaceBg: Color(0xFF1B1018),
      primary: Color(0xFFFF758F),
      secondary: Color(0xFFFFB703),
      myBubbleGradient: [Color(0xFF331829), Color(0xFF261322)],
      peerBubbleGradient: [Color(0xFF20131C), Color(0xFF190F17)],
    ),
    VolnaThemePreset(
      id: 'light_day',
      name: 'Светлая дневная',
      isDark: false,
      scaffoldBg: Color(0xFFF0F4F8),
      surfaceBg: Color(0xFFFFFFFF),
      primary: Color(0xFF2481CC),
      secondary: Color(0xFF54A9EB),
      myBubbleGradient: [Color(0xFFD7EEFF), Color(0xFFC8E7FF)],
      peerBubbleGradient: [Color(0xFFFFFFFF), Color(0xFFF8FAFC)],
    ),
  ];

  VolnaThemePreset current = presets.first;
  // Авто-тёмная тема: ночью тёмная, днём светлая (19:00–08:00)
  bool autoDark = false;

  Future<void> init() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/volna_theme.json');
      if (await file.exists()) {
        final data =
            jsonDecode(await file.readAsString()) as Map<String, dynamic>;
        autoDark = data['auto_dark'] == true;
        useDynamic = data['use_dynamic'] == true;
        final savedId = data['theme_id']?.toString();
        final found = presets.where((p) => p.id == savedId);
        if (found.isNotEmpty) {
          current = found.first;
          notifyListeners();
        }
      }
    } catch (_) {}
    if (autoDark) _applyAutoDark();
  }

  void setAutoDark(bool value) {
    autoDark = value;
    _applyAutoDark();
    notifyListeners();
    _persist();
  }

  void refreshAutoDark() {
    if (!autoDark) return;
    final bool wantDark = DateTime.now().hour >= 19 || DateTime.now().hour < 8;
    if (wantDark != current.isDark) {
      current = wantDark
          ? presets.where((p) => p.isDark).first
          : presets.where((p) => !p.isDark).first;
      notifyListeners();
    }
  }

  void _applyAutoDark() {
    if (!autoDark) return;
    final bool wantDark = DateTime.now().hour >= 19 || DateTime.now().hour < 8;
    current = wantDark
        ? presets.where((p) => p.isDark).first
        : presets.where((p) => !p.isDark).first;
  }

  Future<void> _persist() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/volna_theme.json');
      await file.writeAsString(jsonEncode({
        'theme_id': current.id,
        'auto_dark': autoDark,
        'use_dynamic': useDynamic
      }));
    } catch (_) {}
  }

  Future<void> setTheme(VolnaThemePreset preset) async {
    current = preset;
    autoDark = false;
    notifyListeners();
    await _persist();
  }

  bool useDynamic = false;

  void setUseDynamic(bool v) {
    useDynamic = v;
    notifyListeners();
    _persist();
  }

  ThemeData buildThemeData(
      {ColorScheme? lightDynamic, ColorScheme? darkDynamic}) {
    final dyn =
        useDynamic ? (current.isDark ? darkDynamic : lightDynamic) : null;
    if (dyn != null) {
      return ThemeData.from(colorScheme: dyn, useMaterial3: true).copyWith(
        splashFactory: InkRipple.splashFactory,
        scaffoldBackgroundColor: dyn.surface,
        cardColor: dyn.surfaceContainerHighest,
        appBarTheme: AppBarTheme(
          backgroundColor: dyn.surface,
          foregroundColor: dyn.onSurface,
          elevation: 0,
          centerTitle: false,
        ),
        pageTransitionsTheme: const PageTransitionsTheme(
          builders: {
            TargetPlatform.android: _FadeSlidePageTransitionsBuilder(),
            TargetPlatform.iOS: _FadeSlidePageTransitionsBuilder(),
          },
        ),
      );
    }
    final base = current.isDark ? ThemeData.dark() : ThemeData.light();
    return base.copyWith(
      useMaterial3: true,
      splashFactory: InkRipple.splashFactory,
      scaffoldBackgroundColor: current.scaffoldBg,
      cardColor: current.surfaceBg,
      appBarTheme: AppBarTheme(
        backgroundColor: current.scaffoldBg,
        foregroundColor: current.isDark ? Colors.white : Colors.black87,
        elevation: 0,
        centerTitle: false,
      ),
      colorScheme: (current.isDark
              ? const ColorScheme.dark()
              : const ColorScheme.light())
          .copyWith(
        primary: current.primary,
        secondary: current.secondary,
        surface: current.surfaceBg,
        surfaceTint: Colors.transparent,
      ),
      // Современные плавные переходы: исчезновение + лёгкий сдвиг
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: _FadeSlidePageTransitionsBuilder(),
          TargetPlatform.iOS: _FadeSlidePageTransitionsBuilder(),
        },
      ),
    );
  }
}

// Кастомный переход между экранами: плавное появление с лёгким сдвигом вверх
class _FadeSlidePageTransitionsBuilder extends PageTransitionsBuilder {
  const _FadeSlidePageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final anim = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
    return FadeTransition(
      opacity: anim,
      child: SlideTransition(
        position: Tween<Offset>(begin: const Offset(0, 0.035), end: Offset.zero)
            .animate(anim),
        child: child,
      ),
    );
  }
}