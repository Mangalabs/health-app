import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import 'weather_models.dart';

class WeatherRepository {
  WeatherRepository(this._dio);

  final Dio _dio;

  Future<List<City>> cities(String query) async {
    final response = await _dio.get(
      '/weather/cities',
      queryParameters: {'q': query},
    );
    final data = unwrap(response.data);
    return [
      if (data is List)
        for (final item in data.whereType<Map>())
          City.fromJson(Map<String, dynamic>.from(item)),
    ];
  }

  /// A posição vai no corpo, para não ficar registrada em endereços.
  Future<Map<String, dynamic>> report(Map<String, dynamic> query) async {
    final response = await _dio.post(
      '/weather/report',
      data: query,
      // O servidor consulta várias fontes públicas; algumas demoram.
      options: Options(receiveTimeout: const Duration(seconds: 25)),
    );
    return Map<String, dynamic>.from(unwrap(response.data) as Map);
  }
}

final weatherRepositoryProvider = Provider<WeatherRepository>(
  (ref) => WeatherRepository(ref.watch(dioProvider)),
);
