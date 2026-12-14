import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app_colors.dart';

abstract final class AppTheme {
  /// [useGoogleFonts] só deve ser falso em testes (evita baixar fontes).
  static ThemeData light({bool useGoogleFonts = true}) {
    final scheme = ColorScheme.fromSeed(
      seedColor: AppColors.brandPurple,
      primary: AppColors.brandPurpleDark,
      secondary: AppColors.brandPink,
      surface: AppColors.surface,
      error: AppColors.destructive,
      brightness: Brightness.light,
    );

    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.background,
      dividerColor: AppColors.border,
    );

    final textTheme =
        (useGoogleFonts
                ? GoogleFonts.plusJakartaSansTextTheme(base.textTheme)
                : base.textTheme)
            .apply(
              bodyColor: AppColors.foreground,
              displayColor: AppColors.foreground,
            );

    return base.copyWith(
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: AppColors.foreground,
        // Fundo transparente: sem isto os ícones da barra do sistema saem brancos.
        systemOverlayStyle: SystemUiOverlayStyle.dark,
        titleTextStyle: textTheme.titleLarge,
      ),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}
