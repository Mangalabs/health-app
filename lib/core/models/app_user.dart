import 'body_goal.dart';

/// Os `Decimal` do Prisma podem chegar como número ou como texto.
double? _toDoubleOrNull(Object? value) => switch (value) {
  num n => n.toDouble(),
  String s => double.tryParse(s),
  _ => null,
};

class Profile {
  const Profile({
    required this.id,
    required this.name,
    this.streakDays = 0,
    this.currentXp = 0,
    this.dailyHydrationGoal = 2000,
    this.timezone = 'America/Sao_Paulo',
    this.petName = '',
    this.petSpecies = 'CAT',
    this.petDna,
    this.heightCm,
    this.bodyGoal,
    this.targetWeightKg,
    this.healthFloorBmi = 18.5,
    this.trackedModules = const {},
    this.bodyMirror = true,
    this.setupCompleted = false,
    this.coins = 0,
    this.petLoadout = const {},
  });

  final String id;
  final String name;
  final int streakDays;
  final int currentXp;
  final int dailyHydrationGoal;
  final String timezone;
  final String petName;
  final String petSpecies;

  /// Aparência do pet; a estrutura é definida pelo renderizador (Fase G).
  final Map<String, dynamic>? petDna;

  /// "Sobre você": tudo opcional.
  final int? heightCm;
  final BodyGoal? bodyGoal;
  final double? targetWeightKg;

  /// IMC mínimo saudável usado como piso nas metas de peso.
  final double healthFloorBmi;

  /// O que a pessoa escolheu acompanhar.
  final Set<TrackedModule> trackedModules;

  /// false = modo "só hábitos": o corpo do pet não acompanha o peso.
  final bool bodyMirror;

  /// Já passou pelo "Sobre você" (mesmo pulando).
  final bool setupCompleted;
  final int coins;

  /// Itens da loja em uso: `{ "HAIR": "hair_bun", ... }`.
  final Map<String, String> petLoadout;

  /// Módulos que valem agora. Conta antiga acompanha tudo, menos refeições.
  Set<TrackedModule> get activeModules =>
      !setupCompleted && trackedModules.isEmpty
      ? TrackedModule.legacyDefaults
      : trackedModules;

  bool tracks(TrackedModule module) => activeModules.contains(module);

  /// Peso mínimo saudável para a altura, ou null sem altura.
  double? get floorWeightKg {
    final h = heightCm;
    if (h == null) return null;
    final meters = h / 100;
    return (healthFloorBmi * meters * meters * 100).round() / 100;
  }

  factory Profile.fromJson(Map<String, dynamic> json) => Profile(
    id: json['id'] as String,
    name: (json['name'] as String?) ?? '',
    streakDays: (json['streakDays'] as num?)?.toInt() ?? 0,
    currentXp: (json['currentXp'] as num?)?.toInt() ?? 0,
    dailyHydrationGoal: (json['dailyHydrationGoal'] as num?)?.toInt() ?? 2000,
    timezone: (json['timezone'] as String?) ?? 'America/Sao_Paulo',
    petName: (json['petName'] as String?) ?? '',
    petSpecies: (json['petSpecies'] as String?) ?? 'CAT',
    petDna: json['petDna'] is Map
        ? Map<String, dynamic>.from(json['petDna'] as Map)
        : null,
    heightCm: (json['heightCm'] as num?)?.toInt(),
    bodyGoal: BodyGoal.fromApi(json['bodyGoal'] as String?),
    targetWeightKg: _toDoubleOrNull(json['targetWeightKg']),
    healthFloorBmi: _toDoubleOrNull(json['healthFloorBmi']) ?? 18.5,
    trackedModules: {
      for (final value in (json['trackedModules'] as List?) ?? const [])
        ?TrackedModule.fromApi(value as String?),
    },
    bodyMirror: (json['bodyMirror'] as bool?) ?? true,
    setupCompleted: (json['setupCompleted'] as bool?) ?? false,
    coins: (json['coins'] as num?)?.toInt() ?? 0,
    petLoadout: {
      if (json['petLoadout'] is Map)
        for (final e in (json['petLoadout'] as Map).entries)
          if (e.key is String && e.value is String)
            e.key as String: e.value as String,
    },
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'streakDays': streakDays,
    'currentXp': currentXp,
    'dailyHydrationGoal': dailyHydrationGoal,
    'timezone': timezone,
    'petName': petName,
    'petSpecies': petSpecies,
    'petDna': petDna,
    'heightCm': heightCm,
    'bodyGoal': bodyGoal?.api,
    'targetWeightKg': targetWeightKg,
    'healthFloorBmi': healthFloorBmi,
    'trackedModules': [for (final m in trackedModules) m.api],
    'bodyMirror': bodyMirror,
    'setupCompleted': setupCompleted,
    'coins': coins,
    'petLoadout': petLoadout,
  };

  Profile copyWith({
    int? coins,
    int? streakDays,
    int? currentXp,
    Map<String, String>? petLoadout,
  }) => Profile(
    id: id,
    name: name,
    streakDays: streakDays ?? this.streakDays,
    currentXp: currentXp ?? this.currentXp,
    dailyHydrationGoal: dailyHydrationGoal,
    timezone: timezone,
    petName: petName,
    petSpecies: petSpecies,
    petDna: petDna,
    heightCm: heightCm,
    bodyGoal: bodyGoal,
    targetWeightKg: targetWeightKg,
    healthFloorBmi: healthFloorBmi,
    trackedModules: trackedModules,
    bodyMirror: bodyMirror,
    setupCompleted: setupCompleted,
    coins: coins ?? this.coins,
    petLoadout: petLoadout ?? this.petLoadout,
  );
}

class AppUser {
  const AppUser({required this.id, required this.email, required this.profile});

  final String id;
  final String email;
  final Profile profile;

  /// Falta onboarding até o pet ter DNA salvo. Contas antigas, de antes do DNA,
  /// valem como prontas se já trocaram o nome padrão "Nix".
  bool get hasCompletedOnboarding =>
      profile.petDna != null ||
      (profile.petName.isNotEmpty && profile.petName != 'Nix');

  AppUser copyWith({Profile? profile}) =>
      AppUser(id: id, email: email, profile: profile ?? this.profile);

  factory AppUser.fromJson(Map<String, dynamic> json) => AppUser(
    id: json['id'] as String,
    email: json['email'] as String,
    profile: Profile.fromJson(json['profile'] as Map<String, dynamic>),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'email': email,
    'profile': profile.toJson(),
  };
}
