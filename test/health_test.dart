import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:healthy_app/core/api/api_client.dart';
import 'package:healthy_app/core/utils/day_utils.dart';
import 'package:healthy_app/features/health/dose_plan.dart';
import 'package:healthy_app/features/health/dose_state.dart';
import 'package:healthy_app/features/health/health_models.dart';
import 'package:healthy_app/features/home/widgets/weight_card.dart';
import 'package:healthy_app/features/medications/medications_screen.dart';
import 'package:healthy_app/widgets/progress_ring.dart';

MedicationLog _log(String med, MedicationStatus status, int minute) =>
    MedicationLog(
      id: '$med-$minute',
      medicationId: med,
      status: status,
      loggedAt: DateTime(2026, 11, 4, 9, minute),
    );

Medication _med(String id, String time) => Medication(
      id: id,
      name: id,
      dosage: '1 cp',
      stockCount: 5,
      timeOfDay: time,
    );

void main() {
  group('doseStateFor', () {
    test('sem registros fica pendente', () {
      expect(doseStateFor('a', const []), DoseState.pending);
    });

    test('ignora registros de outro medicamento', () {
      expect(
        doseStateFor('a', [_log('b', MedicationStatus.taken, 1)]),
        DoseState.pending,
      );
    });

    test('TAKEN vence qualquer outro registro do dia', () {
      final logs = [
        _log('a', MedicationStatus.taken, 1),
        _log('a', MedicationStatus.skipped, 5),
      ];
      expect(doseStateFor('a', logs), DoseState.taken);
    });

    test('sem TAKEN vale o registro mais recente', () {
      expect(
        doseStateFor('a', [
          _log('a', MedicationStatus.missed, 1),
          _log('a', MedicationStatus.skipped, 9),
        ]),
        DoseState.skipped,
      );
      expect(
        doseStateFor('a', [_log('a', MedicationStatus.missed, 3)]),
        DoseState.late,
      );
    });

    test('atrasado ainda não conta como concluído', () {
      expect(DoseState.late.isDone, isFalse);
      expect(DoseState.pending.isDone, isFalse);
      expect(DoseState.taken.isDone, isTrue);
      expect(DoseState.skipped.isDone, isTrue);
    });
  });

  test('sortForToday põe pendentes primeiro e ordena por horário', () {
    final day = DateTime(2026, 11, 4);
    final doses = [
      for (final med in [
        _med('c', '20:00'),
        _med('a', '08:00'),
        _med('b', '12:00'),
      ])
        ...dosesOn(med, day),
    ];
    final states = doseStates(doses, [_log('a', MedicationStatus.taken, 1)]);
    expect(sortForToday(doses, states).map((d) => d.med.id), ['b', 'c', 'a']);
  });

  group('modelos', () {
    test('peso Decimal chega como string', () {
      final log = WeightLog.tryParse({
        'id': 'w1',
        'weightKg': '68.50',
        'loggedAt': '2026-11-04T10:00:00.000Z',
      });
      expect(log?.weightKg, 68.5);
    });

    test('registro com status desconhecido é descartado', () {
      expect(
        MedicationLog.tryParse({
          'id': 'l1',
          'medicationId': 'm1',
          'status': 'OUTRO',
          'loggedAt': '2026-11-04T10:00:00.000Z',
        }),
        isNull,
      );
    });

    test('lê o status de gamificação do backend', () {
      final status = GamificationStatus.fromJson({
        'totalXp': 120,
        'level': 2,
        'xpIntoLevel': 20,
        'nextLevelGoal': 200,
        'progressPercentage': 10,
        'streakDays': 3,
        'maxStreakDays': 5,
      });
      expect(status.level, 2);
      expect(status.streakDays, 3);
    });
  });

  test('stockLabel concorda no singular', () {
    expect(stockLabel(0), 'Sem estoque');
    expect(stockLabel(1), '1 restante');
    expect(stockLabel(5), '5 restantes');
  });

  group('parseWeight', () {
    test('aceita vírgula e ponto', () {
      expect(parseWeight('68,5'), 68.5);
      expect(parseWeight(' 70.25 '), 70.25);
    });

    test('rejeita vazio, texto, zero e negativo', () {
      expect(parseWeight(''), isNull);
      expect(parseWeight('abc'), isNull);
      expect(parseWeight('0'), isNull);
      expect(parseWeight('-3'), isNull);
    });

    test('formata em pt-BR', () {
      expect(formatKg(68.5), '68,5 kg');
      expect(formatKg(70), '70,0 kg');
    });
  });

  group('validateTime', () {
    test('aceita HH:MM válido', () {
      expect(validateTime('08:00'), isNull);
      expect(validateTime('23:59'), isNull);
    });

    test('completa hora de um dígito', () {
      expect(normalizeTime('9:00'), '09:00');
      expect(normalizeTime(' 08:30 '), '08:30');
      expect(validateTime('9:00'), isNull);
    });

    test('rejeita formatos inválidos', () {
      expect(validateTime('24:00'), isNotNull);
      expect(validateTime('8-00'), isNotNull);
      expect(validateTime('08:60'), isNotNull);
      expect(validateTime(''), isNotNull);
    });
  });

  group('dias', () {
    test('dayKey usa o dia local', () {
      expect(dayKey(DateTime(2026, 11, 4, 23, 59)), '2026-11-04');
      expect(dayKey(DateTime(2026, 1, 5)), '2026-01-05');
    });

    test('saudação por período', () {
      expect(greetingFor(DateTime(2026, 11, 4, 8)), 'Bom dia');
      expect(greetingFor(DateTime(2026, 11, 4, 15)), 'Boa tarde');
      expect(greetingFor(DateTime(2026, 11, 4, 21)), 'Boa noite');
    });
  });

  test('apiErrorMessage desembrulha o erro de um Future.wait em record', () async {
    final offline = DioException(
      requestOptions: RequestOptions(path: '/medications'),
      type: DioExceptionType.connectionError,
    );
    Object? caught;
    try {
      await (Future<int>.error(offline), Future<int>.value(1)).wait;
    } catch (e) {
      caught = e;
    }
    expect(caught, isA<ParallelWaitError>());
    expect(apiErrorMessage(caught!), 'Sem conexão com o servidor.');
  });

  testWidgets('ProgressRing limita o progresso e mostra o conteúdo', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Center(
          child: ProgressRing(progress: 3, size: 100, child: Text('2500')),
        ),
      ),
    );
    expect(find.text('2500'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
