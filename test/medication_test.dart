import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:healthy_app/core/theme/app_theme.dart';
import 'package:healthy_app/core/utils/day_utils.dart';
import 'package:healthy_app/features/health/dose_plan.dart';
import 'package:healthy_app/features/health/dose_state.dart';
import 'package:healthy_app/features/health/health_models.dart';
import 'package:healthy_app/features/health/health_repository.dart';
import 'package:healthy_app/features/home/widgets/medications_card.dart';
import 'package:healthy_app/features/medications/dose_screen.dart';
import 'package:healthy_app/features/medications/medication_form.dart';
import 'package:healthy_app/features/reminders/medication_alarms.dart';
import 'package:healthy_app/features/reminders/medication_plan.dart';
import 'package:healthy_app/features/reminders/reminder_models.dart';
import 'package:healthy_app/features/reminders/reminder_planner.dart';
import 'package:shared_preferences/shared_preferences.dart';

Medication _med({
  String id = 'm1',
  List<String> times = const ['08:00'],
  MedicationFrequency frequency = MedicationFrequency.daily,
  Set<int> weekdays = const {},
  int? monthDay,
  DateTime? since,
  int stock = 10,
}) => Medication(
  id: id,
  name: 'Vitamina D',
  dosage: '1 cápsula',
  stockCount: stock,
  timeOfDay: times.first,
  times: times,
  frequency: frequency,
  weekdays: weekdays,
  monthDay: monthDay,
  scheduledSince: since,
);

MedicationLog _log(
  MedicationStatus status, {
  String? slot,
  DateTime? at,
  String med = 'm1',
}) => MedicationLog(
  id: '$med-$slot-${status.name}',
  medicationId: med,
  status: status,
  loggedAt: at ?? DateTime(2026, 12, 14, 9),
  scheduledFor: slot,
);

List<String> _slots(List<DoseAlarm> doses) => [for (final d in doses) d.slot];

class _Alarms implements MedicationAlarms {
  final actions = <String>[];
  final silenced = <String>[];

  @override
  bool get supported => true;
  @override
  Future<void> sync(MedicationPlan plan) async {}
  @override
  Future<void> clear() async {}
  @override
  Future<void> act(String medicationId, String slot, DoseAction action) async =>
      actions.add('$medicationId $slot ${action.name}');
  @override
  Future<void> answered(String medicationId, String slot) async =>
      silenced.add('$medicationId $slot');
  @override
  Future<List<DoseReply>> replies() async => const [];
  @override
  Future<void> acknowledge(List<String> ids) async {}
  @override
  Future<OpenedReminder?> takeOpened() async => null;
  @override
  void listen({VoidCallback? onReplies, VoidCallback? onOpened}) {}
}

class _Health extends HealthRepository {
  _Health(this.meds) : super(Dio());
  final List<Medication> meds;
  final sent = <String>[];

  @override
  Future<List<Medication>> medications() async => meds;
  @override
  Future<List<MedicationLog>> medicationLogsToday() async => const [];
  @override
  Future<void> logMedication(
    String id,
    MedicationStatus status, {
    String? scheduledFor,
    DateTime? at,
  }) async => sent.add('$id $scheduledFor ${status.api}');
}

void main() {
  // 14/12/2026 é uma segunda-feira.
  final monday = DateTime(2026, 12, 14);

  group('agenda', () {
    test('vários horários no mesmo dia, em ordem', () {
      final doses = dosesOn(_med(times: const ['20:00', '08:00']), monday);
      expect(doses.map((d) => d.time), ['08:00', '20:00']);
      expect(doses.first.slot, '2026-12-14T08:00');
    });

    test('semanal só nos dias escolhidos', () {
      final med = _med(
        frequency: MedicationFrequency.weekly,
        weekdays: const {1, 4},
      );
      expect(occursOn(med, monday), isTrue);
      expect(occursOn(med, DateTime(2026, 12, 15)), isFalse);
      expect(nextDoseAfter(med, monday.add(const Duration(hours: 9)))?.slot,
          '2026-12-17T08:00');
      expect(frequencyLabel(med), 'Seg, Qui');
    });

    test('mensal no dia 31 cai no último dia dos meses curtos', () {
      final med = _med(frequency: MedicationFrequency.monthly, monthDay: 31);
      expect(occursOn(med, DateTime(2027, 2, 28)), isTrue);
      expect(occursOn(med, DateTime(2027, 2, 27)), isFalse);
      expect(occursOn(med, DateTime(2027, 4, 30)), isTrue);
      expect(occursOn(med, DateTime(2027, 5, 30)), isFalse);
    });

    test('registro responde a dose dele; o antigo, à primeira em aberto', () {
      final doses = dosesOn(_med(times: const ['08:00', '20:00']), monday);
      var states = doseStates(doses, [
        _log(MedicationStatus.taken, slot: '2026-12-14T20:00'),
      ]);
      expect(states[doses.first.id], DoseState.pending);
      expect(states[doses.last.id], DoseState.taken);

      states = doseStates(doses, [_log(MedicationStatus.taken)]);
      expect(states[doses.first.id], DoseState.taken);
      expect(states[doses.last.id], DoseState.pending);
    });
  });

  group('até quando o aviso insiste', () {
    final now = DateTime(2026, 12, 14, 7);

    test('até a próxima dose do mesmo remédio, ou o fim do dia', () {
      final doses = planDoseAlarms(
        medications: [_med(times: const ['08:00', '20:00'])],
        logs: const [],
        now: now,
      );
      expect(doses[0].slot, '2026-12-14T08:00');
      expect(doses[0].stopSlot, '2026-12-14T20:00');
      expect(doses[1].stopSlot, '2026-12-15T00:00');
      expect(doses[0].title, 'Vitamina D · 1 cápsula');
    });

    test('dose perto da meia-noite insiste por pelo menos uma hora', () {
      final doses = planDoseAlarms(
        medications: [_med(times: const ['23:30'])],
        logs: const [],
        // Meia-noite e dez: a de ontem ainda está valendo.
        now: DateTime(2026, 12, 14, 0, 10),
      );
      expect(doses.first.slot, '2026-12-13T23:30');
      expect(doses.first.stopSlot, '2026-12-14T00:30');
    });

    test('dose respondida ou encerrada sai; a sem resposta fica', () {
      final med = _med(times: const ['08:00', '12:00', '20:00']);
      final doses = planDoseAlarms(
        medications: [med],
        logs: [_log(MedicationStatus.skipped, slot: '2026-12-14T20:00')],
        now: DateTime(2026, 12, 14, 13),
      );
      // 08:00 parou quando chegou a das 12:00; a das 20:00 foi ignorada.
      expect(_slots(doses).take(2), ['2026-12-14T12:00', '2026-12-15T08:00']);
    });

    test('remédio recém-cadastrado não cobra o horário que já passou', () {
      final doses = planDoseAlarms(
        medications: [
          _med(
            times: const ['08:00', '20:00'],
            since: DateTime(2026, 12, 14, 14),
          ),
        ],
        logs: const [],
        now: DateTime(2026, 12, 14, 14),
      );
      expect(doses.first.slot, '2026-12-14T20:00');
    });

    test('guarda dois meses à frente, também para semanal e mensal', () {
      final daily = planDoseAlarms(
        medications: [_med()],
        logs: const [],
        now: now,
      );
      expect(daily.length, greaterThanOrEqualTo(60));
      final monthly = planDoseAlarms(
        medications: [
          _med(frequency: MedicationFrequency.monthly, monthDay: 1),
        ],
        logs: const [],
        now: now,
      );
      expect(_slots(monthly), ['2027-01-01T08:00', '2027-02-01T08:00']);
    });

    test('leva o estoque e o intervalo para o aparelho', () {
      final json = MedicationPlan(owner: 'u1', medications: [_med(stock: 2)])
          .toJson();
      expect(json['intervalMinutes'], 15);
      expect(json['medications'], [
        {'id': 'm1', 'name': 'Vitamina D', 'stock': 2},
      ]);
    });
  });

  test('sem aviso insistente, semanal entra só com a próxima data', () {
    final specs = planReminders(
      prefs: const ReminderPrefs(
        enabled: true,
        kinds: {ReminderKind.medication},
      ),
      modules: ReminderKind.values.map((k) => k.module).nonNulls.toSet(),
      medications: [
        _med(times: const ['08:00', '20:00']),
        _med(
          id: 'm2',
          frequency: MedicationFrequency.weekly,
          weekdays: const {4},
          times: const ['09:00'],
        ),
      ],
      petName: 'Mel',
      now: DateTime(2026, 12, 14, 7),
    );
    expect(specs.map((s) => '${s.time} ${s.once}'), [
      '08:00 false',
      '09:00 true',
      '20:00 false',
    ]);
    expect(specs.map((s) => s.id).toSet(), hasLength(3));
  });

  group('telas', () {
    void tall(WidgetTester tester) {
      tester.view.physicalSize = const Size(412, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }

    Future<MedicationDraft? Function()> openForm(
      WidgetTester tester, {
      Medication? initial,
    }) async {
      tall(tester);
      MedicationDraft? result;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(useGoogleFonts: false),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async => result =
                    await showModalBottomSheet<MedicationDraft>(
                      context: context,
                      isScrollControlled: true,
                      builder: (_) => MedicationForm(initial: initial),
                    ),
                child: const Text('abrir'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      return () => result;
    }

    testWidgets('cadastra dias da semana com dois horários', (tester) async {
      final result = await openForm(tester);
      await tester.enterText(find.byType(TextField).at(0), 'Ferro');
      await tester.enterText(find.byType(TextField).at(1), '1 comprimido');
      await tester.tap(find.byKey(const ValueKey('med-freq-weekly')));
      await tester.pump();

      // Sem dia escolhido não salva.
      await tester.tap(find.text('Salvar'));
      await tester.pump();
      expect(find.text('Escolha ao menos um dia.'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('med-weekday-1')));
      await tester.tap(find.byKey(const ValueKey('med-weekday-5')));
      await tester.tap(find.byKey(const ValueKey('med-add-time')));
      await tester.pump();
      await tester.tap(find.text('Salvar'));
      await tester.pumpAndSettle();

      expect(result()!.times, ['08:00', '20:00']);
      expect(result()!.weekdays, {1, 5});
      expect(result()!.frequency, MedicationFrequency.weekly);
      expect(result()!.stock, 30);
    });

    testWidgets('editar começa preenchido e recusa horário repetido', (
      tester,
    ) async {
      final result = await openForm(
        tester,
        initial: _med(times: const ['07:00', '19:00']),
      );
      expect(find.text('Editar medicamento'), findsOneWidget);
      await tester.enterText(
        find.descendant(
          of: find.byKey(const ValueKey('med-time-1')),
          matching: find.byType(TextField),
        ),
        '7:00',
      );
      await tester.tap(find.text('Salvar'));
      await tester.pump();
      expect(find.text('Horário repetido.'), findsOneWidget);

      await tester.tap(find.byTooltip('Tirar horário 2'));
      await tester.pump();
      await tester.tap(find.text('Salvar'));
      await tester.pumpAndSettle();
      expect(result()!.times, ['07:00']);
    });

    testWidgets('confirmar no cartão diz qual dose e para o aviso dela', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      tall(tester);
      final alarms = _Alarms();
      final health = _Health([
        _med(times: const ['00:00', '23:59'], stock: 0),
      ]);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            healthRepositoryProvider.overrideWithValue(health),
            medicationAlarmsProvider.overrideWithValue(alarms),
          ],
          child: MaterialApp(
            theme: AppTheme.light(useGoogleFonts: false),
            home: const Scaffold(body: MedicationsCard()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Doses pendentes para hoje: 2'), findsOneWidget);

      // Sem estoque também dá para confirmar.
      await tester.tap(find.byTooltip('Tomar Vitamina D das 00:00'));
      await tester.pumpAndSettle();
      final slot = '${dayKey(DateTime.now())}T00:00';
      expect(health.sent, ['m1 $slot TAKEN']);
      expect(alarms.silenced, ['m1 $slot']);
    });

    testWidgets('a tela da dose tem as quatro respostas', (tester) async {
      tall(tester);
      final alarms = _Alarms();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            healthRepositoryProvider.overrideWithValue(_Health(const [])),
            medicationAlarmsProvider.overrideWithValue(alarms),
          ],
          child: MaterialApp(
            theme: AppTheme.light(useGoogleFonts: false),
            home: const DoseScreen(
              medicationId: 'm1',
              slot: '2026-12-14T08:00',
              title: 'Vitamina D · 1 cápsula',
            ),
          ),
        ),
      );
      expect(find.text('Dose das 08:00'), findsOneWidget);
      for (final key in ['taken', 'snooze', 'skip', 'skip-all']) {
        expect(find.byKey(ValueKey('dose-$key')), findsOneWidget);
      }
    });

    testWidgets('ignorar todas de hoje vai para o aparelho', (tester) async {
      tall(tester);
      final alarms = _Alarms();
      final router = GoRouter(
        routes: [
          GoRoute(path: '/', builder: (_, _) => const Scaffold()),
          GoRoute(
            path: '/dose',
            builder: (_, _) => const DoseScreen(
              medicationId: 'm1',
              slot: '2026-12-14T08:00',
            ),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            healthRepositoryProvider.overrideWithValue(_Health(const [])),
            medicationAlarmsProvider.overrideWithValue(alarms),
          ],
          child: MaterialApp.router(
            theme: AppTheme.light(useGoogleFonts: false),
            routerConfig: router,
          ),
        ),
      );
      router.push('/dose');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('dose-skip-all')));
      await tester.pumpAndSettle();

      expect(alarms.actions, ['m1 2026-12-14T08:00 skipAllToday']);
      // Respondeu, a tela fecha.
      expect(find.byKey(const ValueKey('dose-skip-all')), findsNothing);
    });
  });
}
