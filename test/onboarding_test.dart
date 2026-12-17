import 'dart:async';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:healthy_app/core/models/app_user.dart';
import 'package:healthy_app/core/theme/app_theme.dart';
import 'package:healthy_app/core/utils/device_timezone.dart';
import 'package:healthy_app/features/auth/auth_controller.dart';
import 'package:healthy_app/features/onboarding/onboarding_screen.dart';
import 'package:healthy_app/features/pet/mascot/mascot.dart';
import 'package:healthy_app/features/pet/mascot/mascot_view.dart';
import 'package:healthy_app/features/pet/pet_ai.dart';
import 'package:healthy_app/features/pet/pet_dna.dart';
import 'package:healthy_app/features/profile/profile_repository.dart';

const _user = AppUser(
  id: 'u1',
  email: 'a@b.com',
  profile: Profile(id: 'p1', name: 'Ana', petName: 'Nix'),
);

class _FakeAuth extends AuthController {
  Profile? updated;
  bool signedOut = false;

  @override
  AuthState build() => const AuthState.authenticated(_user);

  @override
  Future<void> updateProfile(Profile profile) async => updated = profile;

  @override
  Future<void> signOut() async => signedOut = true;
}

class _SaveCall {
  _SaveCall(this.petName, this.dna, this.timezone);
  final String petName;
  final PetDna dna;
  final String? timezone;
}

class _FakeRepo extends ProfileRepository {
  _FakeRepo() : super(Dio());

  final calls = <_SaveCall>[];
  Object? failWith;

  @override
  Future<Profile> saveOnboarding({
    required String petName,
    required PetDna dna,
    String? timezone,
  }) async {
    calls.add(_SaveCall(petName, dna, timezone));
    final error = failWith;
    if (error != null) throw error;
    return Profile(
      id: 'p1',
      name: 'Ana',
      petName: petName,
      petSpecies: dna.species.api,
      petDna: dna.toJson(),
    );
  }
}

class _FakeAi extends PetAiRepository {
  _FakeAi({this.available = false}) : super(Dio());

  final bool available;
  final calls = <(PetDna, String)>[];
  Object? failWith;
  Completer<PetAiResult>? hold;

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<PetAiResult> generate({
    required PetDna base,
    required String description,
  }) async {
    calls.add((base, description));
    final error = failWith;
    if (error != null) throw error;
    final pending = hold;
    if (pending != null) return pending.future;
    return PetAiResult(
      dna: base.copyWith(
        primaryColor: '#F4A6B8',
        secondaryColor: '#FCE3EA',
        pattern: PetPattern.spots,
        eyes: PetEyes.lashes,
      ),
      suggestedName: 'Algodão',
    );
  }
}

/// Espécies sem mascote ilustrado: só elas passam pelo passo de aparência.
const _withoutMascot = [
  PetSpecies.otter,
  PetSpecies.fish,
  PetSpecies.giraffe,
];

void main() {
  late _FakeAuth auth;
  late _FakeRepo repo;
  late _FakeAi ai;

  Future<void> open(
    WidgetTester tester, {
    String? timezone,
    bool aiAvailable = false,
    bool mascots = false,
  }) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    auth = _FakeAuth();
    repo = _FakeRepo();
    ai = _FakeAi(available: aiAvailable);
    // Descarta uma tela aberta antes, para o estado não ser reaproveitado.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(() => auth),
          profileRepositoryProvider.overrideWithValue(repo),
          petAiRepositoryProvider.overrideWithValue(ai),
          if (!mascots)
            onboardingSpeciesProvider.overrideWithValue(_withoutMascot),
          deviceTimezoneProvider
              .overrideWithValue(() async => timezone ?? 'America/Sao_Paulo'),
        ],
        child: MaterialApp(
          theme: AppTheme.light(useGoogleFonts: false),
          home: OnboardingScreen(random: math.Random(1)),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapKey(WidgetTester tester, String key) async {
    final finder = find.byKey(ValueKey(key));
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    final finder = find.text(text);
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> goToNameStep(WidgetTester tester) async {
    await tapText(tester, 'Continuar');
    await tapText(tester, 'Continuar');
  }

  testWidgets('começa pela escolha entre os cinco mascotes', (tester) async {
    await open(tester, mascots: true);

    expect(find.text('Escolha seu companheiro'), findsOneWidget);
    for (final mascot in Mascot.values) {
      expect(
        find.byKey(ValueKey('species-${mascot.species.api}')),
        findsOneWidget,
      );
    }
    for (final species in _withoutMascot) {
      expect(find.byKey(ValueKey('species-${species.api}')), findsNothing);
    }
    expect(find.byType(MascotView), findsNWidgets(Mascot.values.length));
    expect(find.bySemanticsLabel('Passo 1 de 2'), findsOneWidget);
  });

  testWidgets('mascote vai direto ao nome e é salvo sem ajustes', (
    tester,
  ) async {
    await open(tester, mascots: true);

    await tapKey(tester, 'species-BEAR');
    await tapText(tester, 'Continuar');
    expect(find.text('Deixe com a sua cara'), findsNothing);
    expect(find.text('Dê um nome ao seu pet'), findsOneWidget);
    // O mascote se apresenta dentro do cenário.
    expect(find.byKey(const ValueKey('pet-scene')), findsOneWidget);

    await tapKey(tester, 'name-Cacau');
    await tapText(tester, 'Começar');

    expect(repo.calls.single.dna.species, PetSpecies.bear);
    expect(auth.updated?.petSpecies, 'BEAR');
  });

  testWidgets('percorre os 3 passos e salva o pet escolhido', (tester) async {
    await open(tester, timezone: 'America/Recife');

    await tapKey(tester, 'species-OTTER');
    await tapText(tester, 'Continuar');
    expect(find.text('Deixe com a sua cara'), findsOneWidget);

    await tapKey(tester, 'palette-5');
    await tapKey(tester, 'pattern-stripes');
    await tapKey(tester, 'eyes-sparkle');
    await tapText(tester, 'Continuar');
    expect(find.text('Dê um nome ao seu pet'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '  Dori ');
    await tapText(tester, 'Começar');

    expect(repo.calls, hasLength(1));
    final call = repo.calls.single;
    expect(call.petName, 'Dori');
    expect(call.timezone, 'America/Recife');
    expect(call.dna.species, PetSpecies.otter);
    expect(call.dna.primaryColor, petPalettes[5].primary);
    expect(call.dna.secondaryColor, petPalettes[5].secondary);
    expect(call.dna.pattern, PetPattern.stripes);
    expect(call.dna.eyes, PetEyes.sparkle);

    // O perfil novo vai para a sessão; é isso que libera o roteador.
    expect(auth.updated?.petName, 'Dori');
    expect(auth.updated?.petSpecies, 'OTTER');
    expect(auth.updated?.petDna, isNotNull);
  });

  testWidgets('não deixa salvar sem nome', (tester) async {
    await open(tester);
    await goToNameStep(tester);

    await tapText(tester, 'Começar');
    expect(find.text('Dê um nome ao seu pet.'), findsOneWidget);
    expect(repo.calls, isEmpty);

    // Digitar limpa o erro.
    await tester.enterText(find.byType(TextField), 'M');
    await tester.pump();
    expect(find.text('Dê um nome ao seu pet.'), findsNothing);
  });

  testWidgets('recusa nome muito longo', (tester) async {
    await open(tester);
    await goToNameStep(tester);

    await tester.enterText(find.byType(TextField), 'a' * (maxPetNameLength + 1));
    await tapText(tester, 'Começar');

    expect(find.text('Use até $maxPetNameLength caracteres.'), findsOneWidget);
    expect(repo.calls, isEmpty);
  });

  testWidgets('sugestão de nome preenche o campo', (tester) async {
    await open(tester);
    await tapKey(tester, 'species-FISH');
    await goToNameStep(tester);

    await tapKey(tester, 'name-Nemo');
    expect(find.widgetWithText(TextField, 'Nemo'), findsOneWidget);
  });

  testWidgets('voltar mantém as escolhas já feitas', (tester) async {
    await open(tester);
    await tapKey(tester, 'species-FISH');
    await tapText(tester, 'Continuar');
    await tapKey(tester, 'palette-4');

    await tester.tap(find.byTooltip('Voltar'));
    await tester.pumpAndSettle();
    expect(find.text('Escolha seu companheiro'), findsOneWidget);

    await goToNameStep(tester);
    await tester.enterText(find.byType(TextField), 'Nemo');
    await tapText(tester, 'Começar');

    expect(repo.calls.single.dna.species, PetSpecies.fish);
    expect(repo.calls.single.dna.primaryColor, petPalettes[4].primary);
  });

  testWidgets('trocar para girafa traz as manchas naturais', (tester) async {
    await open(tester);
    await tapKey(tester, 'species-GIRAFFE');
    await tapText(tester, 'Continuar');

    final chip =
        tester.widget<ChoiceChip>(find.byKey(const ValueKey('pattern-spots')));
    expect(chip.selected, isTrue);
  });

  testWidgets('Surpreenda-me muda a aparência mas mantém a espécie',
      (tester) async {
    await open(tester);
    await tapKey(tester, 'species-FISH');
    await goToNameStep(tester);
    await tester.enterText(find.byType(TextField), 'Rex');
    await tapText(tester, 'Começar');
    final before = repo.calls.single.dna;

    await open(tester);
    await tapKey(tester, 'species-FISH');
    await tapText(tester, 'Continuar');
    await tapKey(tester, 'surprise');
    await tapText(tester, 'Continuar');
    await tester.enterText(find.byType(TextField), 'Rex');
    await tapText(tester, 'Começar');
    final after = repo.calls.single.dna;

    expect(after.species, PetSpecies.fish);
    expect(after, isNot(before));
  });

  testWidgets('mostra os acessórios bloqueados com o requisito', (tester) async {
    await open(tester);
    await tapText(tester, 'Continuar');

    for (final accessory in PetAccessory.values) {
      await tester.ensureVisible(find.text(accessory.label));
      expect(find.text(accessory.label), findsOneWidget);
      expect(find.text(accessory.requirement), findsOneWidget);
    }
  });

  testWidgets('falha ao salvar avisa e permite tentar de novo', (tester) async {
    await open(tester);
    await goToNameStep(tester);
    repo.failWith = DioException(
      requestOptions: RequestOptions(path: '/profile'),
      type: DioExceptionType.connectionError,
    );

    await tester.enterText(find.byType(TextField), 'Mel');
    await tester.tap(find.text('Começar'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Não foi possível salvar'), findsOneWidget);
    expect(find.text('Sem conexão com o servidor.'), findsOneWidget);
    expect(auth.updated, isNull);

    // O botão volta a funcionar.
    repo.failWith = null;
    await tester.pumpAndSettle(const Duration(seconds: 5));
    await tapText(tester, 'Começar');
    expect(repo.calls, hasLength(2));
    expect(auth.updated?.petName, 'Mel');
  });

  group('Criar com IA', () {
    Future<void> openLookStep(
      WidgetTester tester, {
      bool aiAvailable = true,
    }) async {
      await open(tester, aiAvailable: aiAvailable);
      await tapKey(tester, 'species-OTTER');
      await tapText(tester, 'Continuar');
    }

    testWidgets('some quando o servidor não tem a IA ligada', (tester) async {
      await openLookStep(tester, aiAvailable: false);
      expect(find.text('Deixe com a sua cara'), findsOneWidget);
      expect(find.byKey(const ValueKey('ai-create')), findsNothing);
      expect(find.byKey(const ValueKey('surprise')), findsOneWidget);
    });

    testWidgets('descreve, aplica a aparência e sugere o nome', (tester) async {
      await openLookStep(tester);
      await tapKey(tester, 'ai-create');
      expect(find.text('Criar com IA'), findsWidgets);

      await tester.enterText(
        find.byKey(const ValueKey('ai-description')),
        '  gatinha rosa de cílios longos ',
      );
      await tester.tap(find.byKey(const ValueKey('ai-generate')));
      await tester.pumpAndSettle();

      expect(ai.calls, hasLength(1));
      expect(ai.calls.single.$1.species, PetSpecies.otter);
      expect(ai.calls.single.$2.trim(), 'gatinha rosa de cílios longos');
      expect(find.byKey(const ValueKey('ai-description')), findsNothing);
      expect(find.byKey(const ValueKey('ai-applied')), findsOneWidget);

      final spots = tester.widget<ChoiceChip>(
        find.byKey(const ValueKey('pattern-spots')),
      );
      final lashes = tester.widget<ChoiceChip>(
        find.byKey(const ValueKey('eyes-lashes')),
      );
      expect(spots.selected, isTrue);
      expect(lashes.selected, isTrue);

      // O nome sugerido já aparece no último passo; a pessoa pode trocar.
      await tapText(tester, 'Continuar');
      expect(find.widgetWithText(TextField, 'Algodão'), findsOneWidget);
      await tapText(tester, 'Começar');
      expect(repo.calls.single.petName, 'Algodão');
      expect(repo.calls.single.dna.primaryColor, '#F4A6B8');
      expect(repo.calls.single.dna.pattern, PetPattern.spots);
    });

    testWidgets('não troca um nome que a pessoa já digitou', (tester) async {
      await openLookStep(tester);
      await tapText(tester, 'Continuar');
      await tester.enterText(find.byType(TextField), 'Mel');
      await tester.tap(find.byTooltip('Voltar'));
      await tester.pumpAndSettle();

      await tapKey(tester, 'ai-create');
      await tester.enterText(
        find.byKey(const ValueKey('ai-description')),
        'gatinha rosa',
      );
      await tester.tap(find.byKey(const ValueKey('ai-generate')));
      await tester.pumpAndSettle();

      await tapText(tester, 'Continuar');
      expect(find.widgetWithText(TextField, 'Mel'), findsOneWidget);
    });

    testWidgets('exemplo preenche o campo', (tester) async {
      await openLookStep(tester);
      await tapKey(tester, 'ai-create');
      await tester.tap(find.byKey(const ValueKey('ai-example-0')));
      await tester.pump();
      expect(
        find.widgetWithText(TextField, 'Todo rosa, com cílios longos'),
        findsOneWidget,
      );
    });

    testWidgets('descrição curta pede mais detalhe sem chamar a IA', (
      tester,
    ) async {
      await openLookStep(tester);
      await tapKey(tester, 'ai-create');
      await tester.enterText(
        find.byKey(const ValueKey('ai-description')),
        'ab',
      );
      await tester.tap(find.byKey(const ValueKey('ai-generate')));
      await tester.pump();

      expect(find.byKey(const ValueKey('ai-error')), findsOneWidget);
      expect(ai.calls, isEmpty);
    });

    testWidgets('erro do servidor aparece na folha e deixa tentar de novo', (
      tester,
    ) async {
      await openLookStep(tester);
      await tapKey(tester, 'ai-create');
      ai.failWith = DioException(
        requestOptions: RequestOptions(path: '/pets/generate'),
        response: Response(
          requestOptions: RequestOptions(path: '/pets/generate'),
          statusCode: 429,
          data: {
            'error':
                'Você já criou vários pets com IA. Tente de novo em 30 min.',
          },
        ),
        type: DioExceptionType.badResponse,
      );
      await tester.enterText(
        find.byKey(const ValueKey('ai-description')),
        'gatinha rosa',
      );
      await tester.tap(find.byKey(const ValueKey('ai-generate')));
      await tester.pumpAndSettle();

      expect(
        find.text('Você já criou vários pets com IA. Tente de novo em 30 min.'),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('ai-description')), findsOneWidget);

      ai.failWith = null;
      await tester.tap(find.byKey(const ValueKey('ai-generate')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('ai-description')), findsNothing);
      expect(ai.calls, hasLength(2));
    });

    testWidgets('mostra carregando enquanto a IA pensa e não duplica pedido', (
      tester,
    ) async {
      await openLookStep(tester);
      await tapKey(tester, 'ai-create');
      ai.hold = Completer<PetAiResult>();
      await tester.enterText(
        find.byKey(const ValueKey('ai-description')),
        'gatinha rosa',
      );
      await tester.tap(find.byKey(const ValueKey('ai-generate')));
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey('ai-generate')),
        warnIfMissed: false,
      );
      await tester.pump();
      expect(ai.calls, hasLength(1));

      ai.hold!.complete(
        PetAiResult(
          dna: PetDna.initial(PetSpecies.otter),
          suggestedName: null,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('ai-description')), findsNothing);
    });
  });

  testWidgets('Sair encerra a sessão', (tester) async {
    await open(tester);
    await tester.tap(find.text('Sair'));
    await tester.pumpAndSettle();
    expect(auth.signedOut, isTrue);
  });
}
