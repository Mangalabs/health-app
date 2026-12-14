import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:healthy_app/core/models/app_user.dart';
import 'package:healthy_app/core/models/body_goal.dart';
import 'package:healthy_app/core/models/fasting_plan.dart';
import 'package:healthy_app/core/theme/app_theme.dart';
import 'package:healthy_app/features/auth/auth_controller.dart';
import 'package:healthy_app/features/fasting/fasting_card.dart';
import 'package:healthy_app/features/fasting/fasting_chart_data.dart';
import 'package:healthy_app/features/fasting/fasting_models.dart';
import 'package:healthy_app/features/fasting/fasting_repository.dart';
import 'package:healthy_app/features/fasting/fasting_ring.dart';
import 'package:healthy_app/features/fasting/fasting_screen.dart';
import 'package:healthy_app/features/fasting/fasting_stages.dart';
import 'package:healthy_app/features/goals/goals_repository.dart';
import 'package:healthy_app/features/health/health_models.dart';
import 'package:healthy_app/features/health/health_providers.dart';
import 'package:healthy_app/features/health/health_repository.dart';
import 'package:healthy_app/features/profile/profile_repository.dart';
import 'package:healthy_app/features/reminders/reminder_models.dart';
import 'package:healthy_app/features/reminders/reminder_planner.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Domingo, 13/12/2026, 15:00.
final _now = DateTime(2026, 12, 13, 15, 0);

class _FakeFasting extends FastingRepository {
  _FakeFasting() : super(Dio());

  FastingOverview current = const FastingOverview();
  FastingOverview? afterAction;
  FastingStats currentStats = const FastingStats();
  final dayNotes = <String, List<JournalNote>>{};
  final calls = <String>[];
  final times = <DateTime?>[];

  Future<FastingOverview> _act(String name, [DateTime? at]) async {
    calls.add(name);
    times.add(at);
    return current = afterAction ?? current;
  }

  @override
  Future<FastingOverview> overview() async => current;

  @override
  Future<FastingStats> stats() async => currentStats;

  @override
  Future<FastingOverview> start([DateTime? startedAt, FastingPlan? plan]) =>
      _act('start ${plan?.api}', startedAt);

  @override
  Future<FastingOverview> end([DateTime? endedAt]) => _act('end', endedAt);

  @override
  Future<FastingOverview> add(
    DateTime startedAt,
    DateTime endedAt,
    FastingPlan plan,
  ) => _act('add ${plan.api} ${endedAt.difference(startedAt).inHours}h');

  @override
  Future<FastingOverview> update(
    String id, {
    required DateTime startedAt,
    DateTime? endedAt,
    required FastingPlan plan,
  }) => _act('update $id ${plan.api}');

  @override
  Future<FastingOverview> remove(String id) => _act('remove $id');

  @override
  Future<List<JournalNote>> notes(String day) async => dayNotes[day] ?? [];

  @override
  Future<void> addNote(String day, String text, Mood? mood) async {
    calls.add('note $day $text ${mood?.api}');
    (dayNotes[day] ??= []).add(JournalNote(id: 'n1', text: text, mood: mood));
  }
}

class _FakeHealth extends HealthRepository {
  _FakeHealth() : super(Dio());

  int water = 500;
  List<WeightLog> weights = [];

  @override
  Future<int> hydrationOn(String day) async => water;

  @override
  Future<void> addHydration(int amountMl, {DateTime? at}) async =>
      water += amountMl;

  @override
  Future<List<WeightLog>> weightHistory() async => weights;

  @override
  Future<List<WeightLog>> weightLogsSince(DateTime since) async => weights;
}

class _FakeProfiles extends ProfileRepository {
  _FakeProfiles() : super(Dio());

  Map<String, Object?>? saved;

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
    saved = {
      'plan': fastingPlan,
      'start': fastingStartTime,
      'custom': fastingCustomHours,
      'week': fastingWeekPlan,
    };
    return _profile;
  }
}

const _profile = Profile(
  id: 'p1',
  name: 'Ana',
  trackedModules: {
    TrackedModule.fasting,
    TrackedModule.hydration,
    TrackedModule.weight,
  },
  setupCompleted: true,
  targetWeightKg: 60,
);

class _FakeAuth extends AuthController {
  @override
  AuthState build() => const AuthState.authenticated(
    AppUser(id: 'u1', email: 'a@b.com', profile: _profile),
  );

  @override
  Future<void> updateProfile(Profile profile) async {}
}

Fast _fast({
  String id = 'f1',
  FastingPlan plan = FastingPlan.f16,
  required Duration ago,
  Duration? lasted,
  bool met = false,
  bool over = false,
  int xp = 0,
}) {
  final start = _now.subtract(ago);
  return Fast(
    id: id,
    plan: plan,
    targetHours: plan.hours,
    startedAt: start,
    endedAt: lasted == null ? null : start.add(lasted),
    metTarget: met,
    overLimit: over,
    xp: xp,
  );
}

void main() {
  group('modelos', () {
    test('lê o estado do servidor, com o resultado da ação', () {
      final data = FastingOverview.fromJson({
        'available': true,
        'plan': 'F18_6',
        'todayPlan': 'CUSTOM',
        'customHours': 13,
        'weekPlan': {'7': 'CUSTOM', 'x': 'F12_12'},
        'startTime': '19:00',
        'active': null,
        'history': [
          {
            'id': 'a',
            'plan': 'F18_6',
            'targetHours': 18,
            'startedAt': '2026-12-12T22:00:00.000Z',
            'endedAt': '2026-12-13T16:00:00.000Z',
            'metTarget': true,
            'overLimit': false,
            'xp': 30,
          },
          {'id': 'x', 'plan': 'F99', 'startedAt': '2026-12-12T22:00:00Z'},
        ],
        'streakDays': 2,
        'rules': {'maxHours': 24, 'rewardXp': 30},
        'result': {'xp': 30, 'coins': 5, 'fastId': 'a'},
      });
      expect(data.plan, FastingPlan.f18);
      expect(data.todayPlan, FastingPlan.custom);
      expect(data.weekPlan, {7: FastingPlan.custom});
      expect(data.history, hasLength(1), reason: 'plano desconhecido sai');
      expect(data.find(data.changedId)?.duration(_now).inHours, 18);
      expect(fastResultMessage(data), (
        'Jejum cumprido!',
        '+30 XP e +5 moedas',
      ));
    });

    test('a penalidade é avisada sem tom de cobrança', () {
      final (title, text) = fastResultMessage(
        const FastingOverview(xpChange: -60),
      );
      expect(title, 'Passou de 24 h: -60 XP');
      expect(text, contains('corrigir'));
    });

    test('datas e durações', () {
      expect(
        formatDuration(const Duration(hours: 16, minutes: 5)),
        '16h 05min',
      );
      expect(formatShort(const Duration(minutes: 45)), '45m');
      expect(
        formatShort(const Duration(days: 2, hours: 23, minutes: 59)),
        '2d 23h 59m',
      );
      expect(formatDay(DateTime(2026, 12, 12, 23), now: _now), 'Ontem');
      expect(formatDay(DateTime(2026, 12, 10), now: _now), 'qui, 10/12');
    });

    test('a janela define quantas refeições contam', () {
      final targets = {
        for (final p in FastingPlan.values) p.api: p.mealsTargetWith(13),
      };
      expect(targets['F14_10'], 3);
      expect(targets['F15_9'], 2);
      expect(targets['F18_6'], 2);
      expect(targets['F19_5'], 1);
      expect(targets['CUSTOM'], 3);
      expect(targets['F72'], 3);
      expect(FastingPlan.custom.labelFor(13), '13:11');
    });

    test('gráficos: barras de horas e pesos por dia', () {
      final week = hoursChart(
        {'2026-12-13': 30, '2026-12-12': 15},
        ChartPeriod.week,
        _now,
      );
      expect(week.top, 30);
      expect(week.bars.map((b) => b.value), [
        null,
        null,
        null,
        null,
        null,
        .5,
        1,
      ]);
      final year = hoursChart(
        {'2026-12-13': 12, '2026-12-12': 18, '2026-11-01': 16},
        ChartPeriod.year,
        _now,
      );
      expect(year.bars, hasLength(12));
      expect(year.bars.last.value, 15 / 24);

      WeightLog log(int day, int hour, double kg) => WeightLog(
        id: '$day-$hour',
        weightKg: kg,
        loggedAt: DateTime(2026, 12, day, hour),
      );
      final points = weightPoints(
        [log(13, 9, 70), log(13, 8, 71), log(1, 8, 72), log(10, 8, 71.5)],
        ChartPeriod.week,
        _now,
      );
      expect(points.map((p) => p.kg), [71.5, 70]);
    });
  });

  group('lembretes com jejum', () {
    List<ReminderSpec> plan(FastingSchedule? fasting, {DateTime? now}) =>
        planReminders(
          prefs: ReminderPrefs(enabled: true, kinds: {...ReminderKind.values}),
          modules: const {TrackedModule.meals, TrackedModule.fasting},
          medications: const [],
          petName: 'Mel',
          fasting: fasting,
          now: now ?? _now,
        );

    List<String> times(List<ReminderSpec> specs, ReminderKind kind) => [
      for (final s in specs)
        if (s.kind == kind) s.time,
    ];

    test('refeições ficam dentro da janela', () {
      // 16:8 começando às 20:00: come das 12:00 às 20:00.
      final specs = plan(
        const FastingSchedule(
          plan: FastingPlan.f16,
          startHour: 20,
          startMinute: 0,
        ),
      );
      expect(times(specs, ReminderKind.meals), ['12:30', '19:00']);
      expect(times(specs, ReminderKind.fasting), ['20:00']);
    });

    test('uma refeição só, numa janela que vira o dia', () {
      // OMAD começando às 01:00: a janela é das 00:00 à 01:00.
      final specs = plan(
        const FastingSchedule(
          plan: FastingPlan.omad,
          startHour: 1,
          startMinute: 0,
        ),
      );
      expect(times(specs, ReminderKind.meals), ['00:30']);
    });

    test('com jejum em andamento avisa a hora de comer e as 24 h, uma vez', () {
      final specs = plan(
        FastingSchedule(
          plan: FastingPlan.f16,
          startHour: 20,
          startMinute: 0,
          activeStart: DateTime(2026, 12, 13, 14, 15),
          targetHours: 16,
        ),
      );
      final fasting = specs.where((s) => s.kind == ReminderKind.fasting);
      expect(fasting.map((s) => (s.id, s.time, s.once)), [
        (501, '06:15', true),
        (502, '14:15', true),
      ]);
    });

    test('72 h escolhido não convida a começar nem muda as refeições', () {
      final specs = plan(
        const FastingSchedule(
          plan: FastingPlan.f72,
          startHour: 20,
          startMinute: 0,
        ),
      );
      expect(times(specs, ReminderKind.fasting), isEmpty);
      expect(times(specs, ReminderKind.meals), ['08:00', '12:30', '19:30']);
    });

    test('em 72 h avisa nos marcos, antes de dormir, sem refeições', () {
      // Começou às 23:30: o marco de 24 h cairia às 23:30 do dia seguinte.
      final specs = plan(
        FastingSchedule(
          plan: FastingPlan.f72,
          activePlan: FastingPlan.f72,
          startHour: 20,
          startMinute: 0,
          activeStart: DateTime(2026, 12, 13, 14, 30),
          targetHours: 72,
        ),
      );
      expect(times(specs, ReminderKind.meals), isEmpty);
      final checks = {
        for (final s in specs)
          if (s.kind == ReminderKind.fasting) s.id: s.at,
      };
      expect(checks, {
        503: DateTime(2026, 12, 14, 14, 30),
        // 36 h cairia às 02:30: toca às 22:00 da véspera.
        504: DateTime(2026, 12, 14, 22),
        505: DateTime(2026, 12, 15, 14, 30),
        506: DateTime(2026, 12, 16, 14, 30),
      });
      expect(
        specs.firstWhere((s) => s.id == 504).body,
        contains('durante a noite'),
      );
    });

    test('antes de dormir', () {
      expect(
        beforeSleep(DateTime(2026, 12, 14, 7)),
        DateTime(2026, 12, 13, 22),
      );
      expect(
        beforeSleep(DateTime(2026, 12, 14, 23)),
        DateTime(2026, 12, 14, 22),
      );
      expect(beforeSleep(DateTime(2026, 12, 14, 8)), DateTime(2026, 12, 14, 8));
    });
  });

  group('telas', () {
    late _FakeFasting fasting;
    late _FakeHealth health;
    late _FakeProfiles profiles;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      fasting = _FakeFasting();
      health = _FakeHealth();
      profiles = _FakeProfiles();
    });

    Future<void> pump(WidgetTester tester, Widget home) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            fastingRepositoryProvider.overrideWithValue(fasting),
            healthRepositoryProvider.overrideWithValue(health),
            profileRepositoryProvider.overrideWithValue(profiles),
            authControllerProvider.overrideWith(_FakeAuth.new),
            gamificationProvider.overrideWith(
              (ref) => throw UnimplementedError('não usado'),
            ),
            dailyGoalProvider.overrideWith(
              (ref) => throw UnimplementedError('não usado'),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light(useGoogleFonts: false),
            home: home,
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> open(WidgetTester tester) =>
        pump(tester, FastingScreen(clock: () => _now));

    Future<void> tapKey(WidgetTester tester, String key) async {
      final finder = find.byKey(ValueKey(key));
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    /// Deixa o aviso de resultado sumir.
    Future<void> dismissToast(WidgetTester tester) async {
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
    }

    String textOf(WidgetTester tester, String key) =>
        tester.widget<Text>(find.byKey(ValueKey(key))).data!;

    testWidgets('parado: mostra quando terminaria e começa agora', (
      tester,
    ) async {
      await open(tester);
      expect(
        textOf(tester, 'fasting-preview'),
        'Começando agora, termina amanhã às 07:00',
      );
      expect(textOf(tester, 'fasting-rules'), contains('30 XP e 5 moedas'));
      await tapKey(tester, 'fasting-start');
      expect(fasting.calls, ['start F16_8']);
      await dismissToast(tester);
    });

    testWidgets('em andamento: anel, fases com horário e encerrar', (
      tester,
    ) async {
      final active = _fast(ago: const Duration(hours: 5));
      fasting.current = FastingOverview(active: active);
      await open(tester);
      expect(textOf(tester, 'fasting-elapsed'), '5h 0m');
      expect(textOf(tester, 'fasting-remaining'), '11h 0m');

      await tapKey(tester, 'stage-12');
      expect(textOf(tester, 'stage-when'), '12 h · Hoje às 22:00');
      Navigator.of(tester.element(find.byKey(const ValueKey('stage-when'))))
          .pop();
      await tester.pumpAndSettle();

      // "Não" mantém o jejum.
      await tapKey(tester, 'fasting-end');
      await tapKey(tester, 'confirm-no');
      expect(fasting.calls, isEmpty);

      final done = _fast(
        ago: const Duration(hours: 17),
        lasted: const Duration(hours: 17),
        met: true,
        xp: 30,
      );
      fasting.afterAction = FastingOverview(
        history: [done],
        xpChange: 30,
        coinsChange: 5,
        changedId: done.id,
      );
      await tapKey(tester, 'fasting-end');
      await tapKey(tester, 'confirm-yes');
      expect(fasting.calls, ['end']);
      expect(find.byKey(const ValueKey('summary-trophy')), findsOneWidget);
      expect(textOf(tester, 'summary-duration'), '17h 0m');
      expect(textOf(tester, 'summary-title'), 'Jejum cumprido!');
      await tapKey(tester, 'summary-keep');
      expect(find.byKey(const ValueKey('summary-title')), findsNothing);
    });

    testWidgets('jejum curto não ganha troféu', (tester) async {
      fasting.current = FastingOverview(
        active: _fast(ago: const Duration(minutes: 1)),
      );
      final short = _fast(
        ago: const Duration(minutes: 1),
        lasted: const Duration(minutes: 1),
      );
      fasting.afterAction = FastingOverview(
        history: [short],
        changedId: short.id,
      );
      await open(tester);
      await tapKey(tester, 'fasting-end');
      await tapKey(tester, 'confirm-yes');
      expect(find.byKey(const ValueKey('summary-trophy')), findsNothing);
      expect(textOf(tester, 'summary-title'), 'Jejum registrado');
    });

    testWidgets('depois de 24 h avisa que está perdendo XP', (tester) async {
      fasting.current = FastingOverview(
        active: _fast(ago: const Duration(hours: 27)),
      );
      await open(tester);
      expect(textOf(tester, 'fasting-over'), contains('cada hora a mais'));
    });

    testWidgets('72 h pede confirmação e avisa que não rende', (tester) async {
      fasting.current = const FastingOverview(plan: FastingPlan.f72);
      await open(tester);
      expect(textOf(tester, 'fasting-rules'), contains('não rende XP'));
      await tapKey(tester, 'fasting-start');
      expect(find.textContaining('acompanhamento médico'), findsOneWidget);
      await tapKey(tester, 'confirm-no');
      expect(fasting.calls, isEmpty);
      await tapKey(tester, 'fasting-start');
      await tapKey(tester, 'confirm-yes');
      expect(fasting.calls, ['start F72']);
      await dismissToast(tester);
    });

    testWidgets('72 h fica bloqueado até o fim do intervalo', (tester) async {
      fasting.current = FastingOverview(
        plan: FastingPlan.f72,
        extendedAvailableFrom: _now.add(const Duration(days: 10)),
      );
      await open(tester);
      expect(textOf(tester, 'fasting-preview'), contains('qua, 23/12'));
      await tapKey(tester, 'fasting-start');
      expect(find.textContaining('acompanhamento médico'), findsNothing);
      expect(fasting.calls, isEmpty);
    });

    testWidgets('em 72 h pergunta como a pessoa está, uma vez por marco', (
      tester,
    ) async {
      fasting.current = FastingOverview(
        active: _fast(plan: FastingPlan.f72, ago: const Duration(hours: 25)),
      );
      await open(tester);
      expect(find.byKey(const ValueKey('fasting-symptoms')), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('24 horas de jejum'), findsOneWidget);
      await tapKey(tester, 'confirm-no');
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.text('24 horas de jejum'), findsNothing);
      expect(fasting.calls, isEmpty);
    });

    testWidgets('escolhe personalizado e plano por dia', (tester) async {
      await open(tester);
      await tapKey(tester, 'fasting-plan-button');
      await tapKey(tester, 'fasting-plan-custom');
      await tapKey(tester, 'custom-minus');
      expect(textOf(tester, 'custom-hours'), contains('15 h sem comer'));
      await tapKey(tester, 'week-6');
      await tester.tap(find.text('12:12').last);
      await tester.pumpAndSettle();
      await tapKey(tester, 'fasting-plan-save');
      expect(profiles.saved, {
        'plan': FastingPlan.custom,
        'start': '20:00',
        'custom': 15,
        'week': {6: FastingPlan.f12},
      });
    });

    testWidgets('diário: jejuns, água e notas do dia', (tester) async {
      fasting.current = FastingOverview(
        history: [
          _fast(
            ago: const Duration(hours: 20),
            lasted: const Duration(hours: 17),
            met: true,
            xp: 30,
          ),
        ],
      );
      await open(tester);
      await tapKey(tester, 'fasting-tab-diary');
      expect(textOf(tester, 'diary-day'), 'Hoje');
      expect(textOf(tester, 'diary-fast-total'), 'Total do dia: 17h 0m');
      expect(textOf(tester, 'diary-water'), '500 ml / 2000 ml');
      await tapKey(tester, 'diary-water-250');
      expect(textOf(tester, 'diary-water'), '750 ml / 2000 ml');
      await dismissToast(tester);

      await tapKey(tester, 'diary-add-note');
      await tapKey(tester, 'mood-good');
      await tester.enterText(
        find.byKey(const ValueKey('note-text')),
        'Dia leve',
      );
      await tapKey(tester, 'note-save');
      expect(fasting.calls, ['note 2026-12-13 Dia leve GOOD']);
      expect(find.text('Dia leve'), findsOneWidget);

      // Em outro dia não dá para marcar água, e o jejum de hoje não aparece.
      await tapKey(tester, 'week-day-9');
      expect(textOf(tester, 'diary-day'), 'qua, 09/12');
      expect(textOf(tester, 'diary-fast-total'), 'Total do dia: 0m');
      expect(find.byKey(const ValueKey('diary-water-250')), findsNothing);
    });

    testWidgets('diário: calendário escolhe o dia', (tester) async {
      await open(tester);
      await tapKey(tester, 'fasting-tab-diary');
      await tapKey(tester, 'diary-calendar');
      await tapKey(tester, 'calendar-2');
      expect(textOf(tester, 'diary-day'), 'qua, 02/12');
    });

    testWidgets('painel: totais e gráfico de peso com meta', (tester) async {
      fasting.currentStats = const FastingStats(
        totalFasts: 3,
        totalHours: 50,
        longestHours: 18.5,
        daysFasted: 3,
        hoursByDay: {'2026-12-13': 16},
      );
      health.weights = [WeightLog(id: 'w', weightKg: 68.5, loggedAt: _now)];
      await open(tester);
      await tapKey(tester, 'fasting-tab-panel');
      expect(textOf(tester, 'stat-total'), '3');
      expect(textOf(tester, 'stat-longest'), '18h 30m');
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('panel-weight-now')),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.byKey(const ValueKey('panel-weight-chart')), findsOneWidget);
      expect(
        textOf(tester, 'panel-weight-now'),
        'Atual: 68,5 kg · Meta: 60,0 kg',
      );
    });

    testWidgets('card do Início mostra a fase atual', (tester) async {
      fasting.current = FastingOverview(
        active: _fast(ago: const Duration(hours: 13)),
      );
      await pump(tester, Scaffold(body: FastingCard(clock: () => _now)));
      expect(
        textOf(tester, 'fasting-card-status'),
        '13h 0m · Queima de gordura',
      );
      expect(find.byKey(const ValueKey('fasting-open')), findsOneWidget);
    });

    testWidgets('no anel de 72 h os ícones das fases não se sobrepõem', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: FastingRing(
              targetHours: 72,
              elapsed: null,
              child: SizedBox(),
            ),
          ),
        ),
      );
      final centers = [
        for (final stage in fastingStages)
          tester.getCenter(find.byKey(ValueKey('stage-${stage.hour}'))),
      ];
      for (var i = 1; i < centers.length; i++) {
        expect((centers[i] - centers[i - 1]).distance, greaterThan(34));
      }
    });
  });
}
