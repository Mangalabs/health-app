import 'package:flutter_riverpod/flutter_riverpod.dart';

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

final weightHistoryProvider = FutureProvider.autoDispose<List<WeightLog>>(
  (ref) => ref.watch(healthRepositoryProvider).weightHistory(),
);

final gamificationProvider = FutureProvider.autoDispose<GamificationStatus>(
  (ref) => ref.watch(healthRepositoryProvider).gamification(),
);

/// Puxar para atualizar na tela inicial.
void refreshHome(WidgetRef ref) {
  ref.invalidate(medicationsTodayProvider);
  ref.invalidate(hydrationTodayProvider);
  ref.invalidate(exerciseTodayProvider);
  ref.invalidate(weightHistoryProvider);
  ref.invalidate(gamificationProvider);
}
