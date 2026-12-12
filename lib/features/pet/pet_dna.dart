import 'dart:math' as math;
import 'dart:ui' show Color;

/// Espécies que o app sabe desenhar. O backend aceita outras (hamster);
/// elas entram aqui quando ganharem desenho.
enum PetSpecies {
  cat('CAT', 'Gato', BodyType.sitting, EarType.pointy),
  dog('DOG', 'Cachorro', BodyType.standing, EarType.floppy),
  otter('OTTER', 'Lontra', BodyType.upright, EarType.round),
  fish('FISH', 'Peixe', BodyType.fish, EarType.none),
  giraffe('GIRAFFE', 'Girafa', BodyType.tall, EarType.horns),
  rabbit('RABBIT', 'Coelho', BodyType.bunny, EarType.long),
  // Urso e raposa aparecem ilustrados (ver `mascot/mascot.dart`); o molde só
  // serve ao desenho por código.
  bear('BEAR', 'Urso', BodyType.sitting, EarType.round),
  fox('FOX', 'Raposa', BodyType.sitting, EarType.pointy);

  const PetSpecies(this.api, this.label, this.bodyType, this.earType);

  /// Valor aceito pelo backend em `petSpecies`.
  final String api;
  final String label;
  final BodyType bodyType;
  final EarType earType;

  /// Espécie desconhecida (ex.: criada por outro cliente) cai no gato.
  static PetSpecies fromApi(String? value) => PetSpecies.values.firstWhere(
    (s) => s.api == value,
    orElse: () => PetSpecies.cat,
  );
}

/// A silhueta de cada espécie: sentadinho, de quatro, em pé, peixe ou alto.
enum BodyType { sitting, standing, upright, fish, tall, bunny }

enum EarType { none, pointy, floppy, round, horns, long }

enum PetPattern {
  none('Liso'),
  spots('Manchas'),
  stripes('Listras'),
  belly('Barriguinha');

  const PetPattern(this.label);
  final String label;
}

enum PetEyes {
  round('Redondos'),
  happy('Felizes'),
  sparkle('Brilhantes'),
  lashes('Cílios'),
  dots('Pontinhos'),
  wink('Piscadinha');

  const PetEyes(this.label);
  final String label;
}

enum PetMouth {
  smile('Sorrisinho'),
  open('Aberta'),
  kitty('Gatinho');

  const PetMouth(this.label);
  final String label;
}

/// Acessórios são cosméticos desbloqueados por nível ou sequência de dias.
enum PetAccessory {
  bow('Laço', minLevel: 2),
  glasses('Óculos', minLevel: 3),
  hat('Chapéu', minLevel: 5),
  scarf('Cachecol', minStreak: 7);

  const PetAccessory(this.label, {this.minLevel = 0, this.minStreak = 0});

  final String label;
  final int minLevel;
  final int minStreak;

  /// Texto curto do requisito, para mostrar nos itens bloqueados.
  String get requirement =>
      minLevel > 0 ? 'Nível $minLevel' : '$minStreak dias seguidos';

  bool isUnlocked({required int level, required int streakDays}) =>
      level >= minLevel && streakDays >= minStreak;

  static PetAccessory? fromName(String? name) {
    for (final a in PetAccessory.values) {
      if (a.name == name) return a;
    }
    return null;
  }
}

/// Uma cor principal com a cor de apoio (barriga, focinho, padrões).
class PetPalette {
  const PetPalette(this.name, this.primary, this.secondary);

  final String name;
  final String primary;
  final String secondary;
}

const petPalettes = <PetPalette>[
  PetPalette('Caramelo', '#E8A55C', '#F8E3C4'),
  PetPalette('Cinza', '#9AA5B1', '#E6EAEE'),
  PetPalette('Grafite', '#515866', '#A7ADBA'),
  PetPalette('Creme', '#F3E9DA', '#FFFFFF'),
  PetPalette('Rosa', '#F4A6B8', '#FCE3EA'),
  PetPalette('Lilás', '#B9A0E8', '#EBE2FB'),
  PetPalette('Azul', '#8DB8E8', '#DDEBFA'),
  PetPalette('Menta', '#8FD6B5', '#DEF5E9'),
  PetPalette('Pêssego', '#FFB59E', '#FFE6DC'),
  PetPalette('Café', '#9C6B4E', '#E7CDB6'),
  PetPalette('Pérola', '#FBF6F2', '#F3D9E0'),
  PetPalette('Grafite escuro', '#3E3D4A', '#8E8CA3'),
];

/// Cor a partir de `#RRGGBB`; valor inválido vira [fallback] em vez de quebrar.
Color parseHexColor(String? hex, {Color fallback = const Color(0xFFE8A55C)}) {
  if (hex == null) return fallback;
  final clean = hex.replaceFirst('#', '');
  if (clean.length != 6) return fallback;
  final value = int.tryParse(clean, radix: 16);
  return value == null ? fallback : Color(0xFF000000 | value);
}

/// Aparência do pet, salva em `petDna` no perfil.
///
/// É tolerante na leitura (campo ausente ou desconhecido vira o padrão) porque
/// o JSON vive no servidor e pode ter sido escrito por outra versão do app.
class PetDna {
  const PetDna({
    required this.species,
    required this.primaryColor,
    required this.secondaryColor,
    this.pattern = PetPattern.none,
    this.eyes = PetEyes.round,
    this.mouth = PetMouth.smile,
    this.accessory,
    this.seed = 0,
  });

  static const currentVersion = 1;

  final PetSpecies species;
  final String primaryColor;
  final String secondaryColor;
  final PetPattern pattern;
  final PetEyes eyes;
  final PetMouth mouth;
  final PetAccessory? accessory;

  /// Varia detalhes sutis (proporções, posição das manchas) de forma estável.
  final int seed;

  BodyType get bodyType => species.bodyType;

  Color get primary => parseHexColor(primaryColor);
  Color get secondary =>
      parseHexColor(secondaryColor, fallback: const Color(0xFFFFFFFF));

  /// DNA inicial de uma espécie, com a primeira paleta e padrão sugerido.
  factory PetDna.initial(PetSpecies species, {int seed = 0}) {
    final palette = petPalettes.first;
    return PetDna(
      species: species,
      primaryColor: palette.primary,
      secondaryColor: palette.secondary,
      // A girafa sem manchas não parece girafa.
      pattern: species == PetSpecies.giraffe
          ? PetPattern.spots
          : PetPattern.belly,
      seed: seed,
    );
  }

  /// "Surpreenda-me": combinação aleatória, mas sempre agradável.
  factory PetDna.random(PetSpecies species, math.Random random) {
    final palette = petPalettes[random.nextInt(petPalettes.length)];
    return PetDna(
      species: species,
      primaryColor: palette.primary,
      secondaryColor: palette.secondary,
      pattern: PetPattern.values[random.nextInt(PetPattern.values.length)],
      eyes: PetEyes.values[random.nextInt(PetEyes.values.length)],
      mouth: PetMouth.values[random.nextInt(PetMouth.values.length)],
      seed: random.nextInt(1 << 31),
    );
  }

  PetDna copyWith({
    PetSpecies? species,
    String? primaryColor,
    String? secondaryColor,
    PetPattern? pattern,
    PetEyes? eyes,
    PetMouth? mouth,
    PetAccessory? accessory,
    bool clearAccessory = false,
    int? seed,
  }) => PetDna(
    species: species ?? this.species,
    primaryColor: primaryColor ?? this.primaryColor,
    secondaryColor: secondaryColor ?? this.secondaryColor,
    pattern: pattern ?? this.pattern,
    eyes: eyes ?? this.eyes,
    mouth: mouth ?? this.mouth,
    accessory: clearAccessory ? null : (accessory ?? this.accessory),
    seed: seed ?? this.seed,
  );

  factory PetDna.fromJson(Map<String, dynamic>? json, {PetSpecies? species}) {
    final base = PetDna.initial(species ?? PetSpecies.cat);
    if (json == null) return base;

    T pick<T extends Enum>(List<T> values, Object? name, T fallback) {
      for (final v in values) {
        if (v.name == name) return v;
      }
      return fallback;
    }

    return PetDna(
      species: base.species,
      primaryColor: (json['primaryColor'] as String?) ?? base.primaryColor,
      secondaryColor:
          (json['secondaryColor'] as String?) ?? base.secondaryColor,
      pattern: pick(PetPattern.values, json['pattern'], base.pattern),
      eyes: pick(PetEyes.values, json['eyeType'], base.eyes),
      mouth: pick(PetMouth.values, json['mouthType'], base.mouth),
      accessory: PetAccessory.fromName(json['accessory'] as String?),
      seed: (json['seed'] as num?)?.toInt() ?? 0,
    );
  }

  /// Formato do plano (seção 4 do doc de migração) + versão do esquema.
  Map<String, dynamic> toJson() => {
    'v': currentVersion,
    'bodyType': bodyType.name,
    'primaryColor': primaryColor,
    'secondaryColor': secondaryColor,
    'pattern': pattern.name,
    'earType': species.earType.name,
    'eyeType': eyes.name,
    'mouthType': mouth.name,
    'accessory': accessory?.name,
    'seed': seed,
  };

  @override
  bool operator ==(Object other) =>
      other is PetDna &&
      other.species == species &&
      other.primaryColor == primaryColor &&
      other.secondaryColor == secondaryColor &&
      other.pattern == pattern &&
      other.eyes == eyes &&
      other.mouth == mouth &&
      other.accessory == accessory &&
      other.seed == seed;

  @override
  int get hashCode => Object.hash(
    species,
    primaryColor,
    secondaryColor,
    pattern,
    eyes,
    mouth,
    accessory,
    seed,
  );
}
