import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_colors.dart';
import '../../../widgets/app_card.dart';
import '../../../widgets/async_body.dart';
import '../../../widgets/run_action.dart';
import '../../goals/goals_models.dart';
import '../../goals/goals_repository.dart';
import '../../health/health_providers.dart';
import 'card_header.dart';

const coinColor = Color(0xFFF5A524);

/// "1.500 de 2.000 ml", "2 de 3" ou "Feito", conforme a tarefa.
String taskProgressLabel(DailyTask task) {
  if (task.done) return 'Feito';
  final fmt = NumberFormat.decimalPattern('pt_BR');
  return switch (task.key) {
    DailyTaskKey.hydration =>
      '${fmt.format(task.current)} de ${fmt.format(task.target)} ml',
    _ => '${task.current} de ${task.target}',
  };
}

String dailyGoalStatusText(DailyGoal goal) {
  if (goal.complete) return 'Meta do dia cumprida! Você mereceu o descanso.';
  if (goal.restDay) {
    return 'Hoje é dia de descanso. Sua sequência está protegida.';
  }
  if (goal.minimumMet) return 'Sequência garantida hoje. Falta pouco para fechar a meta.';
  if (goal.tasks.isEmpty) {
    return 'Registre qualquer hábito para manter a sequência.';
  }
  return 'Cumpra uma tarefa para manter a sequência.';
}

class CoinChip extends StatelessWidget {
  const CoinChip({super.key, required this.coins});

  final int coins;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('coin-chip'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: coinColor.withValues(alpha: .15),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.monetization_on_rounded, size: 18, color: coinColor),
          const SizedBox(width: 4),
          Text(
            NumberFormat.decimalPattern('pt_BR').format(coins),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

class DailyGoalCard extends ConsumerWidget {
  const DailyGoalCard({super.key});

  Future<void> _rest(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Dia de descanso'),
        content: const Text(
          'Hoje você descansa e a sua sequência continua protegida. '
          'Dá para usar uma vez a cada 7 dias.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Agora não'),
          ),
          TextButton(
            key: const ValueKey('rest-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Descansar hoje'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final done = await runAction(
      context,
      () => ref.read(goalsRepositoryProvider).restDay(),
      successTitle: 'Bom descanso!',
      successMessage: 'Sua sequência está protegida hoje.',
    );
    if (done) refreshProgress(ref);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goal = ref.watch(dailyGoalProvider);

    return AppCard(
      key: const ValueKey('daily-goal-card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CardHeader(
            icon: Icons.flag_rounded,
            title: 'Meta do dia',
            subtitle: 'Constância vale mais que pressa',
            trailing: goal.hasValue
                ? CoinChip(coins: goal.requireValue.coins)
                : null,
          ),
          const SizedBox(height: 12),
          AsyncBody<DailyGoal>(
            value: goal,
            onRetry: () => ref.invalidate(dailyGoalProvider),
            builder: (data) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final task in data.tasks) _TaskRow(task: task),
                if (data.tasks.isNotEmpty) const SizedBox(height: 4),
                Text(
                  dailyGoalStatusText(data),
                  key: const ValueKey('daily-goal-status'),
                  style: const TextStyle(
                    color: AppColors.mutedForeground,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: data.xpCap == 0
                        ? 0
                        : (data.xpToday / data.xpCap).clamp(0, 1).toDouble(),
                    minHeight: 6,
                    backgroundColor: AppColors.brandLilac.withValues(alpha: .3),
                    color: AppColors.brandPurple,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'XP de hoje: ${data.xpToday} de ${data.xpCap}',
                  style: const TextStyle(
                    color: AppColors.mutedForeground,
                    fontSize: 12,
                  ),
                ),
                if (data.restDayAvailable)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      key: const ValueKey('rest-day'),
                      onPressed: () => _rest(context, ref),
                      icon: const Icon(Icons.bedtime_outlined, size: 18),
                      label: const Text('Preciso de um dia de descanso'),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TaskRow extends StatelessWidget {
  const _TaskRow({required this.task});

  final DailyTask task;

  @override
  Widget build(BuildContext context) {
    return Padding(
      key: ValueKey('task-${task.key.api}'),
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(task.key.module.icon, size: 20, color: AppColors.brandPurpleDark),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  task.key.label,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: task.progress,
                    minHeight: 5,
                    backgroundColor: AppColors.border,
                    color: task.done ? AppColors.success : AppColors.brandPurple,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Text(
            taskProgressLabel(task),
            style: TextStyle(
              fontSize: 13,
              fontWeight: task.done ? FontWeight.w700 : FontWeight.w400,
              color: task.done ? AppColors.successDark : AppColors.mutedForeground,
            ),
          ),
          const SizedBox(width: 6),
          Icon(
            task.done ? Icons.check_circle : Icons.circle_outlined,
            size: 20,
            color: task.done ? AppColors.success : AppColors.border,
          ),
        ],
      ),
    );
  }
}
