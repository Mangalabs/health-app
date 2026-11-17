import '../../core/models/body_goal.dart';
import '../health/health_models.dart';
import 'reminder_models.dart';

const _maxMedicationReminders = 40;

/// Transforma as preferências, os módulos ativos e os remédios na lista de
/// lembretes diários. Função pura: o tom é sempre de convite, nunca de cobrança,
/// e nenhum texto fala de peso, dieta ou calorias.
List<ReminderSpec> planReminders({
  required ReminderPrefs prefs,
  required Set<TrackedModule> modules,
  required List<Medication> medications,
  required String petName,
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

  if (wants(ReminderKind.meals)) {
    const meals = [
      (8, 0, 'Bom dia! Hora do café da manhã.'),
      (12, 30, 'Hora do almoço.'),
      (19, 30, 'Hora do jantar.'),
    ];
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

  if (wants(ReminderKind.medication)) {
    var count = 0;
    for (final med in medications) {
      if (count >= _maxMedicationReminders) break;
      final time = parseTimeOfDay(med.timeOfDay);
      if (time == null) continue;
      final dose = med.dosage.trim();
      specs.add(
        ReminderSpec(
          id: 1000 + count,
          kind: ReminderKind.medication,
          hour: time.$1,
          minute: time.$2,
          title: 'Hora do seu remédio',
          body: dose.isEmpty ? med.name : '${med.name} · $dose',
        ),
      );
      count++;
    }
  }

  specs.sort((a, b) {
    final byTime = (a.hour * 60 + a.minute).compareTo(b.hour * 60 + b.minute);
    return byTime != 0 ? byTime : a.id.compareTo(b.id);
  });
  return specs;
}
