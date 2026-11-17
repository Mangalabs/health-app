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
import 'package:healthy_app/features/statistics/statistics_logic.dart';
import 'package:healthy_app/features/statistics/statistics_providers.dart';
import 'package:healthy_app/features/statistics/statistics_screen.dart';

ActivityDay _day(
  String key, {
  int done = 0,
  int total = 2,
  bool rest = false,
  bool habit = false,
  List<DailyTask> tasks = const [],
}) => ActivityDay(
  dayKey: key,
  tasksTotal: total,
  tasksDone: done,
  anyHabit: habit || done > 0,
  restDay: rest,
  tasks: tasks,
);

DailyTask _water(int ml, {int goal = 2000}) => DailyTask(
  key: DailyTaskKey.hydration,
  current: ml,
  target: goal,
  done: ml >= goal,
);

DailyTask _workout(bool done) => DailyTask(
  key: DailyTaskKey.exercise,
  current: done ? 1 : 0,
  target: 1,
  done: done,
);

WeightLog _log(double kg, DateTime at) =>
    WeightLog(id: '${at.millisecondsSinceEpoch}', weightKg: kg, loggedAt: at);

class _FakeAuth extends AuthController {
  _FakeAuth(this.modules);
  final Set<TrackedModule> modules;

  @override
  AuthState build() => AuthState.authenticated(
    AppUser(
      id: 'u1',
      email: 'a@b.com',
      profile: Profile(
        id: 'p1',
        name: 'Ana',
        trackedModules: modules,
        setupCompleted: true,
      ),
    ),
  );
}

void main() {
  group('lógica', () {
    test('letra do dia e data curta', () {
      expect(weekdayLetter('2026-11-15'), 'D'); // domingo
      expect(weekdayLetter('2026-11-16'), 'S'); // segunda
      expect(weekdayLetter('2026-11-18'), 'Q'); // quarta
      expect(weekdayLetter('lixo'), '');
      expect(shortDate('2026-11-16'), '16/11');
      expect(shortDate('lixo'), 'lixo');
    });

    test('só conta a partir do primeiro dia com registro', () {
      final days = [
        _day('a'),
        _day('b'),
        _day('c', done: 1),
        _day('d'),
      ];
      expect(fromFirstActivity(days).map((d) => d.dayKey), ['c', 'd']);
      expect(fromFirstActivity([_day('a'), _day('b')]), isEmpty);
      expect(daysWithActivity(days), 1);
    });

    test('resumos falam do que foi feito', () {
      final days = [
        _day('a', tasks: [_water(2000), _workout(true)]),
        _day('b', tasks: [_water(1000), _workout(false)]),
        _day('c', tasks: [_water(0), _workout(true)]),
      ];
      expect(
        summarizeTask(DailyTaskKey.hydration, days),
        'Média de 1.000 ml por dia. Meta batida em 1 de 3 dias.',
      );
      expect(
        summarizeTask(DailyTaskKey.exercise, days),
        'Você treinou em 2 de 3 dias.',
      );
      expect(
        summarizeTask(DailyTaskKey.meals, days),
        'Ainda sem registros neste período.',
      );
      expect(
        summarizeTask(DailyTaskKey.medication, [
          _day('a', tasks: const [
            DailyTask(key: DailyTaskKey.medication, current: 1, target: 2, done: false),
          ]),
        ]),
        '1 de 2 doses registradas.',
      );
    });

    test('variação de peso precisa de duas pesagens com uma semana entre elas', () {
      final now = DateTime(2026, 11, 16);
      expect(weightChange([_log(60, now)]), isNull);
      expect(
        weightChange([_log(60, now.subtract(const Duration(days: 3))), _log(59, now)]),
        isNull,
      );
      expect(
        weightChange([_log(60, now.subtract(const Duration(days: 20))), _log(59.2, now)]),
        closeTo(-.8, .001),
      );
      // pesos fora da janela de 28 dias não contam
      expect(
        weightChange([
          _log(70, now.subtract(const Duration(days: 60))),
          _log(60, now.subtract(const Duration(days: 10))),
          _log(61, now),
        ]),
        closeTo(1, .001),
      );
      expect(describeChange(-.8), '−0,8 kg');
      expect(describeChange(1.24), '+1,2 kg');
      expect(describeChange(.01), 'sem variação');
    });

    test('lê as tarefas de cada dia do histórico', () {
      final history = ActivityHistory.fromJson({
        'days': [
          {
            'dayKey': '2026-11-16',
            'tasksTotal': 2,
            'tasksDone': 1,
            'anyHabit': true,
            'restDay': false,
            'tasks': [
              {'key': 'hydration', 'current': 1500, 'target': 2000, 'done': false},
              {'key': 'viagem', 'current': 1, 'target': 1, 'done': true},
            ],
          },
          {'dayKey': '2026-11-15', 'tasksTotal': 0, 'tasksDone': 0},
        ],
        'daysSinceActivity': 0,
      });
      expect(history.days.first.tasks, hasLength(1));
      expect(history.days.first.task(DailyTaskKey.hydration)!.current, 1500);
      expect(history.days.first.task(DailyTaskKey.exercise), isNull);
      expect(history.days.last.tasks, isEmpty);
      expect(history.days.first.complete, isFalse);
    });
  });

  group('StatisticsScreen', () {
    String key(int daysAgo) {
      final d = DateTime(2026, 11, 16).subtract(Duration(days: daysAgo));
      return '${d.year}-${d.month.toString().padLeft(2, '0')}-'
          '${d.day.toString().padLeft(2, '0')}';
    }

    List<ActivityDay> history(int count) => [
      for (var i = 0; i < count; i++)
        _day(
          key(count - 1 - i),
          done: i % 3 == 0 ? 2 : (i % 3 == 1 ? 1 : 0),
          rest: i % 3 == 2 && i == 2,
          tasks: [_water(i.isEven ? 2000 : 800), _workout(i % 3 == 0)],
        ),
    ];

    Future<void> open(
      WidgetTester tester, {
      Set<TrackedModule> modules = const {
        TrackedModule.hydration,
        TrackedModule.exercise,
        TrackedModule.weight,
      },
      List<WeightLog> weights = const [],
      List<Goal> goals = const [],
    }) async {
      tester.view.physicalSize = const Size(412, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(() => _FakeAuth(modules)),
            activityHistoryProvider.overrideWith(
              (ref, days) async =>
                  ActivityHistory(days: history(days), daysSinceActivity: 0),
            ),
            weightSeriesProvider.overrideWith((ref) async => weights),
            goalsProvider.overrideWith((ref) async => goals),
            gamificationProvider.overrideWith(
              (ref) async => const GamificationStatus(
                totalXp: 10,
                level: 1,
                xpIntoLevel: 10,
                nextLevelGoal: 100,
                progressPercentage: 10,
                streakDays: 1,
                maxStreakDays: 5,
              ),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light(useGoogleFonts: false),
            home: const StatisticsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('mostra um quadradinho por dia, sequência e só os módulos ativos', (
      tester,
    ) async {
      await open(tester);
      expect(find.byKey(const ValueKey('stats-consistency')), findsOneWidget);
      expect(find.byKey(const ValueKey('day-2026-11-16')), findsOneWidget);
      expect(find.byKey(const ValueKey('day-2026-11-03')), findsOneWidget);
      expect(find.byKey(const ValueKey('day-2026-11-02')), findsNothing);
      expect(find.text('1 dia'), findsOneWidget);
      expect(find.text('5 dias'), findsOneWidget);

      expect(find.byKey(const ValueKey('stats-task-hydration')), findsOneWidget);
      expect(find.byKey(const ValueKey('stats-task-exercise')), findsOneWidget);
      expect(find.byKey(const ValueKey('stats-task-medication')), findsNothing);
      expect(find.byKey(const ValueKey('stats-task-meals')), findsNothing);
    });

    testWidgets('trocar o período recarrega com mais dias', (tester) async {
      await open(tester);
      await tester.tap(find.byKey(const ValueKey('range-30')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('day-2026-10-18')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('range-7')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('day-2026-11-10')), findsOneWidget);
      expect(find.byKey(const ValueKey('day-2026-11-09')), findsNothing);
    });

    testWidgets('sem módulo de água não há gráfico de água', (tester) async {
      await open(tester, modules: const {TrackedModule.exercise});
      expect(find.byKey(const ValueKey('stats-task-hydration')), findsNothing);
      expect(find.byKey(const ValueKey('stats-task-exercise')), findsOneWidget);
      expect(find.byKey(const ValueKey('stats-weight')), findsNothing);
    });

    testWidgets('peso: gráfico neutro, último registro e variação', (tester) async {
      final now = DateTime(2026, 11, 16, 8);
      await open(
        tester,
        weights: [
          _log(61, now.subtract(const Duration(days: 21))),
          _log(60.2, now),
        ],
        goals: [
          Goal(
            id: 'g1',
            kind: GoalKind.weight,
            direction: GoalDirection.lose,
            achieved: false,
            startValue: 61,
            targetValue: 55,
            rewardTarget: 55,
            checkpoints: const [],
          ),
        ],
      );
      expect(find.byKey(const ValueKey('weight-chart')), findsOneWidget);
      expect(find.text('Último registro: 60,2 kg'), findsOneWidget);
      expect(find.text('Nas últimas 4 semanas: −0,8 kg'), findsOneWidget);
      expect(find.textContaining('O número da balança é só uma informação'), findsOneWidget);
    });

    testWidgets('peso sem registros convida a registrar, sem cobrar', (tester) async {
      await open(tester);
      expect(find.textContaining('Quando você registrar o peso'), findsOneWidget);
      expect(find.byKey(const ValueKey('weight-chart')), findsNothing);
    });
  });
}
