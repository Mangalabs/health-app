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

  factory Profile.fromJson(Map<String, dynamic> json) => Profile(
        id: json['id'] as String,
        name: (json['name'] as String?) ?? '',
        streakDays: (json['streakDays'] as num?)?.toInt() ?? 0,
        currentXp: (json['currentXp'] as num?)?.toInt() ?? 0,
        dailyHydrationGoal:
            (json['dailyHydrationGoal'] as num?)?.toInt() ?? 2000,
        timezone: (json['timezone'] as String?) ?? 'America/Sao_Paulo',
        petName: (json['petName'] as String?) ?? '',
        petSpecies: (json['petSpecies'] as String?) ?? 'CAT',
        petDna: json['petDna'] is Map
            ? Map<String, dynamic>.from(json['petDna'] as Map)
            : null,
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
      };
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

  Map<String, dynamic> toJson() =>
      {'id': id, 'email': email, 'profile': profile.toJson()};
}
