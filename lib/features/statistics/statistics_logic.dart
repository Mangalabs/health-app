import 'package:intl/intl.dart';

import '../goals/goals_models.dart';
import '../health/health_models.dart';

/// Letra do dia da semana (D S T Q Q S S) a partir de `yyyy-MM-dd`.
String weekdayLetter(String dayKey) {
  final date = DateTime.tryParse(dayKey);
  if (date == null) return '';
  return const ['D', 'S', 'T', 'Q', 'Q', 'S', 'S'][date.weekday % 7];
}

/// "16/11" a partir de `yyyy-MM-dd`.
String shortDate(String dayKey) {
  final date = DateTime.tryParse(dayKey);
  if (date == null) return dayKey;
  return DateFormat('dd/MM').format(date);
}

/// Os dias a partir do primeiro com algum registro: quem acabou de chegar não
/// é cobrado pelos dias antes de começar.
List<ActivityDay> fromFirstActivity(List<ActivityDay> days) {
  final first = days.indexWhere((d) => d.anyHabit || d.tasksDone > 0);
  return first < 0 ? const [] : days.sublist(first);
}

/// Quantos dias do período tiveram algum registro.
int daysWithActivity(List<ActivityDay> days) =>
    days.where((d) => d.anyHabit || d.tasksDone > 0).length;

/// Progresso (0 a 1) da tarefa [key] em [day]; null quando ela não existia.
double? taskProgress(ActivityDay day, DailyTaskKey key) {
  final task = day.task(key);
  if (task == null) return null;
  return task.progress;
}

/// Resumo de uma frase da tarefa [key] nos [days] (já a partir do primeiro
/// registro). Sempre fala do que foi feito, nunca do que faltou.
String summarizeTask(DailyTaskKey key, List<ActivityDay> days) {
  final tasks = [for (final d in days) ?d.task(key)];
  if (tasks.isEmpty) return 'Ainda sem registros neste período.';
  final fmt = NumberFormat.decimalPattern('pt_BR');
  switch (key) {
    case DailyTaskKey.hydration:
      final total = tasks.fold<int>(0, (sum, t) => sum + t.current);
      final avg = (total / tasks.length).round();
      final doneDays = tasks.where((t) => t.done).length;
      return 'Média de ${fmt.format(avg)} ml por dia. '
          'Meta batida em $doneDays de ${tasks.length} dias.';
    case DailyTaskKey.medication:
      final taken = tasks.fold<int>(0, (sum, t) => sum + t.current);
      final planned = tasks.fold<int>(0, (sum, t) => sum + t.target);
      return '$taken de $planned doses registradas.';
    case DailyTaskKey.exercise:
      final trained = tasks.where((t) => t.done).length;
      return 'Você treinou em $trained de ${tasks.length} dias.';
    case DailyTaskKey.meals:
      final done = tasks.fold<int>(0, (sum, t) => sum + t.current);
      final planned = tasks.fold<int>(0, (sum, t) => sum + t.target);
      return '$done de $planned refeições marcadas.';
  }
}

/// Variação de peso (kg) entre o primeiro e o último registro dos últimos
/// [days] dias; null com menos de dois registros ou menos de uma semana de
/// distância entre eles.
double? weightChange(List<WeightLog> logs, {int days = 28}) {
  if (logs.length < 2) return null;
  final sorted = [...logs]..sort((a, b) => a.loggedAt.compareTo(b.loggedAt));
  final last = sorted.last;
  final window = sorted
      .where((l) => last.loggedAt.difference(l.loggedAt).inDays <= days)
      .toList();
  if (window.length < 2) return null;
  if (last.loggedAt.difference(window.first.loggedAt).inDays < 7) return null;
  return last.weightKg - window.first.weightKg;
}

/// "−0,8 kg", "+1,2 kg" ou "sem variação".
String describeChange(double kg) {
  if (kg.abs() < .05) return 'sem variação';
  final text = NumberFormat('0.0', 'pt_BR').format(kg.abs());
  return '${kg < 0 ? '−' : '+'}$text kg';
}
