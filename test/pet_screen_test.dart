import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:healthy_app/core/models/app_user.dart';
import 'package:healthy_app/core/models/body_goal.dart';
import 'package:healthy_app/core/theme/app_theme.dart';
import 'package:healthy_app/features/auth/auth_controller.dart';
import 'package:healthy_app/features/goals/goals_models.dart';
import 'package:healthy_app/features/goals/goals_repository.dart';
import 'package:healthy_app/features/health/health_models.dart';
import 'package:healthy_app/features/health/health_providers.dart';
import 'package:healthy_app/features/pet/mascot/mascot.dart';
import 'package:healthy_app/features/pet/mascot/mascot_view.dart';
import 'package:healthy_app/features/pet/pet_look.dart';
import 'package:healthy_app/features/pet/pet_providers.dart';
import 'package:healthy_app/features/pet/pet_screen.dart';
import 'package:healthy_app/features/pet/pet_state.dart';

class _FakeAuth extends AuthController {
  _FakeAuth(this.profile);
  final Profile profile;

  @override
  AuthState build() => AuthState.authenticated(
    AppUser(id: 'u1', email: 'a@b.com', profile: profile),
  );
}

Profile _profile({
  Set<TrackedModule> modules = const {
    TrackedModule.hydration,
    TrackedModule.exercise,
  },
  String species = 'CAT',
}) => Profile(
  id: 'p1',
  name: 'Ana',
  petName: 'Mel',
  petSpecies: species,
  petDna: const {'v': 1},
  trackedModules: modules,
  setupCompleted: true,
);

const _tasks = [
  DailyTask(key: DailyTaskKey.hydration, current: 1000, target: 2000, done: false),
  DailyTask(key: DailyTaskKey.exercise, current: 1, target: 1, done: true),
];

DailyGoal _goal({List<DailyTask> tasks = _tasks}) => DailyGoal(
  dayKey: '2026-11-16',
  tasks: tasks,
  complete: false,
  minimumMet: true,
  restDay: false,
  restDayAvailable: false,
  xpToday: 40,
  xpCap: 150,
  coinsToday: 0,
  coins: 25,
  streakDays: 2,
);

const _status = GamificationStatus(
  totalXp: 130,
  level: 2,
  xpIntoLevel: 30,
  nextLevelGoal: 100,
  progressPercentage: 30,
  streakDays: 2,
  maxStreakDays: 4,
  coins: 25,
);

PetState _state({
  PetVitality vitality = PetVitality.normal,
  String message = 'Estou feliz! Obrigado por cuidar de nós.',
  String? notice,
  PetLook look = const PetLook(mood: PetMood.happy),
}) => PetState(look: look, vitality: vitality, message: message, notice: notice);

void main() {
  Future<void> open(
    WidgetTester tester, {
    PetState? state,
    Profile? profile,
    DailyGoal? goal,
    Size screen = const Size(412, 915),
  }) async {
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    // Sem animações contínuas: o pet não "respira" e o teste pode assentar.
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(() {
      tester.view.reset();
      tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(
            () => _FakeAuth(profile ?? _profile()),
          ),
          // Meio-dia: a roupa e o cenário não dependem da hora do teste.
          petClockProvider.overrideWithValue(() => DateTime(2026, 11, 16, 12)),
          petStateProvider.overrideWith((ref) async => state ?? _state()),
          gamificationProvider.overrideWith((ref) async => _status),
          dailyGoalProvider.overrideWith((ref) async => goal ?? _goal()),
        ],
        child: MaterialApp(
          theme: AppTheme.light(useGoogleFonts: false),
          home: const PetScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('mostra o nome, a vitalidade, a fala e o nível', (tester) async {
    await open(tester, state: _state(vitality: PetVitality.radiant));
    expect(find.text('Mel'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('vitality-chip')),
        matching: find.text('Radiante'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('pet-speech')),
        matching: find.text('Estou feliz! Obrigado por cuidar de nós.'),
      ),
      findsOneWidget,
    );
    expect(find.text('Nível 2'), findsOneWidget);
    expect(find.byKey(const ValueKey('coin-chip')), findsOneWidget);
  });

  testWidgets('necessidades vêm só dos módulos que a pessoa acompanha', (tester) async {
    await open(tester);
    expect(find.byKey(const ValueKey('need-hydration')), findsOneWidget);
    expect(find.byKey(const ValueKey('need-exercise')), findsOneWidget);
    expect(find.byKey(const ValueKey('need-medication')), findsNothing);
    expect(find.text('Sede'), findsOneWidget);
    expect(find.text('Disposição'), findsOneWidget);
    expect(find.text('1.000 de 2.000 ml'), findsOneWidget);
    expect(find.text('Feito'), findsOneWidget);
  });

  testWidgets('sem módulos o pet fica só de companhia', (tester) async {
    await open(
      tester,
      profile: _profile(modules: const {}),
      goal: _goal(tasks: const []),
    );
    expect(find.textContaining('só de companhia'), findsOneWidget);
    expect(find.byKey(const ValueKey('need-hydration')), findsNothing);
  });

  testWidgets('sem o que avisar, o aviso gentil não aparece', (tester) async {
    await open(tester);
    expect(find.byKey(const ValueKey('pet-notice')), findsNothing);
  });

  testWidgets('pet frágil mostra o aviso gentil', (tester) async {
    await open(
      tester,
      state: _state(notice: 'Seu pet está bem magrinho e frágil.'),
    );
    expect(find.byKey(const ValueKey('pet-notice')), findsOneWidget);
    expect(find.textContaining('magrinho e frágil'), findsOneWidget);
  });

  testWidgets('tocar no pet faz ele reagir e depois volta à fala normal', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const ValueKey('pet-stage')));
    await tester.pump();
    expect(find.text('Hihi, cócegas!'), findsOneWidget);
    expect(find.text('Estou feliz! Obrigado por cuidar de nós.'), findsNothing);

    await tester.pump(const Duration(seconds: 3));
    expect(find.text('Hihi, cócegas!'), findsNothing);
    expect(find.text('Estou feliz! Obrigado por cuidar de nós.'), findsOneWidget);
  });

  testWidgets('prévia do corpo: muda só a tela, avisa e dá para sair', (tester) async {
    // Volume e músculo só existem no desenho por código.
    await open(tester, profile: _profile(species: 'OTTER'));
    expect(find.byKey(const ValueKey('preview-banner')), findsNothing);

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('preview-open')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('preview-open')));
    await tester.pumpAndSettle();
    expect(find.text('Prévia do corpo'), findsWidgets);

    await tester.tap(find.byKey(const ValueKey('preview-volume-round')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('preview-muscle-buff')));
    await tester.pumpAndSettle();

    // Fecha a folha tocando fora dela.
    await tester.tapAt(const Offset(200, 40));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('preview-banner')), findsOneWidget);
    expect(find.textContaining('Só uma prévia'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('preview-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('preview-banner')), findsNothing);
    expect(find.text('Estou feliz! Obrigado por cuidar de nós.'), findsOneWidget);
  });

  MascotExpression faceShown(WidgetTester tester) =>
      tester.widget<MascotView>(find.byType(MascotView)).expression;

  String asset(WidgetTester tester, String key) =>
      (tester.widget<Image>(find.byKey(ValueKey(key))).image as ResizeImage)
          .imageProvider
          .toString();

  Future<void> tapChip(WidgetTester tester, String key) async {
    await tester.ensureVisible(find.byKey(ValueKey(key)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey(key)));
    await tester.pumpAndSettle();
  }

  testWidgets('mascote: rosto vem do humor, sem loja nem prévia de corpo', (
    tester,
  ) async {
    await open(tester, state: _state(look: const PetLook(mood: PetMood.proud)));

    expect(faceShown(tester), MascotExpression.happy);
    expect(find.byKey(const ValueKey('pet-scene')), findsOneWidget);
    expect(find.byKey(const ValueKey('shop-open')), findsNothing);
    expect(find.byKey(const ValueKey('preview-open')), findsNothing);
    expect(find.byKey(const ValueKey('coin-chip')), findsOneWidget);
  });

  testWidgets('mascote: dias sem registro não viram cara triste', (
    tester,
  ) async {
    await open(
      tester,
      state: _state(
        vitality: PetVitality.pale,
        look: const PetLook(mood: PetMood.sad),
      ),
    );
    expect(faceShown(tester), MascotExpression.normal);
  });

  testWidgets('mascote: carinho deixa o rosto apaixonado e depois passa', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.byKey(const ValueKey('pet-stage')));
    await tester.pump();
    expect(faceShown(tester), MascotExpression.inLove);

    await tester.pump(const Duration(seconds: 3));
    expect(faceShown(tester), MascotExpression.excited);
  });

  testWidgets('mascote: testar expressões troca só a cabeça e dá para sair', (
    tester,
  ) async {
    await open(tester, profile: _profile(species: 'FOX'));
    final body = asset(tester, 'mascot-body');

    await tester.tap(find.byKey(const ValueKey('try-on-open')));
    await tester.pumpAndSettle();
    await tapChip(tester, 'expression-sleeping');

    expect(faceShown(tester), MascotExpression.sleeping);
    expect(
      asset(tester, 'mascot-head'),
      contains('raposa/expressions/dormindo'),
    );
    expect(asset(tester, 'mascot-body'), body);

    await tester.tapAt(const Offset(200, 40));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('preview-close')));
    await tester.pumpAndSettle();
    expect(faceShown(tester), MascotExpression.excited);
  });

  testWidgets('mascote: testar roupas troca só o corpo e dá para sair', (
    tester,
  ) async {
    // Sem treino hoje, a roupa de partida é a do dia a dia.
    await open(
      tester,
      profile: _profile(species: 'BEAR'),
      goal: _goal(tasks: const []),
    );
    expect(asset(tester, 'mascot-body'), contains('urso/bodies/casual'));
    final head = asset(tester, 'mascot-head');

    await tester.tap(find.byKey(const ValueKey('try-on-open')));
    await tester.pumpAndSettle();

    for (final (outfit, file) in const [
      (MascotOutfit.exercise, 'exercicio'),
      (MascotOutfit.pajamas, 'pijama'),
    ]) {
      await tapChip(tester, 'outfit-${outfit.name}');
      expect(asset(tester, 'mascot-body'), contains('urso/bodies/$file'));
      expect(asset(tester, 'mascot-head'), head);
    }

    // Trocar o rosto não mexe na roupa escolhida.
    await tapChip(tester, 'expression-laughing');
    expect(asset(tester, 'mascot-body'), contains('urso/bodies/pijama'));

    await tester.tapAt(const Offset(200, 40));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('preview-close')));
    await tester.pumpAndSettle();
    expect(asset(tester, 'mascot-body'), contains('urso/bodies/casual'));
    expect(asset(tester, 'mascot-head'), head);
  });

  testWidgets('a folha de roupas não esconde o mascote', (tester) async {
    for (final screen in const [
      Size(360, 640),
      Size(360, 780),
      Size(412, 915),
    ]) {
      await open(tester, screen: screen);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('try-on-open')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.byKey(const ValueKey('try-on-open')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('try-on-open')));
      await tester.pumpAndSettle();

      final pet = tester.getRect(find.byType(MascotView));
      final sheet = tester.getRect(find.byKey(const ValueKey('try-on-sheet')));
      expect(pet.top, greaterThanOrEqualTo(0), reason: '$screen');
      expect(pet.bottom, lessThanOrEqualTo(sheet.top - 48), reason: '$screen');

      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('mascote: cabe em celular pequeno, comum e tablet', (
    tester,
  ) async {
    for (final screen in const [
      Size(320, 568),
      Size(412, 915),
      Size(800, 1280),
    ]) {
      await tester.pumpWidget(const SizedBox());
      await open(tester, profile: _profile(species: 'RABBIT'), screen: screen);
      expect(tester.takeException(), isNull, reason: '$screen');
      final mascot = tester.getRect(find.byType(MascotView));
      expect(mascot.left, greaterThanOrEqualTo(0), reason: '$screen');
      expect(mascot.right, lessThanOrEqualTo(screen.width), reason: '$screen');
      expect(mascot.width, closeTo(mascot.height, 1e-6), reason: '$screen');
    }
  });

  test('cada tarefa tem uma necessidade com nome carinhoso', () {
    for (final key in DailyTaskKey.values) {
      expect(needFor(key).label, isNotEmpty);
    }
    expect(needFor(DailyTaskKey.meals).label, 'Alimentação');
  });
}
