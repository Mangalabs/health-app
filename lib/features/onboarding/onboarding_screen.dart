import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/device_timezone.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_input.dart';
import '../../widgets/run_action.dart';
import '../auth/auth_controller.dart';
import '../pet/mascot/mascot.dart';
import '../pet/pet_ai.dart';
import '../pet/pet_ai_sheet.dart';
import '../pet/pet_dna.dart';
import '../pet/pet_painter.dart';
import '../pet/scene/pet_scene.dart';
import '../profile/profile_repository.dart';

const maxPetNameLength = 30;

/// Nomes sugeridos por espécie, só para destravar quem não sabe o que escolher.
const petNameSuggestions = <PetSpecies, List<String>>{
  PetSpecies.cat: ['Mel', 'Luna', 'Mimi', 'Nix'],
  PetSpecies.dog: ['Thor', 'Pipoca', 'Bolinha', 'Rex'],
  PetSpecies.otter: ['Lua', 'Dori', 'Nina', 'Bubu'],
  PetSpecies.fish: ['Nemo', 'Bolha', 'Coral', 'Dourado'],
  PetSpecies.giraffe: ['Gigi', 'Alta', 'Pintada', 'Girau'],
  PetSpecies.rabbit: ['Trevo', 'Nuvem', 'Cenoura', 'Algodão'],
  PetSpecies.bear: ['Mel', 'Urso', 'Cacau', 'Bento'],
  PetSpecies.fox: ['Canela', 'Foxy', 'Amora', 'Pimenta'],
};

/// Espécies oferecidas no primeiro acesso: hoje, só os mascotes ilustrados,
/// que não têm ajuste de aparência.
final onboardingSpeciesProvider = Provider<List<PetSpecies>>(
  (ref) => [for (final mascot in Mascot.values) mascot.species],
);

enum _Step { species, look, name }

/// Validação do nome do pet; null quando está ok.
String? validatePetName(String raw) {
  final name = raw.trim();
  if (name.isEmpty) return 'Dê um nome ao seu pet.';
  if (name.length > maxPetNameLength) {
    return 'Use até $maxPetNameLength caracteres.';
  }
  return null;
}

/// Primeiro acesso: escolher o pet e dar um nome. Espécies sem mascote
/// ilustrado também passam pelo passo de aparência.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key, this.random});

  /// Só para testes: torna o "Surpreenda-me" previsível.
  final math.Random? random;

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  late final math.Random _rng = widget.random ?? math.Random();
  late PetDna _dna = PetDna.initial(
    ref.read(onboardingSpeciesProvider).first,
    seed: _rng.nextInt(1 << 31),
  );
  final _name = TextEditingController();
  int _step = 0;
  bool _saving = false;
  bool _aiApplied = false;
  String? _nameError;

  List<_Step> get _steps => [
    _Step.species,
    if (Mascot.of(_dna.species) == null) _Step.look,
    _Step.name,
  ];

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _pickSpecies(PetSpecies species) {
    if (species == _dna.species) return;
    // Quem não mexeu no padrão ganha o padrão natural da nova espécie.
    final untouched = _dna.pattern == PetDna.initial(_dna.species).pattern;
    setState(() {
      _dna = _dna.copyWith(
        species: species,
        pattern: untouched ? PetDna.initial(species).pattern : null,
      );
    });
  }

  void _surprise() => setState(() => _dna = PetDna.random(_dna.species, _rng));

  Future<void> _createWithAi() async {
    final result = await showPetAiSheet(context, base: _dna);
    if (result == null || !mounted) return;
    setState(() {
      _dna = result.dna;
      _aiApplied = true;
      // O nome sugerido só entra se a pessoa ainda não escolheu o dela.
      final suggestion = result.suggestedName;
      if (_name.text.trim().isEmpty && suggestion != null) {
        _name.text = suggestion;
      }
    });
  }

  void _next() {
    if (_step < _steps.length - 1) setState(() => _step++);
  }

  void _back() {
    if (_step > 0 && !_saving) setState(() => _step--);
  }

  Future<void> _finish() async {
    if (_saving) return;
    final error = validatePetName(_name.text);
    if (error != null) {
      setState(() => _nameError = error);
      return;
    }
    setState(() {
      _nameError = null;
      _saving = true;
    });

    final controller = ref.read(authControllerProvider.notifier);
    final repository = ref.read(profileRepositoryProvider);
    final readTimezone = ref.read(deviceTimezoneProvider);

    // Sucesso: o roteador percebe o perfil completo e leva para o início.
    await runAction(context, () async {
      final profile = await repository.saveOnboarding(
        petName: _name.text.trim(),
        dna: _dna,
        timezone: await readTimezone(),
      );
      await controller.updateProfile(profile);
    }, errorTitle: 'Não foi possível salvar');
    // Em caso de sucesso o roteador já está trocando de tela; soltar o botão
    // aqui só evita que ele fique preso se algo impedir a troca.
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final steps = _steps;
    final isLast = _step == steps.length - 1;
    // A opção só aparece quando o servidor tem a IA configurada.
    final aiAvailable = ref.watch(petAiAvailableProvider).value == true;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 448),
            child: Column(
              children: [
                _TopBar(
                  step: _step,
                  total: steps.length,
                  onBack: _step > 0 && !_saving ? _back : null,
                  onSignOut: _saving
                      ? null
                      : () =>
                            ref.read(authControllerProvider.notifier).signOut(),
                ),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 200),
                    layoutBuilder: (current, previous) => Stack(
                      fit: StackFit.expand,
                      children: [...previous, ?current],
                    ),
                    child: switch (steps[_step]) {
                      _Step.species => _SpeciesStep(
                        key: const ValueKey(_Step.species),
                        species: ref.watch(onboardingSpeciesProvider),
                        selected: _dna.species,
                        onPick: _pickSpecies,
                      ),
                      _Step.look => _LookStep(
                        key: const ValueKey(_Step.look),
                        dna: _dna,
                        onChanged: (dna) => setState(() => _dna = dna),
                        onSurprise: _surprise,
                        onCreateWithAi: aiAvailable ? _createWithAi : null,
                        aiApplied: _aiApplied,
                      ),
                      _Step.name => _NameStep(
                        key: const ValueKey(_Step.name),
                        dna: _dna,
                        controller: _name,
                        errorText: _nameError,
                        enabled: !_saving,
                        onChanged: (_) {
                          if (_nameError != null) {
                            setState(() => _nameError = null);
                          }
                        },
                        onSuggestion: (name) => setState(() {
                          _name.text = name;
                          _nameError = null;
                        }),
                        onSubmit: _finish,
                      ),
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: AppButton(
                    label: isLast ? 'Começar' : 'Continuar',
                    loading: _saving,
                    onPressed: isLast ? _finish : _next,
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
    required this.total,
    required this.onBack,
    required this.onSignOut,
  });

  final int step;
  final int total;
  final VoidCallback? onBack;
  final VoidCallback? onSignOut;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 8, 0),
      child: Row(
        children: [
          SizedBox(
            width: 48,
            child: onBack == null
                ? null
                : IconButton(
                    tooltip: 'Voltar',
                    onPressed: onBack,
                    icon: const Icon(Icons.arrow_back),
                  ),
          ),
          Expanded(
            child: Semantics(
              label: 'Passo ${step + 1} de $total',
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < total; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      width: i == step ? 24 : 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: i <= step
                            ? AppColors.brandPurple
                            : AppColors.border,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                ],
              ),
            ),
          ),
          SizedBox(
            width: 64,
            child: TextButton(onPressed: onSignOut, child: const Text('Sair')),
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
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        children: [
          Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              color: AppColors.brandPurple,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.mutedForeground),
          ),
        ],
      ),
    );
  }
}

// -------------------------------------------------------------- passo 1

class _SpeciesStep extends StatelessWidget {
  const _SpeciesStep({
    super.key,
    required this.species,
    required this.selected,
    required this.onPick,
  });

  final List<PetSpecies> species;
  final PetSpecies selected;
  final ValueChanged<PetSpecies> onPick;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Column(
        children: [
          const _StepTitle(
            'Escolha seu companheiro',
            'Ele vai viver os seus hábitos: cuide de você e ele fica bem.',
          ),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            children: [
              for (final option in species)
                _SpeciesCard(
                  species: option,
                  selected: option == selected,
                  onTap: () => onPick(option),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SpeciesCard extends StatelessWidget {
  const _SpeciesCard({
    required this.species,
    required this.selected,
    required this.onTap,
  });

  final PetSpecies species;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: species.label,
      child: ExcludeSemantics(
        child: InkWell(
          key: ValueKey('species-${species.api}'),
          borderRadius: BorderRadius.circular(24),
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            decoration: BoxDecoration(
              color: selected
                  ? AppColors.brandLilac.withValues(alpha: .25)
                  : Colors.white,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: selected ? AppColors.brandPurple : AppColors.border,
                width: selected ? 2.5 : 1,
              ),
            ),
            child: Column(
              children: [
                // Corpo inteiro, do tamanho que o cartão permitir.
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                    child: FittedBox(
                      child: PetView(dna: PetDna.initial(species), size: 160),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  species.label,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: selected
                        ? AppColors.brandPurpleDark
                        : AppColors.foreground,
                  ),
                ),
                const SizedBox(height: 10),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// -------------------------------------------------------------- passo 2

class _LookStep extends StatelessWidget {
  const _LookStep({
    super.key,
    required this.dna,
    required this.onChanged,
    required this.onSurprise,
    this.onCreateWithAi,
    this.aiApplied = false,
  });

  final PetDna dna;
  final ValueChanged<PetDna> onChanged;
  final VoidCallback onSurprise;

  /// Nulo quando a IA não está disponível: o botão some.
  final VoidCallback? onCreateWithAi;

  /// A IA já montou o pet: mostra uma dica de que dá para ajustar.
  final bool aiApplied;

  @override
  Widget build(BuildContext context) {
    // A prévia fica fixa no alto: quem rola as opções continua vendo o pet.
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Column(
            children: [
              const _StepTitle(
                'Deixe com a sua cara',
                'Cada pet é único. Escolha as cores e os traços.',
              ),
              _PetStage(dna: dna, size: 140),
              Wrap(
                alignment: WrapAlignment.center,
                children: [
                  TextButton.icon(
                    key: const ValueKey('surprise'),
                    onPressed: onSurprise,
                    icon: const Icon(Icons.casino_outlined),
                    label: const Text('Surpreenda-me'),
                  ),
                  if (onCreateWithAi != null)
                    TextButton.icon(
                      key: const ValueKey('ai-create'),
                      onPressed: onCreateWithAi,
                      icon: const Icon(Icons.auto_awesome),
                      label: const Text('Criar com IA'),
                    ),
                ],
              ),
              if (aiApplied)
                const Padding(
                  key: ValueKey('ai-applied'),
                  padding: EdgeInsets.only(bottom: 4),
                  child: Text(
                    'Seu pet ficou pronto! Ajuste o que quiser abaixo.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AppColors.brandPurpleDark,
                      fontSize: 13,
                    ),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _SectionLabel('Cor'),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    for (var i = 0; i < petPalettes.length; i++)
                      _PaletteDot(
                        key: ValueKey('palette-$i'),
                        palette: petPalettes[i],
                        selected: petPalettes[i].primary == dna.primaryColor,
                        onTap: () => onChanged(
                          dna.copyWith(
                            primaryColor: petPalettes[i].primary,
                            secondaryColor: petPalettes[i].secondary,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 20),
                const _SectionLabel('Padrão'),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final pattern in PetPattern.values)
                      ChoiceChip(
                        key: ValueKey('pattern-${pattern.name}'),
                        label: Text(pattern.label),
                        selected: dna.pattern == pattern,
                        onSelected: (_) =>
                            onChanged(dna.copyWith(pattern: pattern)),
                      ),
                  ],
                ),
                const SizedBox(height: 20),
                const _SectionLabel('Olhos'),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final eyes in PetEyes.values)
                      ChoiceChip(
                        key: ValueKey('eyes-${eyes.name}'),
                        label: Text(eyes.label),
                        selected: dna.eyes == eyes,
                        onSelected: (_) => onChanged(dna.copyWith(eyes: eyes)),
                      ),
                  ],
                ),
                const SizedBox(height: 20),
                const _SectionLabel('Boquinha'),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final mouth in PetMouth.values)
                      ChoiceChip(
                        key: ValueKey('mouth-${mouth.name}'),
                        label: Text(mouth.label),
                        selected: dna.mouth == mouth,
                        onSelected: (_) =>
                            onChanged(dna.copyWith(mouth: mouth)),
                      ),
                  ],
                ),
                const SizedBox(height: 20),
                const _SectionLabel('Acessórios'),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final accessory in PetAccessory.values)
                      _LockedAccessory(accessory: accessory),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  'Desbloqueie jogando: suba de nível e mantenha a sequência.',
                  style: TextStyle(
                    color: AppColors.mutedForeground,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _PetStage extends StatelessWidget {
  const _PetStage({required this.dna, required this.size});

  final PetDna dna;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (Mascot.of(dna.species) != null) {
      return PetSceneStage(
        builder: (petSize) => PetView(dna: dna, size: petSize),
      );
    }
    return Center(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [
              AppColors.brandLilac.withValues(alpha: .35),
              AppColors.brandLilac.withValues(alpha: .08),
            ],
          ),
        ),
        child: PetView(dna: dna, size: size),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(
        text,
        style: const TextStyle(
          fontWeight: FontWeight.w700,
          color: AppColors.foreground,
        ),
      ),
    );
  }
}

class _PaletteDot extends StatelessWidget {
  const _PaletteDot({
    super.key,
    required this.palette,
    required this.selected,
    required this.onTap,
  });

  final PetPalette palette;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final primary = parseHexColor(palette.primary);
    final secondary = parseHexColor(palette.secondary);
    return Semantics(
      button: true,
      selected: selected,
      label: 'Cor ${palette.name}',
      child: ExcludeSemantics(
        child: GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: 48,
            height: 48,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: selected ? AppColors.brandPurple : Colors.transparent,
                width: 3,
              ),
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [primary, primary, secondary, secondary],
                  stops: const [0, .55, .55, 1],
                ),
                border: Border.all(color: AppColors.border),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LockedAccessory extends StatelessWidget {
  const _LockedAccessory({required this.accessory});

  final PetAccessory accessory;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '${accessory.label}, bloqueado, ${accessory.requirement}',
      child: ExcludeSemantics(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.muted,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.lock_outline,
                size: 16,
                color: AppColors.mutedForeground,
              ),
              const SizedBox(width: 6),
              Text(
                accessory.label,
                style: const TextStyle(color: AppColors.mutedForeground),
              ),
              const SizedBox(width: 6),
              Text(
                accessory.requirement,
                style: const TextStyle(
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
}

// -------------------------------------------------------------- passo 3

class _NameStep extends StatelessWidget {
  const _NameStep({
    super.key,
    required this.dna,
    required this.controller,
    required this.errorText,
    required this.enabled,
    required this.onChanged,
    required this.onSuggestion,
    required this.onSubmit,
  });

  final PetDna dna;
  final TextEditingController controller;
  final String? errorText;
  final bool enabled;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSuggestion;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final suggestions = petNameSuggestions[dna.species] ?? const [];
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _StepTitle(
            'Dê um nome ao seu pet',
            'É assim que ele vai aparecer para você todo dia.',
          ),
          _PetStage(dna: dna, size: 150),
          const SizedBox(height: 20),
          AppInput(
            controller: controller,
            label: 'Nome do pet',
            errorText: errorText,
            enabled: enabled,
            textInputAction: TextInputAction.done,
            onChanged: onChanged,
            onSubmitted: (_) => onSubmit(),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              for (final name in suggestions)
                ActionChip(
                  key: ValueKey('name-$name'),
                  label: Text(name),
                  onPressed: enabled ? () => onSuggestion(name) : null,
                ),
            ],
          ),
        ],
      ),
    );
  }
}
