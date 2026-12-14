import '../../core/models/fasting_plan.dart';

/// Um jejum, em andamento (sem [endedAt]) ou encerrado.
class Fast {
  const Fast({
    required this.id,
    required this.plan,
    required this.targetHours,
    required this.startedAt,
    this.endedAt,
    this.metTarget = false,
    this.overLimit = false,
    this.xp = 0,
  });

  final String id;
  final FastingPlan plan;
  final int targetHours;
  final DateTime startedAt;
  final DateTime? endedAt;
  final bool metTarget;
  final bool overLimit;

  /// XP que este jejum rendeu (negativo quando passou do limite).
  final int xp;

  String get label => plan.labelFor(targetHours);

  Duration duration(DateTime now) => (endedAt ?? now).difference(startedAt);

  static Fast? tryParse(Object? json) {
    if (json is! Map) return null;
    final startedAt = DateTime.tryParse(json['startedAt'] as String? ?? '');
    final plan = FastingPlan.fromApi(json['plan'] as String?);
    if (startedAt == null || plan == null) return null;
    return Fast(
      id: json['id'] as String,
      plan: plan,
      targetHours: (json['targetHours'] as num?)?.toInt() ?? plan.hours,
      startedAt: startedAt.toLocal(),
      endedAt: DateTime.tryParse(json['endedAt'] as String? ?? '')?.toLocal(),
      metTarget: (json['metTarget'] as bool?) ?? false,
      overLimit: (json['overLimit'] as bool?) ?? false,
      xp: (json['xp'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Limites e prêmios que o servidor aplica.
class FastingRules {
  const FastingRules({
    this.maxHours = 24,
    this.penaltyPerHour = 10,
    this.maxPenalty = 100,
    this.rewardXp = 30,
    this.rewardCoins = 5,
    this.rewardWindowDays = 7,
    this.extendedHours = 72,
    this.extendedIntervalDays = 30,
  });

  final int maxHours;
  final int penaltyPerHour;
  final int maxPenalty;
  final int rewardXp;
  final int rewardCoins;
  final int rewardWindowDays;
  final int extendedHours;
  final int extendedIntervalDays;

  /// A partir de quantas horas este jejum tira pontos.
  int limitFor(FastingPlan plan) => plan.isExtended ? extendedHours : maxHours;

  factory FastingRules.fromJson(Map<String, dynamic> json) {
    const d = FastingRules();
    int read(String key, int fallback) =>
        (json[key] as num?)?.toInt() ?? fallback;
    return FastingRules(
      maxHours: read('maxHours', d.maxHours),
      penaltyPerHour: read('penaltyPerHour', d.penaltyPerHour),
      maxPenalty: read('maxPenalty', d.maxPenalty),
      rewardXp: read('rewardXp', d.rewardXp),
      rewardCoins: read('rewardCoins', d.rewardCoins),
      rewardWindowDays: read('rewardWindowDays', d.rewardWindowDays),
      extendedHours: read('extendedHours', d.extendedHours),
      extendedIntervalDays: read(
        'extendedIntervalDays',
        d.extendedIntervalDays,
      ),
    );
  }
}

/// Plano por dia da semana (1 segunda ... 7 domingo), como vem da API.
Map<int, FastingPlan> parseWeekPlan(Object? json) => {
  if (json is Map)
    for (final entry in json.entries)
      if (int.tryParse('${entry.key}') case final int day when day >= 1)
        if (FastingPlan.fromApi('${entry.value}') case final FastingPlan plan)
          day: plan,
};

class FastingOverview {
  const FastingOverview({
    this.available = true,
    this.unavailableReason,
    this.plan = FastingPlan.f16,
    FastingPlan? todayPlan,
    this.customHours = 16,
    this.weekPlan = const {},
    this.extendedAvailableFrom,
    this.startTime = '20:00',
    this.active,
    this.history = const [],
    this.streakDays = 0,
    this.rules = const FastingRules(),
    this.xpChange = 0,
    this.coinsChange = 0,
    this.changedId,
  }) : todayPlan = todayPlan ?? plan;

  /// false para quem não pode jejuar pelo app.
  final bool available;
  final String? unavailableReason;

  /// Plano padrão e o que vale hoje (pode vir do plano da semana).
  final FastingPlan plan;
  final FastingPlan todayPlan;
  final int customHours;
  final Map<int, FastingPlan> weekPlan;

  /// Quando outro jejum de 72 h fica liberado; null = já está.
  final DateTime? extendedAvailableFrom;
  final String startTime;
  final Fast? active;
  final List<Fast> history;
  final int streakDays;
  final FastingRules rules;

  /// O que a última ação rendeu ou tirou, e em qual jejum.
  final int xpChange;
  final int coinsChange;
  final String? changedId;

  Fast? find(String? id) {
    for (final fast in [?active, ...history]) {
      if (fast.id == id) return fast;
    }
    return null;
  }

  factory FastingOverview.fromJson(Map<String, dynamic> json) {
    final result = json['result'] as Map?;
    return FastingOverview(
      available: (json['available'] as bool?) ?? true,
      unavailableReason: json['unavailableReason'] as String?,
      plan: FastingPlan.fromApi(json['plan'] as String?) ?? FastingPlan.f16,
      todayPlan: FastingPlan.fromApi(json['todayPlan'] as String?),
      customHours: (json['customHours'] as num?)?.toInt() ?? 16,
      weekPlan: parseWeekPlan(json['weekPlan']),
      extendedAvailableFrom: DateTime.tryParse(
        json['extendedAvailableFrom'] as String? ?? '',
      )?.toLocal(),
      startTime: (json['startTime'] as String?) ?? '20:00',
      active: Fast.tryParse(json['active']),
      history: [
        for (final item in (json['history'] as List?) ?? const [])
          ?Fast.tryParse(item),
      ],
      streakDays: (json['streakDays'] as num?)?.toInt() ?? 0,
      rules: FastingRules.fromJson(
        Map<String, dynamic>.from((json['rules'] as Map?) ?? const {}),
      ),
      xpChange: (result?['xp'] as num?)?.toInt() ?? 0,
      coinsChange: (result?['coins'] as num?)?.toInt() ?? 0,
      changedId: result?['fastId'] as String?,
    );
  }
}

/// Os números do painel, sobre todos os jejuns encerrados.
class FastingStats {
  const FastingStats({
    this.totalFasts = 0,
    this.totalHours = 0,
    this.longestHours = 0,
    this.averageHours = 0,
    this.daysFasted = 0,
    this.streakDays = 0,
    this.hoursByDay = const {},
  });

  final int totalFasts;
  final double totalHours;
  final double longestHours;
  final double averageHours;
  final int daysFasted;
  final int streakDays;

  /// Horas jejuadas por dia (`yyyy-MM-dd`) no último ano.
  final Map<String, double> hoursByDay;

  factory FastingStats.fromJson(Map<String, dynamic> json) {
    double read(String key) => (json[key] as num?)?.toDouble() ?? 0;
    return FastingStats(
      totalFasts: read('totalFasts').round(),
      totalHours: read('totalHours'),
      longestHours: read('longestHours'),
      averageHours: read('averageHours'),
      daysFasted: read('daysFasted').round(),
      streakDays: read('streakDays').round(),
      hoursByDay: {
        for (final item in (json['days'] as List?) ?? const [])
          if (item is Map)
            item['day'] as String: (item['hours'] as num).toDouble(),
      },
    );
  }
}

/// Como a pessoa se sentiu, numa anotação do diário.
enum Mood {
  great('GREAT', '😄', 'Ótimo'),
  good('GOOD', '🙂', 'Bem'),
  ok('OK', '😐', 'Mais ou menos'),
  bad('BAD', '😕', 'Mal');

  const Mood(this.api, this.emoji, this.label);

  final String api;
  final String emoji;
  final String label;

  static Mood? fromApi(Object? value) {
    for (final mood in values) {
      if (mood.api == value) return mood;
    }
    return null;
  }
}

class JournalNote {
  const JournalNote({required this.id, required this.text, this.mood});

  final String id;
  final String text;
  final Mood? mood;

  static JournalNote fromJson(Map<String, dynamic> json) => JournalNote(
    id: json['id'] as String,
    text: (json['text'] as String?) ?? '',
    mood: Mood.fromApi(json['mood']),
  );
}

/// "16h 05min"; com [seconds], "16:05:09" para o cronômetro.
String formatDuration(Duration d, {bool seconds = false}) {
  final total = d.isNegative ? Duration.zero : d;
  String two(int n) => n.toString().padLeft(2, '0');
  final hours = total.inHours;
  final minutes = total.inMinutes % 60;
  if (seconds) {
    return '${two(hours)}:${two(minutes)}:${two(total.inSeconds % 60)}';
  }
  return '${hours}h ${two(minutes)}min';
}

/// Curto, como no anel: "45m", "16h 5m", "2d 23h 59m".
String formatShort(Duration d) {
  final total = d.isNegative ? Duration.zero : d;
  final minutes = total.inMinutes % 60;
  if (total.inDays > 0) {
    return '${total.inDays}d ${total.inHours % 24}h ${minutes}m';
  }
  if (total.inHours > 0) return '${total.inHours}h ${minutes}m';
  return '${minutes}m';
}

String formatClock(DateTime time) =>
    '${time.hour.toString().padLeft(2, '0')}:'
    '${time.minute.toString().padLeft(2, '0')}';

const weekdayShort = ['seg', 'ter', 'qua', 'qui', 'sex', 'sáb', 'dom'];
const monthShort = [
  'jan',
  'fev',
  'mar',
  'abr',
  'mai',
  'jun',
  'jul',
  'ago',
  'set',
  'out',
  'nov',
  'dez',
];

/// "Hoje", "Ontem", "Amanhã" ou "qui, 10/12".
String formatDay(DateTime day, {required DateTime now}) {
  final diff = DateTime.utc(
    day.year,
    day.month,
    day.day,
  ).difference(DateTime.utc(now.year, now.month, now.day)).inDays;
  return switch (diff) {
    0 => 'Hoje',
    -1 => 'Ontem',
    1 => 'Amanhã',
    _ =>
      '${weekdayShort[day.weekday - 1]}, ${day.day.toString().padLeft(2, '0')}/'
          '${day.month.toString().padLeft(2, '0')}',
  };
}

/// "Hoje às 20:00".
String formatMoment(DateTime time, {required DateTime now}) =>
    '${formatDay(time, now: now)} às ${formatClock(time)}';

/// Recado depois de encerrar ou corrigir um jejum, sem tom de cobrança.
(String, String?) fastResultMessage(FastingOverview result) {
  final fast = result.find(result.changedId);
  if (result.xpChange < 0) {
    final limit = result.rules.limitFor(fast?.plan ?? FastingPlan.f16);
    return (
      'Passou de $limit h: ${result.xpChange} XP',
      'Se o horário estiver errado, é só corrigir no diário.',
    );
  }
  if (result.xpChange > 0 || result.coinsChange > 0) {
    final coins = result.coinsChange > 0
        ? ' e +${result.coinsChange} moedas'
        : '';
    return ('Jejum cumprido!', '+${result.xpChange} XP$coins');
  }
  return ('Jejum registrado', null);
}
