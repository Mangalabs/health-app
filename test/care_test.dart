import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:healthy_app/core/models/app_user.dart';
import 'package:healthy_app/core/models/body_goal.dart';
import 'package:healthy_app/core/models/fasting_plan.dart';
import 'package:healthy_app/core/theme/app_theme.dart';
import 'package:healthy_app/core/utils/day_utils.dart';
import 'package:healthy_app/features/auth/auth_controller.dart';
import 'package:healthy_app/features/health/health_models.dart';
import 'package:healthy_app/features/health/health_repository.dart';
import 'package:healthy_app/features/reminders/care_alarms.dart';
import 'package:healthy_app/features/reminders/care_plan.dart';
import 'package:healthy_app/features/reminders/medication_alarms.dart';
import 'package:healthy_app/features/reminders/reminder_controller.dart';
import 'package:healthy_app/features/reminders/reminder_models.dart';
import 'package:healthy_app/features/reminders/reminder_scheduler.dart';
import 'package:healthy_app/features/reminders/reminders_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _modules = {
  TrackedModule.hydration,
  TrackedModule.meals,
  TrackedModule.exercise,
  TrackedModule.weight,
  TrackedModule.fasting,
};

/// Segunda-feira, 14 de dezembro de 2026, 7 h.
final _now = DateTime(2026, 12, 14, 7);

CarePlan _plan({
  Set<ReminderKind>? kinds,
  int? cup = 300,
  ReminderTimes times = const ReminderTimes(),
  CareDone done = const CareDone(),
  FastingSchedule? fasting,
  DateTime? now,
  bool weighing = true,
}) => planCare(
  owner: 'u1',
  prefs: ReminderPrefs(
    enabled: true,
    kinds: kinds ?? ReminderKind.values.toSet(),
    cupMl: cup,
    times: times,
  ),
  modules: _modules,
  petName: 'Mel',
  now: now ?? _now,
  done: done,
  waterGoal: 2000,
  fasting: fasting,
  weighing: weighing,
);

List<CareNotice> _today(CarePlan plan, String group, [DateTime? day]) => [
  for (final n in plan.notices)
    if (n.group == group && dayKey(n.at) == dayKey(day ?? _now)) n,
];

List<String> _labels(CareNotice notice) => [
  for (final b in notice.buttons) b.label,
];

String _time(DateTime at) =>
    '${at.hour.toString().padLeft(2, '0')}:'
    '${at.minute.toString().padLeft(2, '0')}';

void main() {
  group('plano dos avisos com botões', () {
    test('desligado não agenda nada', () {
      final plan = planCare(
        owner: 'u1',
        prefs: ReminderPrefs.off,
        modules: _modules,
        petName: 'Mel',
        now: _now,
      );
      expect(plan.notices, isEmpty);
    });

    test('água sem copo escolhido não sugere quantidade', () {
      final first = _today(_plan(cup: null), 'water').first;
      expect(_labels(first), ['Digitar quanto', 'Mais tarde']);
      expect(first.buttons.first.action, 'waterInput');
      expect(first.buttons.any((b) => b.action == 'water'), isFalse);
    });

    test('água com o copo da pessoa registra com um toque', () {
      final water = _today(_plan(cup: 350), 'water');
      expect(water.map((n) => _time(n.at)), ['10:00', '14:30', '18:30']);
      expect(_labels(water.first), [
        'Bebi 350 ml',
        'Outro valor',
        'Mais tarde',
      ]);
      expect(water.first.buttons.first.value, '350');
    });

    test('meta de água batida: hoje não toca mais, amanhã sim', () {
      final plan = _plan(done: const CareDone(waterMl: 2000));
      expect(_today(plan, 'water'), isEmpty);
      expect(
        _today(plan, 'water', DateTime(2026, 12, 15)),
        hasLength(3),
      );
    });

    test('refeição já registrada não é lembrada hoje', () {
      final plan = _plan(done: const CareDone(meals: {MealType.breakfast}));
      expect(_today(plan, 'meal').map((n) => _time(n.at)), ['12:30', '19:30']);
      final lunch = _today(plan, 'meal').first;
      expect(_labels(lunch), ['Comi', 'Mais tarde', 'Pular']);
      expect(lunch.buttons.first.value, 'LUNCH');
    });

    test('treino: lembrete, última chamada e dias sem treinar', () {
      final plan = _plan(done: CareDone(lastWorkout: DateTime(2026, 12, 11)));
      final today = _today(plan, 'exercise');
      expect(today.map((n) => _time(n.at)), ['19:00', '21:30']);
      expect(_labels(today.first), [
        'Já treinei',
        'Mais tarde',
        'Hoje é descanso',
      ]);
      expect(today.first.gapText, contains('{gap} dias'));
      expect(plan.toJson()['lastWorkout'], '2026-12-11');
    });

    test('treino ou descanso registrado encerra o dia', () {
      final plan = _plan(done: const CareDone(exerciseLogged: true));
      expect(_today(plan, 'exercise'), isEmpty);
      expect(
        _today(plan, 'exercise', DateTime(2026, 12, 15)),
        hasLength(2),
      );
    });

    test('peso: uma vez por semana, no dia do último registro', () {
      expect(
        nextWeighDay(DateTime(2026, 12, 10, 8), DateTime(2026, 12, 14)),
        DateTime(2026, 12, 17),
      );
      expect(
        nextWeighDay(DateTime(2026, 11, 1), DateTime(2026, 12, 14)),
        DateTime(2026, 12, 20),
      );
      // Sem registro, segunda-feira.
      expect(
        nextWeighDay(null, DateTime(2026, 12, 16)),
        DateTime(2026, 12, 21),
      );
      final weigh = [
        for (final n in _plan().notices)
          if (n.group == 'weight') dayKey(n.at),
      ];
      expect(weigh, [
        '2026-12-14',
        '2026-12-21',
        '2026-12-28',
        '2027-01-04',
        '2027-01-11',
      ]);
      expect(
        _labels(_today(_plan(), 'weight').single),
        ['Registrar', 'Amanhã'],
      );
      expect(_today(_plan(weighing: false), 'weight'), isEmpty);
    });

    test('entre 22 h e 8 h nenhum aviso comum é agendado', () {
      final plan = _plan(
        times: const ReminderTimes(
          water: ['07:00', '23:00', '12:00'],
          pet: '22:00',
        ),
      );
      expect(plan.notices.where((n) => !n.alert && inQuietHours(n.at)), isEmpty);
      expect(_today(plan, 'water').map((n) => _time(n.at)), ['12:00']);
      expect(_today(plan, 'pet'), isEmpty);
    });

    test('antes do jejum: começar no horário, com os avisos seguintes', () {
      final plan = _plan(
        fasting: const FastingSchedule(
          plan: FastingPlan.f16,
          startHour: 20,
          startMinute: 0,
        ),
      );
      final start = _today(plan, 'fastStart').single;
      expect(_labels(start), ['Começar', 'Mais tarde', 'Hoje não']);
      expect(start.after.map((a) => a['group']), ['fastGoal', 'fastLimit']);
      expect(start.after.first['afterMinutes'], 16 * 60);
      expect(plan.fasting, isNull);
    });

    test('jejum em andamento: cronômetro, meta e 24 h', () {
      final start = DateTime(2026, 12, 13, 20);
      final plan = _plan(
        fasting: FastingSchedule(
          plan: FastingPlan.f16,
          startHour: 20,
          startMinute: 0,
          activeStart: start,
          targetHours: 16,
          activePlan: FastingPlan.f16,
        ),
      );
      expect(plan.fasting!.start, start);
      expect(plan.fasting!.text, 'Meta: 16 h · a partir das 12:00');
      expect(_today(plan, 'fastStart'), isEmpty);

      final goal = _today(plan, 'fastGoal').single;
      expect(_time(goal.at), '12:00');
      expect(goal.alert, isTrue);
      expect(_labels(goal), ['Encerrar', 'Em 30 min']);
      // A identidade é a mesma que o aparelho usa ao começar pelo aviso.
      expect(goal.key, 'fastGoal|2026-12-13T20:00|16');
      expect(
        _today(plan, 'fastLimit').single.title,
        'Seu jejum chegou a 24 horas',
      );
    });

    test('jejum longo pergunta como a pessoa está e não lembra refeição', () {
      final plan = _plan(
        fasting: FastingSchedule(
          plan: FastingPlan.f72,
          startHour: 20,
          startMinute: 0,
          activeStart: DateTime(2026, 12, 13, 12),
          activePlan: FastingPlan.f72,
        ),
      );
      expect(plan.notices.any((n) => n.group == 'meal'), isFalse);
      final checks = [
        for (final n in plan.notices)
          if (n.group == 'fastCheck') n,
      ];
      expect(checks, hasLength(4));
      expect(_labels(checks.first), ['Estou bem', 'Não estou bem']);
      expect(_labels(checks.last), ['Encerrar', 'Não estou bem']);
    });

    test('o pet não tem botões e vem por último no mesmo minuto', () {
      final plan = _plan(times: const ReminderTimes(pet: '19:00'));
      final at19 = [
        for (final n in _today(plan, 'exercise') + _today(plan, 'pet'))
          if (_time(n.at) == '19:00') n.group,
      ];
      expect(at19, ['exercise', 'pet']);
      expect(
        plan.notices.indexWhere((n) => n.group == 'pet') >
            plan.notices.indexWhere(
              (n) => n.group == 'exercise' && _time(n.at) == '19:00',
            ),
        isTrue,
      );
      expect(_today(plan, 'pet').single.buttons, isEmpty);
    });

    test('nenhum texto cobra, culpa ou fala em tristeza', () {
      final plan = _plan(done: CareDone(lastWorkout: DateTime(2026, 12, 1)));
      final text = [
        for (final n in plan.notices) '${n.title} ${n.text} ${n.gapText ?? ''}',
      ].join(' ').toLowerCase();
      for (final word in [
        'esqueceu',
        'falhou',
        'perdeu',
        'triste',
        'decepcion',
        'você não',
        'engordar',
        'dieta',
        'calorias',
      ]) {
        expect(text, isNot(contains(word)), reason: word);
      }
    });

    test('os horários escolhidos vão e voltam do armazenamento', () {
      const times = ReminderTimes(water: ['09:00'], exercise: '18:15');
      final read = ReminderTimes.fromJson(times.toJson());
      expect(read.water, ['09:00']);
      expect(read.exercise, '18:15');
      expect(read.meals, const ReminderTimes().meals);
      expect(
        ReminderTimes.fromJson(const {'water': <String>[]}).water,
        const ReminderTimes().water,
      );
    });
  });

  group('respostas e agenda', () {
    late _Care care;
    late _Health health;
    late _Scheduler scheduler;

    setUp(() {
      SharedPreferences.setMockInitialValues({'reminders.enabled': true});
      care = _Care();
      health = _Health();
      scheduler = _Scheduler();
    });

    ProviderContainer container() {
      final container = ProviderContainer(
        overrides: [
          reminderSchedulerProvider.overrideWithValue(scheduler),
          medicationAlarmsProvider.overrideWithValue(const NoMedicationAlarms()),
          careAlarmsProvider.overrideWithValue(care),
          healthRepositoryProvider.overrideWithValue(health),
          authControllerProvider.overrideWith(_Auth.new),
        ],
      );
      addTearDown(container.dispose);
      return container;
    }

    test('manda ao servidor, na hora certa, o que foi tocado no aviso', () async {
      care.queued = [
        _reply('a', 'water', '300'),
        _reply('b', 'meal', 'LUNCH'),
        _reply('c', 'exercise', 'false'),
        _reply('d', 'water', '200', owner: 'outra'),
      ];
      final c = container();
      await c.read(reminderControllerProvider.notifier).sendReplies();
      expect(health.sent, [
        'água 300 2026-12-14T12:00:00.000Z',
        'refeição LUNCH 2026-12-14T12:00:00.000Z',
        'treino false 2026-12-14T12:00:00.000Z',
      ]);
      // A resposta de outra conta espera por ela.
      expect(care.queued.map((r) => r.id), ['d']);
    });

    test('sem rede o registro fica guardado no aparelho', () async {
      care.queued = [_reply('a', 'water', '300')];
      health.offline = true;
      final ctl = container().read(reminderControllerProvider.notifier);
      await ctl.sendReplies();
      expect(care.queued, hasLength(1));
      health.offline = false;
      await ctl.sendReplies();
      expect(care.queued, isEmpty);
    });

    test('com botões, os lembretes comuns ficam vazios', () async {
      health.water = 450;
      final ctl = container().read(reminderControllerProvider.notifier);
      await ctl.resync();
      expect(scheduler.applied.single, isEmpty);
      final plan = care.plans.single;
      expect(plan.owner, 'u1');
      expect(plan.waterByDay.values.single, 450);
      expect(plan.notices.any((n) => n.group == 'water'), isTrue);
    });

    test('sem rede mantém a agenda que já existia', () async {
      health.offline = true;
      final ctl = container().read(reminderControllerProvider.notifier);
      await ctl.resync();
      expect(care.plans, isEmpty);
      expect(scheduler.applied, isEmpty);
    });

    test('copo e horários ficam guardados e refazem a agenda', () async {
      var ctl = container().read(reminderControllerProvider.notifier);
      await ctl.setCup(250);
      await ctl.setTimes(const ReminderTimes(water: ['11:00']));
      expect(care.plans.last.notices.firstWhere((n) => n.group == 'water')
          .buttons.first.label, 'Bebi 250 ml');

      // "reinicia o app"
      final c = container();
      ctl = c.read(reminderControllerProvider.notifier);
      await ctl.resync();
      final prefs = c.read(reminderControllerProvider).prefs;
      expect(prefs.cupMl, 250);
      expect(prefs.times.water, ['11:00']);
    });

    test('desligar para os avisos', () async {
      final ctl = container().read(reminderControllerProvider.notifier);
      await ctl.disable();
      expect(care.clears, 1);
    });

    testWidgets('o Perfil pede o copo sem nada marcado', (tester) async {
      tester.view.physicalSize = const Size(412, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final c = container();
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: c,
          child: MaterialApp(
            theme: AppTheme.light(useGoogleFonts: false),
            home: Scaffold(
              body: SingleChildScrollView(
                child: RemindersCard(profile: _user.profile),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Escolha o seu copo para registrar com um toque'),
        findsOneWidget,
      );
      for (final ml in [200, 250, 300, 500]) {
        final chip = tester.widget<ChoiceChip>(find.byKey(ValueKey('cup-$ml')));
        expect(chip.selected, isFalse);
      }

      await tester.tap(find.byKey(const ValueKey('cup-300')));
      await tester.pumpAndSettle();
      expect(c.read(reminderControllerProvider).prefs.cupMl, 300);
      expect(find.text('Meu copo'), findsOneWidget);

      // Tirar um horário da água.
      expect(find.byKey(const ValueKey('water-time-2')), findsOneWidget);
      tester
          .widget<InputChip>(find.byKey(const ValueKey('water-time-0')))
          .onDeleted!();
      await tester.pumpAndSettle();
      expect(c.read(reminderControllerProvider).prefs.times.water, [
        '14:30',
        '18:30',
      ]);
    });
  });
}

final _user = AppUser(
  id: 'u1',
  email: 'a@b.com',
  profile: const Profile(
    id: 'p1',
    name: 'Ana',
    petName: 'Mel',
    trackedModules: {
      TrackedModule.hydration,
      TrackedModule.meals,
      TrackedModule.exercise,
    },
    setupCompleted: true,
  ),
);

CareReply _reply(
  String id,
  String type,
  String value, {
  String owner = 'u1',
}) => CareReply(
  id: id,
  type: type,
  value: value,
  at: DateTime.utc(2026, 12, 14, 12),
  owner: owner,
);

class _Auth extends AuthController {
  @override
  AuthState build() => AuthState.authenticated(_user);
}

class _Care implements CareAlarms {
  final plans = <CarePlan>[];
  int clears = 0;
  var queued = <CareReply>[];

  @override
  bool get supported => true;
  @override
  Future<void> sync(CarePlan plan) async => plans.add(plan);
  @override
  Future<void> clear() async => clears++;
  @override
  Future<List<CareReply>> replies() async => queued;
  @override
  Future<void> acknowledge(List<String> ids) async => queued = [
    for (final r in queued)
      if (!ids.contains(r.id)) r,
  ];
  @override
  Future<String?> takeOpened() async => null;
  @override
  void listen({VoidCallback? onReplies, VoidCallback? onOpened}) {}
}

class _Health extends HealthRepository {
  _Health() : super(Dio());
  final sent = <String>[];
  bool offline = false;
  int water = 0;

  void _check() {
    if (offline) {
      throw DioException(
        requestOptions: RequestOptions(path: '/'),
        type: DioExceptionType.connectionError,
      );
    }
  }

  @override
  Future<void> addHydration(int amountMl, {DateTime? at}) async {
    _check();
    sent.add('água $amountMl ${at!.toIso8601String()}');
  }

  @override
  Future<void> logMeal(MealType type, {DateTime? at}) async {
    _check();
    sent.add('refeição ${type.api} ${at!.toIso8601String()}');
  }

  @override
  Future<void> logExercise({
    required bool didExercise,
    int? minutes,
    DateTime? at,
  }) async {
    _check();
    sent.add('treino $didExercise ${at!.toIso8601String()}');
  }

  @override
  Future<int> hydrationToday() async {
    _check();
    return water;
  }

  @override
  Future<List<MealLog>> mealsToday() async => const [];
  @override
  Future<ExerciseLog?> exerciseToday() async => null;
  @override
  Future<DateTime?> lastWorkout() async => null;
  @override
  Future<List<WeightLog>> weightHistory() async => const [];
  @override
  Future<List<Medication>> medications() async => const [];
}

class _Scheduler implements ReminderScheduler {
  final applied = <List<Object>>[];

  @override
  Future<bool> requestPermission() async => true;
  @override
  Future<bool> notificationsAllowed() async => true;
  @override
  Future<bool> canScheduleExact() async => true;
  @override
  Future<void> requestExact() async {}
  @override
  Future<void> replaceAll(List<ReminderSpec> specs) async => applied.add(specs);
  @override
  Future<void> cancelAll() async {}
  @override
  Future<void> showTest(String title, String body) async {}
}
