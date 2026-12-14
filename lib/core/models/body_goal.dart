import 'package:flutter/material.dart';

/// Objetivo corporal da pessoa. Define o que o corpo do pet significa: em
/// [recover], por exemplo, ganhar peso é conquista e magreza nunca é.
enum BodyGoal {
  lose('LOSE', 'Emagrecer', 'Perder peso no seu ritmo'),
  define('DEFINE', 'Definir', 'Mais definição e força'),
  gain('GAIN', 'Ganhar massa', 'Ganhar peso e músculos'),
  maintain('MAINTAIN', 'Manter', 'Seguir como estou'),
  recover('RECOVER', 'Recuperação', 'Ganhar peso com cuidado, no meu tempo');

  const BodyGoal(this.api, this.label, this.description);

  final String api;
  final String label;
  final String description;

  /// Quer o peso subindo (ganho de massa ou recuperação).
  bool get wantsGain => this == gain || this == recover;

  /// Quer o peso descendo.
  bool get wantsLoss => this == lose || this == define;

  static BodyGoal? fromApi(String? value) {
    for (final goal in values) {
      if (goal.api == value) return goal;
    }
    return null;
  }
}

/// Partes do app que a pessoa escolhe acompanhar. O pet só reage ao que está ativo.
enum TrackedModule {
  medication(
    'MEDICATION',
    'Remédios',
    'Registrar as doses do dia',
    Icons.medication_outlined,
  ),
  hydration(
    'HYDRATION',
    'Água',
    'Bater a meta de água',
    Icons.water_drop_outlined,
  ),
  exercise(
    'EXERCISE',
    'Exercício',
    'Marcar os dias de treino',
    Icons.fitness_center,
  ),
  weight(
    'WEIGHT',
    'Peso',
    'Acompanhar a evolução, quando quiser',
    Icons.monitor_weight_outlined,
  ),
  meals(
    'MEALS',
    'Refeições',
    'Marcar que comeu, sem contar calorias',
    Icons.restaurant_outlined,
  ),
  fasting(
    'FASTING',
    'Jejum intermitente',
    'Cronômetro, plano e pontos por cumprir',
    Icons.hourglass_bottom_rounded,
  );

  const TrackedModule(this.api, this.label, this.description, this.icon);

  final String api;
  final String label;
  final String description;
  final IconData icon;

  static TrackedModule? fromApi(String? value) {
    for (final module in values) {
      if (module.api == value) return module;
    }
    return null;
  }

  /// Módulos que contas antigas (sem "Sobre você") acompanham: tudo, menos
  /// refeições e jejum, que só entram se a pessoa pedir.
  static const legacyDefaults = {medication, hydration, exercise, weight};
}
