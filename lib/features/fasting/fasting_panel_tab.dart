import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/body_goal.dart';
import '../../core/theme/app_colors.dart';
import '../../widgets/app_card.dart';
import '../../widgets/async_body.dart';
import '../auth/auth_controller.dart';
import '../health/health_models.dart';
import '../health/health_repository.dart';
import '../home/widgets/weight_card.dart' show formatKg;
import '../statistics/charts.dart';
import 'fasting_chart_data.dart';
import 'fasting_models.dart';
import 'fasting_repository.dart';

/// Um ano de pesos, para o gráfico do painel.
final panelWeightProvider = FutureProvider.autoDispose<List<WeightLog>>(
  (ref) => ref
      .watch(healthRepositoryProvider)
      .weightLogsSince(DateTime.now().subtract(const Duration(days: 365))),
);

/// Aba do painel: os totais e os gráficos de horas e de peso.
class FastingPanelTab extends ConsumerStatefulWidget {
  const FastingPanelTab({super.key, this.clock = DateTime.now});

  final DateTime Function() clock;

  @override
  ConsumerState<FastingPanelTab> createState() => _PanelState();
}

class _PanelState extends ConsumerState<FastingPanelTab> {
  ChartPeriod _hours = ChartPeriod.week;
  ChartPeriod _weight = ChartPeriod.month;

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(authControllerProvider).user?.profile;
    final stats = ref.watch(fastingStatsProvider);
    return ListView(
      key: const ValueKey('fasting-panel'),
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: [
        AsyncBody<FastingStats>(
          value: stats,
          onRetry: () => ref.invalidate(fastingStatsProvider),
          builder: (stats) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _totals(stats),
              const SizedBox(height: 12),
              _hoursCard(stats),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (profile?.tracks(TrackedModule.weight) ?? false)
          _weightCard(profile!.targetWeightKg)
        else
          const AppCard(
            child: Text(
              'Para ver o gráfico de peso, ligue o módulo Peso em Perfil.',
              key: ValueKey('panel-weight-off'),
            ),
          ),
      ],
    );
  }

  Widget _totals(FastingStats stats) {
    String hours(double value) =>
        formatShort(Duration(minutes: (value * 60).round()));
    final items = [
      ('Jejuns', '${stats.totalFasts}', 'total'),
      ('Mais longo', hours(stats.longestHours), 'longest'),
      ('Tempo total', hours(stats.totalHours), 'time'),
      ('Dias em jejum', '${stats.daysFasted}', 'days'),
      ('Média', hours(stats.averageHours), 'average'),
      ('Sequência', '${stats.streakDays}', 'streak'),
    ];
    return LayoutBuilder(
      builder: (context, box) => Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final (label, value, id) in items)
            SizedBox(
              width: (box.maxWidth - 10) / 2,
              child: AppCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(
                        color: AppColors.mutedForeground,
                        fontSize: 12,
                      ),
                    ),
                    Text(
                      value,
                      key: ValueKey('stat-$id'),
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: AppColors.brandPurpleDark,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _periods(
    String id,
    ChartPeriod value,
    ValueChanged<ChartPeriod> onChanged,
  ) => SegmentedButton<ChartPeriod>(
    key: ValueKey(id),
    showSelectedIcon: false,
    segments: [
      for (final p in ChartPeriod.values)
        ButtonSegment(value: p, label: Text(p.label)),
    ],
    selected: {value},
    onSelectionChanged: (s) => onChanged(s.first),
  );

  Widget _hoursCard(FastingStats stats) {
    final chart = hoursChart(stats.hoursByDay, _hours, widget.clock());
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Horas em jejum',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          _periods(
            'panel-hours-period',
            _hours,
            (p) => setState(() => _hours = p),
          ),
          const SizedBox(height: 14),
          DayBars(bars: chart.bars, height: 120),
          const SizedBox(height: 6),
          Text(
            _hours == ChartPeriod.year
                ? 'Média por dia jejuado em cada mês. Topo: '
                      '${chart.top.round()} h.'
                : 'Horas por dia. Topo do gráfico: ${chart.top.round()} h.',
            style: const TextStyle(
              color: AppColors.mutedForeground,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }

  Widget _weightCard(double? target) {
    final logs = ref.watch(panelWeightProvider);
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Peso',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          _periods(
            'panel-weight-period',
            _weight,
            (p) => setState(() => _weight = p),
          ),
          const SizedBox(height: 14),
          AsyncBody<List<WeightLog>>(
            value: logs,
            onRetry: () => ref.invalidate(panelWeightProvider),
            builder: (logs) {
              final points = weightPoints(logs, _weight, widget.clock());
              if (points.isEmpty) {
                return const Text(
                  'Sem peso registrado neste período. Anote pelo Diário.',
                  key: ValueKey('panel-weight-empty'),
                  style: TextStyle(color: AppColors.mutedForeground),
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  WeightLineChart(
                    key: const ValueKey('panel-weight-chart'),
                    points: points,
                    target: target,
                    height: 170,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Atual: ${formatKg(points.last.kg)}'
                    '${target == null ? '' : ' · Meta: ${formatKg(target)}'}',
                    key: const ValueKey('panel-weight-now'),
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
