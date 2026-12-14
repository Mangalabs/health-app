import '../../core/utils/day_utils.dart';
import '../health/health_models.dart';
import '../statistics/charts.dart';
import 'fasting_models.dart';

/// Recorte dos gráficos do painel.
enum ChartPeriod {
  week('Semana', 7),
  month('Mês', 30),
  year('Ano', 365);

  const ChartPeriod(this.label, this.days);

  final String label;
  final int days;
}

/// As barras de horas em jejum e o maior valor da escala.
typedef HoursChart = ({List<DayBar> bars, double top});

/// Semana e mês: uma barra por dia. Ano: a média por dia jejuado em cada mês.
HoursChart hoursChart(
  Map<String, double> byDay,
  ChartPeriod period,
  DateTime now,
) {
  final values = <(String, double?)>[];
  if (period == ChartPeriod.year) {
    for (var i = 11; i >= 0; i--) {
      final month = DateTime(now.year, now.month - i);
      final prefix = dayKey(month).substring(0, 7);
      final hours = [
        for (final e in byDay.entries)
          if (e.key.startsWith(prefix)) e.value,
      ];
      values.add((
        monthShort[month.month - 1].substring(0, 1).toUpperCase(),
        hours.isEmpty ? null : hours.reduce((a, b) => a + b) / hours.length,
      ));
    }
  } else {
    for (var i = period.days - 1; i >= 0; i--) {
      final day = DateTime(now.year, now.month, now.day - i);
      // No mês, só alguns rótulos para não embolar.
      final label = period == ChartPeriod.week
          ? weekdayShort[day.weekday - 1]
          : (i % 7 == 0 ? '${day.day}' : '');
      values.add((label, byDay[dayKey(day)]));
    }
  }
  final top = values.fold<double>(
    24,
    (max, v) => (v.$2 ?? 0) > max ? v.$2! : max,
  );
  return (
    bars: [
      for (final (label, hours) in values)
        DayBar(label: label, value: hours == null ? null : hours / top),
    ],
    top: top,
  );
}

/// Os pesos do período, um por dia (o último do dia), do mais antigo ao novo.
List<WeightPointData> weightPoints(
  List<WeightLog> logs,
  ChartPeriod period,
  DateTime now,
) {
  final first = DateTime(now.year, now.month, now.day - period.days + 1);
  final sorted = [...logs]..sort((a, b) => a.loggedAt.compareTo(b.loggedAt));
  final byDay = {
    for (final log in sorted)
      if (!log.loggedAt.toLocal().isBefore(first)) dayKey(log.loggedAt): log,
  };
  return [
    for (final log in byDay.values)
      WeightPointData(log.loggedAt.toLocal(), log.weightKg),
  ];
}
