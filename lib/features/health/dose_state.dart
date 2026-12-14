import '../../core/utils/day_utils.dart';
import 'dose_plan.dart';
import 'health_models.dart';

/// Situação de uma dose.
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

/// Situação de cada dose, pelo [Dose.id]. O registro que diz a dose vale para
/// ela; o antigo, sem dose, vale para a primeira em aberto do mesmo remédio
/// naquele dia.
Map<String, DoseState> doseStates(List<Dose> doses, List<MedicationLog> logs) {
  final states = <String, DoseState>{};
  for (final dose in doses) {
    states[dose.id] = doseStateFor(dose.med.id, [
      for (final log in logs)
        if (log.scheduledFor == dose.slot) log,
    ]);
  }

  final loose = [
    for (final log in logs)
      if (log.scheduledFor == null) log,
  ]..sort((a, b) {
      // Quem tomou vem antes de quem pulou.
      final taken = (a.status == MedicationStatus.taken ? 0 : 1) -
          (b.status == MedicationStatus.taken ? 0 : 1);
      return taken != 0 ? taken : a.loggedAt.compareTo(b.loggedAt);
    });
  final inOrder = [...doses]..sort((a, b) => a.at.compareTo(b.at));
  for (final log in loose) {
    final day = dayKey(log.loggedAt.toLocal());
    for (final dose in inOrder) {
      if (dose.med.id == log.medicationId &&
          states[dose.id] == DoseState.pending &&
          dayKey(dose.at) == day) {
        states[dose.id] = doseStateFor(dose.med.id, [log]);
        break;
      }
    }
  }
  return states;
}

/// Em aberto primeiro, por horário; concluídas no fim.
List<Dose> sortForToday(List<Dose> doses, Map<String, DoseState> states) {
  int done(Dose dose) => (states[dose.id]?.isDone ?? false) ? 1 : 0;
  return [...doses]..sort((a, b) {
      final byDone = done(a) - done(b);
      return byDone != 0 ? byDone : a.at.compareTo(b.at);
    });
}
