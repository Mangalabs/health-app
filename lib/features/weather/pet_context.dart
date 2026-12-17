/// Como o mascote se apresenta agora, a partir da hora, do tempo, dos avisos e
/// da rotina. Só escolhe entre cenários, roupas e rostos que já existem.
///
/// Ordem de importância: aviso oficial, hora do lugar, tempo, rotina. Nada aqui
/// cobra ou culpa: o clima nunca deixa o mascote triste.
library;

import '../pet/mascot/mascot.dart';
import '../pet/pet_look.dart';
import '../pet/pet_state.dart';
import '../pet/scene/pet_scene.dart';
import 'weather_models.dart';

class PetPresentation {
  const PetPresentation({
    required this.scene,
    required this.outfit,
    required this.message,
    this.expression,
    this.alertFirst = false,
  });

  final PetScene scene;
  final MascotOutfit outfit;

  /// Nulo: o rosto segue o humor da rotina.
  final MascotExpression? expression;
  final String message;

  /// Há um aviso em destaque: brincar com o pet não troca a fala.
  final bool alertFirst;
}

const alertLine =
    'Há um aviso oficial para a sua cidade. Toque nele para ver as orientações.';

PetPresentation presentPet({
  required DateTime now,
  required PetState pet,
  WeatherReport? report,
  bool exercisedToday = false,
}) {
  // Pijama e sono seguem o relógio do aparelho, onde a pessoa está: é o mesmo
  // que decide o humor da rotina. O céu segue o sol da cidade.
  final wall = now.toLocal();
  // Condições com mais de 1 h não mandam no pet.
  final current = report?.currentAt(now);
  final alerts = report?.alertsAt(now) ?? const <OfficialAlert>[];
  // Um aviso para daqui a dias aparece na tela, mas não mexe no pet ainda.
  final soon = now.add(const Duration(hours: 24));
  final rank = alerts
      .where((a) => a.startsBy(soon))
      .fold(0, (top, a) => a.emphasis > top ? a.emphasis : top);
  final night = isNightAt(now, report);
  final bedtime = isNight(wall);
  final wet =
      current != null &&
      (current.rain != RainLevel.none || current.thunder || current.storm);

  final PetScene scene;
  if (wet) {
    scene = PetScene.rainy;
  } else if (night) {
    scene = PetScene.night;
  } else {
    scene = switch (current?.sky) {
      Sky.clear || null => PetScene.sunnyDay,
      Sky.partlyCloudy => PetScene.clearDay,
      Sky.cloudy || Sky.fog => PetScene.cloudy,
    };
  }

  final outfit = bedtime
      ? MascotOutfit.pajamas
      : exercisedToday
      ? MascotOutfit.exercise
      : MascotOutfit.casual;

  final pleasant = current != null && !night && isPleasant(current);

  return PetPresentation(
    scene: scene,
    outfit: outfit,
    expression: _expression(
      pet: pet,
      current: current,
      rank: rank,
      bedtime: bedtime,
      pleasant: pleasant,
      hour: wall.hour,
    ),
    message: rank >= 2
        ? alertLine
        : _message(pet, current, night: night, pleasant: pleasant),
    alertFirst: rank >= 2,
  );
}

/// Entre o pôr e o nascer do sol do lugar; sem esses horários, das 18h às 6h.
bool isNightAt(DateTime now, WeatherReport? report) {
  final local = report == null ? now : report.local(now);
  final today =
      '${local.year.toString().padLeft(4, '0')}-'
      '${local.month.toString().padLeft(2, '0')}-'
      '${local.day.toString().padLeft(2, '0')}';
  for (final day in report?.daily ?? const <DayWeather>[]) {
    final sunrise = day.sunrise;
    final sunset = day.sunset;
    if (day.date == today && sunrise != null && sunset != null) {
      return now.isBefore(sunrise) || now.isAfter(sunset);
    }
  }
  return local.hour >= 18 || local.hour < 6;
}

/// Tempo bom para estar na rua (critério do app).
bool isPleasant(CurrentWeather c) {
  final feels = c.apparentTemperature ?? c.temperature;
  return c.rain == RainLevel.none &&
      !c.thunder &&
      !c.windy &&
      (c.sky == Sky.clear || c.sky == Sky.partlyCloudy) &&
      feels != null &&
      feels >= 18 &&
      feels <= 30;
}

MascotExpression? _expression({
  required PetState pet,
  required CurrentWeather? current,
  required int rank,
  required bool bedtime,
  required bool pleasant,
  required int hour,
}) {
  // De cama, o pet continua como está.
  if (pet.look.inBed) return null;
  if (rank >= 3) return MascotExpression.worried;
  if (bedtime) return MascotExpression.sleeping;
  if (rank == 2 || (current?.storm ?? false)) return MascotExpression.surprised;
  if (current == null) return null;
  if (current.hot) return MascotExpression.tired;
  if (current.rain != RainLevel.none) return MascotExpression.curious;

  // A rotina em dia já deixa o pet alegre; o tempo bom só soma.
  final routine = mascotExpressionFor(pet.look.mood);
  final well =
      pet.vitality == PetVitality.normal ||
      pet.vitality == PetVitality.radiant;
  if (!pleasant || !well || routine != MascotExpression.normal) return null;
  final walkingHour = (hour >= 6 && hour < 10) || (hour >= 16 && hour < 19);
  return walkingHour ? MascotExpression.excited : MascotExpression.happy;
}

/// O tempo só entra na fala quando a rotina não tem nada a dizer.
String _message(
  PetState pet,
  CurrentWeather? current, {
  required bool night,
  required bool pleasant,
}) {
  final quiet =
      pet.vitality == PetVitality.normal && pet.look.mood == PetMood.calm;
  if (current == null || !quiet) return pet.message;
  if (current.storm) {
    return 'Tem tempestade por perto. Vamos ficar num lugar seguro.';
  }
  if (current.rain != RainLevel.none) {
    return night
        ? 'Chuvinha lá fora... que tal um descanso tranquilo?'
        : 'Está chovendo por aqui. Se for sair, leve um guarda-chuva.';
  }
  if (current.hot) return 'Que calorão! Um copo de água cai bem.';
  if (current.cold) return 'Está friozinho. Que tal se agasalhar?';
  if (current.dryAir) return 'O ar está seco. Vamos de água?';
  if (pleasant) return 'O tempo está gostoso. Que tal uma voltinha?';
  return pet.message;
}
