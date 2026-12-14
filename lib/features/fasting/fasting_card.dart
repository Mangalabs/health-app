import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_card.dart';
import '../../widgets/async_body.dart';
import '../home/widgets/card_header.dart';
import 'fasting_models.dart';
import 'fasting_repository.dart';
import 'fasting_stages.dart';

/// Resumo do jejum no Início; o resto fica na tela própria.
class FastingCard extends ConsumerStatefulWidget {
  const FastingCard({super.key, this.clock = DateTime.now});

  final DateTime Function() clock;

  @override
  ConsumerState<FastingCard> createState() => _FastingCardState();
}

class _FastingCardState extends ConsumerState<FastingCard> {
  late final Timer _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(
      const Duration(seconds: 30),
      (_) => setState(() {}),
    );
  }

  @override
  void dispose() {
    _ticker.cancel();
    super.dispose();
  }

  Future<void> _open() async {
    await context.push(AppRoutes.fasting);
    if (mounted) ref.invalidate(fastingProvider);
  }

  @override
  Widget build(BuildContext context) {
    final overview = ref.watch(fastingProvider);
    return AppCard(
      key: const ValueKey('fasting-card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const CardHeader(
            icon: Icons.hourglass_bottom_rounded,
            title: 'Jejum',
            subtitle: 'Jejum intermitente',
          ),
          const SizedBox(height: 12),
          AsyncBody<FastingOverview>(
            value: overview,
            onRetry: () => ref.invalidate(fastingProvider),
            builder: _summary,
          ),
          const SizedBox(height: 12),
          AppButton(
            key: const ValueKey('fasting-open'),
            label: 'Abrir jejum',
            variant: AppButtonVariant.outline,
            onPressed: _open,
          ),
        ],
      ),
    );
  }

  Widget _summary(FastingOverview data) {
    final active = data.active;
    final now = widget.clock();
    if (active == null) {
      final plan = data.todayPlan;
      final hours = plan.hoursWith(data.customHours);
      return Text(
        'Nenhum jejum em andamento. Plano de hoje: ${plan.labelFor(hours)}.',
        key: const ValueKey('fasting-card-status'),
        style: const TextStyle(color: AppColors.mutedForeground),
      );
    }
    final elapsed = active.duration(now);
    final target = Duration(hours: active.targetHours);
    final over = elapsed > Duration(hours: data.rules.limitFor(active.plan));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${formatShort(elapsed)} · ${stageAt(elapsed).name}',
          key: const ValueKey('fasting-card-status'),
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
            value: (elapsed.inSeconds / target.inSeconds).clamp(0.0, 1.0),
            minHeight: 10,
            color: over ? AppColors.destructive : AppColors.brandPurple,
            backgroundColor: AppColors.surfaceSecondary,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          over
              ? 'Passou do limite. Coma alguma coisa e encerre.'
              : elapsed >= target
              ? 'Plano ${active.label} cumprido.'
              : 'Meta '
                    '${formatMoment(active.startedAt.add(target), now: now).toLowerCase()}',
          style: TextStyle(
            color: over ? AppColors.destructive : AppColors.mutedForeground,
          ),
        ),
      ],
    );
  }
}
