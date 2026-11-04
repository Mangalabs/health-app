import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Seta de voltar que funciona também quando a tela foi aberta por link direto
/// ou recarregada (sem pilha): nesse caso vai para [fallback].
class AppBackButton extends StatelessWidget {
  const AppBackButton({super.key, required this.fallback});

  final String fallback;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      icon: const Icon(Icons.arrow_back),
      tooltip: 'Voltar',
      onPressed: () => context.canPop() ? context.pop() : context.go(fallback),
    );
  }
}
