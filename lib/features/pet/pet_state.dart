import '../../core/models/app_user.dart';
import '../../core/models/body_goal.dart';
import '../goals/goals_models.dart';
import 'pet_look.dart';

/// Quão bem a pessoa vem se cuidando, na ótica do pet. Muda em dias, pelos
/// hábitos; nunca pelo número da balança.
enum PetVitality {
  radiant('Radiante'),
  normal('Bem'),
  tired('Cansado'),
  pale('Pálido'),
  sick('Doente'),
  bedridden('De cama');

  const PetVitality(this.label);
  final String label;
}

/// Um peso registrado (já filtrado pelo repositório).
class WeightPoint {
  const WeightPoint(this.at, this.kg);
  final DateTime at;
  final double kg;
}

/// Tudo o que o motor precisa saber. O `now` entra por parâmetro para o motor
/// ser puro e fácil de testar.
class PetInputs {
  const PetInputs({
    required this.profile,
    required this.history,
    required this.now,
    this.today,
    this.weights = const [],
    this.workouts28 = 0,
  });

  final Profile profile;
  final ActivityHistory history;
  final DailyGoal? today;

  /// Pesos dos últimos ~90 dias, em qualquer ordem.
  final List<WeightPoint> weights;

  /// Treinos feitos nos últimos 28 dias.
  final int workouts28;
  final DateTime now;
}

class PetState {
  const PetState({
    required this.look,
    required this.vitality,
    required this.message,
    this.notice,
    this.bmi,
  });

  final PetLook look;
  final PetVitality vitality;

  /// O que o pet "diz" agora.
  final String message;

  /// Aviso gentil sobre o corpo (ex.: pet frágil), quando couber.
  final String? notice;
  final double? bmi;
}

// ------------------------------------------------------------------ regras

/// Dias sem registro a partir dos quais o pet piora.
const daysToTired = 2;
const daysToPale = 3;
const daysToSick = 5;
const daysToBed = 7;

/// Aderência (0 a 1) nos dias que a pessoa já vinha usando o app: ignora os
/// dias antes do primeiro registro e os dias de descanso. Null quando ainda há
/// pouco histórico para julgar.
double? adherence(List<ActivityDay> days, {int? lastN}) {
  final first = days.indexWhere((d) => d.anyHabit || d.tasksDone > 0);
  if (first < 0) return null;
  var window = days.sublist(first);
  if (window.length < 3) return null;
  if (lastN != null && window.length > lastN) {
    window = window.sublist(window.length - lastN);
  }
  var total = 0;
  var done = 0;
  for (final day in window) {
    if (day.restDay) continue;
    total += day.tasksTotal;
    done += day.tasksDone;
  }
  return total == 0 ? null : done / total;
}

PetVitality computeVitality(PetInputs inputs) {
  final profile = inputs.profile;
  if (profile.activeModules.isEmpty) return PetVitality.normal;

  final since = inputs.history.daysSinceActivity ?? 0;
  if (since >= daysToBed) return PetVitality.bedridden;
  if (since >= daysToSick) return PetVitality.sick;
  if (since >= daysToPale) return PetVitality.pale;

  final week = adherence(inputs.history.days, lastN: 7);
  if (since >= daysToTired || (week != null && week < .3)) {
    return PetVitality.tired;
  }

  final streak = inputs.today?.streakDays ?? profile.streakDays;
  final recent = adherence(inputs.history.days, lastN: 3);
  final radiantByHabits = recent != null && recent >= .85 && streak >= 3;
  // Na recuperação, ganhar peso com cuidado deixa o pet radiante.
  final radiantByRecovery =
      profile.bodyGoal == BodyGoal.recover &&
      weightTrendKgPerWeek(inputs.weights) > .1;
  return radiantByHabits || radiantByRecovery
      ? PetVitality.radiant
      : PetVitality.normal;
}

/// Variação de peso por semana entre o primeiro e o último registro dos
/// últimos 28 dias; 0 quando há pouco dado.
double weightTrendKgPerWeek(List<WeightPoint> weights) {
  if (weights.length < 2) return 0;
  final sorted = [...weights]..sort((a, b) => a.at.compareTo(b.at));
  final latest = sorted.last;
  final window = sorted
      .where((w) => latest.at.difference(w.at).inDays <= 28)
      .toList();
  if (window.length < 2) return 0;
  final span = window.last.at.difference(window.first.at).inHours / 24;
  if (span < 7) return 0;
  return (window.last.kg - window.first.kg) / (span / 7);
}

/// Peso "de referência" do corpo do pet: a mediana dos registros das 3
/// últimas semanas. Um dia fora do normal (ou um peso digitado errado) não
/// muda o corpo do pet.
double? smoothedWeightKg(List<WeightPoint> weights) {
  if (weights.isEmpty) return null;
  final latest = weights.reduce((a, b) => a.at.isAfter(b.at) ? a : b);
  final recent =
      weights
          .where((w) => latest.at.difference(w.at).inDays <= 21)
          .map((w) => w.kg)
          .toList()
        ..sort();
  final mid = recent.length ~/ 2;
  return recent.length.isOdd ? recent[mid] : (recent[mid - 1] + recent[mid]) / 2;
}

double bmiOf(double kg, int heightCm) {
  final meters = heightCm / 100;
  return kg / (meters * meters);
}

/// Volume do corpo do pet pelo IMC. Abaixo do piso de saúde o pet fica frágil
/// (nunca "mais bonito"); quem tem mais peso continua com um pet feliz.
PetVolume volumeFor(double bmi, {double floorBmi = 18.5}) {
  if (bmi < floorBmi) return PetVolume.frail;
  if (bmi < floorBmi + 1.5) return PetVolume.slim;
  if (bmi < 25) return PetVolume.medium;
  if (bmi < 30) return PetVolume.soft;
  return PetVolume.round;
}

/// Músculo pelos treinos das últimas 4 semanas.
PetMuscle muscleFor(int workouts28) {
  if (workouts28 >= 20) return PetMuscle.buff;
  if (workouts28 >= 12) return PetMuscle.strong;
  if (workouts28 >= 4) return PetMuscle.toned;
  return PetMuscle.none;
}

bool isNight(DateTime now) => now.hour >= 22 || now.hour < 6;

PetState computePetState(PetInputs inputs) {
  final profile = inputs.profile;
  final vitality = computeVitality(inputs);
  final today = inputs.today;

  // ---- corpo: só com o espelho ligado, a altura e algum peso registrado
  var volume = PetVolume.medium;
  var muscle = PetMuscle.none;
  double? bmi;
  if (profile.bodyMirror) {
    final kg = smoothedWeightKg(inputs.weights);
    final height = profile.heightCm;
    if (kg != null && height != null) {
      bmi = bmiOf(kg, height);
      volume = volumeFor(bmi, floorBmi: profile.healthFloorBmi);
    }
    if (profile.tracks(TrackedModule.exercise)) {
      muscle = muscleFor(inputs.workouts28);
    }
  }
  final frail = volume == PetVolume.frail;

  // ---- humor e cor, pela vitalidade e pelo dia de hoje
  final complete = today?.complete ?? false;
  final started = today?.minimumMet ?? false;
  final PetMood mood;
  var paleness = switch (vitality) {
    PetVitality.bedridden => .7,
    PetVitality.sick => .55,
    PetVitality.pale => .35,
    PetVitality.tired => .1,
    _ => 0.0,
  };
  switch (vitality) {
    case PetVitality.bedridden || PetVitality.sick:
      mood = PetMood.sick;
    case PetVitality.pale:
      mood = PetMood.sad;
    case PetVitality.tired:
      mood = PetMood.tired;
    case PetVitality.radiant:
      mood = complete
          ? PetMood.proud
          : started
          ? PetMood.dazzled
          : PetMood.happy;
    case PetVitality.normal:
      mood = complete
          ? PetMood.proud
          : started
          ? PetMood.happy
          : isNight(inputs.now)
          ? PetMood.sleepy
          : PetMood.calm;
  }
  // Frágil: o pet fica um pouco desbotado, nunca mais "bonito".
  if (frail) paleness = paleness < .25 ? .25 : paleness;

  return PetState(
    look: PetLook(
      mood: mood,
      volume: volume,
      muscle: muscle,
      paleness: paleness,
      inBed: vitality == PetVitality.bedridden,
    ),
    vitality: vitality,
    message: petMessage(
      vitality,
      mood,
      name: profile.petName,
      recovering: profile.bodyGoal == BodyGoal.recover,
    ),
    notice: bodyNotice(frail: frail, recovering: profile.bodyGoal == BodyGoal.recover),
    bmi: bmi,
  );
}

/// Frase do pet. Fala de cuidado e de hábitos, nunca de peso ou de magreza.
String petMessage(
  PetVitality vitality,
  PetMood mood, {
  required String name,
  bool recovering = false,
}) {
  switch (vitality) {
    case PetVitality.bedridden:
      return 'Estou de cama, mas melhoro assim que você voltar. Um passo pequeno já ajuda.';
    case PetVitality.sick:
      return 'Não estou me sentindo bem... Sinto sua falta. Que tal um gesto de cuidado hoje?';
    case PetVitality.pale:
      return 'Estou meio desbotado. Com um registro hoje eu já começo a melhorar.';
    case PetVitality.tired:
      return 'Estou cansadinho. Vamos juntos devagar?';
    case PetVitality.radiant:
      return switch (mood) {
        PetMood.proud => 'Meta do dia cumprida! Estou muito orgulhoso de nós dois.',
        PetMood.dazzled => 'Estou radiante! Cada cuidado seu me faz brilhar.',
        _ => recovering
            ? 'Estou radiante. Você está se cuidando muito bem, no seu tempo.'
            : 'Estou radiante! Vamos manter esse ritmo?',
      };
    case PetVitality.normal:
      return switch (mood) {
        PetMood.proud => 'Meta do dia cumprida! Estou muito orgulhoso de nós dois.',
        PetMood.happy => 'Estou feliz! Obrigado por cuidar de nós.',
        PetMood.sleepy => 'Zzz... Já é tarde. Descanse bem, que amanhã tem mais.',
        _ => 'Oi! Estou por aqui. O que vamos fazer hoje?',
      };
  }
}

/// Aviso gentil sobre o corpo do pet; null quando não há o que dizer.
String? bodyNotice({required bool frail, required bool recovering}) {
  if (!frail) return null;
  if (recovering) {
    return 'Seu pet está se recuperando. Cada refeição e cada dia de cuidado '
        'contam, no seu tempo.';
  }
  return 'Seu pet está bem magrinho e frágil. Cuidar de você vem primeiro. '
      'Se comer ou se sentir bem estiver difícil, conversar com um '
      'profissional de saúde pode ajudar.';
}
