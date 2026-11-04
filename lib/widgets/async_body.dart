import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/api/api_client.dart';
import '../core/theme/app_colors.dart';

/// Carregando / erro com "Tentar de novo" / conteúdo, para o corpo de um card.
class AsyncBody<T> extends StatelessWidget {
  const AsyncBody({
    super.key,
    required this.value,
    required this.onRetry,
    required this.builder,
  });

  final AsyncValue<T> value;
  final VoidCallback onRetry;
  final Widget Function(T data) builder;

  @override
  Widget build(BuildContext context) {
    // Em recarga, mantém o dado anterior na tela em vez de piscar o spinner.
    if (value.hasValue) return builder(value.requireValue);

    if (value.hasError) {
      return Column(
        children: [
          Text(
            apiErrorMessage(value.error!, fallback: 'Não foi possível carregar.'),
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.destructive),
          ),
          TextButton(onPressed: onRetry, child: const Text('Tentar de novo')),
        ],
      );
    }

    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 24),
      child: Center(child: CircularProgressIndicator()),
    );
  }
}
