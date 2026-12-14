/// Em que grupo o plano aparece na tela de escolha.
enum PlanLevel {
  beginner('Iniciante'),
  intermediate('Intermediário'),
  advanced('Avançado'),
  other('Do seu jeito'),
  extended('Prolongado');

  const PlanLevel(this.title);
  final String title;
}

/// Planos de jejum (horas sem comer : horas para comer), iguais aos do servidor.
enum FastingPlan {
  f12('F12_12', '12:12', 12, PlanLevel.beginner),
  f14('F14_10', '14:10', 14, PlanLevel.beginner),
  f15('F15_9', '15:9', 15, PlanLevel.beginner),
  f16('F16_8', '16:8', 16, PlanLevel.intermediate),
  f17('F17_7', '17:7', 17, PlanLevel.intermediate),
  f18('F18_6', '18:6', 18, PlanLevel.intermediate),
  f19('F19_5', '19:5', 19, PlanLevel.intermediate),
  f20('F20_4', '20:4', 20, PlanLevel.advanced),
  f21('F21_3', '21:3', 21, PlanLevel.advanced),
  f22('F22_2', '22:2', 22, PlanLevel.advanced),
  omad('OMAD', '23:1', 23, PlanLevel.advanced),
  free('FREE', 'Livre', 12, PlanLevel.other),
  custom('CUSTOM', 'Personalizado', 16, PlanLevel.other),

  /// Não rende pontos.
  f72('F72', '72 h', 72, PlanLevel.extended);

  const FastingPlan(this.api, this.label, this.hours, this.level);

  static const minCustomHours = 12;
  static const maxCustomHours = 23;

  final String api;
  final String label;

  /// Horas de jejum; no livre, o mínimo para o jejum contar.
  final int hours;
  final PlanLevel level;

  static FastingPlan? fromApi(String? value) {
    for (final plan in values) {
      if (plan.api == value) return plan;
    }
    return null;
  }

  bool get isExtended => this == f72;

  /// Horas de jejum, com [customHours] valendo no personalizado.
  int hoursWith(int customHours) => this == custom ? customHours : hours;

  /// "16:8"; no personalizado, as horas escolhidas.
  String labelFor(int targetHours) =>
      this == custom ? '$targetHours:${24 - targetHours}' : label;

  String get description => switch (this) {
    free => 'Sem hora certa para encerrar; conta a partir de 12 h',
    custom => 'Você escolhe as horas',
    omad => 'Uma refeição por dia (OMAD)',
    f72 => 'Três dias, sem pontos. Só com acompanhamento médico',
    _ => '$hours h de jejum, ${24 - hours} h para comer',
  };

  /// Refeições que fecham a tarefa do dia (mesma conta do servidor).
  int mealsTargetWith(int customHours) {
    if (this == free) return 2;
    if (isExtended) return 3;
    final eating = 24 - hoursWith(customHours);
    if (eating >= 10) return 3;
    return eating >= 6 ? 2 : 1;
  }
}
