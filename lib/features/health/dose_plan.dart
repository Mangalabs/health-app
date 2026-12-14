import '../../core/utils/day_utils.dart';
import 'health_models.dart';

/// Horário `HH:MM` (ou `H:MM`) em hora e minuto; null se não for um horário.
(int, int)? parseTimeOfDay(String raw) {
  final match = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(raw.trim());
  if (match == null) return null;
  final hour = int.parse(match.group(1)!);
  final minute = int.parse(match.group(2)!);
  if (hour > 23 || minute > 59) return null;
  return (hour, minute);
}

String _two(int value) => value.toString().padLeft(2, '0');

/// `2026-12-14T08:00`, na hora local: é o que identifica uma dose.
String doseSlot(DateTime at) =>
    '${dayKey(at)}T${_two(at.hour)}:${_two(at.minute)}';

/// Uma dose: um remédio, num horário de um dia.
class Dose {
  const Dose(this.med, this.at);

  final Medication med;
  final DateTime at;

  String get slot => doseSlot(at);
  String get id => '${med.id}|$slot';
  String get time => '${_two(at.hour)}:${_two(at.minute)}';
}

/// Se o remédio tem dose no dia.
bool occursOn(Medication med, DateTime day) {
  switch (med.frequency) {
    case MedicationFrequency.daily:
      return true;
    case MedicationFrequency.weekly:
      return med.weekdays.contains(day.weekday);
    case MedicationFrequency.monthly:
      // Dia 31 num mês curto vale o último dia dele.
      final lastDay = DateTime(day.year, day.month + 1, 0).day;
      final wanted = med.monthDay ?? 1;
      return day.day == (wanted > lastDay ? lastDay : wanted);
  }
}

/// As doses do dia, em ordem de horário.
List<Dose> dosesOn(Medication med, DateTime day) {
  if (!occursOn(med, day)) return const [];
  final doses = <Dose>[];
  for (final raw in med.times) {
    final time = parseTimeOfDay(raw);
    if (time == null) continue;
    doses.add(Dose(med, DateTime(day.year, day.month, day.day, time.$1, time.$2)));
  }
  doses.sort((a, b) => a.at.compareTo(b.at));
  return doses;
}

/// A primeira dose depois de [after], olhando até dois meses à frente.
Dose? nextDoseAfter(Medication med, DateTime after) {
  for (var i = 0; i <= 62; i++) {
    final day = DateTime(after.year, after.month, after.day + i);
    for (final dose in dosesOn(med, day)) {
      if (dose.at.isAfter(after)) return dose;
    }
  }
  return null;
}

const weekdayNames = ['Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb', 'Dom'];

/// "Todo dia", "Seg, Qui" ou "Todo dia 5".
String frequencyLabel(Medication med) => switch (med.frequency) {
  MedicationFrequency.daily => 'Todo dia',
  MedicationFrequency.weekly => [
    for (var day = 1; day <= 7; day++)
      if (med.weekdays.contains(day)) weekdayNames[day - 1],
  ].join(', '),
  MedicationFrequency.monthly => 'Todo dia ${med.monthDay ?? 1}',
};
