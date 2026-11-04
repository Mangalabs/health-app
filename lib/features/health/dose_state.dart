import 'health_models.dart';

/// Situação de um medicamento no dia.
enum DoseState {
  pending,
  taken,
  skipped,

  /// Marcado como atrasado; ainda pode ser tomado.
  late,
}

extension DoseStateX on DoseState {
  bool get isDone => this == DoseState.taken || this == DoseState.skipped;
}

/// Qualquer registro TAKEN vence; senão vale o mais recente.
DoseState doseStateFor(String medicationId, List<MedicationLog> todayLogs) {
  final logs = todayLogs.where((l) => l.medicationId == medicationId).toList();
  if (logs.isEmpty) return DoseState.pending;
  if (logs.any((l) => l.status == MedicationStatus.taken)) {
    return DoseState.taken;
  }
  logs.sort((a, b) => b.loggedAt.compareTo(a.loggedAt));
  return switch (logs.first.status) {
    MedicationStatus.skipped => DoseState.skipped,
    MedicationStatus.missed => DoseState.late,
    MedicationStatus.taken => DoseState.taken,
  };
}

/// Pendentes e atrasados primeiro, por horário; concluídos no fim.
List<Medication> sortForToday(
  List<Medication> meds,
  List<MedicationLog> todayLogs,
) {
  final sorted = [...meds];
  sorted.sort((a, b) {
    final doneA = doseStateFor(a.id, todayLogs).isDone ? 1 : 0;
    final doneB = doseStateFor(b.id, todayLogs).isDone ? 1 : 0;
    if (doneA != doneB) return doneA - doneB;
    return a.timeOfDay.compareTo(b.timeOfDay);
  });
  return sorted;
}
