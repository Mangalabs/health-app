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
}) => Profile(
  id: 'p1',
  name: 'Ana',
  petName: 'Mel',
  petSpecies: 'CAT',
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
  }) async {
    tester.view.physicalSize = const Size(412, 915);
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
    await open(tester);
    expect(find.byKey(const ValueKey('preview-banner')), findsNothing);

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

  test('cada tarefa tem uma necessidade com nome carinhoso', () {
    for (final key in DailyTaskKey.values) {
      expect(needFor(key).label, isNotEmpty);
    }
    expect(needFor(DailyTaskKey.meals).label, 'Alimentação');
  });
}
