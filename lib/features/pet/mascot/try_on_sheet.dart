import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import 'mascot.dart';

/// Folha para experimentar as roupas e expressões do mascote. Só visual: nada é
/// salvo.
class TryOnSheet extends StatefulWidget {
  const TryOnSheet({
    super.key,
    required this.outfit,
    required this.expression,
    required this.onOutfit,
    required this.onExpression,
  });

  final MascotOutfit outfit;
  final MascotExpression expression;
  final ValueChanged<MascotOutfit> onOutfit;
  final ValueChanged<MascotExpression> onExpression;

  @override
  State<TryOnSheet> createState() => _TryOnSheetState();
}

class _TryOnSheetState extends State<TryOnSheet> {
  late MascotOutfit _outfit = widget.outfit;
  late MascotExpression _expression = widget.expression;

  @override
  Widget build(BuildContext context) {
    // Baixa o bastante para o mascote continuar aparecendo atrás.
    final height = MediaQuery.sizeOf(context).height * .34;
    final theme = Theme.of(context).textTheme;
    return SafeArea(
      child: SizedBox(
        height: height,
        child: SingleChildScrollView(
          key: const ValueKey('try-on-sheet'),
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Testar roupas e expressões',
                style: theme.titleLarge?.copyWith(
                  color: AppColors.brandPurple,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final outfit in MascotOutfit.values)
                    ChoiceChip(
                      key: ValueKey('outfit-${outfit.name}'),
                      label: Text(outfit.label),
                      selected: outfit == _outfit,
                      onSelected: (_) {
                        setState(() => _outfit = outfit);
                        widget.onOutfit(outfit);
                      },
                    ),
                ],
              ),
              const Divider(height: 24),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final expression in MascotExpression.values)
                    ChoiceChip(
                      key: ValueKey('expression-${expression.name}'),
                      label: Text(expression.label),
                      selected: expression == _expression,
                      onSelected: (_) {
                        setState(() => _expression = expression);
                        widget.onExpression(expression);
                      },
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
