import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../widgets/app_card.dart';
import '../../../widgets/async_body.dart';
import '../../../widgets/run_action.dart';
import '../../health/health_models.dart';
import '../../health/health_providers.dart';
import '../../health/health_repository.dart';
import 'card_header.dart';

/// Quantas refeições marcadas fecham a tarefa do dia (igual ao servidor).
const mealsPerDay = 3;

String mealsStatusText(int logged) {
  if (logged == 0) return 'Marque o que você já comeu hoje.';
  if (logged >= mealsPerDay) return 'Tudo marcado por hoje. Que bom cuidar de você!';
  return '$logged de $mealsPerDay refeições marcadas.';
}

/// Marcar que comeu, sem calorias nem alimentos. Tocar de novo desfaz.
class MealsCard extends ConsumerStatefulWidget {
  const MealsCard({super.key});

  @override
  ConsumerState<MealsCard> createState() => _MealsCardState();
}

class _MealsCardState extends ConsumerState<MealsCard> {
  bool _saving = false;

  Future<void> _toggle(MealType type, MealLog? current) async {
    if (_saving) return;
    setState(() => _saving = true);
    final repo = ref.read(healthRepositoryProvider);
    final ok = await runAction(
      context,
      () => current == null ? repo.logMeal(type) : repo.removeMeal(current.id),
      successTitle: current == null ? '${type.label} marcado!' : null,
      successMessage: current == null ? 'Bom apetite e obrigado por se cuidar.' : null,
    );
    if (ok) {
      ref.invalidate(mealsTodayProvider);
      refreshProgress(ref);
    }
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final meals = ref.watch(mealsTodayProvider);

    return AppCard(
      key: const ValueKey('meals-card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const CardHeader(
            icon: Icons.restaurant_outlined,
            title: 'Refeições',
            subtitle: 'Só marque que comeu. Sem contar calorias.',
          ),
          const SizedBox(height: 14),
          AsyncBody<List<MealLog>>(
            value: meals,
            onRetry: () => ref.invalidate(mealsTodayProvider),
            builder: (logs) {
              final byType = {for (final log in logs) log.type: log};
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final type in MealType.values)
                        FilterChip(
                          key: ValueKey('meal-${type.name}'),
                          avatar: Icon(type.icon, size: 18),
                          label: Text(type.label),
                          selected: byType.containsKey(type),
                          showCheckmark: true,
                          onSelected: _saving
                              ? null
                              : (_) => _toggle(type, byType[type]),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    mealsStatusText(byType.length),
                    key: const ValueKey('meals-status'),
                    style: const TextStyle(color: AppColors.mutedForeground),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
