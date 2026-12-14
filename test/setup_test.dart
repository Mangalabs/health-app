import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:healthy_app/core/models/app_user.dart';
import 'package:healthy_app/core/models/body_goal.dart';
import 'package:healthy_app/core/router/app_router.dart';
import 'package:healthy_app/core/theme/app_theme.dart';
import 'package:healthy_app/features/auth/auth_controller.dart';
import 'package:healthy_app/features/goals/goals_models.dart';
import 'package:healthy_app/features/goals/goals_repository.dart';
import 'package:healthy_app/features/health/health_repository.dart';
import 'package:healthy_app/features/profile/profile_repository.dart';
import 'package:healthy_app/features/setup/setup_screen.dart';

const _baseUser = AppUser(
  id: 'u1',
  email: 'a@b.com',
  profile: Profile(id: 'p1', name: 'Ana', petName: 'Mel', petDna: {'v': 1}),
);

class _FakeAuth extends AuthController {
  Profile? updated;

  @override
  AuthState build() => const AuthState.authenticated(_baseUser);

  @override
  Future<void> updateProfile(Profile profile) async => updated = profile;
}

class _PrefsCall {
  _PrefsCall({
    required this.modules,
    required this.heightCm,
    required this.goal,
    required this.targetWeightKg,
    required this.bodyMirror,
    required this.dailyHydrationGoal,
  });
  final Set<TrackedModule> modules;
  final int? heightCm;
  final BodyGoal? goal;
  final double? targetWeightKg;
  final bool? bodyMirror;
  final int? dailyHydrationGoal;
}

class _FakeProfiles extends ProfileRepository {
  _FakeProfiles() : super(Dio());
  final calls = <_PrefsCall>[];

  @override
  Future<Profile> savePreferences({
    required Set<TrackedModule> modules,
    int? heightCm,
    BodyGoal? goal,
    double? targetWeightKg,
    bool? bodyMirror,
    int? dailyHydrationGoal,
  }) async {
    calls.add(
      _PrefsCall(
        modules: modules,
        heightCm: heightCm,
        goal: goal,
        targetWeightKg: targetWeightKg,
        bodyMirror: bodyMirror,
        dailyHydrationGoal: dailyHydrationGoal,
      ),
    );
    return Profile(
      id: 'p1',
      name: 'Ana',
      petName: 'Mel',
      petDna: const {'v': 1},
      trackedModules: modules,
      heightCm: heightCm,
      bodyGoal: goal,
      targetWeightKg: targetWeightKg,
      bodyMirror: bodyMirror ?? true,
      setupCompleted: true,
    );
  }
}

class _FakeHealth extends HealthRepository {
  _FakeHealth() : super(Dio());
  final weights = <double>[];
  int failures = 0;

  @override
  Future<void> addWeight(double kg) async {
    if (failures > 0) {
      failures--;
      throw Exception('sem rede');
    }
    weights.add(kg);
  }
}

class _GoalCall {
  _GoalCall(this.target, this.confirmed);
  final double target;
  final bool confirmed;
}

class _FakeGoals extends GoalsRepository {
  _FakeGoals() : super(Dio());
  final calls = <_GoalCall>[];

  /// Quando definido, a primeira chamada sem confirmação é recusada.
  double? serverFloor;

  @override
  Future<Goal?> createWeightGoal(
    double targetKg, {
    bool confirmBelowFloor = false,
  }) async {
    calls.add(_GoalCall(targetKg, confirmBelowFloor));
    final floor = serverFloor;
    if (floor != null && !confirmBelowFloor) {
      throw TargetBelowFloor(floor, 'Abaixo do mínimo saudável.');
    }
    return null;
  }
}

void main() {
  group('validações', () {
    test('altura é opcional e fica entre 100 e 250 cm', () {
      expect(validateHeight(''), isNull);
      expect(validateHeight('165'), isNull);
      expect(validateHeight('99'), isNotNull);
      expect(validateHeight('251'), isNotNull);
      expect(validateHeight('alta'), isNotNull);
    });

    test('peso aceita vírgula e fica entre 25 e 400 kg', () {
      expect(validateKg(''), isNull);
      expect(validateKg('68,5'), isNull);
      expect(validateKg('68.5'), isNull);
      expect(validateKg('24'), isNotNull);
      expect(validateKg('401'), isNotNull);
      expect(validateKg('abc'), isNotNull);
    });

    test('o peso meta aponta para o lado do objetivo', () {
      expect(
        validateTargetDirection(goal: BodyGoal.lose, current: 70, target: 60),
        isNull,
      );
      expect(
        validateTargetDirection(goal: BodyGoal.lose, current: 70, target: 75),
        isNotNull,
      );
      expect(
        validateTargetDirection(goal: BodyGoal.recover, current: 45, target: 50),
        isNull,
      );
      expect(
        validateTargetDirection(goal: BodyGoal.gain, current: 60, target: 55),
        isNotNull,
      );
      expect(
        validateTargetDirection(goal: null, current: 60, target: 55),
        isNull,
      );
    });

    test('meta de água sugerida: 35 ml por kg, em passos de 50, com limites', () {
      expect(suggestedWaterMl(70), 2450);
      expect(suggestedWaterMl(45), 1600);
      expect(suggestedWaterMl(30), 1500);
      expect(suggestedWaterMl(200), 4000);
    });
  });

  group('roteamento', () {
    AuthState auth({bool setup = false}) => AuthState.authenticated(
      AppUser(
        id: 'u',
        email: 'a@b.c',
        profile: Profile(
          id: 'p',
          name: 'Ana',
          petName: 'Mel',
          petDna: const {'v': 1},
          setupCompleted: setup,
        ),
      ),
    );

    test('depois do pet vem o "Sobre você", só na primeira vez', () {
      expect(
        resolveRedirect(auth(), AppRoutes.onboarding),
        '${AppRoutes.setup}?first=1',
      );
      expect(resolveRedirect(auth(setup: true), AppRoutes.onboarding), AppRoutes.home);
    });

    test('quem não fez o "Sobre você" ainda entra no início', () {
      expect(resolveRedirect(auth(), AppRoutes.login), AppRoutes.home);
      expect(resolveRedirect(auth(), AppRoutes.setup), isNull);
    });
  });

  group('Profile', () {
    test('conta antiga acompanha tudo, menos refeições', () {
      const legacy = Profile(id: 'p', name: 'Ana');
      expect(legacy.tracks(TrackedModule.hydration), isTrue);
      expect(legacy.tracks(TrackedModule.weight), isTrue);
      expect(legacy.tracks(TrackedModule.meals), isFalse);
    });

    test('depois do "Sobre você", só vale o que foi escolhido', () {
      const profile = Profile(
        id: 'p',
        name: 'Ana',
        trackedModules: {TrackedModule.hydration},
        setupCompleted: true,
      );
      expect(profile.tracks(TrackedModule.hydration), isTrue);
      expect(profile.tracks(TrackedModule.medication), isFalse);
    });

    test('lê os campos novos do servidor, com decimal em texto', () {
      final profile = Profile.fromJson({
        'id': 'p',
        'name': 'Ana',
        'heightCm': 165,
        'bodyGoal': 'RECOVER',
        'targetWeightKg': '52.50',
        'healthFloorBmi': 18.5,
        'trackedModules': ['WATER', 'HYDRATION', 'MEALS'],
        'bodyMirror': false,
        'setupCompleted': true,
        'coins': 42,
      });
      expect(profile.heightCm, 165);
      expect(profile.bodyGoal, BodyGoal.recover);
      expect(profile.targetWeightKg, 52.5);
      expect(profile.trackedModules, {TrackedModule.hydration, TrackedModule.meals});
      expect(profile.bodyMirror, isFalse);
      expect(profile.coins, 42);
      expect(Profile.fromJson(profile.toJson()).trackedModules, profile.trackedModules);
    });

    test('calcula o piso de peso pela altura', () {
      const profile = Profile(id: 'p', name: 'Ana', heightCm: 160);
      expect(profile.floorWeightKg, 47.36);
      expect(const Profile(id: 'p', name: 'Ana').floorWeightKg, isNull);
    });
  });

  group('SetupScreen', () {
    late _FakeAuth auth;
    late _FakeProfiles profiles;
    late _FakeHealth health;
    late _FakeGoals goals;
    var finished = 0;

    Future<void> open(WidgetTester tester, {bool firstTime = true}) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      auth = _FakeAuth();
      profiles = _FakeProfiles();
      health = _FakeHealth();
      goals = _FakeGoals();
      finished = 0;
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(() => auth),
            profileRepositoryProvider.overrideWithValue(profiles),
            healthRepositoryProvider.overrideWithValue(health),
            goalsRepositoryProvider.overrideWithValue(goals),
          ],
          child: MaterialApp(
            theme: AppTheme.light(useGoogleFonts: false),
            home: SetupScreen(
              firstTime: firstTime,
              onFinished: () => finished++,
            ),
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

    Future<void> enter(WidgetTester tester, String key, String text) async {
      final finder = find.descendant(
        of: find.byKey(ValueKey(key)),
        matching: find.byType(TextField),
      );
      await tester.ensureVisible(finder);
      await tester.enterText(finder, text);
      await tester.pumpAndSettle();
    }

    Future<void> pickModulesAndContinue(
      WidgetTester tester, [
      List<String> modules = const ['HYDRATION', 'EXERCISE'],
    ]) async {
      for (final m in modules) {
        await tapKey(tester, 'module-$m');
      }
      await tapKey(tester, 'modules-next');
    }

    testWidgets('exige escolher ao menos um módulo para continuar', (tester) async {
      await open(tester);
      expect(find.text('O que você quer acompanhar?'), findsOneWidget);
      for (final m in TrackedModule.values) {
        expect(find.byKey(ValueKey('module-${m.api}')), findsOneWidget);
      }
      expect(find.text('Escolha pelo menos um para continuar.'), findsOneWidget);
      // Com seis opções, o botão fica abaixo da dobra.
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('modules-next')),
        200,
      );
      final next = tester.widget<FilledButton>(
        find.descendant(
          of: find.byKey(const ValueKey('modules-next')),
          matching: find.byType(FilledButton),
        ),
      );
      expect(next.onPressed, isNull);

      await tapKey(tester, 'module-HYDRATION');
      expect(find.text('Escolha pelo menos um para continuar.'), findsNothing);
      await tapKey(tester, 'modules-next');
      expect(find.text('Sobre você'), findsOneWidget);
    });

    testWidgets('na primeira vez não dá para fechar; pelo convite dá', (tester) async {
      await open(tester);
      expect(find.byKey(const ValueKey('setup-close')), findsNothing);
      await open(tester, firstTime: false);
      expect(find.byKey(const ValueKey('setup-close')), findsOneWidget);
      await tapKey(tester, 'setup-close');
      expect(finished, 1);
    });

    testWidgets('concluir grava preferências, peso e meta, e sugere a água', (tester) async {
      await open(tester);
      await pickModulesAndContinue(tester);
      await enter(tester, 'height', '165');
      await enter(tester, 'weight', '70');
      await tapKey(tester, 'goal-LOSE');
      await enter(tester, 'target-weight', '62,5');
      expect(find.byKey(const ValueKey('water-suggestion')), findsOneWidget);
      expect(find.textContaining('2450 ml'), findsOneWidget);

      await tapKey(tester, 'setup-finish');

      final call = profiles.calls.single;
      expect(call.modules, {TrackedModule.hydration, TrackedModule.exercise});
      expect(call.heightCm, 165);
      expect(call.goal, BodyGoal.lose);
      expect(call.targetWeightKg, 62.5);
      expect(call.bodyMirror, isTrue);
      expect(call.dailyHydrationGoal, 2450);
      expect(health.weights, [70]);
      expect(goals.calls.single.target, 62.5);
      expect(goals.calls.single.confirmed, isFalse);
      expect(auth.updated?.setupCompleted, isTrue);
      expect(finished, 1);
    });

    testWidgets('pular guarda só os módulos', (tester) async {
      await open(tester);
      await pickModulesAndContinue(tester, ['MEDICATION']);
      await enter(tester, 'weight', '70');
      await tapKey(tester, 'setup-skip');

      final call = profiles.calls.single;
      expect(call.modules, {TrackedModule.medication});
      expect(call.heightCm, isNull);
      expect(call.goal, isNull);
      expect(call.bodyMirror, isNull);
      expect(health.weights, isEmpty);
      expect(goals.calls, isEmpty);
      expect(finished, 1);
    });

    testWidgets('modo só hábitos desliga o espelho do corpo', (tester) async {
      await open(tester);
      await pickModulesAndContinue(tester);
      await tapKey(tester, 'body-mirror');
      await tapKey(tester, 'setup-finish');
      expect(profiles.calls.single.bodyMirror, isFalse);
    });

    testWidgets('recuperação mostra o apoio e aceita meta de ganho', (tester) async {
      await open(tester);
      await pickModulesAndContinue(tester, ['WEIGHT', 'MEALS']);
      await enter(tester, 'weight', '45');
      await tapKey(tester, 'goal-RECOVER');
      expect(find.textContaining('ganhar peso é conquista'), findsOneWidget);
      await enter(tester, 'target-weight', '50');
      await tapKey(tester, 'setup-finish');

      expect(profiles.calls.single.goal, BodyGoal.recover);
      expect(goals.calls.single.target, 50);
      expect(finished, 1);
    });

    testWidgets('recusa peso meta do lado errado do objetivo', (tester) async {
      await open(tester);
      await pickModulesAndContinue(tester);
      await enter(tester, 'weight', '70');
      await tapKey(tester, 'goal-LOSE');
      await enter(tester, 'target-weight', '80');
      await tapKey(tester, 'setup-finish');

      expect(find.textContaining('abaixo do atual'), findsOneWidget);
      expect(profiles.calls, isEmpty);
      expect(finished, 0);
    });

    testWidgets('manter não pede peso meta', (tester) async {
      await open(tester);
      await pickModulesAndContinue(tester);
      await enter(tester, 'weight', '70');
      await tapKey(tester, 'goal-MAINTAIN');
      expect(find.byKey(const ValueKey('target-weight')), findsNothing);
      await tapKey(tester, 'setup-finish');
      expect(profiles.calls.single.targetWeightKg, isNull);
      expect(goals.calls, isEmpty);
    });

    testWidgets('alvo abaixo do piso pede confirmação antes de gravar', (tester) async {
      await open(tester);
      await pickModulesAndContinue(tester);
      await enter(tester, 'height', '160');
      await enter(tester, 'weight', '60');
      await tapKey(tester, 'goal-LOSE');
      await enter(tester, 'target-weight', '45');

      await tapKey(tester, 'setup-finish');
      expect(find.byKey(const ValueKey('floor-dialog')), findsOneWidget);
      expect(find.textContaining('47,36 kg'), findsOneWidget);
      // ajustar a meta não grava nada
      await tapKey(tester, 'floor-adjust');
      expect(profiles.calls, isEmpty);
      expect(goals.calls, isEmpty);

      await tapKey(tester, 'setup-finish');
      await tapKey(tester, 'floor-continue');
      expect(goals.calls.single.target, 45);
      expect(goals.calls.single.confirmed, isTrue);
      expect(finished, 1);
    });

    testWidgets('o servidor também pode exigir a confirmação', (tester) async {
      await open(tester);
      goals.serverFloor = 47.36;
      await pickModulesAndContinue(tester);
      // sem altura, o app não conhece o piso
      await enter(tester, 'weight', '60');
      await tapKey(tester, 'goal-LOSE');
      await enter(tester, 'target-weight', '45');
      // Com o botão carregando por baixo, a tela nunca "assenta".
      final finish = find.byKey(const ValueKey('setup-finish'));
      await tester.ensureVisible(finish);
      await tester.tap(finish);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.byKey(const ValueKey('floor-dialog')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('floor-continue')));
      await tester.pump();
      await tester.pumpAndSettle();
      expect(goals.calls.map((c) => c.confirmed), [false, true]);
      expect(finished, 1);
    });

    testWidgets('falha no meio: tentar de novo não repete o que já foi', (tester) async {
      await open(tester);
      health.failures = 1;
      await pickModulesAndContinue(tester);
      await enter(tester, 'weight', '70');
      await tapKey(tester, 'goal-LOSE');
      await enter(tester, 'target-weight', '65');

      await tapKey(tester, 'setup-finish');
      expect(finished, 0);
      expect(profiles.calls, hasLength(1));
      expect(health.weights, isEmpty);

      await tester.pump(const Duration(seconds: 5));
      await tapKey(tester, 'setup-finish');
      expect(profiles.calls, hasLength(1));
      expect(health.weights, [70]);
      expect(goals.calls, hasLength(1));
      expect(finished, 1);
    });
  });
}
