import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../../core/models/app_user.dart';
import '../../core/storage/token_storage.dart';

class AuthRepository {
  AuthRepository(this._dio, this._storage);

  final Dio _dio;
  final TokenStorage _storage;

  Future<AppUser> login(String email, String password) =>
      _authenticate('/auth/login', {'email': email, 'password': password});

  Future<AppUser> register(String name, String email, String password) =>
      _authenticate(
        '/auth/register',
        {'name': name, 'email': email, 'password': password},
      );

  Future<void> forgotPassword(String email) =>
      _dio.post('/auth/forgot-password', data: {'email': email});

  Future<void> resetPassword(
    String email,
    String token,
    String newPassword,
  ) =>
      _dio.post(
        '/auth/reset-password',
        data: {'email': email, 'token': token, 'newPassword': newPassword},
      );

  Future<AppUser> _authenticate(String path, Map<String, dynamic> body) async {
    final response = await _dio.post(path, data: body);
    final payload = unwrap(response.data) as Map<String, dynamic>;
    final token =
        (payload['accessToken'] ?? payload['access_token']) as String?;
    final userJson = payload['user'] as Map<String, dynamic>?;

    if (token == null || userJson == null) {
      throw StateError('Token ou usuário ausente na resposta da API');
    }

    final user = AppUser.fromJson(userJson);
    await _storage.saveSession(
      token,
      user,
      refreshToken: payload['refreshToken'] as String?,
    );
    return user;
  }

  Future<AppUser?> restoreSession() async {
    final token = await _storage.readToken();
    if (token == null || token.isEmpty) return null;
    return _storage.readUser();
  }

  /// Guarda o usuário atualizado (ex.: depois do onboarding) sem mexer nos tokens.
  Future<void> saveUser(AppUser user) => _storage.saveUser(user);

  /// Encerra a sessão local na hora e revoga o refresh token no servidor
  /// (melhor esforço: sem rede, o token ainda expira sozinho).
  Future<void> logout() async {
    final refreshToken = await _storage.readRefreshToken();
    await _storage.clear();
    if (refreshToken == null || refreshToken.isEmpty) return;
    try {
      await _dio.post('/auth/logout', data: {'refreshToken': refreshToken});
    } catch (_) {}
  }
}

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) =>
      AuthRepository(ref.watch(dioProvider), ref.watch(tokenStorageProvider)),
);
