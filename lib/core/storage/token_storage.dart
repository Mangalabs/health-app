import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../models/app_user.dart';

const _tokenKey = 'healthy_access_token';
const _refreshKey = 'healthy_refresh_token';
const _userKey = 'healthy_user_data';

class TokenStorage {
  TokenStorage([FlutterSecureStorage? storage])
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  Future<String?> readToken() => _read(_tokenKey);

  Future<String?> readRefreshToken() => _read(_refreshKey);

  Future<String?> _read(String key) async {
    try {
      return await _storage.read(key: key);
    } catch (_) {
      return null;
    }
  }

  /// Guarda os dois tokens; chamado no login e a cada renovação.
  Future<void> saveTokens(String accessToken, String? refreshToken) async {
    await _storage.write(key: _tokenKey, value: accessToken);
    if (refreshToken == null || refreshToken.isEmpty) {
      await _storage.delete(key: _refreshKey);
    } else {
      await _storage.write(key: _refreshKey, value: refreshToken);
    }
  }

  Future<void> saveSession(
    String token,
    AppUser user, {
    String? refreshToken,
  }) async {
    await saveTokens(token, refreshToken);
    await _storage.write(key: _userKey, value: jsonEncode(user.toJson()));
  }

  Future<AppUser?> readUser() async {
    try {
      final raw = await _storage.read(key: _userKey);
      if (raw == null) return null;
      return AppUser.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveUser(AppUser user) =>
      _storage.write(key: _userKey, value: jsonEncode(user.toJson()));

  Future<void> clear() async {
    await _storage.delete(key: _tokenKey);
    await _storage.delete(key: _refreshKey);
    await _storage.delete(key: _userKey);
  }
}

final tokenStorageProvider = Provider<TokenStorage>((ref) => TokenStorage());
