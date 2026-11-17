import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../../core/utils/day_utils.dart';
import 'health_models.dart';

String _nowIso() => DateTime.now().toUtc().toIso8601String();

List<Map<String, dynamic>> _asList(dynamic body) {
  final data = unwrap(body);
  if (data is! List) return const [];
  return data.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
}

class HealthRepository {
  HealthRepository(this._dio);

  final Dio _dio;

  // Medicamentos
  Future<List<Medication>> medications() async {
    final response = await _dio.get('/medications');
    return _asList(response.data).map(Medication.fromJson).toList();
  }

  Future<List<MedicationLog>> medicationLogsToday() async {
    final response = await _dio.get(
      '/medications/logs',
      queryParameters: {
        'startDate': startOfDay(DateTime.now()).toUtc().toIso8601String(),
      },
    );
    return _asList(response.data)
        .map(MedicationLog.tryParse)
        .whereType<MedicationLog>()
        .toList();
  }

  Future<void> logMedication(String id, MedicationStatus status) =>
      _dio.post(
        '/medications/$id/log',
        data: {'status': status.api, 'loggedAt': _nowIso()},
      );

  Future<void> createMedication({
    required String name,
    required String dosage,
    required String timeOfDay,
    required int stockCount,
  }) =>
      _dio.post('/medications', data: {
        'name': name,
        'dosage': dosage,
        'timeOfDay': timeOfDay,
        'stockCount': stockCount,
      });

  Future<void> deactivateMedication(String id) =>
      _dio.patch('/medications/$id/deactivate');

  // Hidratação
  Future<int> hydrationToday() async {
    final response = await _dio
        .get('/hydration/daily', queryParameters: {'date': dayKey(DateTime.now())});
    final data = unwrap(response.data);
    return data is Map ? (data['totalMl'] as num?)?.toInt() ?? 0 : 0;
  }

  Future<void> addHydration(int amountMl) => _dio.post(
        '/hydration',
        data: {'amountMl': amountMl, 'loggedAt': _nowIso()},
      );

  // Refeições (só a marcação de que comeu)
  Future<List<MealLog>> mealsToday() async {
    final response = await _dio
        .get('/meals/daily', queryParameters: {'date': dayKey(DateTime.now())});
    return _asList(response.data)
        .map(MealLog.tryParse)
        .whereType<MealLog>()
        .toList();
  }

  Future<void> logMeal(MealType type) => _dio.post(
        '/meals',
        data: {'mealType': type.api, 'loggedAt': _nowIso()},
      );

  Future<void> removeMeal(String id) => _dio.delete('/meals/$id');

  // Exercício
  Future<ExerciseLog?> exerciseToday() async {
    final response = await _dio
        .get('/exercise/daily', queryParameters: {'date': dayKey(DateTime.now())});
    final data = unwrap(response.data);
    return data is Map ? ExerciseLog.fromJson(Map<String, dynamic>.from(data)) : null;
  }

  /// Quantos treinos foram registrados desde [since].
  Future<int> workoutsSince(DateTime since) async {
    final response = await _dio.get(
      '/exercise/history',
      queryParameters: {'startDate': since.toUtc().toIso8601String()},
    );
    return _asList(response.data)
        .where((log) => log['didExercise'] == true)
        .length;
  }

  Future<void> logExercise({required bool didExercise, int? minutes}) =>
      _dio.post('/exercise', data: {
        'didExercise': didExercise,
        'durationMinutes': ?minutes,
        'loggedAt': _nowIso(),
      });

  // Peso
  Future<List<WeightLog>> weightHistory() async {
    final response = await _dio.get('/weight/history');
    return _asList(response.data)
        .map(WeightLog.tryParse)
        .whereType<WeightLog>()
        .toList();
  }

  /// Pesos registrados desde [since] (o servidor devolve do mais novo ao mais antigo).
  Future<List<WeightLog>> weightLogsSince(DateTime since) async {
    final response = await _dio.get(
      '/weight/history',
      queryParameters: {'startDate': since.toUtc().toIso8601String()},
    );
    return _asList(response.data)
        .map(WeightLog.tryParse)
        .whereType<WeightLog>()
        .toList();
  }

  Future<void> addWeight(double kg) => _dio.post(
        '/weight',
        data: {'weightKg': kg, 'loggedAt': _nowIso()},
      );

  // Gamificação
  Future<GamificationStatus> gamification() async {
    final response = await _dio.get('/gamification/status');
    return GamificationStatus.fromJson(
      Map<String, dynamic>.from(unwrap(response.data) as Map),
    );
  }
}

final healthRepositoryProvider =
    Provider<HealthRepository>((ref) => HealthRepository(ref.watch(dioProvider)));
