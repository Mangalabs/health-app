import '../health/dose_plan.dart';
import '../health/dose_state.dart';
import '../health/health_models.dart';

/// Quantos dias de doses o aparelho guarda: continua avisando mesmo que a
/// pessoa passe semanas sem abrir o app.
const _planDays = 60;
const _maxDoses = 1500;

/// Sem resposta, o aviso de remédio toca de novo a cada tanto.
const insistInterval = Duration(minutes: 15);

/// Uma dose que o aparelho vai cobrar até ser respondida.
class DoseAlarm {
  const DoseAlarm({
    required this.medicationId,
    required this.slot,
    required this.stopSlot,
    required this.title,
  });

  final String medicationId;

  /// Hora local da dose, `2026-12-14T08:00`.
  final String slot;

  /// Quando para de insistir: na próxima dose ou no fim do dia.
  final String stopSlot;
  final String title;

  Map<String, Object> toJson() => {
    'medicationId': medicationId,
    'slot': slot,
    'stopSlot': stopSlot,
    'title': title,
  };

  @override
  String toString() => '$medicationId $slot até $stopSlot';
}

/// Tudo o que o aparelho precisa saber para avisar sem o app aberto.
class MedicationPlan {
  const MedicationPlan({
    required this.owner,
    this.doses = const [],
    this.medications = const [],
  });

  /// Conta dona dos avisos; as respostas voltam marcadas com ela.
  final String owner;
  final List<DoseAlarm> doses;

  /// Para o aviso de "acabando".
  final List<Medication> medications;

  Map<String, Object> toJson() => {
    'owner': owner,
    'intervalMinutes': insistInterval.inMinutes,
    'doses': [for (final dose in doses) dose.toJson()],
    'medications': [
      for (final med in medications)
        {'id': med.id, 'name': med.name, 'stock': med.stockCount},
    ],
  };
}

String doseTitle(Medication med) {
  final dosage = med.dosage.trim();
  return dosage.isEmpty ? med.name : '${med.name} · $dosage';
}

/// As doses ainda sem resposta, de ontem (as da noite) até dois meses à frente.
List<DoseAlarm> planDoseAlarms({
  required List<Medication> medications,
  required List<MedicationLog> logs,
  DateTime? now,
}) {
  final at = now ?? DateTime.now();
  final planned = <(DateTime, DoseAlarm)>[];

  for (final med in medications) {
    final doses = [
      for (var i = -1; i <= _planDays; i++)
        ...dosesOn(med, DateTime(at.year, at.month, at.day + i)),
    ];
    final states = doseStates(doses, logs);

    for (var i = 0; i < doses.length; i++) {
      final dose = doses[i];
      final day = dose.at;
      // Até a meia-noite; uma dose bem tarde insiste por pelo menos uma hora.
      final midnight = DateTime(day.year, day.month, day.day + 1);
      final hourLater = day.add(const Duration(hours: 1));
      var stop = hourLater.isAfter(midnight) ? hourLater : midnight;
      final next = i + 1 < doses.length ? doses[i + 1] : null;
      // Chegando a próxima, a anterior para: não é para tomar duas.
      if (next != null && next.at.isBefore(stop)) stop = next.at;

      if (!stop.isAfter(at)) continue;
      final since = med.scheduledSince;
      if (since != null && dose.at.isBefore(since)) continue;
      if (states[dose.id]!.isDone) continue;

      planned.add((
        dose.at,
        DoseAlarm(
          medicationId: med.id,
          slot: dose.slot,
          stopSlot: doseSlot(stop),
          title: doseTitle(med),
        ),
      ));
    }
  }

  planned.sort((a, b) => a.$1.compareTo(b.$1));
  return [for (final (_, dose) in planned.take(_maxDoses)) dose];
}
