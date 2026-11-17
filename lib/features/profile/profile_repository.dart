import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../../core/models/app_user.dart';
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
}

final profileRepositoryProvider = Provider<ProfileRepository>(
  (ref) => ProfileRepository(ref.watch(dioProvider)),
);
