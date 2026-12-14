import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../../core/models/app_user.dart';
import '../../core/models/body_goal.dart';
import '../../core/models/fasting_plan.dart';
import '../pet/pet_dna.dart';

class ProfileRepository {
  ProfileRepository(this._dio);

  final Dio _dio;

  /// Grava o pet escolhido no onboarding e devolve o perfil atualizado.
  /// O fuso só vai junto quando o aparelho informou um válido; se o servidor
  /// recusar o fuso (400), tenta de novo sem ele para não travar o cadastro.
  Future<Profile> saveOnboarding({
    required String petName,
    required PetDna dna,
    String? timezone,
  }) async {
    Future<Response<dynamic>> send(String? tz) => _dio.patch(
      '/profile',
      data: {
        'petName': petName,
        'petSpecies': dna.species.api,
        'petDna': dna.toJson(),
        'timezone': ?tz,
      },
    );

    Response<dynamic> response;
    try {
      response = await send(timezone);
    } on DioException catch (error) {
      if (timezone == null || error.response?.statusCode != 400) rethrow;
      response = await send(null);
    }
    return Profile.fromJson(
      Map<String, dynamic>.from(unwrap(response.data) as Map),
    );
  }

  /// Ajustes do perfil: só o que for informado é enviado.
  Future<Profile> updateSettings({
    bool? bodyMirror,
    int? dailyHydrationGoal,
    double? healthFloorBmi,
    Set<TrackedModule>? modules,
    FastingPlan? fastingPlan,
    String? fastingStartTime,
    int? fastingCustomHours,
    Map<int, FastingPlan>? fastingWeekPlan,
  }) async {
    final response = await _dio.patch(
      '/profile',
      data: {
        'bodyMirror': ?bodyMirror,
        'dailyHydrationGoal': ?dailyHydrationGoal,
        'healthFloorBmi': ?healthFloorBmi,
        if (modules != null) 'trackedModules': [for (final m in modules) m.api],
        'fastingPlan': ?fastingPlan?.api,
        'fastingStartTime': ?fastingStartTime,
        'fastingCustomHours': ?fastingCustomHours,
        if (fastingWeekPlan != null)
          'fastingWeekPlan': {
            for (final e in fastingWeekPlan.entries) '${e.key}': e.value.api,
          },
      },
    );
    return Profile.fromJson(
      Map<String, dynamic>.from(unwrap(response.data) as Map),
    );
  }

  /// Grava o "O que acompanhar" e o "Sobre você" (tudo opcional, menos os
  /// módulos) e marca o perfil como configurado.
  Future<Profile> savePreferences({
    required Set<TrackedModule> modules,
    int? heightCm,
    BodyGoal? goal,
    double? targetWeightKg,
    bool? bodyMirror,
    int? dailyHydrationGoal,
  }) async {
    final response = await _dio.patch(
      '/profile',
      data: {
        'trackedModules': [for (final m in modules) m.api],
        'heightCm': ?heightCm,
        'bodyGoal': ?goal?.api,
        'targetWeightKg': ?targetWeightKg,
        'bodyMirror': ?bodyMirror,
        'dailyHydrationGoal': ?dailyHydrationGoal,
        'setupCompleted': true,
      },
    );
    return Profile.fromJson(
      Map<String, dynamic>.from(unwrap(response.data) as Map),
    );
  }
}

final profileRepositoryProvider = Provider<ProfileRepository>(
  (ref) => ProfileRepository(ref.watch(dioProvider)),
);
