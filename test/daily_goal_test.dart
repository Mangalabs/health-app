import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:healthy_app/core/theme/app_theme.dart';
import 'package:healthy_app/features/goals/goals_models.dart';
import 'package:healthy_app/features/goals/goals_repository.dart';
import 'package:healthy_app/features/health/health_providers.dart';
import 'package:healthy_app/features/home/widgets/daily_goal_card.dart';

DailyGoal _goal({
  List<DailyTask>? tasks,
  bool complete = false,
  bool minimumMet = false,
  bool restDay = false,
  bool restAvailable = false,
  int coins = 0,
  int xpToday = 0,
}) => DailyGoal(
  dayKey: '2026-11-16',
  tasks:
      tasks ??
      const [
        DailyTask(key: DailyTaskKey.hydration, current: 500, target: 2000, done: false),
        DailyTask(key: DailyTaskKey.exercise, current: 0, target: 1, done: false),
      ],
  complete: complete,
  minimumMet: minimumMet,
  restDay: restDay,
  restDayAvailable: restAvailable,
  xpToday: xpToday,
  xpCap: 150,
  coinsToday: 0,
  coins: coins,
  streakDays: 0,
);

class _FakeGoals extends GoalsRepository {
  _FakeGoals() : super(Dio());
  int restCalls = 0;

  @override
  Future<DailyGoal> restDay() async {
    restCalls++;
    return _goal(restDay: true);
  }
}

void main() {
  group('modelos', () {
    test('lê a meta do dia do servidor e ignora tarefa desconhecida', () {
      final goal = DailyGoal.fromJson({
        'dayKey': '2026-11-16',
        'tasks': [
          {'key': 'hydration', 'current': 1500, 'target': 2000, 'done': false},
          {'key': 'viagem', 'current': 1, 'target': 1, 'done': true},
          {'key': 'exercise', 'current': 1, 'target': 1, 'done': true},
        ],
        'complete': false,
        'minimumMet': true,
        'restDay': false,
        'restDayAvailable': false,
        'xpToday': 60,
        'xpCap': 150,
        'coinsToday': 5,
        'coins': 18,
        'streakDays': 3,
      });
      expect(goal.tasks.map((t) => t.key), [
        DailyTaskKey.hydration,
        DailyTaskKey.exercise,
      ]);
      expect(goal.doneCount, 1);
      expect(goal.tasks.first.progress, .75);
      expect(goal.coins, 18);
      expect(goal.streakDays, 3);
    });

    test('lê a meta de peso com degraus e decimal em texto', () {
      final goal = Goal.tryParse({
        'id': 'g1',
        'type': 'WEIGHT',
        'direction': 'LOSE',
        'status': 'ACTIVE',
        'startValue': '60',
        'targetValue': 50,
        'rewardTarget': '50.00',
        'checkpoints': [
          {'value': 58, 'achievedAt': '2026-11-10T10:00:00.000Z'},
          {'value': 56, 'achievedAt': null},
        ],
      })!;
      expect(goal.kind, GoalKind.weight);
      expect(goal.direction, GoalDirection.lose);
      expect(goal.achieved, isFalse);
      expect(goal.rewardTarget, 50);
      expect(goal.checkpoints.first.achievedAt, isNotNull);
      expect(goal.checkpoints.last.achievedAt, isNull);
      expect(Goal.tryParse({'id': 'x', 'type': 'OUTRA'}), isNull);
    });

    test('rótulos de progresso', () {
      expect(
        taskProgressLabel(
          const DailyTask(key: DailyTaskKey.hydration, current: 1500, target: 2000, done: false),
        ),
        '1.500 de 2.000 ml',
      );
      expect(
        taskProgressLabel(
          const DailyTask(key: DailyTaskKey.medication, current: 1, target: 3, done: false),
        ),
        '1 de 3',
      );
      expect(
        taskProgressLabel(
          const DailyTask(key: DailyTaskKey.exercise, current: 1, target: 1, done: true),
        ),
        'Feito',
      );
    });

    test('o texto de status acompanha o dia', () {
      expect(dailyGoalStatusText(_goal()), contains('Cumpra uma tarefa'));
      expect(dailyGoalStatusText(_goal(minimumMet: true)), contains('Sequência garantida'));
      expect(dailyGoalStatusText(_goal(complete: true)), contains('cumprida'));
      expect(dailyGoalStatusText(_goal(restDay: true)), contains('descanso'));
      expect(dailyGoalStatusText(_goal(tasks: const [])), contains('qualquer hábito'));
    });
  });

  group('DailyGoalCard', () {
    late _FakeGoals repo;

    Future<void> open(WidgetTester tester, DailyGoal goal) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      repo = _FakeGoals();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            dailyGoalProvider.overrideWith((ref) async => goal),
            goalsRepositoryProvider.overrideWithValue(repo),
            gamificationProvider.overrideWith(
              (ref) => throw UnimplementedError('não usado'),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light(useGoogleFonts: false),
            home: const Scaffold(body: SingleChildScrollView(child: DailyGoalCard())),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('mostra as tarefas, as moedas e o XP do dia', (tester) async {
      await open(tester, _goal(coins: 18, xpToday: 60));
      expect(find.text('Meta do dia'), findsOneWidget);
      expect(find.byKey(const ValueKey('task-hydration')), findsOneWidget);
      expect(find.byKey(const ValueKey('task-exercise')), findsOneWidget);
      expect(find.byKey(const ValueKey('task-medication')), findsNothing);
      expect(find.text('500 de 2.000 ml'), findsOneWidget);
      expect(find.text('XP de hoje: 60 de 150'), findsOneWidget);
      expect(find.byKey(const ValueKey('coin-chip')), findsOneWidget);
      expect(find.text('18'), findsOneWidget);
    });

    testWidgets('tarefa feita mostra "Feito"', (tester) async {
      await open(
        tester,
        _goal(
          tasks: const [
            DailyTask(key: DailyTaskKey.exercise, current: 1, target: 1, done: true),
          ],
          minimumMet: true,
          complete: true,
        ),
      );
      expect(find.text('Feito'), findsOneWidget);
      expect(find.textContaining('Meta do dia cumprida'), findsOneWidget);
      expect(find.byKey(const ValueKey('rest-day')), findsNothing);
    });

    testWidgets('descanso só aparece quando está disponível e pede confirmação', (tester) async {
      await open(tester, _goal(restAvailable: true));
      expect(find.byKey(const ValueKey('rest-day')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('rest-day')));
      await tester.pumpAndSettle();
      expect(find.text('Dia de descanso'), findsOneWidget);
      await tester.tap(find.text('Agora não'));
      await tester.pumpAndSettle();
      expect(repo.restCalls, 0);

      await tester.tap(find.byKey(const ValueKey('rest-day')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('rest-confirm')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(repo.restCalls, 1);
    });

    testWidgets('sem descanso disponível não oferece o botão', (tester) async {
      await open(tester, _goal());
      expect(find.byKey(const ValueKey('rest-day')), findsNothing);
    });
  });
}
