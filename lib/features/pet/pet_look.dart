import 'dart:ui' show Color;

/// Como o pet está se sentindo agora. Muda o rosto, a postura e os enfeites
/// (lágrima, estrelinhas, termômetro...), mas nunca o corpo.
enum PetMood {
  calm('Tranquilo'),
  happy('Feliz'),
  sad('Triste'),
  sick('Doentinho'),
  tired('Cansado'),
  dazzled('Deslumbrado'),
  proud('Orgulhoso'),
  sleepy('Com sono');

  const PetMood(this.label);
  final String label;
}

/// Volume do corpo, do mais magrinho ao mais fofinho. É só aparência: o nível
/// de saúde do pet vem dos hábitos, não deste número.
enum PetVolume {
  frail('Bem magrinho'),
  slim('Magrinho'),
  medium('Médio'),
  soft('Fofinho'),
  round('Gordinho');

  const PetVolume(this.label);
  final String label;

  /// Fator horizontal do tronco (1 = tamanho médio).
  double get width => const [.66, .84, 1.0, 1.2, 1.4][index];

  /// Fator vertical do tronco: engordar alarga mais do que alonga.
  double get height => const [1.0, 1.0, 1.0, 1.02, 1.04][index];
}

/// Definição muscular, do nenhum ao musculoso.
enum PetMuscle {
  none('Sem definição'),
  toned('Tonificado'),
  strong('Forte'),
  buff('Musculoso');

  const PetMuscle(this.label);
  final String label;
}

/// Estado visual do pet: humor + corpo + palidez. A aparência fixa (cores,
/// espécie, olhos) fica no [PetDna]; isto aqui muda ao longo dos dias.
class PetLook {
  const PetLook({
    this.mood = PetMood.calm,
    this.volume = PetVolume.medium,
    this.muscle = PetMuscle.none,
    this.paleness = 0,
    this.inBed = false,
  });

  final PetMood mood;
  final PetVolume volume;
  final PetMuscle muscle;

  /// 0 (cor normal) a 1 (bem desbotado).
  final double paleness;

  /// Doente de cama: o pet aparece deitado, coberto até a barriga.
  final bool inBed;

  static const normal = PetLook();

  PetLook copyWith({
    PetMood? mood,
    PetVolume? volume,
    PetMuscle? muscle,
    double? paleness,
    bool? inBed,
  }) => PetLook(
    mood: mood ?? this.mood,
    volume: volume ?? this.volume,
    muscle: muscle ?? this.muscle,
    paleness: paleness ?? this.paleness,
    inBed: inBed ?? this.inBed,
  );

  /// Descolore e esverdeia a cor do pet conforme a palidez e a doença.
  Color tint(Color color) {
    var result = color;
    if (paleness > 0) {
      result = Color.lerp(result, const Color(0xFFE3E6EC), paleness * .55)!;
    }
    if (mood == PetMood.sick) {
      result = Color.lerp(result, const Color(0xFFB9D8A8), .28)!;
    }
    return result;
  }

  @override
  bool operator ==(Object other) =>
      other is PetLook &&
      other.mood == mood &&
      other.volume == volume &&
      other.muscle == muscle &&
      other.paleness == paleness &&
      other.inBed == inBed;

  @override
  int get hashCode => Object.hash(mood, volume, muscle, paleness, inBed);
}
