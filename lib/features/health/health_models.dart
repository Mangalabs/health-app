import 'package:flutter/material.dart' show IconData, Icons;

/// Os `Decimal` do Prisma chegam como string no JSON.
double _toDouble(Object? value) => switch (value) {
      num n => n.toDouble(),
      String s => double.tryParse(s) ?? 0,
      _ => 0,
    };

/// De quanto em quanto tempo o remédio é tomado.
enum MedicationFrequency {
  daily('DAILY', 'Todo dia'),
  weekly('WEEKLY', 'Dias da semana'),
  monthly('MONTHLY', 'Todo mês');

  const MedicationFrequency(this.api, this.label);
  final String api;
  final String label;

  static MedicationFrequency fromApi(String? value) => values.firstWhere(
        (f) => f.api == value,
        orElse: () => MedicationFrequency.daily,
      );
}

class Medication {
  const Medication({
    required this.id,
    required this.name,
    required this.dosage,
    required this.stockCount,
    required this.timeOfDay,
    this._times,
    this.frequency = MedicationFrequency.daily,
    this.weekdays = const {},
    this.monthDay,
    this.scheduledSince,
  });

  final String id;
  final String name;
  final String dosage;
  final int stockCount;

  /// Primeiro horário, `HH:MM`.
  final String timeOfDay;

  final List<String>? _times;

  /// Todos os horários do dia.
  List<String> get times {
    final list = _times;
    return list == null || list.isEmpty ? [timeOfDay] : list;
  }

  final MedicationFrequency frequency;

  /// Semanal: 1 = segunda ... 7 = domingo.
  final Set<int> weekdays;

  /// Mensal: dia do mês.
  final int? monthDay;

  /// Desde quando vale a agenda atual; antes disso não há o que lembrar.
  final DateTime? scheduledSince;

  factory Medication.fromJson(Map<String, dynamic> json) => Medication(
        id: json['id'] as String,
        name: (json['name'] as String?) ?? '',
        dosage: (json['dosage'] as String?) ?? '',
        stockCount: (json['stockCount'] as num?)?.toInt() ?? 0,
        timeOfDay: (json['timeOfDay'] as String?) ?? '08:00',
        times: (json['times'] as List?)?.whereType<String>().toList(),
        frequency: MedicationFrequency.fromApi(json['frequency'] as String?),
        weekdays: {
          ...?(json['weekdays'] as List?)?.whereType<num>().map((d) => d.toInt()),
        },
        monthDay: (json['monthDay'] as num?)?.toInt(),
        scheduledSince:
            DateTime.tryParse((json['scheduledSince'] as String?) ?? '')
                ?.toLocal(),
      );
}

/// "Sem estoque", "1 restante" ou "N restantes".
String stockLabel(int count) => switch (count) {
      0 => 'Sem estoque',
      1 => '1 restante',
      _ => '$count restantes',
    };

enum MedicationStatus {
  taken('TAKEN'),
  skipped('SKIPPED'),
  missed('MISSED');

  const MedicationStatus(this.api);
  final String api;

  static MedicationStatus? parse(String? value) {
    for (final status in values) {
      if (status.api == value) return status;
    }
    return null;
  }
}

class MedicationLog {
  const MedicationLog({
    required this.id,
    required this.medicationId,
    required this.status,
    required this.loggedAt,
    this.scheduledFor,
  });

  final String id;
  final String medicationId;
  final MedicationStatus status;
  final DateTime loggedAt;

  /// Dose respondida (`2026-12-14T08:00`); registros antigos não têm.
  final String? scheduledFor;

  static MedicationLog? tryParse(Map<String, dynamic> json) {
    final status = MedicationStatus.parse(json['status'] as String?);
    final loggedAt = DateTime.tryParse((json['loggedAt'] as String?) ?? '');
    if (status == null || loggedAt == null) return null;
    return MedicationLog(
      id: json['id'] as String,
      medicationId: json['medicationId'] as String,
      status: status,
      loggedAt: loggedAt,
      scheduledFor: json['scheduledFor'] as String?,
    );
  }
}

/// Tipo de refeição marcada. O app só registra que a pessoa comeu.
enum MealType {
  breakfast('BREAKFAST', 'Café da manhã', Icons.free_breakfast_outlined),
  lunch('LUNCH', 'Almoço', Icons.lunch_dining_outlined),
  dinner('DINNER', 'Jantar', Icons.dinner_dining_outlined),
  snack('SNACK', 'Lanche', Icons.cookie_outlined);

  const MealType(this.api, this.label, this.icon);
  final String api;
  final String label;
  final IconData icon;

  static MealType? fromApi(String? value) {
    for (final type in values) {
      if (type.api == value) return type;
    }
    return null;
  }
}

class MealLog {
  const MealLog({required this.id, required this.type, required this.loggedAt});

  final String id;
  final MealType type;
  final DateTime loggedAt;

  static MealLog? tryParse(Map<String, dynamic> json) {
    final type = MealType.fromApi(json['mealType'] as String?);
    final loggedAt = DateTime.tryParse((json['loggedAt'] as String?) ?? '');
    final id = json['id'] as String?;
    if (type == null || loggedAt == null || id == null) return null;
    return MealLog(id: id, type: type, loggedAt: loggedAt);
  }
}

class WeightLog {
  const WeightLog({
    required this.id,
    required this.weightKg,
    required this.loggedAt,
  });

  final String id;
  final double weightKg;
  final DateTime loggedAt;

  static WeightLog? tryParse(Map<String, dynamic> json) {
    final loggedAt = DateTime.tryParse((json['loggedAt'] as String?) ?? '');
    if (loggedAt == null) return null;
    return WeightLog(
      id: json['id'] as String,
      weightKg: _toDouble(json['weightKg']),
      loggedAt: loggedAt,
    );
  }
}

class ExerciseLog {
  const ExerciseLog({required this.didExercise, this.durationMinutes});

  final bool didExercise;
  final int? durationMinutes;

  factory ExerciseLog.fromJson(Map<String, dynamic> json) => ExerciseLog(
        didExercise: json['didExercise'] as bool? ?? false,
        durationMinutes: (json['durationMinutes'] as num?)?.toInt(),
      );
}

/// Resposta de `GET /gamification/status`.
class GamificationStatus {
  const GamificationStatus({
    required this.totalXp,
    required this.level,
    required this.xpIntoLevel,
    required this.nextLevelGoal,
    required this.progressPercentage,
    required this.streakDays,
    required this.maxStreakDays,
    this.coins = 0,
  });

  final int totalXp;
  final int level;
  final int xpIntoLevel;
  final int nextLevelGoal;
  final int progressPercentage;
  final int streakDays;
  final int maxStreakDays;
  final int coins;

  factory GamificationStatus.fromJson(Map<String, dynamic> json) {
    int read(String key, [int fallback = 0]) =>
        (json[key] as num?)?.toInt() ?? fallback;
    return GamificationStatus(
      totalXp: read('totalXp'),
      level: read('level', 1),
      xpIntoLevel: read('xpIntoLevel'),
      nextLevelGoal: read('nextLevelGoal', 100),
      progressPercentage: read('progressPercentage'),
      streakDays: read('streakDays'),
      maxStreakDays: read('maxStreakDays'),
      coins: read('coins'),
    );
  }
}
