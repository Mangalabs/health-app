import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/app_user.dart';
import '../../core/theme/app_colors.dart';
import '../../widgets/app_card.dart';
import '../../core/router/app_routes.dart';
import '../../widgets/async_body.dart';
import '../auth/auth_controller.dart';
import '../goals/goals_models.dart';
import '../goals/goals_repository.dart';
import '../health/health_providers.dart';
import '../home/widgets/card_header.dart';
import '../home/widgets/daily_goal_card.dart';
import '../home/widgets/home_header.dart';
import '../shop/shop_repository.dart';
import '../weather/pet_context.dart';
import '../weather/weather_controller.dart';
import '../weather/widgets/alert_banner.dart';
import '../weather/widgets/weather_row.dart';
import 'mascot/mascot.dart';
import 'mascot/try_on_sheet.dart';
import 'pet_dna.dart';
import 'pet_loadout.dart';
import 'pet_look.dart';
import 'pet_painter.dart';
import 'pet_providers.dart';
import 'pet_state.dart';
import 'scene/pet_scene.dart';

Color vitalityColor(PetVitality vitality) => switch (vitality) {
  PetVitality.radiant => AppColors.brandPink,
  PetVitality.normal => AppColors.success,
  PetVitality.tired => AppColors.warning,
  PetVitality.pale => AppColors.mutedForeground,
  PetVitality.sick || PetVitality.bedridden => AppColors.destructive,
};

/// Como cada tarefa da meta do dia aparece como "necessidade" do pet.
({String label, IconData icon}) needFor(DailyTaskKey key) => switch (key) {
  DailyTaskKey.hydration => (label: 'Sede', icon: Icons.water_drop_rounded),
  DailyTaskKey.medication => (
    label: 'Cuidados',
    icon: Icons.medication_rounded,
  ),
  DailyTaskKey.exercise => (
    label: 'Disposição',
    icon: Icons.fitness_center_rounded,
  ),
  DailyTaskKey.meals => (label: 'Alimentação', icon: Icons.restaurant_rounded),
};

class PetScreen extends ConsumerStatefulWidget {
  const PetScreen({super.key});

  @override
  ConsumerState<PetScreen> createState() => _PetScreenState();
}

class _PetScreenState extends ConsumerState<PetScreen>
    with TickerProviderStateMixin {
  late final AnimationController _breath = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );
  late final AnimationController _bounce = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 650),
  );
  final _petKey = GlobalKey();
  Timer? _reactionTimer;
  String? _reaction;
  int _taps = 0;

  /// Prévia do corpo/humor escolhida na folha "Prévia do corpo".
  PetLook? _preview;

  /// Expressão e roupa em teste na folha "Testar roupas e expressões". Nulas,
  /// quem escolhe é a hora, o tempo e a rotina.
  MascotExpression? _face;
  MascotOutfit? _outfit;

  static const _reactions = [
    'Hihi, cócegas!',
    'Gosto quando você me visita!',
    'Que carinho bom!',
    'Estou aqui com você.',
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Quem pediu menos animação não vê o pet respirando.
    if (MediaQuery.disableAnimationsOf(context)) {
      _breath.stop();
    } else if (!_breath.isAnimating) {
      _breath.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _reactionTimer?.cancel();
    _breath.dispose();
    _bounce.dispose();
    super.dispose();
  }

  void _poke() {
    _bounce.forward(from: 0);
    _reactionTimer?.cancel();
    setState(() => _reaction = _reactions[_taps++ % _reactions.length]);
    _reactionTimer = Timer(const Duration(milliseconds: 2800), () {
      if (mounted) setState(() => _reaction = null);
    });
  }

  Future<void> _openPreview(PetLook current) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _PreviewSheet(
        initial: _preview ?? current,
        onChanged: (look) => setState(() => _preview = look),
      ),
    );
  }

  Future<void> _openTryOn(
    MascotExpression current,
    MascotOutfit wearing,
  ) async {
    // O botão fica no fim da tela: rola até o mascote ficar inteiro na parte
    // de cima, acima da folha.
    final pet = _petKey.currentContext;
    if (pet != null) {
      unawaited(
        Scrollable.ensureVisible(
          pet,
          alignment: .2,
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 250),
        ),
      );
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      // Sem escurecer: dá para ver o mascote mudando atrás da folha.
      barrierColor: Colors.transparent,
      builder: (context) => TryOnSheet(
        outfit: _outfit ?? wearing,
        expression: _face ?? current,
        onOutfit: (outfit) => setState(() => _outfit = outfit),
        onExpression: (face) => setState(() => _face = face),
      ),
    );
  }

  Future<void> _refresh() async {
    unawaited(ref.read(weatherControllerProvider.notifier).refresh());
    refreshHome(ref);
    ref.invalidate(petStateProvider);
    try {
      await ref.read(petStateProvider.future);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(authControllerProvider).user?.profile;
    final state = ref.watch(petStateProvider);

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
                  if (profile == null)
                    const SizedBox.shrink()
                  else
                    ..._content(context, profile, state),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _content(
    BuildContext context,
    Profile profile,
    AsyncValue<PetState> state,
  ) {
    final name = profile.petName.isEmpty ? 'Seu pet' : profile.petName;
    final dna = PetDna.fromJson(
      profile.petDna,
      species: PetSpecies.fromApi(profile.petSpecies),
    );

    if (!state.hasValue) {
      return [
        _Header(name: name, vitality: null),
        const SizedBox(height: 24),
        AppCard(
          child: AsyncBody<PetState>(
            value: state,
            onRetry: () => ref.invalidate(petStateProvider),
            builder: (_) => const SizedBox.shrink(),
          ),
        ),
      ];
    }

    final pet = state.requireValue;
    final look = _preview ?? pet.look;
    final mascot = Mascot.of(dna.species);
    final face = _face;
    final exercised =
        ref
            .watch(dailyGoalProvider)
            .value
            ?.tasks
            .any((t) => t.key == DailyTaskKey.exercise && t.current > 0) ??
        false;
    // Cenário, roupa e rosto conforme a hora, o tempo e os avisos.
    final now = presentPet(
      now: ref.read(petClockProvider)(),
      pet: pet,
      report: ref.watch(weatherControllerProvider).report,
      exercisedToday: exercised,
    );
    // Um aviso oficial em destaque passa na frente de qualquer brincadeira.
    final message = now.alertFirst
        ? now.message
        : _preview != null
        ? 'Só uma prévia! Meu corpo de verdade segue os seus hábitos.'
        : face != null
        ? 'Olha minha cara de ${face.label.toLowerCase()}! É só um teste.'
        : (_reaction ?? now.message);
    // Um carinho vale um rosto apaixonado enquanto durar a fala.
    final expression =
        face ??
        (_reaction != null && !now.alertFirst
            ? MascotExpression.inLove
            : _preview != null
            ? null
            : now.expression);
    final outfit = _outfit ?? now.outfit;

    return [
      _Header(name: name, vitality: pet.vitality),
      const SizedBox(height: 16),
      const AlertBanner(padding: EdgeInsets.only(bottom: 12)),
      _Stage(
        scene: now.scene,
        petKey: _petKey,
        dna: dna,
        look: look,
        loadout: loadoutOf(profile),
        expression: expression,
        outfit: outfit,
        message: message,
        breath: _breath,
        bounce: _bounce,
        onTap: _poke,
      ),
      if (_preview != null || face != null || _outfit != null) ...[
        const SizedBox(height: 12),
        _PreviewBanner(
          onClose: () => setState(() {
            _preview = null;
            _face = null;
            _outfit = null;
          }),
        ),
      ],
      if (pet.notice != null) ...[
        const SizedBox(height: 16),
        _NoticeCard(text: pet.notice!),
      ],
      const SizedBox(height: 16),
      _Progress(showShop: mascot == null),
      const SizedBox(height: 16),
      _Needs(profile: profile),
      const SizedBox(height: 16),
      Align(
        child: mascot == null
            ? OutlinedButton.icon(
                key: const ValueKey('preview-open'),
                onPressed: () => _openPreview(pet.look),
                icon: const Icon(Icons.auto_awesome_rounded),
                label: const Text('Prévia do corpo'),
              )
            : OutlinedButton.icon(
                key: const ValueKey('try-on-open'),
                onPressed: () => _openTryOn(
                  now.expression ?? mascotExpressionFor(pet.look.mood),
                  now.outfit,
                ),
                icon: const Icon(Icons.mood_rounded),
                label: const Text('Testar roupas e expressões'),
              ),
      ),
    ];
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.name, required this.vitality});

  final String name;
  final PetVitality? vitality;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            name,
            key: const ValueKey('pet-name'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              color: AppColors.brandPurple,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        if (vitality != null) _VitalityChip(vitality: vitality!),
      ],
    );
  }
}

class _VitalityChip extends StatelessWidget {
  const _VitalityChip({required this.vitality});

  final PetVitality vitality;

  @override
  Widget build(BuildContext context) {
    final color = vitalityColor(vitality);
    return Container(
      key: const ValueKey('vitality-chip'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.favorite_rounded, size: 16, color: color),
          const SizedBox(width: 6),
          Text(
            vitality.label,
            style: TextStyle(fontWeight: FontWeight.w700, color: color),
          ),
        ],
      ),
    );
  }
}

/// O pet respirando, com o balão de fala. Tocar nele faz ele pular.
class _Stage extends StatelessWidget {
  const _Stage({
    required this.scene,
    required this.petKey,
    required this.dna,
    required this.look,
    required this.loadout,
    required this.expression,
    required this.outfit,
    required this.message,
    required this.breath,
    required this.bounce,
    required this.onTap,
  });

  final PetScene scene;

  /// Marca o mascote, para a tela poder rolar até ele.
  final GlobalKey petKey;
  final PetDna dna;
  final PetLook look;
  final PetLoadout loadout;
  final MascotExpression? expression;
  final MascotOutfit outfit;
  final String message;
  final Animation<double> breath;
  final Animation<double> bounce;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    Widget pet(double size, {double jump = 48}) => AnimatedBuilder(
      animation: Listenable.merge([breath, bounce]),
      builder: (context, child) {
        final b = Curves.easeInOut.transform(breath.value);
        // Salto: sobe e volta com um pequeno quique.
        final hop = -jump * _hop(bounce.value);
        return Transform.translate(
          offset: Offset(0, hop),
          child: Transform.scale(
            scale: 1 + .025 * b,
            alignment: Alignment.bottomCenter,
            child: child,
          ),
        );
      },
      child: PetView(
        dna: dna,
        look: look,
        loadout: loadout,
        expression: expression,
        outfit: outfit,
        size: size,
      ),
    );

    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
      child: Column(
        children: [
          Container(
            key: const ValueKey('pet-speech'),
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.surfaceSecondary,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.foreground,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(height: 8),
          GestureDetector(
            key: const ValueKey('pet-stage'),
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            // Os mascotes ficam no cenário; os bichos desenhados por código
            // seguem no círculo de sempre.
            child: Mascot.of(dna.species) != null
                ? PetSceneStage(
                    scene: scene,
                    maxHeight: MediaQuery.sizeOf(context).height * .6,
                    // O pulo acompanha o tamanho, para não sair da moldura.
                    builder: (size) => KeyedSubtree(
                      key: petKey,
                      child: pet(size, jump: size * .18),
                    ),
                  )
                : Container(
                    width: 260,
                    height: 260,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          AppColors.brandLilac.withValues(alpha: .45),
                          AppColors.brandLilac.withValues(alpha: 0),
                        ],
                      ),
                    ),
                    child: pet(220),
                  ),
          ),
          const SizedBox(height: 4),
          Text(
            'Toque para brincar',
            style: TextStyle(
              fontSize: 12,
              color: AppColors.mutedForeground.withValues(alpha: .8),
            ),
          ),
          const SizedBox(height: 12),
          const WeatherRow(),
        ],
      ),
    );
  }

  /// 0→1→0 com um quique no fim.
  static double _hop(double t) {
    if (t <= 0 || t >= 1) return 0;
    if (t < .6) {
      final u = t / .6;
      return 4 * u * (1 - u);
    }
    final u = (t - .6) / .4;
    return .25 * 4 * u * (1 - u);
  }
}

class _PreviewBanner extends StatelessWidget {
  const _PreviewBanner({required this.onClose});

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('preview-banner'),
      padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
      decoration: BoxDecoration(
        color: AppColors.brandLilac.withValues(alpha: .25),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          const Icon(Icons.visibility_rounded, size: 18),
          const SizedBox(width: 8),
          const Expanded(
            child: Text(
              'Prévia: não muda o seu pet de verdade.',
              style: TextStyle(fontSize: 13),
            ),
          ),
          TextButton(
            key: const ValueKey('preview-close'),
            onPressed: onClose,
            child: const Text('Sair da prévia'),
          ),
        ],
      ),
    );
  }
}

class _NoticeCard extends StatelessWidget {
  const _NoticeCard({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('pet-notice'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.brandPinkLight.withValues(alpha: .35),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.favorite_border_rounded, color: AppColors.brandPink),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: const TextStyle(height: 1.35))),
        ],
      ),
    );
  }
}

/// Nível, sequência e moedas.
class _Progress extends ConsumerWidget {
  const _Progress({required this.showShop});

  /// Os enfeites da loja são desenhados por código e não se aplicam aos
  /// mascotes ilustrados.
  final bool showShop;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(gamificationProvider);
    if (!status.hasValue) return const SizedBox.shrink();
    final data = status.requireValue;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LevelBar(status: data),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            if (showShop) ...[
              TextButton.icon(
                key: const ValueKey('shop-open'),
                onPressed: () => context.push(AppRoutes.shop),
                icon: const Icon(Icons.storefront_outlined, size: 18),
                label: const Text('Loja'),
              ),
              const SizedBox(width: 4),
            ],
            CoinChip(coins: data.coins),
          ],
        ),
      ],
    );
  }
}

/// As tarefas de hoje, vistas como necessidades do pet.
class _Needs extends ConsumerWidget {
  const _Needs({required this.profile});

  final Profile profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goal = ref.watch(dailyGoalProvider);
    return AppCard(
      key: const ValueKey('pet-needs'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const CardHeader(
            icon: Icons.pets_rounded,
            title: 'Necessidades de hoje',
            subtitle: 'O que o seu pet está sentindo',
          ),
          const SizedBox(height: 12),
          if (profile.activeModules.isEmpty)
            const Text(
              'Seu pet está só de companhia. Escolha o que acompanhar no '
              'perfil e ele passa a reagir aos seus hábitos.',
              style: TextStyle(color: AppColors.mutedForeground),
            )
          else
            AsyncBody<DailyGoal>(
              value: goal,
              onRetry: () => ref.invalidate(dailyGoalProvider),
              builder: (data) => Column(
                children: [
                  for (final task in data.tasks) _NeedRow(task: task),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _NeedRow extends StatelessWidget {
  const _NeedRow({required this.task});

  final DailyTask task;

  @override
  Widget build(BuildContext context) {
    final need = needFor(task.key);
    final color = task.done ? AppColors.success : AppColors.brandPurple;
    return Padding(
      key: ValueKey('need-${task.key.api}'),
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(need.icon, size: 22, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        need.label,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        taskProgressLabel(task),
                        textAlign: TextAlign.end,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          color: task.done
                              ? AppColors.successDark
                              : AppColors.mutedForeground,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: task.progress,
                    minHeight: 6,
                    backgroundColor: color.withValues(alpha: .15),
                    color: color,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Icon(
            task.done ? Icons.check_circle_rounded : Icons.circle_outlined,
            size: 20,
            color: task.done ? AppColors.success : AppColors.border,
          ),
        ],
      ),
    );
  }
}

/// Folha para brincar com humor, volume e músculo do pet. Só visual: nada é
/// salvo nem muda a conta.
class _PreviewSheet extends StatefulWidget {
  const _PreviewSheet({required this.initial, required this.onChanged});

  final PetLook initial;
  final ValueChanged<PetLook> onChanged;

  @override
  State<_PreviewSheet> createState() => _PreviewSheetState();
}

class _PreviewSheetState extends State<_PreviewSheet> {
  late PetLook _look = widget.initial;

  void _set(PetLook look) {
    setState(() => _look = look);
    widget.onChanged(look);
  }

  Widget _group<T extends Enum>({
    required String title,
    required String keyPrefix,
    required List<T> values,
    required T selected,
    required String Function(T) label,
    required ValueChanged<T> onSelected,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final value in values)
              ChoiceChip(
                key: ValueKey('$keyPrefix-${value.name}'),
                label: Text(label(value)),
                selected: value == selected,
                onSelected: (_) => onSelected(value),
              ),
          ],
        ),
        const SizedBox(height: 12),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Prévia do corpo',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                color: AppColors.brandPurple,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Só para brincar: o seu pet de verdade segue os seus hábitos.',
              style: TextStyle(color: AppColors.mutedForeground),
            ),
            const SizedBox(height: 16),
            _group<PetMood>(
              title: 'Humor',
              keyPrefix: 'preview-mood',
              values: PetMood.values,
              selected: _look.mood,
              label: (v) => v.label,
              onSelected: (v) => _set(_look.copyWith(mood: v)),
            ),
            _group<PetVolume>(
              title: 'Corpo',
              keyPrefix: 'preview-volume',
              values: PetVolume.values,
              selected: _look.volume,
              label: (v) => v.label,
              onSelected: (v) => _set(_look.copyWith(volume: v)),
            ),
            _group<PetMuscle>(
              title: 'Músculos',
              keyPrefix: 'preview-muscle',
              values: PetMuscle.values,
              selected: _look.muscle,
              label: (v) => v.label,
              onSelected: (v) => _set(_look.copyWith(muscle: v)),
            ),
          ],
        ),
      ),
    );
  }
}
