import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/models/app_user.dart';
import '../../core/models/body_goal.dart';
import '../../core/router/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_toast.dart';
import '../../widgets/async_body.dart';
import '../../widgets/run_action.dart';
import '../../widgets/value_sheet.dart';
import '../auth/auth_controller.dart';
import '../goals/goal_dialogs.dart';
import '../goals/goals_models.dart';
import '../goals/goals_repository.dart';
import '../health/health_providers.dart';
import '../home/widgets/card_header.dart';
import '../home/widgets/daily_goal_card.dart';
import '../pet/pet_dna.dart';
import '../pet/pet_look.dart';
import '../pet/pet_painter.dart';
import '../pet/pet_providers.dart';
import '../shop/shop_repository.dart';
import '../reminders/reminders_card.dart';
import '../setup/setup_screen.dart' show parseKg, validateKg;
import 'profile_repository.dart';

const _minWater = 500;
const _maxWater = 5000;
const _waterStep = 250;
const _defaultFloor = 18.5;
const _minFloor = 16.0;
const _maxFloor = 22.0;

String bmiText(double bmi) =>
    NumberFormat('0.0', 'pt_BR').format(bmi);

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  bool _busy = false;

  /// Salva ajustes do perfil e atualiza a sessão e o pet.
  Future<void> _save({
    bool? bodyMirror,
    int? dailyHydrationGoal,
    double? healthFloorBmi,
  }) async {
    if (_busy) return;
    setState(() => _busy = true);
    final auth = ref.read(authControllerProvider.notifier);
    final repo = ref.read(profileRepositoryProvider);
    final ok = await runAction(context, () async {
      final saved = await repo.updateSettings(
        bodyMirror: bodyMirror,
        dailyHydrationGoal: dailyHydrationGoal,
        healthFloorBmi: healthFloorBmi,
      );
      await auth.updateProfile(saved);
    }, errorTitle: 'Não foi possível salvar');
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      ref.invalidate(petStateProvider);
      refreshProgress(ref);
    }
  }

  Future<void> _changeFloor(Profile profile, double delta) async {
    final next = ((profile.healthFloorBmi + delta) * 10).round() / 10;
    if (next < _minFloor || next > _maxFloor) return;
    if (next < _defaultFloor && profile.healthFloorBmi >= _defaultFloor) {
      final go = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          key: const ValueKey('floor-lower-dialog'),
          title: const Text('Baixar o mínimo de segurança?'),
          content: const Text(
            'O mínimo de segurança evita que o app incentive um peso baixo '
            'demais. Só diminua se um profissional de saúde orientou.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Manter'),
            ),
            TextButton(
              key: const ValueKey('floor-lower-confirm'),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Baixar mesmo assim'),
            ),
          ],
        ),
      );
      if (go != true) return;
    }
    await _save(healthFloorBmi: next);
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(authControllerProvider).user?.profile;
    final email = ref.watch(authControllerProvider).user?.email ?? '';
    if (profile == null) return const Scaffold();

    final tracks = profile.activeModules;
    return Scaffold(
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 448),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 24, 16, 32),
              children: [
                _Header(profile: profile, email: email),
                const SizedBox(height: 16),
                _ModulesCard(profile: profile),
                const SizedBox(height: 16),
                AppCard(
                  key: const ValueKey('profile-care'),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const CardHeader(
                        icon: Icons.tune_rounded,
                        title: 'Cuidados',
                        subtitle: 'Ajustes que mudam como o pet reage',
                      ),
                      const SizedBox(height: 8),
                      // O card tem fundo próprio; o Material evita que o
                      // ListTile esconda o efeito de toque.
                      Material(
                        type: MaterialType.transparency,
                        child: SwitchListTile(
                          key: const ValueKey('mirror-switch'),
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Corpo do pet acompanha meu peso'),
                          subtitle: const Text(
                            'Desligado, o pet reage só aos seus hábitos e o '
                            'corpo dele não muda.',
                          ),
                          value: profile.bodyMirror,
                          onChanged: _busy
                              ? null
                              : (value) => _save(bodyMirror: value),
                        ),
                      ),
                      if (tracks.contains(TrackedModule.hydration))
                        _Stepper(
                          label: 'Meta de água por dia',
                          valueText:
                              '${NumberFormat.decimalPattern('pt_BR').format(profile.dailyHydrationGoal)} ml',
                          valueKey: 'water-value',
                          minusKey: 'water-minus',
                          plusKey: 'water-plus',
                          onMinus: _busy || profile.dailyHydrationGoal <= _minWater
                              ? null
                              : () => _save(
                                  dailyHydrationGoal:
                                      profile.dailyHydrationGoal - _waterStep,
                                ),
                          onPlus: _busy || profile.dailyHydrationGoal >= _maxWater
                              ? null
                              : () => _save(
                                  dailyHydrationGoal:
                                      profile.dailyHydrationGoal + _waterStep,
                                ),
                        ),
                      _Stepper(
                        label: 'Mínimo de segurança (IMC)',
                        help:
                            'Abaixo disso o pet fica frágil e o app não dá '
                            'moedas por perder mais peso.',
                        valueText: bmiText(profile.healthFloorBmi),
                        valueKey: 'floor-value',
                        minusKey: 'floor-minus',
                        plusKey: 'floor-plus',
                        onMinus: _busy || profile.healthFloorBmi <= _minFloor
                            ? null
                            : () => _changeFloor(profile, -.5),
                        onPlus: _busy || profile.healthFloorBmi >= _maxFloor
                            ? null
                            : () => _changeFloor(profile, .5),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                RemindersCard(profile: profile),
                const SizedBox(height: 16),
                _GoalsCard(profile: profile),
                const SizedBox(height: 24),
                AppButton(
                  key: const ValueKey('sign-out'),
                  label: 'Sair',
                  variant: AppButtonVariant.outline,
                  onPressed: () =>
                      ref.read(authControllerProvider.notifier).signOut(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Header extends ConsumerWidget {
  const _Header({required this.profile, required this.email});

  final Profile profile;
  final String email;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final look = ref.watch(petStateProvider).maybeWhen(
      data: (state) => state.look,
      orElse: () => PetLook.normal,
    );
    final status = ref.watch(gamificationProvider);
    final dna = PetDna.fromJson(
      profile.petDna,
      species: PetSpecies.fromApi(profile.petSpecies),
    );

    return AppCard(
      child: Row(
        children: [
          PetView(
            dna: dna,
            look: look,
            loadout: loadoutOf(profile),
            size: 92,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  profile.name.isEmpty ? 'Você' : profile.name,
                  key: const ValueKey('profile-name'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: AppColors.brandPurple,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (email.isNotEmpty)
                  Text(
                    email,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.mutedForeground,
                      fontSize: 13,
                    ),
                  ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (profile.petName.isNotEmpty)
                      Text(
                        'Pet: ${profile.petName}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    if (status.hasValue)
                      Text(
                        'Nível ${status.requireValue.level}',
                        key: const ValueKey('profile-level'),
                        style: const TextStyle(
                          color: AppColors.brandPurpleDark,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    CoinChip(coins: profile.coins),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ModulesCard extends StatelessWidget {
  const _ModulesCard({required this.profile});

  final Profile profile;

  @override
  Widget build(BuildContext context) {
    final tracks = profile.activeModules;
    return AppCard(
      key: const ValueKey('profile-modules'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const CardHeader(
            icon: Icons.checklist_rounded,
            title: 'O que acompanho',
            subtitle: 'O pet só reage ao que está ativo',
          ),
          const SizedBox(height: 12),
          if (tracks.isEmpty)
            const Text(
              'Nada por enquanto. O pet fica só de companhia.',
              style: TextStyle(color: AppColors.mutedForeground),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final module in TrackedModule.values)
                  if (tracks.contains(module))
                    Chip(
                      key: ValueKey('module-${module.name}'),
                      avatar: Icon(module.icon, size: 18),
                      label: Text(module.label),
                    ),
              ],
            ),
          const SizedBox(height: 12),
          _SummaryLine(profile: profile),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              key: const ValueKey('edit-setup'),
              onPressed: () => context.push(AppRoutes.setup),
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Editar'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Altura e objetivo, quando a pessoa informou.
class _SummaryLine extends StatelessWidget {
  const _SummaryLine({required this.profile});

  final Profile profile;

  @override
  Widget build(BuildContext context) {
    final parts = [
      if (profile.heightCm != null) '${profile.heightCm} cm',
      if (profile.bodyGoal != null) 'Objetivo: ${profile.bodyGoal!.label}',
      if (profile.targetWeightKg != null)
        'Peso meta: ${formatKg(profile.targetWeightKg!)} kg',
    ];
    if (parts.isEmpty) return const SizedBox.shrink();
    return Text(
      parts.join(' · '),
      key: const ValueKey('profile-summary'),
      style: const TextStyle(color: AppColors.mutedForeground),
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.label,
    required this.valueText,
    required this.valueKey,
    required this.minusKey,
    required this.plusKey,
    required this.onMinus,
    required this.onPlus,
    this.help,
  });

  final String label;
  final String? help;
  final String valueText;
  final String valueKey;
  final String minusKey;
  final String plusKey;
  final VoidCallback? onMinus;
  final VoidCallback? onPlus;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              IconButton.outlined(
                key: ValueKey(minusKey),
                tooltip: 'Diminuir',
                onPressed: onMinus,
                icon: const Icon(Icons.remove),
              ),
              SizedBox(
                width: 84,
                child: Text(
                  valueText,
                  key: ValueKey(valueKey),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              IconButton.outlined(
                key: ValueKey(plusKey),
                tooltip: 'Aumentar',
                onPressed: onPlus,
                icon: const Icon(Icons.add),
              ),
            ],
          ),
          if (help != null)
            Text(
              help!,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.mutedForeground,
              ),
            ),
        ],
      ),
    );
  }
}

class _GoalsCard extends ConsumerStatefulWidget {
  const _GoalsCard({required this.profile});

  final Profile profile;

  @override
  ConsumerState<_GoalsCard> createState() => _GoalsCardState();
}

class _GoalsCardState extends ConsumerState<_GoalsCard> {
  bool _busy = false;

  Future<void> _cancel(Goal goal) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cancelar esta meta?'),
        content: const Text(
          'As moedas e o XP que você já ganhou continuam com você.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Manter'),
          ),
          TextButton(
            key: const ValueKey('goal-cancel-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Cancelar meta'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final repo = ref.read(goalsRepositoryProvider);
    final done = await runAction(
      context,
      () => repo.cancel(goal.id),
      errorTitle: 'Não foi possível cancelar',
    );
    if (done) ref.invalidate(goalsProvider);
  }

  Future<void> _newWeightGoal() async {
    final raw = await showValueSheet(
      context,
      title: 'Peso meta',
      subtitle: 'Em kg, por exemplo 62,5',
      hint: '62,5',
      confirmLabel: 'Criar meta',
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      formatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9,.]'))],
    );
    if (raw == null || !mounted) return;
    final error = validateKg(raw);
    final kg = parseKg(raw);
    if (error != null || kg == null) {
      AppToast.show(
        context,
        title: 'Peso meta',
        message: error ?? 'Use um peso entre 25 e 400 kg.',
        type: ToastType.error,
      );
      return;
    }

    setState(() => _busy = true);
    final repo = ref.read(goalsRepositoryProvider);
    var created = false;
    final ok = await runAction(context, () async {
      try {
        await repo.createWeightGoal(kg);
        created = true;
      } on TargetBelowFloor catch (e) {
        // Quem escolhe "Ajustar meta" só volta para digitar outro peso.
        if (!mounted || !await confirmBelowFloor(context, e.floorKg, e.message)) {
          return;
        }
        await repo.createWeightGoal(kg, confirmBelowFloor: true);
        created = true;
      }
    }, errorTitle: 'Não foi possível criar');
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok && created) {
      ref.invalidate(goalsProvider);
      AppToast.show(context, title: 'Meta criada!', type: ToastType.success);
    }
  }

  Future<void> _newWorkoutGoal() async {
    var perWeek = 3;
    final chosen = await showDialog<int>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: const Text('Treinos por semana'),
          content: Wrap(
            spacing: 8,
            children: [
              for (var n = 1; n <= 7; n++)
                ChoiceChip(
                  key: ValueKey('workouts-$n'),
                  label: Text('$n'),
                  selected: perWeek == n,
                  onSelected: (_) => setLocal(() => perWeek = n),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Agora não'),
            ),
            TextButton(
              key: const ValueKey('workouts-confirm'),
              onPressed: () => Navigator.pop(context, perWeek),
              child: const Text('Criar meta'),
            ),
          ],
        ),
      ),
    );
    if (chosen == null || !mounted) return;
    setState(() => _busy = true);
    final repo = ref.read(goalsRepositoryProvider);
    final ok = await runAction(
      context,
      () => repo.createWeeklyWorkouts(chosen),
      successTitle: 'Meta criada!',
      errorTitle: 'Não foi possível criar',
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) ref.invalidate(goalsProvider);
  }

  @override
  Widget build(BuildContext context) {
    final goals = ref.watch(goalsProvider);
    final tracks = widget.profile.activeModules;

    return AppCard(
      key: const ValueKey('profile-goals'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const CardHeader(
            icon: Icons.flag_rounded,
            title: 'Minhas metas',
            subtitle: 'Cada degrau conquistado rende moedas',
          ),
          const SizedBox(height: 12),
          AsyncBody<List<Goal>>(
            value: goals,
            onRetry: () => ref.invalidate(goalsProvider),
            builder: (list) {
              final active = list.where((g) => !g.achieved).toList();
              final done = list.where((g) => g.achieved).toList();
              final canWeight =
                  tracks.contains(TrackedModule.weight) &&
                  !active.any((g) => g.kind == GoalKind.weight);
              final canWorkouts =
                  tracks.contains(TrackedModule.exercise) &&
                  !active.any((g) => g.kind == GoalKind.weeklyWorkouts);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (list.isEmpty)
                    const Text(
                      'Nenhuma meta por enquanto. Crie uma quando quiser.',
                      key: ValueKey('goals-empty'),
                      style: TextStyle(color: AppColors.mutedForeground),
                    ),
                  for (final goal in active)
                    _GoalRow(goal: goal, onCancel: () => _cancel(goal)),
                  for (final goal in done) _GoalRow(goal: goal),
                  if (canWeight || canWorkouts) const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      if (canWeight)
                        OutlinedButton.icon(
                          key: const ValueKey('new-weight-goal'),
                          onPressed: _busy ? null : _newWeightGoal,
                          icon: const Icon(Icons.add),
                          label: const Text('Meta de peso'),
                        ),
                      if (canWorkouts)
                        OutlinedButton.icon(
                          key: const ValueKey('new-workout-goal'),
                          onPressed: _busy ? null : _newWorkoutGoal,
                          icon: const Icon(Icons.add),
                          label: const Text('Meta de treinos'),
                        ),
                    ],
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

class _GoalRow extends StatelessWidget {
  const _GoalRow({required this.goal, this.onCancel});

  final Goal goal;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final reached = goal.checkpoints.where((c) => c.achievedAt != null).length;
    final total = goal.checkpoints.length;
    final isWeight = goal.kind == GoalKind.weight;

    final title = isWeight
        ? 'Peso meta: ${formatKg(goal.targetValue)} kg'
        : '${goal.targetValue.round()} treinos por semana';
    final subtitle = goal.achieved
        ? 'Conquistada!'
        : isWeight
        ? 'De ${formatKg(goal.startValue)} kg para ${formatKg(goal.targetValue)} kg'
        : 'Cada semana que você bate a meta rende moedas';

    return Padding(
      key: ValueKey('goal-${goal.id}'),
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Icon(
            goal.achieved
                ? Icons.emoji_events_rounded
                : isWeight
                ? Icons.monitor_weight_outlined
                : Icons.fitness_center_rounded,
            color: goal.achieved ? coinColor : AppColors.brandPurple,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.mutedForeground,
                  ),
                ),
                if (isWeight && total > 0 && !goal.achieved) ...[
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: reached / total,
                      minHeight: 6,
                      backgroundColor: AppColors.brandLilac.withValues(alpha: .3),
                      color: AppColors.brandPurple,
                    ),
                  ),
                  Text(
                    '$reached de $total degraus',
                    key: ValueKey('goal-steps-${goal.id}'),
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.mutedForeground,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (onCancel != null)
            IconButton(
              key: ValueKey('goal-cancel-${goal.id}'),
              tooltip: 'Cancelar meta',
              onPressed: onCancel,
              icon: const Icon(Icons.close_rounded),
            ),
        ],
      ),
    );
  }
}
