import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:healthy_app/core/models/app_user.dart';
import 'package:healthy_app/core/models/body_goal.dart';
import 'package:healthy_app/core/theme/app_theme.dart';
import 'package:healthy_app/features/auth/auth_controller.dart';
import 'package:healthy_app/features/health/health_models.dart';
import 'package:healthy_app/features/health/health_repository.dart';
import 'package:healthy_app/features/reminders/care_alarms.dart';
import 'package:healthy_app/features/reminders/medication_alarms.dart';
import 'package:healthy_app/features/reminders/medication_plan.dart';
import 'package:healthy_app/features/reminders/reminder_controller.dart';
import 'package:healthy_app/features/reminders/reminder_models.dart';
import 'package:healthy_app/features/reminders/reminder_notices.dart';
import 'package:healthy_app/features/reminders/reminder_planner.dart';
import 'package:healthy_app/features/reminders/reminder_scheduler.dart';
import 'package:healthy_app/features/reminders/reminder_sync.dart';
import 'package:healthy_app/features/reminders/reminders_card.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

const _allModules = {
  TrackedModule.medication,
  TrackedModule.hydration,
  TrackedModule.exercise,
  TrackedModule.weight,
  TrackedModule.meals,
};

ReminderPrefs _prefs({Set<ReminderKind>? kinds, bool enabled = true}) =>
    ReminderPrefs(enabled: enabled, kinds: kinds ?? {...ReminderKind.values});

const _med = Medication(
  id: 'm1',
  name: 'Vitamina D',
  dosage: '1 cápsula',
  stockCount: 10,
  timeOfDay: '08:30',
);

class _FakeScheduler implements ReminderScheduler {
  bool grant = true;
  bool exact = true;

  /// O que o aparelho passa a responder depois de a pessoa mexer no ajuste.
  bool grantExactOnRequest = true;
  int exactRequests = 0;
  final applied = <List<ReminderSpec>>[];
  int cancels = 0;
  final tests = <String>[];

  @override
  Future<bool> requestPermission() async => grant;

  @override
  Future<bool> notificationsAllowed() async => grant;

  @override
  Future<bool> canScheduleExact() async => exact;

  @override
  Future<void> requestExact() async {
    exactRequests++;
    exact = grantExactOnRequest;
  }

  @override
  Future<void> replaceAll(List<ReminderSpec> specs) async => applied.add(specs);

  @override
  Future<void> cancelAll() async => cancels++;

  @override
  Future<void> showTest(String title, String body) async => tests.add(title);
}

class _FakeAlarms implements MedicationAlarms {
  @override
  bool supported = true;
  final plans = <MedicationPlan>[];
  int clears = 0;
  var queued = <DoseReply>[];

  @override
  Future<void> sync(MedicationPlan plan) async => plans.add(plan);
  @override
  Future<void> clear() async => clears++;
  @override
  Future<void> act(String medicationId, String slot, DoseAction action) async {}
  @override
  Future<void> answered(String medicationId, String slot) async {}
  @override
  Future<List<DoseReply>> replies() async => queued;
  @override
  Future<void> acknowledge(List<String> ids) async =>
      queued = [for (final r in queued) if (!ids.contains(r.id)) r];
  @override
  Future<OpenedReminder?> takeOpened() async => null;
  @override
  void listen({VoidCallback? onReplies, VoidCallback? onOpened}) {}
}

DoseReply _reply(String id, {String owner = 'u1'}) => DoseReply(
  id: id,
  medicationId: 'm1',
  slot: '2026-12-14T08:30',
  status: MedicationStatus.taken,
  at: DateTime.utc(2026, 12, 14, 11, 31),
  owner: owner,
);

class _FakeHealth extends HealthRepository {
  _FakeHealth() : super(Dio());
  List<Medication> meds = const [_med];
  bool fail = false;
  int calls = 0;
  bool offline = false;
  final sent = <String>[];

  @override
  Future<List<MedicationLog>> medicationLogsToday() async => const [];

  @override
  Future<void> logMedication(
    String id,
    MedicationStatus status, {
    String? scheduledFor,
    DateTime? at,
  }) async {
    if (offline) {
      throw DioException(
        requestOptions: RequestOptions(path: '/medications'),
        type: DioExceptionType.connectionError,
      );
    }
    sent.add('$id $scheduledFor ${status.api}');
  }

  @override
  Future<List<Medication>> medications() async {
    calls++;
    if (fail) throw Exception('sem rede');
    return meds;
  }
}

class _FakeAuth extends AuthController {
  _FakeAuth(this.initial);
  AppUser? initial;

  @override
  AuthState build() => initial == null
      ? const AuthState.unauthenticated()
      : AuthState.authenticated(initial!);

  void set(AppUser? user) => state = user == null
      ? const AuthState.unauthenticated()
      : AuthState.authenticated(user);

  void expire() => state = const AuthState.sessionExpired();
}

AppUser _user({
  Set<TrackedModule> modules = _allModules,
  String petName = 'Mel',
  String id = 'u1',
}) => AppUser(
  id: id,
  email: 'a@b.com',
  profile: Profile(
    id: 'p1',
    name: 'Ana',
    petName: petName,
    trackedModules: modules,
    setupCompleted: true,
  ),
);

void main() {
  group('planejador', () {
    test('desligado não agenda nada', () {
      expect(
        planReminders(
          prefs: _prefs(enabled: false),
          modules: _allModules,
          medications: const [_med],
          petName: 'Mel',
        ),
        isEmpty,
      );
    });

    test('com tudo ligado agenda por horário, com ids únicos', () {
      final specs = planReminders(
        prefs: _prefs(),
        modules: _allModules,
        medications: const [_med],
        petName: 'Mel',
      );
      expect(specs.map((s) => s.time), [
        '08:00',
        '08:30',
        '10:00',
        '12:30',
        '14:30',
        '18:00',
        '18:30',
        '19:30',
        '20:30',
      ]);
      expect(specs.map((s) => s.id).toSet(), hasLength(specs.length));
      final remedio = specs.firstWhere((s) => s.kind == ReminderKind.medication);
      expect(remedio.body, 'Vitamina D · 1 cápsula');
    });

    test('só vale para os módulos ativos; o pet vale sempre', () {
      final specs = planReminders(
        prefs: _prefs(),
        modules: const {TrackedModule.hydration},
        medications: const [_med],
        petName: 'Mel',
      );
      expect(
        specs.map((s) => s.kind).toSet(),
        {ReminderKind.water, ReminderKind.pet},
      );
    });

    test('respeita os tipos escolhidos', () {
      final specs = planReminders(
        prefs: _prefs(kinds: {ReminderKind.meals}),
        modules: _allModules,
        medications: const [_med],
        petName: 'Mel',
      );
      expect(specs.map((s) => s.kind).toSet(), {ReminderKind.meals});
      expect(specs, hasLength(3));
    });

    test('remédio com horário inválido é ignorado e o resto segue', () {
      final specs = planReminders(
        prefs: _prefs(kinds: {ReminderKind.medication}),
        modules: _allModules,
        medications: const [
          Medication(id: 'a', name: 'A', dosage: '', stockCount: 1, timeOfDay: '25:00'),
          Medication(id: 'b', name: 'B', dosage: '', stockCount: 1, timeOfDay: 'manhã'),
          Medication(id: 'c', name: 'C', dosage: '', stockCount: 1, timeOfDay: '21:05'),
        ],
        petName: '',
      );
      expect(specs, hasLength(1));
      expect(specs.single.time, '21:05');
      expect(specs.single.body, 'C', reason: 'sem dose, só o nome');
    });

    test('sem nome de pet usa "seu pet"', () {
      final specs = planReminders(
        prefs: _prefs(kinds: {ReminderKind.pet}),
        modules: const {},
        medications: const [],
        petName: '  ',
      );
      expect(specs.single.title, 'Um oizinho de seu pet');
    });

    test('nenhum texto fala de peso, dieta ou calorias', () {
      final specs = planReminders(
        prefs: _prefs(),
        modules: _allModules,
        medications: const [_med],
        petName: 'Mel',
      );
      final text = specs.map((s) => '${s.title} ${s.body}').join(' ').toLowerCase();
      for (final word in ['peso', 'dieta', 'caloria', 'emagre', 'gordura', 'meta']) {
        expect(text, isNot(contains(word)), reason: word);
      }
    });

    test('lê horários HH:MM', () {
      expect(parseTimeOfDay('08:30'), (8, 30));
      expect(parseTimeOfDay('8:05'), (8, 5));
      expect(parseTimeOfDay('23:59'), (23, 59));
      expect(parseTimeOfDay('24:00'), isNull);
      expect(parseTimeOfDay('12:60'), isNull);
      expect(parseTimeOfDay(''), isNull);
    });
  });

  group('próximo disparo', () {
    setUpAll(() {
      tzdata.initializeTimeZones();
      tz.setLocalLocation(tz.getLocation('America/Sao_Paulo'));
    });

    tz.TZDateTime at(int h, int m) => tz.TZDateTime(tz.local, 2026, 11, 16, h, m);

    test('mais tarde hoje', () {
      final next = LocalNotificationsScheduler.nextOccurrence(at(14, 0), 18, 30);
      expect(next, at(18, 30));
    });

    test('já passou: amanhã', () {
      final next = LocalNotificationsScheduler.nextOccurrence(at(14, 0), 10, 0);
      expect(next, tz.TZDateTime(tz.local, 2026, 11, 17, 10, 0));
    });

    test('exatamente agora: amanhã', () {
      final next = LocalNotificationsScheduler.nextOccurrence(at(10, 0), 10, 0);
      expect(next.day, 17);
    });

    test('virada de mês', () {
      final next = LocalNotificationsScheduler.nextOccurrence(
        tz.TZDateTime(tz.local, 2026, 11, 30, 22, 0),
        8,
        0,
      );
      expect(next, tz.TZDateTime(tz.local, 2026, 12, 1, 8, 0));
    });
  });

  group('controlador', () {
    late _FakeScheduler scheduler;
    late _FakeHealth health;
    late _FakeAuth auth;
    late _FakeAlarms alarms;

    ProviderContainer makeContainer({AppUser? user}) {
      auth = _FakeAuth(user ?? _user());
      final container = ProviderContainer(
        overrides: [
          reminderSchedulerProvider.overrideWithValue(scheduler),
          medicationAlarmsProvider.overrideWithValue(alarms),
          careAlarmsProvider.overrideWithValue(const NoCareAlarms()),
          healthRepositoryProvider.overrideWithValue(health),
          authControllerProvider.overrideWith(() => auth),
        ],
      );
      addTearDown(container.dispose);
      return container;
    }

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      scheduler = _FakeScheduler();
      health = _FakeHealth();
      alarms = _FakeAlarms();
    });

    test('começa desligado, com todos os tipos marcados', () async {
      final c = makeContainer();
      final ctl = c.read(reminderControllerProvider.notifier);
      expect(c.read(reminderControllerProvider).loaded, isFalse);
      await ctl.resync(); // espera o carregamento
      final state = c.read(reminderControllerProvider);
      expect(state.loaded, isTrue);
      expect(state.prefs.enabled, isFalse);
      expect(state.prefs.kinds, ReminderKind.values.toSet());
      expect(scheduler.applied, isEmpty);
    });

    test('ligar com permissão agenda, guarda e sobrevive a reiniciar', () async {
      var c = makeContainer();
      expect(await c.read(reminderControllerProvider.notifier).enable(), isTrue);
      expect(scheduler.applied, hasLength(1));
      // O remédio vai pelo aviso insistente, não pelos lembretes comuns.
      expect(scheduler.applied.single.length, 8);
      expect(alarms.plans.single.doses, isNotEmpty);
      expect(alarms.plans.single.owner, 'u1');
      expect(c.read(reminderControllerProvider).prefs.enabled, isTrue);

      // "reinicia o app"
      c = makeContainer();
      await c.read(reminderControllerProvider.notifier).resync();
      expect(c.read(reminderControllerProvider).prefs.enabled, isTrue);
      expect(scheduler.applied, hasLength(2));
    });

    test('permissão negada não liga nem agenda', () async {
      scheduler.grant = false;
      final c = makeContainer();
      expect(await c.read(reminderControllerProvider.notifier).enable(), isFalse);
      final state = c.read(reminderControllerProvider);
      expect(state.permissionDenied, isTrue);
      expect(state.prefs.enabled, isFalse);
      expect(scheduler.applied, isEmpty);
    });

    test('desligar cancela tudo', () async {
      final c = makeContainer();
      final ctl = c.read(reminderControllerProvider.notifier);
      await ctl.enable();
      await ctl.disable();
      expect(scheduler.cancels, 1);
      expect(alarms.clears, 1);
      expect(c.read(reminderControllerProvider).prefs.enabled, isFalse);
      final store = await SharedPreferences.getInstance();
      expect(store.getBool('reminders.enabled'), isFalse);
    });

    test('desmarcar um tipo refaz a agenda sem ele', () async {
      final c = makeContainer();
      final ctl = c.read(reminderControllerProvider.notifier);
      await ctl.enable();
      await ctl.setKind(ReminderKind.water, false);
      final last = scheduler.applied.last;
      expect(last.any((s) => s.kind == ReminderKind.water), isFalse);
      expect(last.any((s) => s.kind == ReminderKind.meals), isTrue);
    });

    test('sem rede para ler os remédios mantém a agenda que já existia', () async {
      final c = makeContainer();
      final ctl = c.read(reminderControllerProvider.notifier);
      await ctl.enable();
      final applied = scheduler.applied.length;
      health.fail = true;
      await ctl.resync();
      expect(scheduler.applied, hasLength(applied));
    });

    test('sem remédios ativos nem busca a lista', () async {
      final c = makeContainer(user: _user(modules: const {TrackedModule.hydration}));
      await c.read(reminderControllerProvider.notifier).enable();
      expect(health.calls, 0);
    });

    test('sair da conta apaga os lembretes e a mesma pessoa os recupera', () async {
      var c = makeContainer();
      var ctl = c.read(reminderControllerProvider.notifier);
      await ctl.enable();
      await ctl.signedOut();
      expect(scheduler.cancels, 1);

      c = makeContainer();
      ctl = c.read(reminderControllerProvider.notifier);
      await ctl.resync();
      expect(c.read(reminderControllerProvider).prefs.enabled, isTrue);
      expect(scheduler.applied, hasLength(2));
    });

    test('outra conta no mesmo aparelho começa desligada', () async {
      var c = makeContainer();
      await c.read(reminderControllerProvider.notifier).enable();

      c = makeContainer(user: _user(id: 'u2'));
      await c.read(reminderControllerProvider.notifier).resync();
      expect(c.read(reminderControllerProvider).prefs.enabled, isFalse);
      expect(scheduler.applied, hasLength(1));
      expect(scheduler.cancels, 1);
    });

    test('ligar só o remédio quando tudo estava desligado', () async {
      final c = makeContainer();
      final ctl = c.read(reminderControllerProvider.notifier);
      expect(await ctl.enableMedication(), isTrue);
      expect(c.read(reminderControllerProvider).prefs.kinds, {
        ReminderKind.medication,
      });
      expect(scheduler.applied.single, isEmpty);
      expect(
        alarms.plans.single.doses.map((d) => d.medicationId).toSet(),
        {'m1'},
      );
    });

    test('aparelho sem aviso insistente usa lembretes comuns', () async {
      alarms.supported = false;
      final c = makeContainer();
      await c.read(reminderControllerProvider.notifier).enableMedication();
      expect(scheduler.applied.single.single.kind, ReminderKind.medication);
      expect(alarms.plans, isEmpty);
    });

    test('o que foi respondido no aviso vai para o servidor', () async {
      final c = makeContainer();
      alarms.queued = [_reply('r1'), _reply('r2', owner: 'outra')];
      await c.read(reminderControllerProvider.notifier).sendReplies();
      expect(health.sent, ['m1 2026-12-14T08:30 TAKEN']);
      // A resposta de outra conta espera por ela.
      expect(alarms.queued.map((r) => r.id), ['r2']);
    });

    test('sem rede a resposta fica guardada no aparelho', () async {
      final c = makeContainer();
      final ctl = c.read(reminderControllerProvider.notifier);
      alarms.queued = [_reply('r1')];
      health.offline = true;
      await ctl.sendReplies();
      expect(alarms.queued, hasLength(1));

      health.offline = false;
      await ctl.sendReplies();
      expect(alarms.queued, isEmpty);
      expect(health.sent, hasLength(1));
    });

    test('sem hora exata avisa, e permitir refaz a agenda', () async {
      scheduler.exact = false;
      final c = makeContainer();
      final ctl = c.read(reminderControllerProvider.notifier);
      await ctl.enable();
      expect(c.read(reminderControllerProvider).exactDenied, isTrue);

      await ctl.allowExact();
      expect(scheduler.exactRequests, 1);
      expect(c.read(reminderControllerProvider).exactDenied, isFalse);
      expect(scheduler.applied, hasLength(2));
    });

    test('voltando ao app, refaz a agenda e relê as permissões', () async {
      scheduler.exact = false;
      final c = makeContainer();
      final ctl = c.read(reminderControllerProvider.notifier);
      await ctl.enable();

      scheduler.exact = true;
      alarms.queued = [_reply('r1')];
      await ctl.resumed();
      expect(scheduler.applied, hasLength(2));
      expect(alarms.plans, hasLength(2));
      expect(health.sent, hasLength(1));
      expect(c.read(reminderControllerProvider).exactDenied, isFalse);
    });

    test('o teste mostra uma notificação na hora', () async {
      final c = makeContainer();
      await c.read(reminderControllerProvider.notifier).sendTest();
      expect(scheduler.tests, ['Lembretes funcionando']);
    });
  });

  group('ReminderSync', () {
    late _FakeScheduler scheduler;
    late _FakeAuth auth;

    setUp(() {
      SharedPreferences.setMockInitialValues({
        'reminders.enabled': true,
        'reminders.kinds': ['water', 'pet'],
      });
      scheduler = _FakeScheduler();
    });

    Future<ProviderContainer> open(WidgetTester tester, AppUser? user) async {
      auth = _FakeAuth(user);
      final container = ProviderContainer(
        overrides: [
          reminderSchedulerProvider.overrideWithValue(scheduler),
          medicationAlarmsProvider.overrideWithValue(_FakeAlarms()),
          careAlarmsProvider.overrideWithValue(const NoCareAlarms()),
          healthRepositoryProvider.overrideWithValue(_FakeHealth()),
          authControllerProvider.overrideWith(() => auth),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const ReminderSync(
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: SizedBox(),
            ),
          ),
        ),
      );
      await tester.pump();
      return container;
    }

    testWidgets('refaz a agenda quando a sessão começa', (tester) async {
      final c = await open(tester, null);
      c.read(reminderControllerProvider); // carrega as preferências
      await tester.pump();
      expect(scheduler.applied, isEmpty);

      auth.set(_user());
      await tester.pump();
      await tester.pump();
      expect(scheduler.applied, hasLength(1));
      expect(
        scheduler.applied.single.map((s) => s.kind).toSet(),
        {ReminderKind.water, ReminderKind.pet},
      );
    });

    testWidgets('refaz quando os módulos mudam, mas não por qualquer mudança', (
      tester,
    ) async {
      final c = await open(tester, _user());
      c.read(reminderControllerProvider);
      await tester.pump();
      await tester.pump();
      final first = scheduler.applied.length;

      // mesmo conjunto de módulos e mesmo pet: nada a refazer
      auth.set(_user());
      await tester.pump();
      await tester.pump();
      expect(scheduler.applied, hasLength(first));

      auth.set(_user(modules: const {TrackedModule.meals}));
      await tester.pump();
      await tester.pump();
      expect(scheduler.applied, hasLength(first + 1));
      expect(
        scheduler.applied.last.map((s) => s.kind).toSet(),
        {ReminderKind.pet},
      );
    });

    testWidgets('sair da conta apaga os lembretes', (tester) async {
      final c = await open(tester, _user());
      c.read(reminderControllerProvider);
      await tester.pump();
      await tester.pump();

      auth.set(null);
      await tester.pump();
      await tester.pump();
      expect(scheduler.cancels, 1);
      expect(c.read(reminderControllerProvider).prefs.enabled, isTrue);
    });

    testWidgets('sessão vencida não apaga os lembretes', (tester) async {
      final c = await open(tester, _user());
      c.read(reminderControllerProvider);
      await tester.pump();
      await tester.pump();

      auth.expire();
      await tester.pump();
      await tester.pump();
      expect(scheduler.cancels, 0);
    });
  });

  group('RemindersCard', () {
    late _FakeScheduler scheduler;

    Future<void> open(
      WidgetTester tester, {
      Set<TrackedModule> modules = _allModules,
      bool granted = true,
      Map<String, Object> saved = const {},
    }) async {
      SharedPreferences.setMockInitialValues(saved);
      scheduler = _FakeScheduler()..grant = granted;
      tester.view.physicalSize = const Size(412, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final user = _user(modules: modules);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            reminderSchedulerProvider.overrideWithValue(scheduler),
            medicationAlarmsProvider.overrideWithValue(_FakeAlarms()),
            careAlarmsProvider.overrideWithValue(const NoCareAlarms()),
            healthRepositoryProvider.overrideWithValue(_FakeHealth()),
            authControllerProvider.overrideWith(() => _FakeAuth(user)),
          ],
          child: MaterialApp(
            theme: AppTheme.light(useGoogleFonts: false),
            home: Scaffold(
              body: SingleChildScrollView(
                child: RemindersCard(profile: user.profile),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('começa desligado, sem opções à vista', (tester) async {
      await open(tester);
      expect(tester.widget<SwitchListTile>(find.byKey(const ValueKey('reminders-switch'))).value, isFalse);
      expect(find.byKey(const ValueKey('reminder-kind-water')), findsNothing);
      expect(find.byKey(const ValueKey('reminder-test')), findsNothing);
    });

    testWidgets('ligar mostra só os tipos dos módulos ativos', (tester) async {
      await open(tester, modules: const {TrackedModule.hydration, TrackedModule.meals});
      await tester.tap(find.byKey(const ValueKey('reminders-switch')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('reminder-kind-water')), findsOneWidget);
      expect(find.byKey(const ValueKey('reminder-kind-meals')), findsOneWidget);
      expect(find.byKey(const ValueKey('reminder-kind-pet')), findsOneWidget);
      expect(find.byKey(const ValueKey('reminder-kind-medication')), findsNothing);
      expect(find.byKey(const ValueKey('reminder-kind-exercise')), findsNothing);
      expect(find.text('10:00, 14:30 e 18:30'), findsOneWidget);
      expect(scheduler.applied, hasLength(1));
    });

    testWidgets('desmarcar um tipo atualiza a agenda', (tester) async {
      await open(tester, saved: {'reminders.enabled': true});
      await tester.tap(find.byKey(const ValueKey('reminder-kind-water')));
      await tester.pumpAndSettle();
      expect(scheduler.applied.last.any((s) => s.kind == ReminderKind.water), isFalse);
    });

    testWidgets('permissão negada avisa e mantém desligado', (tester) async {
      await open(tester, granted: false);
      await tester.tap(find.byKey(const ValueKey('reminders-switch')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('reminders-denied')), findsOneWidget);
      expect(find.byKey(const ValueKey('reminder-kind-water')), findsNothing);
      expect(scheduler.applied, isEmpty);
    });

    testWidgets('desligar apaga os lembretes e esconde as opções', (tester) async {
      await open(tester, saved: {'reminders.enabled': true});
      await tester.tap(find.byKey(const ValueKey('reminders-switch')));
      await tester.pumpAndSettle();
      expect(scheduler.cancels, 1);
      expect(find.byKey(const ValueKey('reminder-kind-water')), findsNothing);
    });

    testWidgets('sem hora exata oferece permitir', (tester) async {
      await open(tester, saved: {'reminders.enabled': true});
      expect(find.byKey(const ValueKey('reminders-exact')), findsNothing);

      // Desliga e liga de novo num aparelho que não deixa agendar na hora.
      scheduler.exact = false;
      await tester.tap(find.byKey(const ValueKey('reminders-switch')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('reminders-switch')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('reminders-exact')));
      await tester.pumpAndSettle();
      expect(scheduler.exactRequests, 1);
      expect(find.byKey(const ValueKey('reminders-exact')), findsNothing);
    });

    testWidgets('o aviso da tela de remédios liga e some', (tester) async {
      SharedPreferences.setMockInitialValues({});
      scheduler = _FakeScheduler();
      final user = _user();
      final alarms = _FakeAlarms();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            reminderSchedulerProvider.overrideWithValue(scheduler),
            medicationAlarmsProvider.overrideWithValue(alarms),
            careAlarmsProvider.overrideWithValue(const NoCareAlarms()),
            healthRepositoryProvider.overrideWithValue(_FakeHealth()),
            authControllerProvider.overrideWith(() => _FakeAuth(user)),
          ],
          child: MaterialApp(
            theme: AppTheme.light(useGoogleFonts: false),
            home: const Scaffold(body: MedicationReminderNotice()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('medication-reminder-enable')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('medication-reminder-notice')),
        findsNothing,
      );
      expect(alarms.plans.single.doses, isNotEmpty);
    });

    testWidgets('o botão de teste mostra uma notificação', (tester) async {
      await open(tester, saved: {'reminders.enabled': true});
      await tester.tap(find.byKey(const ValueKey('reminder-test')));
      await tester.pumpAndSettle();
      expect(scheduler.tests, ['Lembretes funcionando']);
    });
  });
}
