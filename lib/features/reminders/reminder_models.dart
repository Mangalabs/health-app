import 'package:flutter/material.dart';

import '../../core/models/body_goal.dart';
import '../../core/models/fasting_plan.dart';
import '../health/health_models.dart';

export '../health/dose_plan.dart' show parseTimeOfDay;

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
  weight(
    'Peso',
    'Uma vez por semana',
    Icons.monitor_weight_outlined,
    TrackedModule.weight,
  ),
  fasting(
    'Jejum',
    'Na hora de começar e na de comer',
    Icons.hourglass_bottom_rounded,
    TrackedModule.fasting,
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

/// O que o jejum muda nos lembretes.
class FastingSchedule {
  const FastingSchedule({
    required this.plan,
    required this.startHour,
    required this.startMinute,
    this.activeStart,
    this.targetHours,
    this.activePlan,
    this.customHours = 16,
  });

  /// Plano de hoje, e o do jejum em andamento.
  final FastingPlan plan;
  final FastingPlan? activePlan;
  final int customHours;

  /// Quando a pessoa costuma começar.
  final int startHour;
  final int startMinute;

  /// Jejum em andamento, se houver.
  final DateTime? activeStart;
  final int? targetHours;
}

/// Um lembrete: toda vez que der [hour]:[minute], ou só na próxima, com [once].
class ReminderSpec {
  const ReminderSpec({
    required this.id,
    required this.kind,
    required this.hour,
    required this.minute,
    required this.title,
    required this.body,
    this.once = false,
    this.at,
  });

  final bool once;

  /// Data certa, para avisos a mais de um dia de distância.
  final DateTime? at;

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

/// Horários escolhidos para os avisos (`HH:MM`).
class ReminderTimes {
  const ReminderTimes({
    this.water = const ['10:00', '14:30', '18:30'],
    this.meals = const ['08:00', '12:30', '19:30'],
    this.exercise = '19:00',
    this.exerciseLast = '21:30',
    this.weight = '09:00',
    this.pet = '20:30',
  });

  final List<String> water;

  /// Café da manhã, almoço e jantar.
  final List<String> meals;

  /// Lembrete do treino e a última chamada do dia.
  final String exercise;
  final String exerciseLast;
  final String weight;
  final String pet;

  ReminderTimes copyWith({
    List<String>? water,
    List<String>? meals,
    String? exercise,
    String? exerciseLast,
    String? weight,
    String? pet,
  }) => ReminderTimes(
    water: water ?? this.water,
    meals: meals ?? this.meals,
    exercise: exercise ?? this.exercise,
    exerciseLast: exerciseLast ?? this.exerciseLast,
    weight: weight ?? this.weight,
    pet: pet ?? this.pet,
  );

  Map<String, dynamic> toJson() => {
    'water': water,
    'meals': meals,
    'exercise': exercise,
    'exerciseLast': exerciseLast,
    'weight': weight,
    'pet': pet,
  };

  factory ReminderTimes.fromJson(Map<String, dynamic> json) {
    const d = ReminderTimes();
    final water = (json['water'] as List?)?.whereType<String>().toList();
    final meals = (json['meals'] as List?)?.whereType<String>().toList();
    return ReminderTimes(
      water: water == null || water.isEmpty ? d.water : water,
      meals: meals?.length == 3 ? meals! : d.meals,
      exercise: json['exercise'] as String? ?? d.exercise,
      exerciseLast: json['exerciseLast'] as String? ?? d.exerciseLast,
      weight: json['weight'] as String? ?? d.weight,
      pet: json['pet'] as String? ?? d.pet,
    );
  }
}

class ReminderPrefs {
  const ReminderPrefs({
    this.enabled = false,
    this.kinds = const {},
    this.times = const ReminderTimes(),
    this.cupMl,
  });

  final bool enabled;
  final Set<ReminderKind> kinds;
  final ReminderTimes times;

  /// O copo da pessoa; nulo até ela escolher (não há padrão).
  final int? cupMl;

  static const off = ReminderPrefs();

  ReminderPrefs copyWith({
    bool? enabled,
    Set<ReminderKind>? kinds,
    ReminderTimes? times,
    int? cupMl,
  }) => ReminderPrefs(
    enabled: enabled ?? this.enabled,
    kinds: kinds ?? this.kinds,
    times: times ?? this.times,
    cupMl: cupMl ?? this.cupMl,
  );
}

typedef MedicationList = List<Medication>;
