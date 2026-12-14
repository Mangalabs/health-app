import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:healthy_app/core/models/app_user.dart';
import 'package:healthy_app/core/models/body_goal.dart';
import 'package:healthy_app/core/models/fasting_plan.dart';
import 'package:healthy_app/core/theme/app_theme.dart';
import 'package:healthy_app/features/auth/auth_controller.dart';
import 'package:healthy_app/features/goals/goals_models.dart';
import 'package:healthy_app/features/goals/goals_repository.dart';
import 'package:healthy_app/features/health/health_models.dart';
import 'package:healthy_app/features/health/health_providers.dart';
import 'package:healthy_app/features/pet/pet_look.dart';
import 'package:healthy_app/features/pet/pet_providers.dart';
import 'package:healthy_app/features/pet/pet_state.dart';
import 'package:healthy_app/features/profile/profile_repository.dart';
import 'package:healthy_app/features/profile/profile_screen.dart';

Profile _profile({
  Set<TrackedModule> modules = const {
    TrackedModule.hydration,
    TrackedModule.exercise,
    TrackedModule.weight,
  },
  bool mirror = true,
  int water = 2000,
  double floor = 18.5,
}) => Profile(
  id: 'p1',
  name: 'Ana',
  petName: 'Mel',
  petDna: const {'v': 1},
  trackedModules: modules,
  bodyMirror: mirror,
  dailyHydrationGoal: water,
  healthFloorBmi: floor,
  heightCm: 165,
  bodyGoal: BodyGoal.lose,
  targetWeightKg: 58.5,
  coins: 12,
  setupCompleted: true,
);

class _FakeAuth extends AuthController {
  _FakeAuth(this.initial);
  final Profile initial;
  int signOuts = 0;

  @override
  AuthState build() => AuthState.authenticated(
    AppUser(id: 'u1', email: 'ana@exemplo.com', profile: initial),
  );

  @override
  Future<void> updateProfile(Profile profile) async {
    state = AuthState.authenticated(state.user!.copyWith(profile: profile));
  }

  @override
  Future<void> signOut() async => signOuts++;
}

class _FakeProfiles extends ProfileRepository {
  _FakeProfiles(this.current) : super(Dio());
  Profile current;
  final calls = <Map<String, Object?>>[];
  bool fail = false;

  @override
  Future<Profile> updateSettings({
    bool? bodyMirror,
    int? dailyHydrationGoal,
    double? healthFloorBmi,
    Set<TrackedModule>? modules,
    FastingPlan? fastingPlan,
    String? fastingStartTime,
    int? fastingCustomHours,
    Map<int, FastingPlan>? fastingWeekPlan,
  }) async {
    calls.add({
      'bodyMirror': bodyMirror,
      'water': dailyHydrationGoal,
      'floor': healthFloorBmi,
    });
    if (fail) throw Exception('sem rede');
    current = Profile(
      id: current.id,
      name: current.name,
      petName: current.petName,
      petDna: current.petDna,
      trackedModules: modules ?? current.trackedModules,
      bodyMirror: bodyMirror ?? current.bodyMirror,
      dailyHydrationGoal: dailyHydrationGoal ?? current.dailyHydrationGoal,
      healthFloorBmi: healthFloorBmi ?? current.healthFloorBmi,
      heightCm: current.heightCm,
      bodyGoal: current.bodyGoal,
      targetWeightKg: current.targetWeightKg,
      coins: current.coins,
      setupCompleted: true,
    );
    return current;
  }
}

Goal _weightGoal({bool achieved = false, int reached = 1}) => Goal(
  id: 'gw',
  kind: GoalKind.weight,
  direction: GoalDirection.lose,
  achieved: achieved,
  startValue: 64,
  targetValue: 58.5,
  rewardTarget: 58.5,
  checkpoints: [
    for (var i = 0; i < 4; i++)
      GoalCheckpoint(
        value: 63.0 - i,
        achievedAt: i < reached ? DateTime(2026, 11, 10) : null,
      ),
  ],
);

Goal _workoutGoal() => const Goal(
  id: 'gx',
  kind: GoalKind.weeklyWorkouts,
  direction: GoalDirection.maintain,
  achieved: false,
  startValue: 0,
  targetValue: 3,
  rewardTarget: 3,
  checkpoints: [],
);

class _FakeGoals extends GoalsRepository {
  _FakeGoals(this.list) : super(Dio());
  List<Goal> list;
  final cancelled = <String>[];
  final createdWeight = <(double, bool)>[];
  final createdWorkouts = <int>[];
  double? floorKg;

  @override
  Future<List<Goal>> goals() async => [...list];

  @override
  Future<void> cancel(String id) async {
    cancelled.add(id);
    list = list.where((g) => g.id != id).toList();
  }

  @override
  Future<Goal?> createWeightGoal(
    double targetKg, {
    bool confirmBelowFloor = false,
  }) async {
    createdWeight.add((targetKg, confirmBelowFloor));
    final floor = floorKg;
    if (floor != null && targetKg < floor && !confirmBelowFloor) {
      throw TargetBelowFloor(floor, '');
    }
    list = [...list, _weightGoal(reached: 0)];
    return null;
  }

  @override
  Future<Goal?> createWeeklyWorkouts(int perWeek) async {
    createdWorkouts.add(perWeek);
    list = [...list, _workoutGoal()];
    return null;
  }
}

void main() {
  late _FakeAuth auth;
  late _FakeProfiles profiles;
  late _FakeGoals goals;

  Future<void> open(
    WidgetTester tester, {
    Profile? profile,
    List<Goal> goalList = const [],
  }) async {
    tester.view.physicalSize = const Size(412, 2200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final initial = profile ?? _profile();
    auth = _FakeAuth(initial);
    profiles = _FakeProfiles(initial);
    goals = _FakeGoals(goalList);

    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => const ProfileScreen()),
        GoRoute(path: '/setup', builder: (_, _) => const Text('TELA SETUP')),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(() => auth),
          profileRepositoryProvider.overrideWithValue(profiles),
          goalsRepositoryProvider.overrideWithValue(goals),
          petStateProvider.overrideWith(
            (ref) async => const PetState(
              look: PetLook(),
              vitality: PetVitality.normal,
              message: 'oi',
            ),
          ),
          gamificationProvider.overrideWith(
            (ref) async => const GamificationStatus(
              totalXp: 130,
              level: 3,
              xpIntoLevel: 30,
              nextLevelGoal: 100,
              progressPercentage: 30,
              streakDays: 2,
              maxStreakDays: 4,
              coins: 12,
            ),
          ),
          dailyGoalProvider.overrideWith(
            (ref) async => const DailyGoal(
              dayKey: '2026-11-16',
              tasks: [],
              complete: false,
              minimumMet: false,
              restDay: false,
              restDayAvailable: false,
              xpToday: 0,
              xpCap: 150,
              coinsToday: 0,
              coins: 12,
              streakDays: 2,
            ),
          ),
        ],
        child: MaterialApp.router(
          theme: AppTheme.light(useGoogleFonts: false),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('cabeçalho com nome, e-mail, pet, nível e moedas', (tester) async {
    await open(tester);
    expect(find.text('Ana'), findsOneWidget);
    expect(find.text('ana@exemplo.com'), findsOneWidget);
    expect(find.text('Pet: Mel'), findsOneWidget);
    expect(find.text('Nível 3'), findsOneWidget);
    expect(find.byKey(const ValueKey('coin-chip')), findsOneWidget);
  });

  testWidgets('mostra os módulos ativos e o resumo "sobre você"', (tester) async {
    await open(tester);
    expect(find.byKey(const ValueKey('module-hydration')), findsOneWidget);
    expect(find.byKey(const ValueKey('module-weight')), findsOneWidget);
    expect(find.byKey(const ValueKey('module-medication')), findsNothing);
    expect(
      find.text('165 cm · Objetivo: Emagrecer · Peso meta: 58,5 kg'),
      findsOneWidget,
    );
  });

  testWidgets('editar leva para a tela de configuração', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const ValueKey('edit-setup')));
    await tester.pumpAndSettle();
    expect(find.text('TELA SETUP'), findsOneWidget);
  });

  testWidgets('sair chama o logout', (tester) async {
    await open(tester);
    await tester.ensureVisible(find.byKey(const ValueKey('sign-out')));
    await tester.tap(find.byKey(const ValueKey('sign-out')));
    await tester.pump();
    expect(auth.signOuts, 1);
  });

  group('cuidados', () {
    testWidgets('o espelho do corpo liga e desliga e atualiza a sessão', (tester) async {
      await open(tester);
      await tester.tap(find.byKey(const ValueKey('mirror-switch')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(profiles.calls.single['bodyMirror'], isFalse);
      expect(
        ProviderScope.containerOf(tester.element(find.byType(ProfileScreen)))
            .read(authControllerProvider)
            .user!
            .profile
            .bodyMirror,
        isFalse,
      );
    });

    testWidgets('meta de água sobe e desce de 250 em 250 ml', (tester) async {
      await open(tester);
      expect(find.text('2.000 ml'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('water-plus')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(profiles.calls.last['water'], 2250);
      expect(find.text('2.250 ml'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('water-minus')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(profiles.calls.last['water'], 2000);
    });

    testWidgets('a meta de água respeita os limites', (tester) async {
      await open(tester, profile: _profile(water: 500));
      final minus = tester.widget<IconButton>(
        find.byKey(const ValueKey('water-minus')),
      );
      expect(minus.onPressed, isNull);
    });

    testWidgets('sem o módulo de água não há ajuste de água', (tester) async {
      await open(tester, profile: _profile(modules: const {TrackedModule.weight}));
      expect(find.byKey(const ValueKey('water-value')), findsNothing);
    });

    testWidgets('subir o mínimo de segurança salva direto', (tester) async {
      await open(tester);
      await tester.tap(find.byKey(const ValueKey('floor-plus')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(profiles.calls.single['floor'], 19.0);
      expect(find.text('19,0'), findsOneWidget);
    });

    testWidgets('baixar o mínimo abaixo de 18,5 pede confirmação', (tester) async {
      await open(tester);
      await tester.tap(find.byKey(const ValueKey('floor-minus')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('floor-lower-dialog')), findsOneWidget);
      expect(profiles.calls, isEmpty);

      await tester.tap(find.text('Manter'));
      await tester.pumpAndSettle();
      expect(profiles.calls, isEmpty);

      await tester.tap(find.byKey(const ValueKey('floor-minus')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('floor-lower-confirm')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(profiles.calls.single['floor'], 18.0);
    });

    testWidgets('falha ao salvar mantém o valor e avisa', (tester) async {
      await open(tester);
      profiles.fail = true;
      await tester.tap(find.byKey(const ValueKey('water-plus')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Não foi possível salvar'), findsOneWidget);
      expect(find.text('2.000 ml'), findsOneWidget);
    });
  });

  group('metas', () {
    testWidgets('lista metas ativas com degraus e conquistadas', (tester) async {
      await open(
        tester,
        goalList: [_weightGoal(reached: 2), _workoutGoal()],
      );
      expect(find.text('Peso meta: 58,5 kg'), findsOneWidget);
      expect(find.text('De 64 kg para 58,5 kg'), findsOneWidget);
      expect(find.text('2 de 4 degraus'), findsOneWidget);
      expect(find.text('3 treinos por semana'), findsOneWidget);
      expect(find.byKey(const ValueKey('goals-empty')), findsNothing);
      // já existem as duas metas: não oferece criar outra igual
      expect(find.byKey(const ValueKey('new-weight-goal')), findsNothing);
      expect(find.byKey(const ValueKey('new-workout-goal')), findsNothing);
    });

    testWidgets('meta conquistada aparece como conquistada, sem botão de cancelar', (
      tester,
    ) async {
      await open(tester, goalList: [_weightGoal(achieved: true)]);
      expect(find.text('Conquistada!'), findsOneWidget);
      expect(find.byKey(const ValueKey('goal-cancel-gw')), findsNothing);
      expect(find.byKey(const ValueKey('new-weight-goal')), findsOneWidget);
    });

    testWidgets('sem metas mostra o convite', (tester) async {
      await open(tester);
      expect(find.byKey(const ValueKey('goals-empty')), findsOneWidget);
    });

    testWidgets('cancelar pede confirmação', (tester) async {
      await open(tester, goalList: [_workoutGoal()]);
      await tester.tap(find.byKey(const ValueKey('goal-cancel-gx')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Manter'));
      await tester.pumpAndSettle();
      expect(goals.cancelled, isEmpty);

      await tester.tap(find.byKey(const ValueKey('goal-cancel-gx')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('goal-cancel-confirm')));
      await tester.pumpAndSettle();
      expect(goals.cancelled, ['gx']);
      expect(find.text('3 treinos por semana'), findsNothing);
    });

    testWidgets('cria meta de treinos por semana', (tester) async {
      await open(tester);
      await tester.tap(find.byKey(const ValueKey('new-workout-goal')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('workouts-5')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('workouts-confirm')));
      await tester.pumpAndSettle();
      expect(goals.createdWorkouts, [5]);
      expect(find.text('3 treinos por semana'), findsOneWidget);
    });

    testWidgets('cria meta de peso com vírgula', (tester) async {
      await open(tester);
      await tester.tap(find.byKey(const ValueKey('new-weight-goal')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '57,5');
      await tester.tap(find.text('Criar meta'));
      await tester.pumpAndSettle();
      expect(goals.createdWeight, [(57.5, false)]);
    });

    testWidgets('peso meta abaixo do piso pede confirmação e só então grava', (
      tester,
    ) async {
      await open(tester);
      goals.floorKg = 50;
      await tester.tap(find.byKey(const ValueKey('new-weight-goal')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '45');
      await tester.tap(find.text('Criar meta'));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('floor-dialog')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('floor-continue')));
      await tester.pumpAndSettle();
      expect(goals.createdWeight, [(45.0, false), (45.0, true)]);
    });

    testWidgets('recusar o aviso do piso não cria a meta', (tester) async {
      await open(tester);
      goals.floorKg = 50;
      await tester.tap(find.byKey(const ValueKey('new-weight-goal')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '45');
      await tester.tap(find.text('Criar meta'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('floor-adjust')));
      await tester.pumpAndSettle();
      expect(goals.createdWeight, [(45.0, false)]);
      expect(goals.list, isEmpty);
    });

    testWidgets('peso inválido nem chega ao servidor', (tester) async {
      await open(tester);
      await tester.tap(find.byKey(const ValueKey('new-weight-goal')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '5');
      await tester.tap(find.text('Criar meta'));
      await tester.pumpAndSettle();
      expect(goals.createdWeight, isEmpty);
      expect(find.textContaining('entre 25 e 400 kg'), findsOneWidget);
    });
  });
}
