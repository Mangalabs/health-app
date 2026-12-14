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

  /// Registros desde ontem: uma dose da noite pode ser confirmada depois da
  /// meia-noite.
  Future<List<MedicationLog>> medicationLogsToday() async {
    final today = startOfDay(DateTime.now());
    final response = await _dio.get(
      '/medications/logs',
      queryParameters: {
        'startDate': DateTime(today.year, today.month, today.day - 1)
            .toUtc()
            .toIso8601String(),
      },
    );
    return _asList(response.data)
        .map(MedicationLog.tryParse)
        .whereType<MedicationLog>()
        .toList();
  }

  /// [scheduledFor] diz qual dose é; com ela, repetir o envio não duplica.
  Future<void> logMedication(
    String id,
    MedicationStatus status, {
    String? scheduledFor,
    DateTime? at,
  }) =>
      _dio.post(
        '/medications/$id/log',
        data: {
          'status': status.api,
          'loggedAt': at?.toUtc().toIso8601String() ?? _nowIso(),
          'scheduledFor': ?scheduledFor,
        },
      );

  /// Cria o remédio, ou, com [id], troca os dados de um que já existe.
  Future<void> saveMedication({
    String? id,
    required String name,
    required String dosage,
    required List<String> times,
    required MedicationFrequency frequency,
    Set<int> weekdays = const {},
    int? monthDay,
    required int stockCount,
  }) {
    final data = {
      'name': name,
      'dosage': dosage,
      'times': times,
      'frequency': frequency.api,
      if (frequency == MedicationFrequency.weekly)
        'weekdays': weekdays.toList()..sort(),
      if (frequency == MedicationFrequency.monthly) 'monthDay': monthDay,
      'stockCount': stockCount,
    };
    return id == null
        ? _dio.post('/medications', data: data)
        : _dio.patch('/medications/$id', data: data);
  }

  Future<void> deactivateMedication(String id) =>
      _dio.patch('/medications/$id/deactivate');

  // Hidratação
  Future<int> hydrationToday() => hydrationOn(dayKey(DateTime.now()));

  /// Água de um dia (`yyyy-MM-dd`), em ml.
  Future<int> hydrationOn(String day) async {
    final response =
        await _dio.get('/hydration/daily', queryParameters: {'date': day});
    final data = unwrap(response.data);
    return data is Map ? (data['totalMl'] as num?)?.toInt() ?? 0 : 0;
  }

  Future<void> addHydration(int amountMl, {DateTime? at}) => _dio.post(
        '/hydration',
        data: {
          'amountMl': amountMl,
          'loggedAt': at?.toUtc().toIso8601String() ?? _nowIso(),
        },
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

  Future<void> logMeal(MealType type, {DateTime? at}) => _dio.post(
        '/meals',
        data: {
          'mealType': type.api,
          'loggedAt': at?.toUtc().toIso8601String() ?? _nowIso(),
        },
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

  Future<void> logExercise({
    required bool didExercise,
    int? minutes,
    DateTime? at,
  }) =>
      _dio.post('/exercise', data: {
        'didExercise': didExercise,
        'durationMinutes': ?minutes,
        'loggedAt': at?.toUtc().toIso8601String() ?? _nowIso(),
      });

  /// O dia do último treino entre os registros mais recentes.
  Future<DateTime?> lastWorkout() async {
    final response = await _dio.get('/exercise/history');
    DateTime? last;
    for (final log in _asList(response.data)) {
      if (log['didExercise'] != true) continue;
      final at = DateTime.tryParse((log['loggedAt'] as String?) ?? '')?.toLocal();
      if (at != null && (last == null || at.isAfter(last))) last = at;
    }
    return last;
  }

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
