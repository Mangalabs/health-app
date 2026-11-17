import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import 'goals_models.dart';

class GoalsRepository {
  GoalsRepository(this._dio);

  final Dio _dio;

  Future<DailyGoal> today() async {
    final response = await _dio.get('/goals/today');
    return DailyGoal.fromJson(
      Map<String, dynamic>.from(unwrap(response.data) as Map),
    );
  }

  Future<ActivityHistory> history({int days = 7}) async {
    final response = await _dio.get(
      '/goals/history',
      queryParameters: {'days': days},
    );
    return ActivityHistory.fromJson(
      Map<String, dynamic>.from(unwrap(response.data) as Map),
    );
  }

  Future<DailyGoal> restDay() async {
    final response = await _dio.post('/goals/rest-day');
    return DailyGoal.fromJson(
      Map<String, dynamic>.from(unwrap(response.data) as Map),
    );
  }

  Future<List<Goal>> goals() async {
    final response = await _dio.get('/goals');
    final data = unwrap(response.data);
    if (data is! List) return const [];
    return data
        .whereType<Map>()
        .map((e) => Goal.tryParse(Map<String, dynamic>.from(e)))
        .whereType<Goal>()
        .toList();
  }

  /// Cria a meta de peso. Se o alvo estiver abaixo do piso de saúde, lança
  /// [TargetBelowFloor] até a pessoa confirmar com [confirmBelowFloor].
  Future<Goal?> createWeightGoal(
    double targetKg, {
    bool confirmBelowFloor = false,
  }) async {
    try {
      final response = await _dio.post(
        '/goals',
        data: {
          'type': 'WEIGHT',
          'targetValue': targetKg,
          if (confirmBelowFloor) 'confirmBelowFloor': true,
        },
      );
      return Goal.tryParse(
        Map<String, dynamic>.from(unwrap(response.data) as Map),
      );
    } on DioException catch (error) {
      final body = error.response?.data;
      if (error.response?.statusCode == 422 &&
          body is Map &&
          body['code'] == 'TARGET_BELOW_FLOOR') {
        final details = body['details'];
        final floor = details is Map ? details['floorKg'] : null;
        throw TargetBelowFloor(
          floor is num ? floor.toDouble() : 0,
          (body['error'] as String?) ?? '',
        );
      }
      rethrow;
    }
  }

  Future<Goal?> createWeeklyWorkouts(int perWeek) async {
    final response = await _dio.post(
      '/goals',
      data: {'type': 'WEEKLY_WORKOUTS', 'targetValue': perWeek},
    );
    return Goal.tryParse(
      Map<String, dynamic>.from(unwrap(response.data) as Map),
    );
  }

  Future<void> cancel(String id) => _dio.delete('/goals/$id');
}

final goalsRepositoryProvider = Provider<GoalsRepository>(
  (ref) => GoalsRepository(ref.watch(dioProvider)),
);

/// Meta do dia (tarefas, sequência, descanso).
final dailyGoalProvider = FutureProvider.autoDispose<DailyGoal>(
  (ref) => ref.watch(goalsRepositoryProvider).today(),
);

/// Metas de longo prazo ativas e concluídas.
final goalsProvider = FutureProvider.autoDispose<List<Goal>>(
  (ref) => ref.watch(goalsRepositoryProvider).goals(),
);
