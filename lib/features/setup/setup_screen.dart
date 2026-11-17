import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/app_user.dart';
import '../../core/models/body_goal.dart';
import '../../core/router/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_input.dart';
import '../../widgets/app_toast.dart';
import '../../widgets/run_action.dart';
import '../auth/auth_controller.dart';
import '../goals/goals_models.dart';
import '../goals/goals_repository.dart';
import '../health/health_providers.dart';
import '../health/health_repository.dart';
import '../profile/profile_repository.dart';

/// Altura em cm; vazio vale (é opcional). Null quando está ok.
String? validateHeight(String raw) {
  final text = raw.trim();
  if (text.isEmpty) return null;
  final value = int.tryParse(text);
  if (value == null || value < 100 || value > 250) {
    return 'Use a altura em centímetros, de 100 a 250.';
  }
  return null;
}

/// Peso em kg (aceita vírgula); vazio vale. Null quando está ok.
String? validateKg(String raw) {
  final text = raw.trim();
  if (text.isEmpty) return null;
  final value = parseKg(text);
  if (value == null || value < 25 || value > 400) {
    return 'Use um peso entre 25 e 400 kg.';
  }
  return null;
}

double? parseKg(String raw) {
  final value = double.tryParse(raw.trim().replaceAll(',', '.'));
  if (value == null || !value.isFinite) return null;
  return value;
}

/// O peso meta precisa apontar para o lado do objetivo.
String? validateTargetDirection({
  required BodyGoal? goal,
  required double? current,
  required double? target,
}) {
  if (goal == null || current == null || target == null) return null;
  if (goal.wantsLoss && target >= current) {
    return 'Para ${goal.label.toLowerCase()}, o peso meta fica abaixo do atual.';
  }
  if (goal.wantsGain && target <= current) {
    return 'Para ${goal.label.toLowerCase()}, o peso meta fica acima do atual.';
  }
  return null;
}

/// Meta de água sugerida: cerca de 35 ml por kg, em passos de 50 ml.
int suggestedWaterMl(double weightKg) =>
    ((weightKg * 35 / 50).round() * 50).clamp(1500, 4000);

/// "O que acompanhar?" e "Sobre você". Aparece logo depois de escolher o pet
/// e também pelo convite "Complete seu perfil" na tela inicial.
class SetupScreen extends ConsumerStatefulWidget {
  const SetupScreen({super.key, this.firstTime = false, this.onFinished});

  /// Primeira vez (logo após o onboarding): não há como fechar a tela.
  final bool firstTime;

  /// Para testes; por padrão volta ao início.
  final VoidCallback? onFinished;

  @override
  ConsumerState<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends ConsumerState<SetupScreen> {
  late Set<TrackedModule> _modules = {
    ...?ref.read(authControllerProvider).user?.profile.trackedModules,
  };
  final _height = TextEditingController();
  final _weight = TextEditingController();
  final _target = TextEditingController();
  BodyGoal? _goal;
  bool _mirror = true;
  int _step = 0;
  bool _saving = false;
  String? _heightError;
  String? _weightError;
  String? _targetError;

  // Cada etapa de envio roda uma vez, mesmo que a pessoa tente de novo.
  bool _prefsSaved = false;
  bool _weightSaved = false;
  bool _goalSaved = false;

  @override
  void initState() {
    super.initState();
    final profile = ref.read(authControllerProvider).user?.profile;
    if (profile != null) {
      _goal = profile.bodyGoal;
      _mirror = profile.bodyMirror;
      if (profile.heightCm != null) _height.text = '${profile.heightCm}';
      if (profile.targetWeightKg != null) {
        _target.text = _fmt(profile.targetWeightKg!);
      }
    }
  }

  @override
  void dispose() {
    _height.dispose();
    _weight.dispose();
    _target.dispose();
    super.dispose();
  }

  /// "47,36", "50" ou "62,5": sem zeros sobrando e com vírgula.
  String _fmt(double kg) => kg
      .toStringAsFixed(2)
      .replaceFirst(RegExp(r'\.?0+$'), '')
      .replaceAll('.', ',');

  void _leave() {
    final done = widget.onFinished;
    if (done != null) {
      done();
    } else {
      context.go(AppRoutes.home);
    }
  }

  void _toggle(TrackedModule module) => setState(() {
    _modules = _modules.contains(module)
        ? ({..._modules}..remove(module))
        : {..._modules, module};
  });

  /// O peso meta só vale quando há um objetivo de mudar de peso.
  String get _targetText =>
      (_goal != null && _goal != BodyGoal.maintain) ? _target.text : '';

  bool _validate() {
    final heightError = validateHeight(_height.text);
    final weightError = validateKg(_weight.text);
    var targetError = validateKg(_targetText);
    targetError ??= validateTargetDirection(
      goal: _goal,
      current: parseKg(_weight.text),
      target: parseKg(_targetText),
    );
    setState(() {
      _heightError = heightError;
      _weightError = weightError;
      _targetError = targetError;
    });
    return heightError == null && weightError == null && targetError == null;
  }

  Future<bool> _confirmBelowFloor(double floorKg, String? message) async {
    final kg = _fmt(floorKg);
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        key: const ValueKey('floor-dialog'),
        title: const Text('Cuidado com o peso meta'),
        content: Text(
          message?.isNotEmpty == true
              ? message!
              : 'Esse peso fica abaixo do mínimo saudável para a sua altura '
                    '($kg kg). Você pode seguir, mas as moedas vão só até $kg kg. '
                    'Se comer ou o peso estiver difícil, conversar com um '
                    'profissional de saúde pode ajudar.',
        ),
        actions: [
          TextButton(
            key: const ValueKey('floor-adjust'),
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Ajustar meta'),
          ),
          TextButton(
            key: const ValueKey('floor-continue'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Continuar assim'),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  /// [skip] guarda só os módulos e ignora o resto.
  Future<void> _finish({required bool skip}) async {
    if (_saving) return;
    if (!skip && !_validate()) return;

    final profile = ref.read(authControllerProvider).user?.profile;
    final height = skip ? null : int.tryParse(_height.text.trim());
    final current = skip ? null : parseKg(_weight.text);
    final target = skip ? null : parseKg(_targetText);
    final goal = skip ? null : _goal;
    final wantsTarget = target != null && current != null && goal != null;

    // Alvo abaixo do piso de saúde: pergunta antes de gravar qualquer coisa.
    var confirmed = false;
    if (wantsTarget && goal.wantsLoss) {
      final floor = _floorFor(height ?? profile?.heightCm, profile);
      if (floor != null && target < floor) {
        if (!await _confirmBelowFloor(floor, null)) return;
        confirmed = true;
      }
    }
    if (!mounted) return;

    setState(() => _saving = true);
    final auth = ref.read(authControllerProvider.notifier);
    final profiles = ref.read(profileRepositoryProvider);
    final health = ref.read(healthRepositoryProvider);
    final goals = ref.read(goalsRepositoryProvider);

    final ok = await runAction(context, () async {
      if (!_prefsSaved) {
        final saved = await profiles.savePreferences(
          modules: _modules,
          heightCm: height,
          goal: goal,
          targetWeightKg: wantsTarget ? target : null,
          bodyMirror: skip ? null : _mirror,
          dailyHydrationGoal:
              (current != null && _modules.contains(TrackedModule.hydration))
              ? suggestedWaterMl(current)
              : null,
        );
        await auth.updateProfile(saved);
        _prefsSaved = true;
      }
      if (current != null && !_weightSaved) {
        await health.addWeight(current);
        _weightSaved = true;
      }
      if (wantsTarget && !_goalSaved) {
        try {
          await goals.createWeightGoal(target, confirmBelowFloor: confirmed);
        } on TargetBelowFloor catch (e) {
          // O servidor conhece o piso mesmo quando o app não tinha a altura.
          if (!await _confirmBelowFloor(e.floorKg, e.message)) {
            throw Exception('Escolha outro peso meta para continuar.');
          }
          await goals.createWeightGoal(target, confirmBelowFloor: true);
        }
        _goalSaved = true;
      }
    }, errorTitle: 'Não foi possível salvar');

    if (!mounted) return;
    setState(() => _saving = false);
    if (!ok) return;
    ref.invalidate(weightHistoryProvider);
    refreshProgress(ref);
    ref.invalidate(goalsProvider);
    AppToast.show(
      context,
      title: 'Tudo pronto!',
      message: 'Seu pet vai acompanhar o que você escolheu.',
      type: ToastType.success,
    );
    _leave();
  }

  double? _floorFor(int? heightCm, Profile? profile) {
    if (heightCm == null) return null;
    final meters = heightCm / 100;
    return ((profile?.healthFloorBmi ?? 18.5) * meters * meters * 100)
            .round() /
        100;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 448),
            child: Column(
              children: [
                _TopBar(
                  step: _step,
                  canClose: !widget.firstTime,
                  onBack: _step == 0 ? null : () => setState(() => _step = 0),
                  onClose: _leave,
                ),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    child: _step == 0
                        ? _ModulesStep(
                            key: const ValueKey('step-modules'),
                            selected: _modules,
                            onToggle: _toggle,
                            onNext: () => setState(() => _step = 1),
                          )
                        : _AboutStep(
                            key: const ValueKey('step-about'),
                            height: _height,
                            weight: _weight,
                            target: _target,
                            goal: _goal,
                            mirror: _mirror,
                            modules: _modules,
                            saving: _saving,
                            heightError: _heightError,
                            weightError: _weightError,
                            targetError: _targetError,
                            onGoal: (g) =>
                                setState(() => _goal = g == _goal ? null : g),
                            onMirror: (v) => setState(() => _mirror = v),
                            onChanged: () => setState(() {}),
                            onFinish: () => _finish(skip: false),
                            onSkip: () => _finish(skip: true),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.step,
    required this.canClose,
    required this.onBack,
    required this.onClose,
  });

  final int step;
  final bool canClose;
  final VoidCallback? onBack;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
      child: Row(
        children: [
          SizedBox(
            width: 48,
            child: onBack == null
                ? null
                : IconButton(
                    key: const ValueKey('setup-back'),
                    tooltip: 'Voltar',
                    icon: const Icon(Icons.arrow_back_rounded),
                    onPressed: onBack,
                  ),
          ),
          Expanded(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < 2; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: i == step ? 22 : 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: i <= step
                          ? AppColors.brandPurple
                          : AppColors.brandLilac.withValues(alpha: .5),
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
              ],
            ),
          ),
          SizedBox(
            width: 48,
            child: canClose
                ? IconButton(
                    key: const ValueKey('setup-close'),
                    tooltip: 'Fechar',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: onClose,
                  )
                : null,
          ),
        ],
      ),
    );
  }
}

class _StepTitle extends StatelessWidget {
  const _StepTitle(this.title, this.subtitle);

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          title,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
            color: AppColors.brandPurple,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          subtitle,
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.mutedForeground),
        ),
      ],
    );
  }
}

// ------------------------------------------------------------- passo 1

class _ModulesStep extends StatelessWidget {
  const _ModulesStep({
    super.key,
    required this.selected,
    required this.onToggle,
    required this.onNext,
  });

  final Set<TrackedModule> selected;
  final ValueChanged<TrackedModule> onToggle;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      children: [
        const _StepTitle(
          'O que você quer acompanhar?',
          'Escolha o que faz sentido para você. O pet só reage ao que '
              'estiver ligado, e dá para mudar depois no Perfil.',
        ),
        const SizedBox(height: 20),
        for (final module in TrackedModule.values)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _ModuleTile(
              module: module,
              selected: selected.contains(module),
              onTap: () => onToggle(module),
            ),
          ),
        const SizedBox(height: 6),
        if (selected.isEmpty)
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: Text(
              'Escolha pelo menos um para continuar.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.mutedForeground, fontSize: 13),
            ),
          ),
        AppButton(
          key: const ValueKey('modules-next'),
          label: 'Continuar',
          onPressed: selected.isEmpty ? null : onNext,
        ),
      ],
    );
  }
}

class _ModuleTile extends StatelessWidget {
  const _ModuleTile({
    required this.module,
    required this.selected,
    required this.onTap,
  });

  final TrackedModule module;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: module.label,
      child: InkWell(
        key: ValueKey('module-${module.api}'),
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: selected
                ? AppColors.brandLilac.withValues(alpha: .25)
                : Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected ? AppColors.brandPurple : AppColors.border,
              width: selected ? 2 : 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppColors.brandLilac.withValues(alpha: .35),
                  shape: BoxShape.circle,
                ),
                child: Icon(module.icon, color: AppColors.brandPurpleDark),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      module.label,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                      ),
                    ),
                    Text(
                      module.description,
                      style: const TextStyle(
                        color: AppColors.mutedForeground,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                selected ? Icons.check_circle : Icons.circle_outlined,
                color: selected ? AppColors.brandPurple : AppColors.border,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------- passo 2

class _AboutStep extends StatelessWidget {
  const _AboutStep({
    super.key,
    required this.height,
    required this.weight,
    required this.target,
    required this.goal,
    required this.mirror,
    required this.modules,
    required this.saving,
    required this.heightError,
    required this.weightError,
    required this.targetError,
    required this.onGoal,
    required this.onMirror,
    required this.onChanged,
    required this.onFinish,
    required this.onSkip,
  });

  final TextEditingController height;
  final TextEditingController weight;
  final TextEditingController target;
  final BodyGoal? goal;
  final bool mirror;
  final Set<TrackedModule> modules;
  final bool saving;
  final String? heightError;
  final String? weightError;
  final String? targetError;
  final ValueChanged<BodyGoal> onGoal;
  final ValueChanged<bool> onMirror;
  final VoidCallback onChanged;
  final VoidCallback onFinish;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    final current = parseKg(weight.text);
    final showTarget = goal != null && goal != BodyGoal.maintain;
    final water = (current != null && modules.contains(TrackedModule.hydration))
        ? suggestedWaterMl(current)
        : null;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      children: [
        const _StepTitle(
          'Sobre você',
          'Tudo opcional. Isso ajuda a montar as suas metas e o corpinho do '
              'seu pet.',
        ),
        const SizedBox(height: 20),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: AppInput(
                key: const ValueKey('height'),
                controller: height,
                label: 'Altura (cm)',
                hint: '165',
                errorText: heightError,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.next,
                enabled: !saving,
                onChanged: (_) => onChanged(),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: AppInput(
                key: const ValueKey('weight'),
                controller: weight,
                label: 'Peso atual (kg)',
                hint: '68,5',
                errorText: weightError,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                textInputAction: TextInputAction.next,
                enabled: !saving,
                onChanged: (_) => onChanged(),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        const Text(
          'Qual é o seu objetivo?',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final option in BodyGoal.values)
              ChoiceChip(
                key: ValueKey('goal-${option.api}'),
                label: Text(option.label),
                selected: goal == option,
                onSelected: saving ? null : (_) => onGoal(option),
              ),
          ],
        ),
        if (goal != null) ...[
          const SizedBox(height: 8),
          Text(
            goal == BodyGoal.recover
                ? 'Aqui, ganhar peso é conquista. Seu pet fica radiante quando '
                      'você se cuida e se alimenta, no seu tempo.'
                : goal!.description,
            key: const ValueKey('goal-hint'),
            style: const TextStyle(
              color: AppColors.mutedForeground,
              fontSize: 13,
            ),
          ),
        ],
        if (showTarget) ...[
          const SizedBox(height: 16),
          AppInput(
            key: const ValueKey('target-weight'),
            controller: target,
            label: 'Peso meta (kg)',
            hint: 'Opcional',
            errorText: targetError,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textInputAction: TextInputAction.done,
            enabled: !saving,
            onChanged: (_) => onChanged(),
          ),
          const SizedBox(height: 6),
          const Text(
            'Você ganha moedas a cada degrau e ao chegar lá, nunca pela '
            'pressa. A gente cuida para a meta ser saudável para a sua altura.',
            style: TextStyle(color: AppColors.mutedForeground, fontSize: 12),
          ),
        ],
        if (water != null) ...[
          const SizedBox(height: 16),
          Container(
            key: const ValueKey('water-suggestion'),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.brandLilac.withValues(alpha: .18),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.water_drop_outlined,
                  color: AppColors.brandPurpleDark,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Meta de água sugerida: $water ml por dia. Dá para mudar '
                    'depois no Perfil.',
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),
        SwitchListTile(
          key: const ValueKey('body-mirror'),
          contentPadding: EdgeInsets.zero,
          value: mirror,
          onChanged: saving ? null : onMirror,
          title: const Text('O corpo do pet acompanha o meu'),
          subtitle: const Text(
            'Desligue para ver só os hábitos: o pet nunca muda de corpo.',
          ),
        ),
        const SizedBox(height: 16),
        AppButton(
          key: const ValueKey('setup-finish'),
          label: 'Concluir',
          loading: saving,
          onPressed: onFinish,
        ),
        const SizedBox(height: 8),
        AppButton(
          key: const ValueKey('setup-skip'),
          label: 'Pular por enquanto',
          variant: AppButtonVariant.ghost,
          onPressed: saving ? null : onSkip,
        ),
      ],
    );
  }
}
