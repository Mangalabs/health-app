import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/day_utils.dart';
import '../../auth/auth_controller.dart';
import '../../health/health_models.dart';
import '../../health/health_providers.dart';

class HomeHeader extends ConsumerWidget {
  const HomeHeader({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = ref.watch(authControllerProvider).user?.profile.name;
    final status = ref.watch(gamificationProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${greetingFor(DateTime.now())}, ${name == null || name.isEmpty ? 'Amigo(a)' : name}!',
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                color: AppColors.brandPurple,
                fontWeight: FontWeight.w700,
              ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Pronto para cuidar de você hoje?',
          style: TextStyle(color: AppColors.mutedForeground),
        ),
        const SizedBox(height: 16),
        if (status.hasValue) LevelBar(status: status.requireValue),
      ],
    );
  }
}

class LevelBar extends StatelessWidget {
  const LevelBar({super.key, required this.status});

  final GamificationStatus status;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border.withValues(alpha: 0.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                'Nível ${status.level}',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: AppColors.brandPurpleDark,
                ),
              ),
              const Spacer(),
              Icon(
                Icons.local_fire_department,
                size: 20,
                color: status.streakDays > 0 ? const Color(0xFFF97316) : AppColors.border,
              ),
              const SizedBox(width: 4),
              Text(
                status.streakDays == 1 ? '1 dia' : '${status.streakDays} dias',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: (status.progressPercentage / 100).clamp(0, 1).toDouble(),
              minHeight: 8,
              backgroundColor: AppColors.brandLilac.withValues(alpha: 0.3),
              color: AppColors.brandPurple,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${status.xpIntoLevel} / ${status.nextLevelGoal} XP',
            style: const TextStyle(color: AppColors.mutedForeground, fontSize: 12),
          ),
        ],
      ),
    );
  }
}
