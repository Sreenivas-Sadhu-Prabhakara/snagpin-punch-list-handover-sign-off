import 'package:flutter/material.dart';

import '../domain/register.dart';

/// The look of the app, built for one situation: a site engineer walking a
/// half-finished unit with a tablet, in daylight, often in gloves.
///
/// Large type, large tap targets, strong contrast, and states that are told
/// apart by their words as well as by colour.
class AppTheme {
  AppTheme._();

  /// The one brand colour.
  static const Color accent = Color(0xFFB45309);

  /// Something is outstanding.
  static const Color openInk = Color(0xFFB42318);

  /// Somebody went back and looked, and it passed.
  static const Color closedInk = Color(0xFF15803D);

  /// A claim nobody has checked. Deliberately its own colour, because this is
  /// the state that gets mistaken for done.
  static const Color unverifiedInk = Color(0xFF9A3412);

  /// Nothing smaller than this is ever tapped.
  static const double tapTarget = 56;

  static ThemeData light() => _build(Brightness.light);

  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final scheme = ColorScheme.fromSeed(
      seedColor: accent,
      brightness: brightness,
    );
    final base = ThemeData(colorScheme: scheme, useMaterial3: true);

    return base.copyWith(
      scaffoldBackgroundColor: scheme.surface,
      textTheme: base.textTheme.copyWith(
        headlineMedium: base.textTheme.headlineMedium?.copyWith(
          fontSize: 28,
          fontWeight: FontWeight.w700,
        ),
        titleLarge: base.textTheme.titleLarge?.copyWith(
          fontSize: 22,
          fontWeight: FontWeight.w700,
        ),
        titleMedium: base.textTheme.titleMedium?.copyWith(
          fontSize: 18,
          fontWeight: FontWeight.w600,
        ),
        bodyLarge: base.textTheme.bodyLarge?.copyWith(fontSize: 17),
        bodyMedium: base.textTheme.bodyMedium?.copyWith(fontSize: 16),
        labelLarge: base.textTheme.labelLarge?.copyWith(fontSize: 17),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: base.textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w700,
          color: scheme.onSurface,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(tapTarget),
          textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(12)),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(tapTarget),
          textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(12)),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerHighest,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 18,
        ),
        border: const OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(12)),
          borderSide: BorderSide.none,
        ),
        labelStyle: TextStyle(fontSize: 16, color: scheme.onSurfaceVariant),
      ),
      listTileTheme: const ListTileThemeData(
        minVerticalPadding: 14,
        horizontalTitleGap: 14,
      ),
      dividerTheme: const DividerThemeData(space: 1, thickness: 1),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  /// The colour a snag state is shown in. The label always says the state in
  /// words as well, so nothing here depends on telling two colours apart.
  static Color stateInk(SnagState state, ColorScheme scheme) {
    final dark = scheme.brightness == Brightness.dark;
    switch (state) {
      case SnagState.closed:
        return dark ? const Color(0xFF7BDCA0) : closedInk;
      case SnagState.fixedPendingReinspection:
        return dark ? const Color(0xFFFFB787) : unverifiedInk;
      case SnagState.open:
      case SnagState.assigned:
      case SnagState.reinspectionFailed:
      case SnagState.reopened:
        return dark ? const Color(0xFFFF8A80) : openInk;
    }
  }
}

/// A loud, unmissable banner. Used for everything that must not be mistaken
/// for a normal state: a store that would not load, a broken chain, a report
/// that is a draft.
class AlarmBanner extends StatelessWidget {
  const AlarmBanner({
    required this.title,
    required this.body,
    this.tone = AlarmTone.bad,
    super.key,
  });

  final String title;
  final String body;
  final AlarmTone tone;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final Color ink;
    switch (tone) {
      case AlarmTone.bad:
        ink = AppTheme.stateInk(SnagState.open, scheme);
      case AlarmTone.unverified:
        ink = AppTheme.stateInk(SnagState.fixedPendingReinspection, scheme);
      case AlarmTone.good:
        ink = AppTheme.stateInk(SnagState.closed, scheme);
    }
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        border: Border.all(color: ink, width: 2),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(color: ink),
          ),
          const SizedBox(height: 6),
          Text(body, style: Theme.of(context).textTheme.bodyMedium),
        ],
      ),
    );
  }
}

enum AlarmTone { bad, unverified, good }
