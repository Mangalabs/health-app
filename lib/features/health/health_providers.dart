import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../fasting/fasting_repository.dart';
import '../goals/goals_repository.dart';
import 'health_models.dart';
import 'health_repository.dart';

typedef MedicationsToday = ({List<Medication> items, List<MedicationLog> logs});

/// Medicamentos ativos junto dos registros de hoje, carregados de uma vez.
final medicationsTodayProvider =
    FutureProvider.autoDispose<MedicationsToday>((ref) async {
  final repo = ref.watch(healthRepositoryProvider);
  final (items, logs) =
      await (repo.medications(), repo.medicationLogsToday()).wait;
  return (items: items, logs: logs);
});

final hydrationTodayProvider = FutureProvider.autoDispose<int>(
  (ref) => ref.watch(healthRepositoryProvider).hydrationToday(),
);

final exerciseTodayProvider = FutureProvider.autoDispose<ExerciseLog?>(
  (ref) => ref.watch(healthRepositoryProvider).exerciseToday(),
);

final mealsTodayProvider = FutureProvider.autoDispose<List<MealLog>>(
  (ref) => ref.watch(healthRepositoryProvider).mealsToday(),
);

final weightHistoryProvider = FutureProvider.autoDispose<List<WeightLog>>(
  (ref) => ref.watch(healthRepositoryProvider).weightHistory(),
);

final gamificationProvider = FutureProvider.autoDispose<GamificationStatus>(
  (ref) => ref.watch(healthRepositoryProvider).gamification(),
);

/// Conta os registros feitos nas telas; quem cuida dos avisos refaz a agenda
/// para não lembrar do que já foi feito.
class HabitsChanged extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

final habitsChangedProvider = NotifierProvider<HabitsChanged, int>(
  HabitsChanged.new,
);

/// Depois de registrar um hábito: nível, sequência, moedas e meta do dia.
void refreshProgress(WidgetRef ref) {
  ref.invalidate(gamificationProvider);
  ref.invalidate(dailyGoalProvider);
  ref.read(habitsChangedProvider.notifier).bump();
}

/// Puxar para atualizar na tela inicial.
void refreshHome(WidgetRef ref) {
  ref.invalidate(medicationsTodayProvider);
  ref.invalidate(hydrationTodayProvider);
  ref.invalidate(exerciseTodayProvider);
  ref.invalidate(mealsTodayProvider);
  ref.invalidate(fastingProvider);
  ref.invalidate(weightHistoryProvider);
  ref.invalidate(gamificationProvider);
  ref.invalidate(dailyGoalProvider);
}
