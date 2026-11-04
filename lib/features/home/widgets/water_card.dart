import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../widgets/app_card.dart';
import '../../../widgets/async_body.dart';
import '../../../widgets/progress_ring.dart';
import '../../../widgets/run_action.dart';
import '../../../widgets/value_sheet.dart';
import '../../auth/auth_controller.dart';
import '../../health/health_providers.dart';
import '../../health/health_repository.dart';
import 'card_header.dart';

class WaterCard extends ConsumerStatefulWidget {
  const WaterCard({super.key});

  @override
  ConsumerState<WaterCard> createState() => _WaterCardState();
}

class _WaterCardState extends ConsumerState<WaterCard> {
  bool _saving = false;

  Future<void> _add(int amountMl) async {
    if (_saving || amountMl <= 0) return;
    setState(() => _saving = true);
    final ok = await runAction(
      context,
      () => ref.read(healthRepositoryProvider).addHydration(amountMl),
      successTitle: 'Hidratação registrada!',
      successMessage: '+$amountMl ml. Continue assim!',
    );
    if (ok) {
      ref.invalidate(hydrationTodayProvider);
      ref.invalidate(gamificationProvider);
    }
    if (mounted) setState(() => _saving = false);
  }

  Future<void> _askAmount() async {
    final value = await showValueSheet(
      context,
      title: 'Adicionar hidratação',
      subtitle: 'Informe a quantidade de água em mililitros (ml).',
      hint: 'Ex: 350',
      formatters: [
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(4),
      ],
    );
    final amount = int.tryParse(value ?? '');
    if (amount != null) await _add(amount);
  }

  @override
  Widget build(BuildContext context) {
    final goal = ref.watch(authControllerProvider).user?.profile.dailyHydrationGoal ?? 2000;
    final water = ref.watch(hydrationTodayProvider);

    return AppCard(
      radius: const BorderRadius.only(
        topLeft: Radius.circular(48),
        topRight: Radius.circular(24),
        bottomRight: Radius.circular(48),
        bottomLeft: Radius.circular(32),
      ),
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CardHeader(
            icon: Icons.water_drop_outlined,
            title: 'Hidratação',
            subtitle: 'Meta: $goal ml / dia',
            color: AppColors.brandPurpleDark,
          ),
          const SizedBox(height: 16),
          AsyncBody<int>(
            value: water,
            onRetry: () => ref.invalidate(hydrationTodayProvider),
            builder: (current) {
              final percent = goal > 0 ? (current / goal * 100).round() : 0;
              return Column(
                children: [
                  Semantics(
                    label: '$current mililitros de $goal bebidos hoje, $percent% da meta',
                    child: ProgressRing(
                      progress: goal > 0 ? current / goal : 0,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '$current',
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                          const Text(
                            'ml',
                            style: TextStyle(
                              color: AppColors.mutedForeground,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '$percent% da meta',
                    style: const TextStyle(color: AppColors.mutedForeground),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(child: _QuickButton(label: '+ 200 ml', onTap: _saving ? null : () => _add(200))),
              const SizedBox(width: 12),
              Expanded(child: _QuickButton(label: '+ 500 ml', onTap: _saving ? null : () => _add(500))),
              const SizedBox(width: 12),
              Tooltip(
                message: 'Informar outro valor',
                child: _QuickButton(
                  icon: Icons.add,
                  onTap: _saving ? null : _askAmount,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _QuickButton extends StatelessWidget {
  const _QuickButton({this.label, this.icon, required this.onTap});

  final String? label;
  final IconData? icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48,
      width: label == null ? 48 : null,
      child: FilledButton(
        onPressed: onTap,
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.brandLilac.withValues(alpha: 0.25),
          foregroundColor: AppColors.brandPurpleDark,
          shape: const StadiumBorder(),
          padding: EdgeInsets.zero,
          elevation: 0,
        ),
        child: label != null
            ? Text(label!, style: const TextStyle(fontWeight: FontWeight.w600))
            : Icon(icon, size: 22),
      ),
    );
  }
}
