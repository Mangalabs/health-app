import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';

enum ToastType { success, error, info }

abstract final class AppToast {
  static void show(
    BuildContext context, {
    required String title,
    String? message,
    ToastType type = ToastType.info,
  }) {
    final color = switch (type) {
      ToastType.success => AppColors.successDark,
      ToastType.error => AppColors.destructive,
      ToastType.info => AppColors.brandPurpleDark,
    };

    // Mesma largura máxima do conteúdo das telas; em celular ocupa a tela com 16px de margem.
    final width = math.min(448.0, MediaQuery.sizeOf(context).width - 32);

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          width: width,
          backgroundColor: Colors.white,
          elevation: 4,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: color.withValues(alpha: 0.4)),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(color: color, fontWeight: FontWeight.w700),
              ),
              if (message != null)
                Text(
                  message,
                  style: const TextStyle(color: AppColors.mutedForeground),
                ),
            ],
          ),
        ),
      );
  }
}
