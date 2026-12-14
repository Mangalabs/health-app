import 'package:intl/intl.dart';

import '../../core/models/body_goal.dart';
import '../../core/utils/day_utils.dart';
import '../health/dose_plan.dart';
import '../health/health_models.dart';
import 'reminder_models.dart';
import 'reminder_planner.dart';

/// Quantos dias de avisos ficam guardados no aparelho.
const carePlanDays = 30;

/// Das 22 h às 8 h só o remédio toca.
const quietFromHour = 22;
const quietUntilHour = 8;

bool inQuietHours(DateTime at) =>
    at.hour >= quietFromHour || at.hour < quietUntilHour;

/// Um botão de aviso. `water`, `waterInput`, `meal`, `exercise` e `fastStart`
/// viram registro; `open` abre o app; `skip`, `snooze` e `tomorrow` só mexem no
/// próprio aviso.
class CareButton {
  const CareButton(this.label, this.action, [this.value]);

  final String label;
  final String action;
  final String? value;

  Map<String, dynamic> toJson() => {
    'label': label,
    'action': action,
    'value': ?value,
  };
}

/// Um aviso com hora marcada. Um mais novo do mesmo [group] toma o lugar.
class CareNotice {
  const CareNotice({
    required this.group,
    required this.at,
    required this.expire,
    required this.title,
    required this.text,
    required this.open,
    this.gapText,
    this.buttons = const [],
    this.alert = false,
    this.id,
    this.after = const [],
  });

  /// Identidade que não muda quando só o horário muda (avisos do jejum).
  final String? id;

  /// Avisos que o aparelho cria quando o jejum começa pelo botão deste.
  final List<Map<String, dynamic>> after;

  final String group;
  final DateTime at;

  /// Depois disso não vale mais a pena avisar.
  final DateTime expire;
  final String title;

  /// `{water}` vira o total de água do dia.
  final String text;

  /// Texto do treino quando faz 3 dias ou mais; `{gap}` vira o número.
  final String? gapText;

  /// Para onde o app vai quando a pessoa toca no aviso.
  final String open;
  final List<CareButton> buttons;

  /// Aviso de segurança do jejum: salta na tela.
  final bool alert;

  String get key => id ?? '$group|${doseSlot(at)}';

  Map<String, dynamic> toJson() => {
    'key': key,
    'group': group,
    'at': doseSlot(at),
    'expire': doseSlot(expire),
    'title': title,
    'text': text,
    'gapText': ?gapText,
    'open': open,
    'buttons': [for (final button in buttons) button.toJson()],
    'alert': alert,
    if (after.isNotEmpty) 'after': after,
  };
}

/// O cronômetro fixo do jejum em andamento.
class OngoingFast {
  const OngoingFast({required this.start, required this.text});

  final DateTime start;
  final String text;

  Map<String, dynamic> toJson() => {
    'start': start.millisecondsSinceEpoch,
    'text': text,
  };
}

/// Tudo o que o aparelho precisa para avisar sem o app aberto.
class CarePlan {
  const CarePlan({
    required this.owner,
    this.notices = const [],
    this.waterGoal = 2000,
    this.waterByDay = const {},
    this.lastWorkout,
    this.fasting,
  });

  final String owner;
  final List<CareNotice> notices;
  final int waterGoal;
  final Map<String, int> waterByDay;
  final DateTime? lastWorkout;
  final OngoingFast? fasting;

  Map<String, dynamic> toJson() => {
    'owner': owner,
    'waterGoal': waterGoal,
    'water': waterByDay,
    'lastWorkout': ?(lastWorkout == null ? null : dayKey(lastWorkout!)),
    'fasting': ?fasting?.toJson(),
    'notices': [for (final notice in notices) notice.toJson()],
  };
}

/// O que a pessoa já fez, para não avisar de novo.
class CareDone {
  const CareDone({
    this.waterMl = 0,
    this.meals = const {},
    this.exerciseLogged = false,
    this.lastWorkout,
    this.lastWeighIn,
  });

  final int waterMl;
  final Set<MealType> meals;

  /// Hoje já há registro de treino (ou de descanso).
  final bool exerciseLogged;
  final DateTime? lastWorkout;
  final DateTime? lastWeighIn;
}

String _hhmm(int hour, int minute) =>
    '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

DateTime _at(DateTime day, String time) {
  final (hour, minute) = parseTimeOfDay(time) ?? (12, 0);
  return DateTime(day.year, day.month, day.day, hour, minute);
}

DateTime _endOfDay(DateTime day) =>
    DateTime(day.year, day.month, day.day, quietFromHour);

/// Leva um horário calculado para fora do silêncio da noite.
DateTime _awake(DateTime at) {
  if (at.hour < quietUntilHour) {
    return DateTime(at.year, at.month, at.day, quietUntilHour);
  }
  if (at.hour >= quietFromHour) {
    return DateTime(at.year, at.month, at.day + 1, quietUntilHour);
  }
  return at;
}

const _mealTitles = {
  MealType.breakfast: 'Hora do café da manhã',
  MealType.lunch: 'Hora do almoço',
  MealType.dinner: 'Hora do jantar',
  MealType.snack: 'Hora do lanche',
};

/// As refeições do dia: os horários da pessoa ou os da janela do jejum.
List<(MealType, String, String)> _meals(
  ReminderTimes times,
  FastingSchedule? fasting,
) {
  if (fasting == null || fasting.plan.isExtended) {
    return [
      for (final (i, type) in const [
        MealType.breakfast,
        MealType.lunch,
        MealType.dinner,
      ].indexed)
        (type, times.meals[i], _mealTitles[type]!),
    ];
  }
  final used = <MealType>{};
  return [
    for (final (hour, minute, title) in windowMeals(fasting))
      () {
        var type = hour < 11
            ? MealType.breakfast
            : hour < 16
            ? MealType.lunch
            : MealType.dinner;
        if (!used.add(type)) type = MealType.snack;
        // Sem o ponto do fim; o do meio da frase fica.
        final clean = title.endsWith('.')
            ? title.substring(0, title.length - 1)
            : title;
        return (type, _hhmm(hour, minute), clean);
      }(),
  ];
}

const _unwell = CareButton('Não estou bem', 'open', 'unwell');
const _endFast = CareButton('Encerrar', 'open', 'end');
const _goalButtons = [_endFast, CareButton('Em 30 min', 'snooze', '30')];

const _goalTitle = 'Você já pode comer';
const _goalText = 'O tempo do seu plano terminou. Encerre quando comer.';
const _limitTitle = 'Seu jejum chegou a 24 horas';
const _limitEarlyTitle = 'Antes de dormir: como você está?';
const _limitText = 'Coma alguma coisa e encerre o jejum.';

/// Os avisos de meta e de 24 h que o aparelho agenda quando a pessoa toca em
/// Começar com o app fechado.
List<Map<String, dynamic>> _afterStart(int hours) => [
  for (final (group, minutes, title, early, text) in [
    ('fastGoal', hours * 60, _goalTitle, null, _goalText),
    ('fastLimit', 24 * 60, _limitTitle, _limitEarlyTitle, _limitText),
  ])
    {
      'group': group,
      'afterMinutes': minutes,
      'title': title,
      'earlyTitle': ?early,
      'text': text,
      'open': 'fasting',
      'alert': true,
      'buttons': [for (final button in _goalButtons) button.toJson()],
    },
];

List<CareNotice> _fastingNotices(
  FastingSchedule fasting,
  DateTime now,
  List<DateTime> days,
) {
  final start = fasting.activeStart;
  if (start == null) {
    // O app não convida ninguém a começar um jejum de 72 h.
    if (fasting.plan.isExtended) return const [];
    final hours = fasting.plan.hoursWith(fasting.customHours);
    return [
      for (final day in days)
        () {
          var at = DateTime(
            day.year,
            day.month,
            day.day,
            fasting.startHour,
            fasting.startMinute,
          );
          if (inQuietHours(at)) {
            at = DateTime(day.year, day.month, day.day, quietFromHour - 1, 45);
          }
          return CareNotice(
            group: 'fastStart',
            at: at,
            expire: at.add(const Duration(hours: 2)),
            title: 'Seu horário de jejum',
            text: 'Se for jejuar hoje, toque em Começar.',
            open: 'fasting',
            after: _afterStart(hours),
            buttons: [
              CareButton('Começar', 'fastStart', '$hours'),
              const CareButton('Mais tarde', 'snooze', '30'),
              const CareButton('Hoje não', 'skip'),
            ],
          );
        }(),
    ];
  }

  if (fasting.activePlan?.isExtended ?? false) {
    return [
      for (final spec in extendedFastReminders(start, now))
        CareNotice(
          group: 'fastCheck',
          at: spec.at!,
          expire: spec.at!.add(const Duration(hours: 6)),
          title: spec.title,
          text: spec.body,
          open: 'fasting',
          alert: true,
          buttons: spec.id == extendedBreakId
              ? const [_endFast, _unwell]
              : const [CareButton('Estou bem', 'skip'), _unwell],
        ),
    ];
  }

  final hours =
      fasting.targetHours ?? fasting.plan.hoursWith(fasting.customHours);
  CareNotice goal(String group, DateTime at, String title, String text) =>
      CareNotice(
        id: '$group|${doseSlot(start)}|$hours',
        group: group,
        at: at,
        expire: at.add(const Duration(hours: 6)),
        title: title,
        text: text,
        open: 'fasting',
        alert: true,
        buttons: _goalButtons,
      );

  final limit = start.add(const Duration(hours: 24));
  var limitAt = beforeSleep(limit);
  // Já passou das 22 h de hoje: melhor avisar na hora do que não avisar.
  if (!limitAt.isAfter(now)) limitAt = limit;
  return [
    goal(
      'fastGoal',
      _awake(start.add(Duration(hours: hours))),
      _goalTitle,
      _goalText,
    ),
    goal(
      'fastLimit',
      limitAt,
      limitAt.isBefore(limit) ? _limitEarlyTitle : _limitTitle,
      _limitText,
    ),
  ];
}

OngoingFast? _ongoing(FastingSchedule fasting) {
  final start = fasting.activeStart;
  if (start == null) return null;
  final plan = fasting.activePlan ?? fasting.plan;
  final hours = fasting.targetHours ?? plan.hoursWith(fasting.customHours);
  final ready = start.add(Duration(hours: hours));
  return OngoingFast(
    start: start,
    text: plan.isExtended
        ? 'Meta: $hours h · se não estiver bem, coma'
        : 'Meta: $hours h · a partir das ${_hhmm(ready.hour, ready.minute)}',
  );
}

/// O próximo dia do lembrete de peso: o mesmo dia da semana do último registro
/// (segunda-feira para quem nunca registrou), nunca antes de uma semana dele.
DateTime nextWeighDay(DateTime? lastWeighIn, DateTime today) {
  var day = lastWeighIn == null
      ? DateTime(2024, 1, 1) // uma segunda-feira
      : DateTime(lastWeighIn.year, lastWeighIn.month, lastWeighIn.day + 7);
  while (day.isBefore(today)) {
    day = DateTime(day.year, day.month, day.day + 7);
  }
  return day;
}

/// Monta os avisos de água, refeições, treino, peso, jejum e pet. Função pura;
/// o tom é de convite e nenhum texto cobra ou culpa.
CarePlan planCare({
  required String owner,
  required ReminderPrefs prefs,
  required Set<TrackedModule> modules,
  required String petName,
  required DateTime now,
  CareDone done = const CareDone(),
  int waterGoal = 2000,
  FastingSchedule? fasting,
  bool weighing = true,
}) {
  if (!prefs.enabled) return CarePlan(owner: owner);
  bool wants(ReminderKind kind) =>
      prefs.kinds.contains(kind) && kind.availableFor(modules);

  final times = prefs.times;
  final today = DateTime(now.year, now.month, now.day);
  final days = [
    for (var i = 0; i < carePlanDays; i++)
      DateTime(today.year, today.month, today.day + i),
  ];
  final notices = <CareNotice>[];

  if (wants(ReminderKind.water)) {
    final cup = prefs.cupMl;
    final buttons = cup == null
        ? const [
            CareButton('Digitar quanto', 'waterInput'),
            CareButton('Mais tarde', 'snooze', '30'),
          ]
        : [
            CareButton('Bebi $cup ml', 'water', '$cup'),
            const CareButton('Outro valor', 'waterInput'),
            const CareButton('Mais tarde', 'snooze', '30'),
          ];
    final sorted = [...times.water]..sort();
    for (final day in days) {
      if (day == today && done.waterMl >= waterGoal) continue;
      for (var i = 0; i < sorted.length; i++) {
        notices.add(
          CareNotice(
            group: 'water',
            at: _at(day, sorted[i]),
            expire: i + 1 < sorted.length
                ? _at(day, sorted[i + 1])
                : _endOfDay(day),
            title: 'Hora de um golinho de água',
            text: '{water} de ${NumberFormat.decimalPattern('pt_BR').format(waterGoal)} ml hoje.',
            open: 'water',
            buttons: buttons,
          ),
        );
      }
    }
  }

  // Durante um jejum prolongado não faz sentido lembrar de refeição.
  final extendedNow =
      fasting?.activeStart != null &&
      (fasting?.activePlan?.isExtended ?? false);
  if (wants(ReminderKind.meals) && !extendedNow) {
    final meals = _meals(times, fasting);
    for (final day in days) {
      for (var i = 0; i < meals.length; i++) {
        final (type, time, title) = meals[i];
        if (day == today && done.meals.contains(type)) continue;
        final at = _at(day, time);
        final next = i + 1 < meals.length ? _at(day, meals[i + 1].$2) : null;
        notices.add(
          CareNotice(
            group: 'meal',
            at: at,
            expire: next != null && next.isAfter(at) ? next : _endOfDay(day),
            title: title,
            text: 'Quando comer, é só marcar. Sem contar nada.',
            open: 'meals',
            buttons: [
              CareButton('Comi', 'meal', type.api),
              const CareButton('Mais tarde', 'snooze', '30'),
              const CareButton('Pular', 'skip'),
            ],
          ),
        );
      }
    }
  }

  if (wants(ReminderKind.exercise)) {
    const buttons = [
      CareButton('Já treinei', 'exercise', 'true'),
      CareButton('Mais tarde', 'snooze', '30'),
      CareButton('Hoje é descanso', 'exercise', 'false'),
    ];
    const gap = 'Faz {gap} dias desde o último treino. 10 minutos já valem.';
    for (final day in days) {
      if (day == today && done.exerciseLogged) continue;
      final first = _at(day, times.exercise);
      final last = _at(day, times.exerciseLast);
      final hasLast = last.isAfter(first);
      notices.add(
        CareNotice(
          group: 'exercise',
          at: first,
          expire: hasLast ? last : _endOfDay(day),
          title: 'Que tal se mexer um pouquinho?',
          text: 'Do seu jeito e no seu ritmo. Qualquer movimento conta.',
          gapText: gap,
          open: 'exercise',
          buttons: buttons,
        ),
      );
      if (hasLast) {
        notices.add(
          CareNotice(
            group: 'exercise',
            at: last,
            expire: _endOfDay(day),
            title: 'Última chamada de hoje',
            text: 'Ainda dá tempo de 10 minutinhos. Descansar também vale.',
            gapText: gap,
            open: 'exercise',
            buttons: buttons,
          ),
        );
      }
    }
  }

  if (wants(ReminderKind.weight) && weighing) {
    var day = nextWeighDay(done.lastWeighIn, today);
    while (!day.isAfter(days.last)) {
      notices.add(
        CareNotice(
          group: 'weight',
          at: _at(day, times.weight),
          expire: _endOfDay(day),
          title: 'Registro da semana',
          text: 'Quando quiser, anote no app. Uma vez por semana basta.',
          open: 'weight',
          buttons: const [
            CareButton('Registrar', 'open', 'weight'),
            CareButton('Amanhã', 'tomorrow'),
          ],
        ),
      );
      day = DateTime(day.year, day.month, day.day + 7);
    }
  }

  final wantsFasting = fasting != null && wants(ReminderKind.fasting);
  if (wantsFasting) {
    notices.addAll(_fastingNotices(fasting, now, days));
  }

  if (wants(ReminderKind.pet)) {
    final name = petName.trim().isEmpty ? 'seu pet' : petName.trim();
    for (final day in days) {
      notices.add(
        CareNotice(
          group: 'pet',
          at: _at(day, times.pet),
          expire: _endOfDay(day),
          title: 'Um oizinho de $name',
          text: 'Passe para ver como $name está hoje.',
          open: 'pet',
        ),
      );
    }
  }

  // Só o jejum (segurança) pode passar do silêncio da noite.
  notices.removeWhere((n) => !n.alert && inQuietHours(n.at));

  // No mesmo minuto, o pet vem por último: se algo já avisou, ele não avisa.
  notices.sort((a, b) {
    final byTime = a.at.compareTo(b.at);
    if (byTime != 0) return byTime;
    return (a.group == 'pet' ? 1 : 0) - (b.group == 'pet' ? 1 : 0);
  });

  return CarePlan(
    owner: owner,
    notices: notices,
    waterGoal: waterGoal,
    waterByDay: {dayKey(today): done.waterMl},
    lastWorkout: done.lastWorkout,
    fasting: wantsFasting ? _ongoing(fasting) : null,
  );
}
