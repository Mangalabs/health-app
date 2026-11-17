import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../goals/goals_models.dart';
import '../goals/goals_repository.dart';
import '../health/health_models.dart';
import '../health/health_repository.dart';
import '../pet/pet_providers.dart';

/// Histórico de tarefas dos últimos [days] dias (de 7 a 30).
final activityHistoryProvider = FutureProvider.autoDispose
    .family<ActivityHistory, int>(
      (ref, days) => ref.watch(goalsRepositoryProvider).history(days: days),
    );

/// Pesos dos últimos 90 dias, do mais antigo ao mais novo.
final weightSeriesProvider = FutureProvider.autoDispose<List<WeightLog>>((
  ref,
) async {
  final now = ref.read(petClockProvider)();
  final logs = await ref
      .watch(healthRepositoryProvider)
      .weightLogsSince(now.subtract(const Duration(days: 90)));
  return [...logs]..sort((a, b) => a.loggedAt.compareTo(b.loggedAt));
});
