import '../../core/models/body_goal.dart';

double _toDouble(Object? value) => switch (value) {
  num n => n.toDouble(),
  String s => double.tryParse(s) ?? 0,
  _ => 0,
};

enum DailyTaskKey {
  hydration('hydration', 'Água', TrackedModule.hydration),
  medication('medication', 'Remédios', TrackedModule.medication),
  exercise('exercise', 'Exercício', TrackedModule.exercise),
  meals('meals', 'Refeições', TrackedModule.meals);

  const DailyTaskKey(this.api, this.label, this.module);
  final String api;
  final String label;
  final TrackedModule module;

  static DailyTaskKey? fromApi(String? value) {
    for (final key in values) {
      if (key.api == value) return key;
    }
    return null;
  }
}

/// Uma tarefa da meta do dia (ex.: água 1500 de 2000 ml).
class DailyTask {
  const DailyTask({
    required this.key,
    required this.current,
    required this.target,
    required this.done,
  });

  final DailyTaskKey key;
  final int current;
  final int target;
  final bool done;

  double get progress =>
      target <= 0 ? 0 : (current / target).clamp(0, 1).toDouble();

  static DailyTask? tryParse(Map<String, dynamic> json) {
    final key = DailyTaskKey.fromApi(json['key'] as String?);
    if (key == null) return null;
    return DailyTask(
      key: key,
      current: (json['current'] as num?)?.toInt() ?? 0,
      target: (json['target'] as num?)?.toInt() ?? 0,
      done: (json['done'] as bool?) ?? false,
    );
  }
}

/// A meta do dia: o que a pessoa escolheu acompanhar, o quanto já fez, a
/// sequência e se pode pedir um dia de descanso.
class DailyGoal {
  const DailyGoal({
    required this.dayKey,
    required this.tasks,
    required this.complete,
    required this.minimumMet,
    required this.restDay,
    required this.restDayAvailable,
    required this.xpToday,
    required this.xpCap,
    required this.coinsToday,
    required this.coins,
    required this.streakDays,
  });

  final String dayKey;
  final List<DailyTask> tasks;
  final bool complete;
  final bool minimumMet;
  final bool restDay;
  final bool restDayAvailable;
  final int xpToday;
  final int xpCap;
  final int coinsToday;
  final int coins;
  final int streakDays;

  int get doneCount => tasks.where((t) => t.done).length;

  factory DailyGoal.fromJson(Map<String, dynamic> json) => DailyGoal(
    dayKey: (json['dayKey'] as String?) ?? '',
    tasks: [
      for (final t in (json['tasks'] as List?) ?? const [])
        ?DailyTask.tryParse(Map<String, dynamic>.from(t as Map)),
    ],
    complete: (json['complete'] as bool?) ?? false,
    minimumMet: (json['minimumMet'] as bool?) ?? false,
    restDay: (json['restDay'] as bool?) ?? false,
    restDayAvailable: (json['restDayAvailable'] as bool?) ?? false,
    xpToday: (json['xpToday'] as num?)?.toInt() ?? 0,
    xpCap: (json['xpCap'] as num?)?.toInt() ?? 150,
    coinsToday: (json['coinsToday'] as num?)?.toInt() ?? 0,
    coins: (json['coins'] as num?)?.toInt() ?? 0,
    streakDays: (json['streakDays'] as num?)?.toInt() ?? 0,
  );
}

/// Um dia do histórico: quantas tarefas da meta foram feitas.
class ActivityDay {
  const ActivityDay({
    required this.dayKey,
    required this.tasksTotal,
    required this.tasksDone,
    required this.anyHabit,
    required this.restDay,
    this.tasks = const [],
  });

  final String dayKey;
  final int tasksTotal;
  final int tasksDone;
  final bool anyHabit;
  final bool restDay;

  /// Detalhe de cada tarefa do dia (água em ml, doses, treino).
  final List<DailyTask> tasks;

  bool get complete => tasksTotal > 0 && tasksDone >= tasksTotal;

  /// A tarefa [key] nesse dia, se ela existia.
  DailyTask? task(DailyTaskKey key) {
    for (final t in tasks) {
      if (t.key == key) return t;
    }
    return null;
  }

  static ActivityDay? tryParse(Map<String, dynamic> json) {
    final key = json['dayKey'] as String?;
    if (key == null) return null;
    return ActivityDay(
      dayKey: key,
      tasksTotal: (json['tasksTotal'] as num?)?.toInt() ?? 0,
      tasksDone: (json['tasksDone'] as num?)?.toInt() ?? 0,
      anyHabit: (json['anyHabit'] as bool?) ?? false,
      restDay: (json['restDay'] as bool?) ?? false,
      tasks: [
        for (final t in (json['tasks'] as List?) ?? const [])
          ?DailyTask.tryParse(Map<String, dynamic>.from(t as Map)),
      ],
    );
  }
}

/// Resposta de `GET /goals/history`: dias do mais antigo ao de hoje e há
/// quantos dias a pessoa não registra nada (null = nunca registrou).
class ActivityHistory {
  const ActivityHistory({required this.days, required this.daysSinceActivity});

  final List<ActivityDay> days;
  final int? daysSinceActivity;

  static const empty = ActivityHistory(days: [], daysSinceActivity: null);

  factory ActivityHistory.fromJson(Map<String, dynamic> json) =>
      ActivityHistory(
        days: [
          for (final d in (json['days'] as List?) ?? const [])
            ?ActivityDay.tryParse(Map<String, dynamic>.from(d as Map)),
        ],
        daysSinceActivity: (json['daysSinceActivity'] as num?)?.toInt(),
      );
}

enum GoalKind { weight, weeklyWorkouts }

enum GoalDirection { lose, gain, maintain }

class GoalCheckpoint {
  const GoalCheckpoint({required this.value, required this.achievedAt});
  final double value;
  final DateTime? achievedAt;
}

/// Meta de longo prazo (peso com degraus, treinos por semana).
class Goal {
  const Goal({
    required this.id,
    required this.kind,
    required this.direction,
    required this.achieved,
    required this.startValue,
    required this.targetValue,
    required this.rewardTarget,
    required this.checkpoints,
  });

  final String id;
  final GoalKind kind;
  final GoalDirection direction;
  final bool achieved;
  final double startValue;
  final double targetValue;

  /// Alvo que dá recompensa (o piso de saúde, quando o alvo fica abaixo dele).
  final double rewardTarget;
  final List<GoalCheckpoint> checkpoints;

  static Goal? tryParse(Map<String, dynamic> json) {
    final kind = switch (json['type']) {
      'WEIGHT' => GoalKind.weight,
      'WEEKLY_WORKOUTS' => GoalKind.weeklyWorkouts,
      _ => null,
    };
    if (kind == null) return null;
    return Goal(
      id: json['id'] as String,
      kind: kind,
      direction: switch (json['direction']) {
        'LOSE' => GoalDirection.lose,
        'GAIN' => GoalDirection.gain,
        _ => GoalDirection.maintain,
      },
      achieved: json['status'] == 'ACHIEVED',
      startValue: _toDouble(json['startValue']),
      targetValue: _toDouble(json['targetValue']),
      rewardTarget: _toDouble(json['rewardTarget']),
      checkpoints: [
        for (final c in (json['checkpoints'] as List?) ?? const [])
          GoalCheckpoint(
            value: _toDouble((c as Map)['value']),
            achievedAt: DateTime.tryParse((c['achievedAt'] as String?) ?? ''),
          ),
      ],
    );
  }
}

/// O servidor recusou um alvo abaixo do piso de saúde e quer confirmação.
class TargetBelowFloor implements Exception {
  const TargetBelowFloor(this.floorKg, this.message);
  final double floorKg;
  final String message;
}
