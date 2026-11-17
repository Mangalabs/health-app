import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/auth_controller.dart';
import '../goals/goals_models.dart';
import '../goals/goals_repository.dart';
import '../health/health_repository.dart';
import 'pet_state.dart';

/// Relógio injetável (os testes trocam por um horário fixo).
final petClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Tenta carregar [load]; se falhar, devolve [fallback] para o pet continuar
/// aparecendo mesmo quando uma das fontes estiver fora do ar.
Future<T> _orElse<T>(Future<T> Function() load, T fallback) async {
  try {
    return await load();
  } catch (_) {
    return fallback;
  }
}

/// Estado do pet (corpo, humor e vitalidade), calculado a partir do perfil, do
/// histórico de hábitos, dos pesos e dos treinos. Recalcula quando a meta do
/// dia é atualizada (ou seja, depois de qualquer registro de hábito).
final petStateProvider = FutureProvider.autoDispose<PetState>((ref) async {
  final profile = ref.watch(authControllerProvider).user?.profile;
  if (profile == null) throw StateError('Sem perfil');

  final now = ref.read(petClockProvider)();
  final goals = ref.read(goalsRepositoryProvider);
  final health = ref.read(healthRepositoryProvider);

  final today = _orElse<DailyGoal?>(
    () => ref.watch(dailyGoalProvider.future),
    null,
  );
  final history = _orElse(
    () => goals.history(days: 28),
    ActivityHistory.empty,
  );
  // O corpo só depende de peso e treino se a pessoa acompanha esses módulos.
  final weights = profile.bodyMirror
      ? _orElse<List<WeightPoint>>(() async {
          final logs = await health.weightLogsSince(
            now.subtract(const Duration(days: 90)),
          );
          return [for (final l in logs) WeightPoint(l.loggedAt, l.weightKg)];
        }, const [])
      : Future.value(const <WeightPoint>[]);
  final workouts = profile.bodyMirror
      ? _orElse(
          () => health.workoutsSince(now.subtract(const Duration(days: 28))),
          0,
        )
      : Future.value(0);

  final (todayGoal, activity, weightList, workoutCount) =
      await (today, history, weights, workouts).wait;

  return computePetState(
    PetInputs(
      profile: profile,
      history: activity,
      today: todayGoal,
      weights: weightList,
      workouts28: workoutCount,
      now: now,
    ),
  );
});
