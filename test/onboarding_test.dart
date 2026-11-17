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

void main() {
  late _FakeAuth auth;
  late _FakeRepo repo;

  Future<void> open(WidgetTester tester, {String? timezone}) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    auth = _FakeAuth();
    repo = _FakeRepo();
    // Descarta uma tela aberta antes, para o estado não ser reaproveitado.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(() => auth),
          profileRepositoryProvider.overrideWithValue(repo),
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

  testWidgets('começa pela escolha da espécie, com as 5 opções', (tester) async {
    await open(tester);

    expect(find.text('Escolha seu companheiro'), findsOneWidget);
    for (final species in PetSpecies.values) {
      expect(find.byKey(ValueKey('species-${species.api}')), findsOneWidget);
    }
    expect(find.text('Continuar'), findsOneWidget);
    expect(find.bySemanticsLabel('Passo 1 de 3'), findsOneWidget);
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
    await tapKey(tester, 'species-DOG');
    await goToNameStep(tester);

    await tapKey(tester, 'name-Thor');
    expect(find.widgetWithText(TextField, 'Thor'), findsOneWidget);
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
    await tapKey(tester, 'species-DOG');
    await goToNameStep(tester);
    await tester.enterText(find.byType(TextField), 'Rex');
    await tapText(tester, 'Começar');
    final before = repo.calls.single.dna;

    await open(tester);
    await tapKey(tester, 'species-DOG');
    await tapText(tester, 'Continuar');
    await tapKey(tester, 'surprise');
    await tapText(tester, 'Continuar');
    await tester.enterText(find.byType(TextField), 'Rex');
    await tapText(tester, 'Começar');
    final after = repo.calls.single.dna;

    expect(after.species, PetSpecies.dog);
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

  testWidgets('Sair encerra a sessão', (tester) async {
    await open(tester);
    await tester.tap(find.text('Sair'));
    await tester.pumpAndSettle();
    expect(auth.signedOut, isTrue);
  });
}
