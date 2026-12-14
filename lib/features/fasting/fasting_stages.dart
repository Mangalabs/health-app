import 'package:flutter/material.dart';

/// Uma fase do jejum: a partir de [hour] horas sem comer.
class FastingStage {
  const FastingStage(this.hour, this.name, this.icon, this.description);

  final int hour;
  final String name;
  final IconData icon;
  final String description;
}

/// Os mesmos marcos do anel do Easy Fast. Os horários são aproximados.
const fastingStages = [
  FastingStage(
    0,
    'Glicose subindo',
    Icons.trending_up,
    'Logo depois de comer, o açúcar no sangue sobe e o corpo usa o que acabou '
        'de chegar.',
  ),
  FastingStage(
    2,
    'Glicose baixando',
    Icons.trending_down,
    'O açúcar no sangue começa a cair e a insulina diminui.',
  ),
  FastingStage(
    5,
    'Glicose estável',
    Icons.water_drop_outlined,
    'O açúcar costuma voltar ao nível de antes da refeição.',
  ),
  FastingStage(
    8,
    'Troca de energia',
    Icons.bolt,
    'O corpo passa a usar mais a reserva guardada no fígado.',
  ),
  FastingStage(
    12,
    'Queima de gordura',
    Icons.local_fire_department_outlined,
    'A gordura vai ganhando espaço como fonte de energia.',
  ),
  FastingStage(
    18,
    'Cetose',
    Icons.whatshot,
    'O fígado produz mais cetonas, que também servem de combustível.',
  ),
  FastingStage(
    24,
    'Autofagia',
    Icons.autorenew,
    'A reciclagem de partes das células tende a aumentar. Em pessoas, a '
        'evidência ainda é limitada.',
  ),
  FastingStage(
    48,
    'Jejum prolongado',
    Icons.warning_amber_rounded,
    'O hormônio do crescimento costuma subir, mas crescem os riscos de '
        'pressão baixa, desidratação e falta de sais. O recomendado é quebrar '
        'o jejum.',
  ),
  FastingStage(
    54,
    'Insulina no mínimo',
    Icons.health_and_safety_outlined,
    'A insulina fica bem baixa. Continue só com acompanhamento e quebre o '
        'jejum ao menor mal-estar.',
  ),
];

/// A fase em que a pessoa está depois de [elapsed] sem comer.
FastingStage stageAt(Duration elapsed) => fastingStages.lastWhere(
  (s) => elapsed >= Duration(hours: s.hour),
  orElse: () => fastingStages.first,
);
