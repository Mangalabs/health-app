import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/models/body_goal.dart';
import '../../core/models/fasting_plan.dart';
import '../../core/theme/app_colors.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_card.dart';
import '../../widgets/async_body.dart';
import '../../widgets/run_action.dart';
import '../auth/auth_controller.dart';
import '../profile/profile_repository.dart';
import 'fasting_actions.dart';
import 'fasting_models.dart';
import 'fasting_plans_screen.dart';
import 'fasting_repository.dart';
import 'fasting_ring.dart';
import 'fasting_stages.dart';

/// Em que horas de um jejum de 72 h o app pergunta como a pessoa está.
const extendedCheckpoints = [24, 36, 48, 72];

/// Aba principal: o anel, o botão e os horários.
class FastingTimerTab extends ConsumerStatefulWidget {
  const FastingTimerTab({super.key, this.clock = DateTime.now, this.action});

  final DateTime Function() clock;

  /// Pedido vindo do botão de um aviso (`end` ou `unwell`), atendido uma vez.
  final String? action;

  @override
  ConsumerState<FastingTimerTab> createState() => _TimerTabState();
}

class _TimerTabState extends ConsumerState<FastingTimerTab>
    with FastingActions {
  late final Timer _ticker;

  /// Plano escolhido agora há pouco, que passa na frente do plano do dia.
  FastingPlan? _picked;
  bool _checkingIn = false;
  late String? _pending = widget.action;

  @override
  DateTime now() => widget.clock();

  Future<void> _answerNotice() async {
    final action = _pending;
    if (action == null || !mounted || busy) return;
    if (ref.read(fastingProvider).value?.active == null) return;
    _pending = null;
    _checkingIn = true;
    if (action == 'unwell') {
      final stop = await confirmDialog(
        context,
        'Coma alguma coisa agora e beba água. Se continuar mal, ou com '
        'desmaio, confusão ou palpitação, procure atendimento.\n\n'
        'Quer encerrar o jejum?',
        title: 'Cuide de você primeiro',
        yes: 'Encerrar o jejum',
        no: 'Ainda não',
      );
      if (stop && mounted) await endFast(confirm: false);
    } else if (action == 'end') {
      await endFast();
    }
    _checkingIn = false;
  }

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      setState(() {});
      _answerNotice().then((_) => _maybeCheckIn());
    });
  }

  @override
  void dispose() {
    _ticker.cancel();
    super.dispose();
  }

  /// Num jejum de 72 h, pergunta como a pessoa está a cada marco alcançado.
  Future<void> _maybeCheckIn() async {
    if (!mounted || _checkingIn || busy) return;
    final active = ref.read(fastingProvider).value?.active;
    if (active == null || !active.plan.isExtended) return;
    if (ModalRoute.of(context)?.isCurrent == false) return;
    final hours = active.duration(now()).inHours;
    final reached = extendedCheckpoints.where((h) => hours >= h).lastOrNull;
    if (reached == null) return;

    _checkingIn = true;
    final store = await SharedPreferences.getInstance();
    final key = 'fasting.checkin.${active.id}';
    if (mounted && (store.getInt(key) ?? 0) < reached) {
      final (question, keep) = switch (reached) {
        24 || 36 => ('Como você está?', 'Estou bem'),
        48 => (
          'Recomendamos quebrar o jejum agora, com uma refeição leve.',
          'Continuar',
        ),
        _ => ('É hora de quebrar o jejum, com uma refeição leve.', 'Agora não'),
      };
      final stop = await confirmDialog(
        context,
        '$question\n\nTontura, desmaio, confusão, palpitação ou fraqueza '
        'forte: coma e procure atendimento.',
        title: '$reached horas de jejum',
        yes: 'Vou quebrar',
        no: keep,
      );
      await store.setInt(key, reached);
      if (stop && mounted) await endFast(confirm: false);
    }
    _checkingIn = false;
  }

  Future<void> _choosePlan(FastingOverview data) async {
    final profile = ref.read(authControllerProvider).user?.profile;
    final active = data.active;
    final current = active?.plan ?? _picked ?? data.todayPlan;
    final choice = await Navigator.of(context).push<PlanChoice>(
      MaterialPageRoute(
        builder: (_) => FastingPlansScreen(
          plan: current,
          customHours: data.customHours,
          weekPlan: data.weekPlan,
          startTime: data.startTime,
          extendedAvailableFrom: data.extendedAvailableFrom,
          medicationNote: profile?.tracks(TrackedModule.medication) ?? false,
        ),
      ),
    );
    if (choice == null || !mounted) return;

    final auth = ref.read(authControllerProvider.notifier);
    final profiles = ref.read(profileRepositoryProvider);
    final saved = await runAction(context, () async {
      await auth.updateProfile(
        await profiles.updateSettings(
          fastingPlan: choice.plan,
          fastingStartTime: choice.startTime,
          fastingCustomHours: choice.customHours,
          fastingWeekPlan: choice.weekPlan,
        ),
      );
    }, errorTitle: 'Não foi possível salvar');
    if (!saved || !mounted) return;
    _picked = choice.plan;

    final changed =
        active != null &&
        (choice.plan != active.plan ||
            (choice.plan == FastingPlan.custom &&
                choice.customHours != active.targetHours));
    if (!changed) {
      refreshFasting();
      return;
    }
    if (choice.plan.isExtended && !await confirmExtended(context)) return;
    await run(
      () => repo.update(
        active.id,
        startedAt: active.startedAt,
        plan: choice.plan,
      ),
      message: (_) => ('Plano trocado', null),
    );
  }

  void _showStage(FastingStage stage, Fast? active) {
    final at = active?.startedAt.add(Duration(hours: stage.hour));
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Icon(stage.icon, size: 40, color: AppColors.brandPurpleDark),
              const SizedBox(height: 8),
              Text(
                stage.name,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              Text(
                at == null
                    ? 'A partir de ${stage.hour} h de jejum'
                    : '${stage.hour} h · ${formatMoment(at, now: now())}',
                key: const ValueKey('stage-when'),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.brandPurpleDark,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              Text(stage.description, textAlign: TextAlign.center),
              const SizedBox(height: 8),
              const Text(
                'Os horários são aproximados e mudam de pessoa para pessoa.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppColors.mutedForeground,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final overview = ref.watch(fastingProvider);
    return SingleChildScrollView(
      key: const ValueKey('fasting-timer'),
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
      child: AsyncBody<FastingOverview>(
        value: overview,
        onRetry: () => ref.invalidate(fastingProvider),
        builder: _body,
      ),
    );
  }

  Widget _body(FastingOverview data) {
    final active = data.active;
    final plan = active?.plan ?? _picked ?? data.todayPlan;
    final target = active?.targetHours ?? plan.hoursWith(data.customHours);
    final elapsed = active?.duration(now());
    final limit = data.rules.limitFor(plan);
    final over = elapsed != null && elapsed > Duration(hours: limit);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            if (data.streakDays > 0)
              Text(
                '🔥 ${data.streakDays} '
                '${data.streakDays == 1 ? 'dia seguido' : 'dias seguidos'}',
                key: const ValueKey('fasting-streak'),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            const Spacer(),
            FilledButton.tonalIcon(
              key: const ValueKey('fasting-plan-button'),
              onPressed: busy || !data.available
                  ? null
                  : () => _choosePlan(data),
              iconAlignment: IconAlignment.end,
              icon: const Icon(Icons.edit, size: 16),
              label: Text(plan.labelFor(target)),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (!data.available) ...[
          Text(
            data.unavailableReason ?? 'O jejum está desligado para você.',
            key: const ValueKey('fasting-unavailable'),
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.mutedForeground),
          ),
          const SizedBox(height: 12),
        ],
        FastingRing(
          targetHours: target,
          elapsed: elapsed,
          over: over,
          onStage: (stage) => _showStage(stage, active),
          child: _center(plan, target, elapsed),
        ),
        const SizedBox(height: 20),
        if (over) ...[
          Text(
            'Passou de $limit h. Coma alguma coisa e encerre: cada hora a '
            'mais tira ${data.rules.penaltyPerHour} XP.',
            key: const ValueKey('fasting-over'),
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.destructive),
          ),
          const SizedBox(height: 12),
        ],
        if (active != null)
          ..._activeControls(data, active)
        else if (data.available)
          ..._idleControls(data, plan),
        if (plan.isExtended) ...[
          const SizedBox(height: 16),
          const AppCard(
            color: Color(0xFFFEF3C7),
            child: Text(
              'Tontura, desmaio, confusão, palpitação ou fraqueza forte: '
              'encerre agora, coma e procure atendimento.',
              key: ValueKey('fasting-symptoms'),
            ),
          ),
        ],
        const SizedBox(height: 24),
        ..._tips(data, plan),
      ],
    );
  }

  Widget _center(FastingPlan plan, int target, Duration? elapsed) {
    const muted = TextStyle(color: AppColors.mutedForeground, fontSize: 13);
    final big = Theme.of(context).textTheme.displaySmall
        ?.copyWith(fontWeight: FontWeight.w800, color: AppColors.foreground);
    final stage = stageAt(elapsed ?? Duration.zero);
    final left = Duration(hours: target) - (elapsed ?? Duration.zero);

    // O FittedBox encolhe o miolo em telas estreitas ou com letra grande.
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            elapsed == null ? Icons.hourglass_empty : stage.icon,
            size: 36,
            color: AppColors.brandPurple,
          ),
          const SizedBox(height: 4),
          Text(elapsed == null ? 'Próximo jejum' : 'Em jejum há', style: muted),
          Text(
            elapsed == null ? '$target h' : formatShort(elapsed),
            key: const ValueKey('fasting-elapsed'),
            style: big,
          ),
          if (elapsed != null) ...[
            Text(
              '${elapsed.inSeconds % 60}s',
              key: const ValueKey('fasting-seconds'),
            ),
            const SizedBox(width: 120, child: Divider()),
            Text(
              left.isNegative ? 'Meta cumprida há' : 'Restante',
              style: muted,
            ),
            Text(
              formatShort(left.abs()),
              key: const ValueKey('fasting-remaining'),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ] else
            Text(plan.labelFor(target), style: muted),
        ],
      ),
    );
  }

  List<Widget> _activeControls(FastingOverview data, Fast active) {
    final goal = active.startedAt.add(Duration(hours: active.targetHours));
    return [
      AppButton(
        key: const ValueKey('fasting-end'),
        label: 'Terminar jejum',
        loading: busy,
        onPressed: endFast,
      ),
      const SizedBox(height: 16),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: _Moment(
              id: 'fasting-adjust-start',
              title: 'Início',
              time: active.startedAt,
              now: now(),
              onEdit: busy || !data.available
                  ? null
                  : () => adjustStart(active),
            ),
          ),
          Expanded(
            child: _Moment(
              id: 'fasting-end-earlier',
              title: 'Fim',
              time: goal,
              now: now(),
              end: true,
              onEdit: busy ? null : () => endEarlier(active),
            ),
          ),
        ],
      ),
      const Text(
        'Parou antes e esqueceu de marcar? Toque no lápis do Fim.',
        textAlign: TextAlign.center,
        style: TextStyle(color: AppColors.mutedForeground, fontSize: 12),
      ),
    ];
  }

  List<Widget> _idleControls(FastingOverview data, FastingPlan plan) {
    final goal = now().add(Duration(hours: plan.hoursWith(data.customHours)));
    final blockedUntil = plan.isExtended ? data.extendedAvailableFrom : null;
    return [
      AppButton(
        key: const ValueKey('fasting-start'),
        label: 'Começar jejum',
        loading: busy,
        onPressed: blockedUntil == null ? () => startFast(data, plan) : null,
      ),
      const SizedBox(height: 8),
      Text(
        blockedUntil == null
            ? 'Começando agora, termina '
                  '${formatMoment(goal, now: now()).toLowerCase()}'
            : 'Outro jejum de 72 h a partir de '
                  '${formatDay(blockedUntil, now: now()).toLowerCase()}. '
                  'Escolha outro plano por enquanto.',
        key: const ValueKey('fasting-preview'),
        textAlign: TextAlign.center,
        style: const TextStyle(color: AppColors.mutedForeground),
      ),
      Wrap(
        alignment: WrapAlignment.center,
        children: [
          TextButton(
            key: const ValueKey('fasting-start-earlier'),
            onPressed: busy || blockedUntil != null
                ? null
                : () => startEarlier(data, plan),
            child: const Text('Comecei mais cedo'),
          ),
          TextButton(
            key: const ValueKey('fasting-add'),
            onPressed: busy ? null : () => addPastFast(data),
            child: const Text('Adicionar jejum passado'),
          ),
        ],
      ),
    ];
  }

  List<Widget> _tips(FastingOverview data, FastingPlan plan) {
    final profile = ref.read(authControllerProvider).user?.profile;
    final rules = data.rules;
    final tips = [
      (Icons.water_drop_outlined, 'Beba água ao longo do jejum.'),
      (Icons.coffee_outlined, 'Café e chá sem açúcar costumam ser aceitos.'),
      (Icons.restaurant_outlined, 'Quebre o jejum com uma refeição leve.'),
      (
        Icons.favorite_border,
        'Sentiu tontura ou fraqueza? Coma e encerre, sem culpa.',
      ),
      if (profile?.tracks(TrackedModule.medication) ?? false)
        (
          Icons.medication_outlined,
          'Remédio que precisa de comida: confirme o horário com quem '
              'receitou.',
        ),
    ];
    return [
      Text('💡 Dicas', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 8),
      for (final (icon, text) in tips)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: AppCard(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Icon(icon, color: AppColors.brandPurple),
                const SizedBox(width: 12),
                Expanded(child: Text(text)),
              ],
            ),
          ),
        ),
      if (data.available)
        Text(
          plan.isExtended
              ? 'O jejum de 72 h não rende XP, moedas nem troféu, e não mexe '
                    'na sequência. Passar de ${rules.extendedHours} h tira '
                    '${rules.penaltyPerHour} XP por hora (até '
                    '${rules.maxPenalty}).'
              : 'Cumprir o plano rende ${rules.rewardXp} XP e '
                    '${rules.rewardCoins} moedas, uma vez por dia. Passar de '
                    '${rules.maxHours} h tira ${rules.penaltyPerHour} XP por '
                    'hora (até ${rules.maxPenalty}). Jejuns de mais de '
                    '${rules.rewardWindowDays} dias atrás só entram no '
                    'histórico.',
          key: const ValueKey('fasting-rules'),
          style: const TextStyle(
            color: AppColors.mutedForeground,
            fontSize: 12,
          ),
        ),
    ];
  }
}

/// "Início" ou "Fim": o dia, a hora e o lápis.
class _Moment extends StatelessWidget {
  const _Moment({
    required this.id,
    required this.title,
    required this.time,
    required this.now,
    required this.onEdit,
    this.end = false,
  });

  final String id;
  final String title;
  final DateTime time;
  final DateTime now;
  final VoidCallback? onEdit;
  final bool end;

  @override
  Widget build(BuildContext context) {
    final pencil = IconButton(
      key: ValueKey(id),
      tooltip: end ? 'Encerrei mais cedo' : 'Corrigir o início',
      icon: const Icon(Icons.edit, size: 18),
      onPressed: onEdit,
    );
    final label = Text(
      title,
      style: const TextStyle(color: AppColors.mutedForeground),
    );
    return Column(
      crossAxisAlignment: end
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: end ? [pencil, label] : [label, pencil],
        ),
        Text(formatDay(time, now: now)),
        Text(formatClock(time)),
      ],
    );
  }
}
