import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/models/body_goal.dart';
import '../../core/theme/app_colors.dart';
import '../../widgets/app_card.dart';
import '../../widgets/async_body.dart';
import '../auth/auth_controller.dart';
import '../goals/goals_models.dart';
import '../goals/goals_repository.dart';
import '../health/health_models.dart';
import '../health/health_providers.dart';
import '../home/widgets/card_header.dart';
import '../pet/pet_screen.dart' show needFor;
import 'charts.dart';
import 'statistics_logic.dart';
import 'statistics_providers.dart';

class StatisticsScreen extends ConsumerStatefulWidget {
  const StatisticsScreen({super.key});

  @override
  ConsumerState<StatisticsScreen> createState() => _StatisticsScreenState();
}

class _StatisticsScreenState extends ConsumerState<StatisticsScreen> {
  int _days = 14;

  Future<void> _refresh() async {
    ref.invalidate(activityHistoryProvider);
    ref.invalidate(weightSeriesProvider);
    ref.invalidate(gamificationProvider);
    ref.invalidate(goalsProvider);
    try {
      await ref.read(activityHistoryProvider(_days).future);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(authControllerProvider).user?.profile;
    final tracks = profile?.activeModules ?? TrackedModule.legacyDefaults;
    final history = ref.watch(activityHistoryProvider(_days));

    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _refresh,
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 448),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 24, 16, 32),
                children: [
                  Text(
                    'Estatísticas',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      color: AppColors.brandPurple,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Como você vem se cuidando, no seu ritmo.',
                    style: TextStyle(color: AppColors.mutedForeground),
                  ),
                  const SizedBox(height: 16),
                  _RangePicker(
                    selected: _days,
                    onChanged: (days) => setState(() => _days = days),
                  ),
                  const SizedBox(height: 16),
                  AsyncBody<ActivityHistory>(
                    value: history,
                    onRetry: () => ref.invalidate(activityHistoryProvider),
                    builder: (data) => Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _ConsistencyCard(days: data.days),
                        for (final key in DailyTaskKey.values)
                          if (tracks.contains(key.module) &&
                              data.days.any((d) => d.task(key) != null)) ...[
                            const SizedBox(height: 16),
                            _TaskCard(taskKey: key, days: data.days),
                          ],
                      ],
                    ),
                  ),
                  if (tracks.contains(TrackedModule.weight)) ...[
                    const SizedBox(height: 16),
                    const _WeightCard(),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RangePicker extends StatelessWidget {
  const _RangePicker({required this.selected, required this.onChanged});

  final int selected;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      children: [
        for (final days in const [7, 14, 30])
          ChoiceChip(
            key: ValueKey('range-$days'),
            label: Text('$days dias'),
            selected: selected == days,
            onSelected: (_) => onChanged(days),
          ),
      ],
    );
  }
}

/// Uma faixa com um quadradinho por dia + sequência atual e melhor sequência.
class _ConsistencyCard extends ConsumerWidget {
  const _ConsistencyCard({required this.days});

  final List<ActivityDay> days;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(gamificationProvider);
    final active = daysWithActivity(days);

    return AppCard(
      key: const ValueKey('stats-consistency'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const CardHeader(
            icon: Icons.local_fire_department_rounded,
            title: 'Constância',
            subtitle: 'Um quadradinho por dia',
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 5,
            runSpacing: 5,
            children: [for (final day in days) _DaySquare(day: day)],
          ),
          const SizedBox(height: 12),
          Text(
            active == 0
                ? 'Registre um hábito para começar a sua sequência.'
                : 'Você cuidou de si em $active de ${days.length} dias.',
            key: const ValueKey('stats-active-days'),
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 10),
          const _Legend(),
          if (status.hasValue) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _Tile(
                    label: 'Sequência atual',
                    value: _daysText(status.requireValue.streakDays),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _Tile(
                    label: 'Melhor sequência',
                    value: _daysText(status.requireValue.maxStreakDays),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  static String _daysText(int n) => n == 1 ? '1 dia' : '$n dias';
}

class _DaySquare extends StatelessWidget {
  const _DaySquare({required this.day});

  final ActivityDay day;

  @override
  Widget build(BuildContext context) {
    final started = day.anyHabit || day.tasksDone > 0;
    final color = day.complete
        ? AppColors.success
        : started
        ? AppColors.brandPurple.withValues(alpha: .6)
        : day.restDay
        ? AppColors.brandLilac.withValues(alpha: .6)
        : AppColors.muted;
    final label = day.complete
        ? 'meta cumprida'
        : started
        ? 'cuidou de si'
        : day.restDay
        ? 'descanso'
        : 'sem registro';
    return Semantics(
      label: '${shortDate(day.dayKey)}: $label',
      child: Container(
        key: ValueKey('day-${day.dayKey}'),
        width: 22,
        height: 22,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(6),
        ),
        child: day.restDay && !started
            ? const Icon(Icons.nightlight_round, size: 13, color: Colors.white)
            : null,
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    Widget item(Color color, String text) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        const SizedBox(width: 4),
        Text(
          text,
          style: const TextStyle(fontSize: 12, color: AppColors.mutedForeground),
        ),
      ],
    );
    return Wrap(
      spacing: 12,
      runSpacing: 4,
      children: [
        item(AppColors.success, 'Meta cumprida'),
        item(AppColors.brandPurple.withValues(alpha: .6), 'Cuidou de si'),
        item(AppColors.brandLilac.withValues(alpha: .6), 'Descanso'),
      ],
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surfaceSecondary,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 12, color: AppColors.mutedForeground),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
          ),
        ],
      ),
    );
  }
}

/// Barras do progresso diário de uma tarefa (água, remédios, treino, refeições).
class _TaskCard extends StatelessWidget {
  const _TaskCard({required this.taskKey, required this.days});

  final DailyTaskKey taskKey;
  final List<ActivityDay> days;

  @override
  Widget build(BuildContext context) {
    final need = needFor(taskKey);
    final title = switch (taskKey) {
      DailyTaskKey.hydration => 'Água',
      DailyTaskKey.medication => 'Remédios',
      DailyTaskKey.exercise => 'Exercício',
      DailyTaskKey.meals => 'Refeições',
    };
    final bars = [
      for (final day in days)
        DayBar(
          label: days.length > 14 ? '' : weekdayLetter(day.dayKey),
          value: taskProgress(day, taskKey),
          done: day.task(taskKey)?.done ?? false,
        ),
    ];

    return AppCard(
      key: ValueKey('stats-task-${taskKey.api}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CardHeader(icon: need.icon, title: title),
          const SizedBox(height: 12),
          DayBars(key: ValueKey('bars-${taskKey.api}'), bars: bars),
          const SizedBox(height: 8),
          Text(
            summarizeTask(taskKey, fromFirstActivity(days)),
            key: ValueKey('summary-${taskKey.api}'),
            style: const TextStyle(color: AppColors.mutedForeground),
          ),
        ],
      ),
    );
  }
}

class _WeightCard extends ConsumerWidget {
  const _WeightCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final series = ref.watch(weightSeriesProvider);
    final goals = ref.watch(goalsProvider);
    final target = goals.maybeWhen(
      data: (list) {
        for (final g in list) {
          if (g.kind == GoalKind.weight && !g.achieved) return g.targetValue;
        }
        return null;
      },
      orElse: () => null,
    );

    return AppCard(
      key: const ValueKey('stats-weight'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const CardHeader(
            icon: Icons.monitor_weight_outlined,
            title: 'Peso',
            subtitle: 'Últimos 90 dias',
          ),
          const SizedBox(height: 12),
          AsyncBody<List<WeightLog>>(
            value: series,
            onRetry: () => ref.invalidate(weightSeriesProvider),
            builder: (logs) {
              if (logs.isEmpty) {
                return const Text(
                  'Quando você registrar o peso na tela inicial, a evolução '
                  'aparece aqui.',
                  style: TextStyle(color: AppColors.mutedForeground),
                );
              }
              final fmt = NumberFormat('0.0', 'pt_BR');
              final change = weightChange(logs);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  WeightLineChart(
                    key: const ValueKey('weight-chart'),
                    points: [
                      for (final l in logs) WeightPointData(l.loggedAt, l.weightKg),
                    ],
                    target: target,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Último registro: ${fmt.format(logs.last.weightKg)} kg',
                    key: const ValueKey('weight-last'),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  if (change != null)
                    Text(
                      'Nas últimas 4 semanas: ${describeChange(change)}',
                      key: const ValueKey('weight-change'),
                      style: const TextStyle(color: AppColors.mutedForeground),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 12),
          const Text(
            'O número da balança é só uma informação entre várias. O seu pet '
            'acompanha os seus hábitos, não só o peso.',
            style: TextStyle(fontSize: 12, color: AppColors.mutedForeground),
          ),
        ],
      ),
    );
  }
}
