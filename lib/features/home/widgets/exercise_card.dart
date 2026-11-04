import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_card.dart';
import '../../../widgets/async_body.dart';
import '../../../widgets/run_action.dart';
import '../../health/health_models.dart';
import '../../health/health_providers.dart';
import '../../health/health_repository.dart';
import 'card_header.dart';

const _durations = [15, 30, 45, 60];

class ExerciseCard extends ConsumerStatefulWidget {
  const ExerciseCard({super.key});

  @override
  ConsumerState<ExerciseCard> createState() => _ExerciseCardState();
}

class _ExerciseCardState extends ConsumerState<ExerciseCard> {
  bool _saving = false;
  bool _editing = false;
  int? _minutes;

  Future<void> _log(bool didExercise) async {
    if (_saving) return;
    setState(() => _saving = true);
    final ok = await runAction(
      context,
      () => ref.read(healthRepositoryProvider).logExercise(
            didExercise: didExercise,
            minutes: didExercise ? _minutes : null,
          ),
      successTitle: didExercise ? 'Treino registrado!' : 'Tudo bem, amanhã tem mais',
      successMessage: didExercise ? 'Seu pet ficou orgulhoso.' : null,
    );
    if (ok) {
      ref.invalidate(exerciseTodayProvider);
      ref.invalidate(gamificationProvider);
      _editing = false;
      _minutes = null;
    }
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final exercise = ref.watch(exerciseTodayProvider);

    return AppCard(
      radius: const BorderRadius.only(
        topLeft: Radius.circular(32),
        topRight: Radius.circular(48),
        bottomRight: Radius.circular(24),
        bottomLeft: Radius.circular(40),
      ),
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const CardHeader(
            icon: Icons.fitness_center,
            title: 'Exercício',
            subtitle: 'Você se mexeu hoje?',
            color: AppColors.brandPurpleDark,
          ),
          const SizedBox(height: 16),
          AsyncBody<ExerciseLog?>(
            value: exercise,
            onRetry: () => ref.invalidate(exerciseTodayProvider),
            builder: (log) {
              if (log != null && !_editing) return _Summary(log: log, onEdit: () => setState(() => _editing = true));
              return _Form(
                minutes: _minutes,
                saving: _saving,
                onMinutes: (m) => setState(() => _minutes = _minutes == m ? null : m),
                onYes: () => _log(true),
                onNo: () => _log(false),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.log, required this.onEdit});

  final ExerciseLog log;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final done = log.didExercise;
    final minutes = log.durationMinutes;
    return Row(
      children: [
        Icon(
          done ? Icons.check_circle : Icons.remove_circle_outline,
          color: done ? AppColors.successDark : AppColors.mutedForeground,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            done
                ? 'Treino feito${minutes != null ? ' · $minutes min' : ''}'
                : 'Hoje foi dia de descanso',
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: done ? AppColors.successDark : AppColors.foreground,
            ),
          ),
        ),
        TextButton(onPressed: onEdit, child: const Text('Alterar')),
      ],
    );
  }
}

class _Form extends StatelessWidget {
  const _Form({
    required this.minutes,
    required this.saving,
    required this.onMinutes,
    required this.onYes,
    required this.onNo,
  });

  final int? minutes;
  final bool saving;
  final ValueChanged<int> onMinutes;
  final VoidCallback onYes;
  final VoidCallback onNo;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final m in _durations)
              ChoiceChip(
                label: Text('$m min'),
                selected: minutes == m,
                onSelected: saving ? null : (_) => onMinutes(m),
              ),
          ],
        ),
        const SizedBox(height: 16),
        AppButton(
          label: 'Treinei hoje',
          variant: AppButtonVariant.success,
          loading: saving,
          onPressed: onYes,
        ),
        const SizedBox(height: 8),
        AppButton(
          label: 'Hoje não',
          variant: AppButtonVariant.outline,
          onPressed: saving ? null : onNo,
        ),
      ],
    );
  }
}
