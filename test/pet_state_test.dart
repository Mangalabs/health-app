import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:healthy_app/core/models/app_user.dart';
import 'package:healthy_app/core/models/body_goal.dart';
import 'package:healthy_app/features/auth/auth_controller.dart';
import 'package:healthy_app/features/goals/goals_models.dart';
import 'package:healthy_app/features/goals/goals_repository.dart';
import 'package:healthy_app/features/health/health_models.dart';
import 'package:healthy_app/features/health/health_repository.dart';
import 'package:healthy_app/features/pet/pet_look.dart';
import 'package:healthy_app/features/pet/pet_providers.dart';
import 'package:healthy_app/features/pet/pet_state.dart';

final _now = DateTime(2026, 11, 16, 14);

Profile _profile({
  BodyGoal? goal,
  int? heightCm = 165,
  bool bodyMirror = true,
  Set<TrackedModule> modules = const {
    TrackedModule.hydration,
    TrackedModule.exercise,
    TrackedModule.weight,
  },
  double floor = 18.5,
  int streak = 0,
}) => Profile(
  id: 'p1',
  name: 'Ana',
  petName: 'Mel',
  heightCm: heightCm,
  bodyGoal: goal,
  bodyMirror: bodyMirror,
  trackedModules: modules,
  healthFloorBmi: floor,
  setupCompleted: true,
  streakDays: streak,
);

/// Um dia do histórico com [done] de [total] tarefas feitas.
ActivityDay _day(int done, {int total = 3, bool rest = false}) => ActivityDay(
  dayKey: 'd',
  tasksTotal: total,
  tasksDone: done,
  anyHabit: done > 0,
  restDay: rest,
);

ActivityHistory _history(List<ActivityDay> days, {int? since}) =>
    ActivityHistory(days: days, daysSinceActivity: since);

/// Sete dias bons seguidos.
ActivityHistory get _good =>
    _history(List.generate(7, (_) => _day(3)), since: 0);

WeightPoint _w(double kg, int daysAgo) =>
    WeightPoint(_now.subtract(Duration(days: daysAgo)), kg);

DailyGoal _today({
  bool complete = false,
  bool minimumMet = false,
  int streak = 0,
}) => DailyGoal(
  dayKey: '2026-11-16',
  tasks: const [],
  complete: complete,
  minimumMet: minimumMet,
  restDay: false,
  restDayAvailable: false,
  xpToday: 0,
  xpCap: 150,
  coinsToday: 0,
  coins: 0,
  streakDays: streak,
);

PetState _compute({
  Profile? profile,
  ActivityHistory? history,
  DailyGoal? today,
  List<WeightPoint> weights = const [],
  int workouts = 0,
  DateTime? now,
}) => computePetState(
  PetInputs(
    profile: profile ?? _profile(),
    history: history ?? _good,
    today: today,
    weights: weights,
    workouts28: workouts,
    now: now ?? _now,
  ),
);

void main() {
  group('vitalidade', () {
    test('quem acabou de chegar começa bem, sem punição', () {
      final s = _compute(history: ActivityHistory.empty);
      expect(s.vitality, PetVitality.normal);
      expect(s.look.paleness, 0);
      expect(s.look.inBed, isFalse);
    });

    test('piora com os dias sem registrar: cansado, pálido, doente, de cama', () {
      PetVitality after(int days) => _compute(
        history: _history(List.generate(7, (_) => _day(0)), since: days),
      ).vitality;

      expect(after(1), PetVitality.normal);
      expect(after(2), PetVitality.tired);
      expect(after(3), PetVitality.pale);
      expect(after(5), PetVitality.sick);
      expect(after(7), PetVitality.bedridden);
    });

    test('doente e de cama ficam com a cara certa', () {
      final sick = _compute(history: _history(const [], since: 5));
      expect(sick.look.mood, PetMood.sick);
      expect(sick.look.paleness, greaterThan(.4));
      expect(sick.look.inBed, isFalse);

      final bed = _compute(history: _history(const [], since: 9));
      expect(bed.look.inBed, isTrue);
      expect(bed.look.mood, PetMood.sick);
      expect(bed.message, contains('de cama'));
    });

    test('sequência boa recente deixa o pet radiante', () {
      final s = _compute(today: _today(streak: 4), history: _good);
      expect(s.vitality, PetVitality.radiant);
    });

    test('sem sequência de 3 dias ainda é só "bem"', () {
      final s = _compute(today: _today(streak: 2), history: _good);
      expect(s.vitality, PetVitality.normal);
    });

    test('aderência baixa na semana deixa o pet cansado, mesmo registrando hoje', () {
      final days = [_day(1), _day(0), _day(0), _day(0), _day(0), _day(0)];
      final s = _compute(history: _history(days, since: 0));
      expect(s.vitality, PetVitality.tired);
    });

    test('uma tarefa de três por dia ainda é um pet bem', () {
      final days = List.generate(7, (_) => _day(1));
      final s = _compute(history: _history(days, since: 0));
      expect(s.vitality, PetVitality.normal);
    });

    test('dias de descanso não contam contra a aderência', () {
      final days = [
        _day(3),
        _day(3),
        _day(0, rest: true),
        _day(3),
        _day(3),
      ];
      expect(adherence(days), 1);
    });

    test('aderência ignora os dias antes do primeiro registro', () {
      final days = [_day(0), _day(0), _day(0), _day(3), _day(3), _day(3)];
      expect(adherence(days), 1);
      expect(adherence([_day(3), _day(3)]), isNull, reason: 'pouco histórico');
      expect(adherence([_day(0), _day(0), _day(0)]), isNull);
    });

    test('sem módulos ativos o pet não adoece por falta de registro', () {
      final s = _compute(
        profile: _profile(modules: const {}),
        history: _history(const [], since: 20),
      );
      expect(s.vitality, PetVitality.normal);
      expect(s.look.inBed, isFalse);
    });

    test('na recuperação, ganhar peso com cuidado deixa o pet radiante', () {
      final gaining = [_w(48, 20), _w(49, 10), _w(50, 1)];
      final s = _compute(
        profile: _profile(goal: BodyGoal.recover),
        history: _history(List.generate(5, (_) => _day(2)), since: 0),
        weights: gaining,
      );
      expect(s.vitality, PetVitality.radiant);
      expect(s.message, contains('no seu tempo'));
    });

    test('emagrecer nunca deixa o pet radiante só pelo peso', () {
      final losing = [_w(70, 20), _w(68, 10), _w(66, 1)];
      final s = _compute(
        profile: _profile(goal: BodyGoal.lose),
        history: _history(List.generate(5, (_) => _day(2)), since: 0),
        weights: losing,
      );
      expect(s.vitality, PetVitality.normal);
    });
  });

  group('corpo', () {
    test('volume pelo IMC, com o piso de saúde ajustável', () {
      expect(volumeFor(17), PetVolume.frail);
      expect(volumeFor(18.5), PetVolume.slim);
      expect(volumeFor(19.9), PetVolume.slim);
      expect(volumeFor(20), PetVolume.medium);
      expect(volumeFor(24.9), PetVolume.medium);
      expect(volumeFor(27), PetVolume.soft);
      expect(volumeFor(32), PetVolume.round);
      // Quem tem orientação médica para um piso maior.
      expect(volumeFor(19.5, floorBmi: 20), PetVolume.frail);
    });

    test('o IMC vem da mediana das últimas semanas, não de um dia só', () {
      // 165 cm: 60 kg = IMC 22; um dia de 80 kg (ou um erro de digitação)
      // não vira corpo "gordinho".
      final s = _compute(
        weights: [_w(60, 14), _w(60, 10), _w(60, 5), _w(60, 3), _w(80, 0)],
      );
      expect(s.look.volume, PetVolume.medium);
      expect(s.bmi, closeTo(60 / 2.7225, .01));
    });

    test('pesos antigos de mais não entram na média', () {
      final s = _compute(weights: [_w(100, 60), _w(60, 2)]);
      expect(s.bmi, closeTo(60 / 2.7225, .01));
    });

    test('sem altura ou sem peso o corpo fica médio', () {
      expect(_compute(profile: _profile(heightCm: null), weights: [_w(50, 1)]).look.volume, PetVolume.medium);
      expect(_compute().look.volume, PetVolume.medium);
    });

    test('modo "só hábitos" desliga o espelho do corpo', () {
      final s = _compute(
        profile: _profile(bodyMirror: false),
        weights: [_w(40, 1)],
        workouts: 25,
      );
      expect(s.look.volume, PetVolume.medium);
      expect(s.look.muscle, PetMuscle.none);
      expect(s.notice, isNull);
    });

    test('músculo cresce com os treinos das últimas 4 semanas', () {
      expect(muscleFor(0), PetMuscle.none);
      expect(muscleFor(3), PetMuscle.none);
      expect(muscleFor(4), PetMuscle.toned);
      expect(muscleFor(12), PetMuscle.strong);
      expect(muscleFor(20), PetMuscle.buff);
    });

    test('sem o módulo de exercício o pet não ganha músculo', () {
      final s = _compute(
        profile: _profile(modules: const {TrackedModule.hydration}),
        workouts: 30,
      );
      expect(s.look.muscle, PetMuscle.none);
    });

    test('tendência de peso por semana', () {
      expect(weightTrendKgPerWeek([_w(60, 0)]), 0);
      expect(weightTrendKgPerWeek([_w(60, 2), _w(61, 0)]), 0, reason: 'menos de 1 semana');
      expect(weightTrendKgPerWeek([_w(60, 14), _w(62, 0)]), closeTo(1, .01));
      expect(weightTrendKgPerWeek([_w(62, 14), _w(60, 0)]), closeTo(-1, .01));
    });
  });

  group('cuidado com o corpo do pet', () {
    // 165 cm, 45 kg: IMC 16,5, abaixo do piso.
    final thin = [_w(45, 1)];

    test('abaixo do piso o pet fica frágil e desbotado, nunca mais bonito', () {
      final s = _compute(weights: thin, today: _today(complete: true));
      expect(s.look.volume, PetVolume.frail);
      expect(s.look.paleness, greaterThanOrEqualTo(.25));
      expect(s.notice, isNotNull);
      expect(s.notice, contains('profissional de saúde'));
    });

    test('magreza não vira elogio: as falas não comentam peso nem beleza', () {
      final s = _compute(weights: thin, today: _today(complete: true));
      final all = '${s.message} ${s.notice}'.toLowerCase();
      for (final word in ['kg', 'perdeu', 'emagre', 'lindo', 'linda', 'bonit']) {
        expect(all, isNot(contains(word)), reason: word);
      }
    });

    test('na recuperação o aviso é de apoio, sem mandar procurar ajuda', () {
      final s = _compute(
        profile: _profile(goal: BodyGoal.recover),
        weights: thin,
      );
      expect(s.look.volume, PetVolume.frail);
      expect(s.notice, contains('se recuperando'));
      expect(s.notice, isNot(contains('profissional')));
    });

    test('quem tem mais peso continua com um pet feliz e saudável', () {
      // 165 cm, 95 kg: IMC 34.
      final s = _compute(
        weights: [_w(95, 1)],
        today: _today(complete: true),
        history: _good,
      );
      expect(s.look.volume, PetVolume.round);
      expect(s.look.mood, PetMood.proud);
      expect(s.look.paleness, 0);
      expect(s.notice, isNull);
    });
  });

  group('humor do dia', () {
    test('meta cumprida deixa o pet orgulhoso', () {
      final s = _compute(today: _today(complete: true, minimumMet: true));
      expect(s.look.mood, PetMood.proud);
      expect(s.message, contains('Meta do dia cumprida'));
    });

    test('começou o dia: feliz; radiante e começou: deslumbrado', () {
      final happy = _compute(
        today: _today(minimumMet: true, streak: 1),
        history: _history([_day(1)], since: 0),
      );
      expect(happy.look.mood, PetMood.happy);

      final dazzled = _compute(
        today: _today(minimumMet: true, streak: 5),
        history: _good,
      );
      expect(dazzled.vitality, PetVitality.radiant);
      expect(dazzled.look.mood, PetMood.dazzled);
    });

    test('de madrugada e sem nada feito, o pet está com sono', () {
      final s = _compute(
        today: _today(),
        history: _history([_day(1)], since: 0),
        now: DateTime(2026, 11, 16, 23, 30),
      );
      expect(s.look.mood, PetMood.sleepy);
      expect(
        _compute(today: _today(), history: _history([_day(1)], since: 0)).look.mood,
        PetMood.calm,
      );
    });

    test('pálido fica triste, cansado fica cansado', () {
      expect(_compute(history: _history(const [], since: 3)).look.mood, PetMood.sad);
      expect(_compute(history: _history(const [], since: 2)).look.mood, PetMood.tired);
    });
  });

  group('petStateProvider', () {
    test('junta perfil, histórico, pesos e treinos', () async {
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(() => _FakeAuth(_profile())),
          petClockProvider.overrideWithValue(() => _now),
          dailyGoalProvider.overrideWith((ref) async => _today(minimumMet: true)),
          goalsRepositoryProvider.overrideWithValue(
            _FakeGoals(_history(List.generate(7, (_) => _day(3)), since: 0)),
          ),
          healthRepositoryProvider.overrideWithValue(
            _FakeHealth(weights: [(60.0, 3), (60.0, 5)], workouts: 13),
          ),
        ],
      );
      addTearDown(container.dispose);

      final s = await container.read(petStateProvider.future);
      expect(s.look.volume, PetVolume.medium);
      expect(s.look.muscle, PetMuscle.strong);
      expect(s.look.mood, PetMood.happy);
    });

    test('se o servidor falhar numa fonte, o pet ainda aparece', () async {
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(() => _FakeAuth(_profile())),
          petClockProvider.overrideWithValue(() => _now),
          dailyGoalProvider.overrideWith((ref) async => throw Exception('fora')),
          goalsRepositoryProvider.overrideWithValue(_FakeGoals(null)),
          healthRepositoryProvider.overrideWithValue(_FakeHealth(fail: true)),
        ],
      );
      addTearDown(container.dispose);

      final s = await container.read(petStateProvider.future);
      expect(s.vitality, PetVitality.normal);
      expect(s.look.volume, PetVolume.medium);
    });

    test('com o espelho desligado nem busca peso nem treinos', () async {
      final health = _FakeHealth(weights: [(40.0, 1)], workouts: 30);
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => _FakeAuth(_profile(bodyMirror: false)),
          ),
          petClockProvider.overrideWithValue(() => _now),
          dailyGoalProvider.overrideWith((ref) async => _today()),
          goalsRepositoryProvider.overrideWithValue(_FakeGoals(_good)),
          healthRepositoryProvider.overrideWithValue(health),
        ],
      );
      addTearDown(container.dispose);

      final s = await container.read(petStateProvider.future);
      expect(s.look.volume, PetVolume.medium);
      expect(health.calls, 0);
    });
  });
}

class _FakeAuth extends AuthController {
  _FakeAuth(this.profile);
  final Profile profile;

  @override
  AuthState build() => AuthState.authenticated(
    AppUser(id: 'u1', email: 'a@b.com', profile: profile),
  );
}

class _FakeGoals extends GoalsRepository {
  _FakeGoals(this.history_) : super(Dio());
  final ActivityHistory? history_;

  @override
  Future<ActivityHistory> history({int days = 7}) async {
    final h = history_;
    if (h == null) throw Exception('fora do ar');
    return h;
  }
}

class _FakeHealth extends HealthRepository {
  _FakeHealth({this.weights = const [], this.workouts = 0, this.fail = false})
    : super(Dio());

  /// (kg, dias atrás)
  final List<(double, int)> weights;
  final int workouts;
  final bool fail;
  int calls = 0;

  @override
  Future<List<WeightLog>> weightLogsSince(DateTime since) async {
    calls++;
    if (fail) throw Exception('fora do ar');
    return [
      for (final (kg, ago) in weights)
        WeightLog(
          id: 'w$ago',
          weightKg: kg,
          loggedAt: _now.subtract(Duration(days: ago)),
        ),
    ];
  }

  @override
  Future<int> workoutsSince(DateTime since) async {
    calls++;
    if (fail) throw Exception('fora do ar');
    return workouts;
  }
}
