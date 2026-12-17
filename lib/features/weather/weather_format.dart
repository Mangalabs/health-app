/// Textos e ícones do clima. Os horários são sempre os do lugar.
library;

import 'package:flutter/material.dart';

import 'weather_models.dart';

String _two(int value) => value.toString().padLeft(2, '0');

String clock(DateTime time) => '${_two(time.hour)}:${_two(time.minute)}';

String dayMonth(DateTime time) => '${_two(time.day)}/${_two(time.month)}';

String dayAndClock(DateTime time) => '${dayMonth(time)} ${clock(time)}';

String degrees(double? value) => value == null ? '--' : '${value.round()}°';

const _weekdays = ['seg', 'ter', 'qua', 'qui', 'sex', 'sáb', 'dom'];

/// "Hoje", "Amanhã" ou o dia da semana, a partir de datas AAAA-MM-DD.
String dayName(String date, DateTime localNow) {
  final parsed = DateTime.tryParse(date);
  if (parsed == null) return date;
  final today = DateTime.utc(localNow.year, localNow.month, localNow.day);
  final day = DateTime.utc(parsed.year, parsed.month, parsed.day);
  return switch (day.difference(today).inDays) {
    0 => 'Hoje',
    1 => 'Amanhã',
    _ => '${_weekdays[day.weekday - 1]} ${dayMonth(day)}',
  };
}

const _compass = ['N', 'NE', 'L', 'SE', 'S', 'SO', 'O', 'NO'];

String compass(double degreesFromNorth) =>
    _compass[((degreesFromNorth % 360) / 45).round() % 8];

IconData weatherIcon(
  Sky sky,
  RainLevel rain, {
  bool thunder = false,
  bool night = false,
}) {
  if (thunder) return Icons.thunderstorm_rounded;
  if (rain != RainLevel.none) return Icons.water_drop_rounded;
  return switch (sky) {
    Sky.clear => night ? Icons.nightlight_round : Icons.wb_sunny_rounded,
    Sky.partlyCloudy =>
      night ? Icons.nights_stay_rounded : Icons.wb_cloudy_rounded,
    Sky.cloudy => Icons.cloud_rounded,
    Sky.fog => Icons.foggy,
  };
}
