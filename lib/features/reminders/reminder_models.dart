import 'package:flutter/material.dart';

import '../../core/models/body_goal.dart';
import '../health/health_models.dart';

/// O que o app pode lembrar. Cada tipo só vale se o módulo correspondente
/// estiver ativo (o pet vale sempre).
enum ReminderKind {
  water(
    'Água',
    '10:00, 14:30 e 18:30',
    Icons.water_drop_outlined,
    TrackedModule.hydration,
  ),
  medication(
    'Remédios',
    'No horário de cada remédio',
    Icons.medication_outlined,
    TrackedModule.medication,
  ),
  meals(
    'Refeições',
    '08:00, 12:30 e 19:30',
    Icons.restaurant_outlined,
    TrackedModule.meals,
  ),
  exercise(
    'Exercício',
    '18:00',
    Icons.fitness_center,
    TrackedModule.exercise,
  ),
  pet('Seu pet', '20:30', Icons.pets_rounded, null);

  const ReminderKind(this.label, this.when, this.icon, this.module);

  final String label;

  /// Texto curto dos horários, para a tela de ajustes.
  final String when;
  final IconData icon;
  final TrackedModule? module;

  static ReminderKind? fromName(String? name) {
    for (final kind in values) {
      if (kind.name == name) return kind;
    }
    return null;
  }

  bool availableFor(Set<TrackedModule> modules) =>
      module == null || modules.contains(module);
}

/// Um lembrete diário: toda vez que der [hour]:[minute].
class ReminderSpec {
  const ReminderSpec({
    required this.id,
    required this.kind,
    required this.hour,
    required this.minute,
    required this.title,
    required this.body,
  });

  final int id;
  final ReminderKind kind;
  final int hour;
  final int minute;
  final String title;
  final String body;

  String get time =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

  @override
  String toString() => '$id $kind $time $title';
}

class ReminderPrefs {
  const ReminderPrefs({this.enabled = false, this.kinds = const {}});

  final bool enabled;
  final Set<ReminderKind> kinds;

  static const off = ReminderPrefs();

  ReminderPrefs copyWith({bool? enabled, Set<ReminderKind>? kinds}) =>
      ReminderPrefs(
        enabled: enabled ?? this.enabled,
        kinds: kinds ?? this.kinds,
      );
}

/// Remédios com horário válido (`HH:MM`), usados para agendar.
(int, int)? parseTimeOfDay(String raw) {
  final match = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(raw.trim());
  if (match == null) return null;
  final hour = int.parse(match.group(1)!);
  final minute = int.parse(match.group(2)!);
  if (hour > 23 || minute > 59) return null;
  return (hour, minute);
}

typedef MedicationList = List<Medication>;
