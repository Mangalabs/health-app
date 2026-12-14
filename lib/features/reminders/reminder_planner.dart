import '../../core/models/body_goal.dart';
import '../health/dose_plan.dart';
import '../health/health_models.dart';
import 'medication_plan.dart';
import 'reminder_models.dart';

const _maxMedicationReminders = 40;

const _usualMeals = [
  (8, 0, 'Bom dia! Hora do café da manhã.'),
  (12, 30, 'Hora do almoço.'),
  (19, 30, 'Hora do jantar.'),
];

/// Com jejum, as refeições são lembradas só dentro da janela de alimentação.
List<(int, int, String)> windowMeals(FastingSchedule fasting) {
  // Plano prolongado só escolhido (sem jejum rodando) não muda o dia.
  if (fasting.plan.isExtended) return _usualMeals;
  final hours = fasting.plan.hoursWith(fasting.customHours);
  final start = fasting.startHour * 60 + fasting.startMinute;
  final open = start + hours * 60;
  final length = (24 - hours) * 60;
  (int, int, String) at(int offset, String title) {
    final minutes = (open + offset) % (24 * 60);
    return (minutes ~/ 60, minutes % 60, title);
  }

  const first = 'Hora da primeira refeição.';
  const last = 'A janela fecha em uma hora. Que tal comer?';
  return switch (fasting.plan.mealsTargetWith(fasting.customHours)) {
    1 => [at(length ~/ 2, 'Hora da sua refeição.')],
    2 => [at(30, first), at(length - 60, last)],
    _ => [
      at(30, first),
      at(length ~/ 2, 'Hora de mais uma refeição.'),
      at(length - 60, last),
    ],
  };
}

/// Aviso que cairia entre 22 h e 8 h toca antes, às 22 h.
DateTime beforeSleep(DateTime at) {
  if (at.hour < 8) return DateTime(at.year, at.month, at.day - 1, 22);
  if (at.hour >= 22) return DateTime(at.year, at.month, at.day, 22);
  return at;
}

/// Número do aviso de 72 h, quando é hora de quebrar o jejum.
const extendedBreakId = 506;

/// Num jejum de 72 h: como a pessoa está, e quando é hora de quebrar.
List<ReminderSpec> extendedFastReminders(DateTime start, DateTime now) {
  const messages = {
    24: ('24 horas de jejum', 'Como você está? Abra o app para responder.'),
    36: ('36 horas de jejum', 'Como você está? Se não estiver bem, coma.'),
    48: (
      '48 horas: recomendamos quebrar',
      'Coma uma refeição leve e encerre no app.',
    ),
    72: (
      'É hora de quebrar o jejum',
      'Coma uma refeição leve e encerre no app.',
    ),
  };
  final specs = <ReminderSpec>[];
  var id = 503;
  for (final MapEntry(key: hours, value: message) in messages.entries) {
    final exact = start.add(Duration(hours: hours));
    var at = beforeSleep(exact);
    // Já passou das 22 h de hoje: melhor avisar na hora do que não avisar.
    if (!at.isAfter(now)) at = exact;
    final early = at.isBefore(exact);
    if (at.isAfter(now)) {
      specs.add(
        ReminderSpec(
          id: id,
          kind: ReminderKind.fasting,
          hour: at.hour,
          minute: at.minute,
          at: at,
          once: true,
          title: early ? 'Antes de dormir: como você está?' : message.$1,
          body: early
              ? 'Seu jejum chega a $hours h durante a noite. Se não estiver '
                    'bem, coma agora.'
              : message.$2,
        ),
      );
    }
    id++;
  }
  return specs;
}

/// Começo do jejum, ou, com ele em andamento, a hora de comer e o limite.
List<ReminderSpec> _fastingReminders(FastingSchedule fasting, DateTime now) {
  ReminderSpec spec(int id, int hour, int minute, String title, String body) =>
      ReminderSpec(
        id: id,
        kind: ReminderKind.fasting,
        hour: hour,
        minute: minute,
        title: title,
        body: body,
        once: fasting.activeStart != null,
      );

  final start = fasting.activeStart;
  if (start != null && (fasting.activePlan?.isExtended ?? false)) {
    return extendedFastReminders(start, now);
  }
  if (start == null) {
    // O app não convida ninguém a começar um jejum de 72 h.
    if (fasting.plan.isExtended) return const [];
    return [
      spec(
        500,
        fasting.startHour,
        fasting.startMinute,
        'Seu horário de jejum',
        'Se for jejuar hoje, é só começar no app.',
      ),
    ];
  }

  final ready = start.add(
    Duration(
      hours:
          fasting.targetHours ?? fasting.plan.hoursWith(fasting.customHours),
    ),
  );
  final limit = start.add(const Duration(hours: 24));
  return [
    if (ready.isAfter(now))
      spec(
        501,
        ready.hour,
        ready.minute,
        'Você já pode comer',
        'O tempo do seu plano terminou. Encerre no app quando comer.',
      ),
    if (limit.isAfter(now))
      spec(
        502,
        limit.hour,
        limit.minute,
        'Seu jejum chegou a 24 horas',
        'Coma alguma coisa e encerre no app.',
      ),
  ];
}

/// Para aparelhos sem o aviso insistente: um lembrete por dose. Remédio
/// semanal ou mensal entra só com a próxima data.
List<ReminderSpec> _medicationReminders(
  List<Medication> medications,
  DateTime now,
) {
  final specs = <ReminderSpec>[];
  void add(Medication med, int hour, int minute, {DateTime? at}) {
    if (specs.length >= _maxMedicationReminders) return;
    specs.add(
      ReminderSpec(
        id: 1000 + specs.length,
        kind: ReminderKind.medication,
        hour: hour,
        minute: minute,
        at: at,
        once: at != null,
        title: 'Hora do seu remédio',
        body: doseTitle(med),
      ),
    );
  }

  for (final med in medications) {
    if (med.frequency == MedicationFrequency.daily) {
      for (final raw in med.times) {
        final time = parseTimeOfDay(raw);
        if (time != null) add(med, time.$1, time.$2);
      }
    } else {
      final next = nextDoseAfter(med, now);
      if (next != null) add(med, next.at.hour, next.at.minute, at: next.at);
    }
  }
  return specs;
}

/// Transforma as preferências, os módulos ativos, os remédios e o jejum na
/// lista de lembretes. Função pura: o tom é sempre de convite, nunca de
/// cobrança, e nenhum texto fala de peso, dieta ou calorias.
List<ReminderSpec> planReminders({
  required ReminderPrefs prefs,
  required Set<TrackedModule> modules,
  required List<Medication> medications,
  required String petName,
  FastingSchedule? fasting,
  DateTime? now,
  bool includeMedication = true,
}) {
  if (!prefs.enabled) return const [];

  bool wants(ReminderKind kind) =>
      prefs.kinds.contains(kind) && kind.availableFor(modules);

  final specs = <ReminderSpec>[];

  if (wants(ReminderKind.water)) {
    const times = [(10, 0), (14, 30), (18, 30)];
    for (var i = 0; i < times.length; i++) {
      specs.add(
        ReminderSpec(
          id: 100 + i,
          kind: ReminderKind.water,
          hour: times[i].$1,
          minute: times[i].$2,
          title: 'Hora de um golinho de água',
          body: 'Um copo agora já ajuda. Depois é só marcar no app.',
        ),
      );
    }
  }

  // Durante um jejum prolongado não faz sentido lembrar de refeição.
  final extendedNow =
      fasting?.activeStart != null &&
      (fasting?.activePlan?.isExtended ?? false);
  if (wants(ReminderKind.meals) && !extendedNow) {
    final meals = fasting == null ? _usualMeals : windowMeals(fasting);
    for (var i = 0; i < meals.length; i++) {
      specs.add(
        ReminderSpec(
          id: 200 + i,
          kind: ReminderKind.meals,
          hour: meals[i].$1,
          minute: meals[i].$2,
          title: meals[i].$3,
          body: 'Quando comer, é só marcar no app. Sem contar nada.',
        ),
      );
    }
  }

  if (wants(ReminderKind.exercise)) {
    specs.add(
      const ReminderSpec(
        id: 300,
        kind: ReminderKind.exercise,
        hour: 18,
        minute: 0,
        title: 'Que tal se mexer um pouquinho?',
        body: 'Do seu jeito e no seu ritmo. Qualquer movimento conta.',
      ),
    );
  }

  if (fasting != null && wants(ReminderKind.fasting)) {
    specs.addAll(_fastingReminders(fasting, now ?? DateTime.now()));
  }

  if (wants(ReminderKind.pet)) {
    final name = petName.trim().isEmpty ? 'seu pet' : petName.trim();
    specs.add(
      ReminderSpec(
        id: 400,
        kind: ReminderKind.pet,
        hour: 20,
        minute: 30,
        title: 'Um oizinho de $name',
        body: 'Passe para ver como $name está hoje.',
      ),
    );
  }

  if (includeMedication && wants(ReminderKind.medication)) {
    specs.addAll(_medicationReminders(medications, now ?? DateTime.now()));
  }

  specs.sort((a, b) {
    final byTime = (a.hour * 60 + a.minute).compareTo(b.hour * 60 + b.minute);
    return byTime != 0 ? byTime : a.id.compareTo(b.id);
  });
  return specs;
}
