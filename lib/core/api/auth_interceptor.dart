import 'package:dio/dio.dart';

import '../storage/token_storage.dart';

/// Resposta do backend sem o envelope `{ data: ... }`.
dynamic _unwrap(dynamic body) =>
    body is Map<String, dynamic> && body.containsKey('data')
        ? body['data']
        : body;

/// Troca o refresh token por um par novo de tokens.
///
/// Várias requisições podem receber 401 ao mesmo tempo, mas o refresh token é
/// de uso único: todas esperam a mesma renovação (single-flight).
class TokenRefresher {
  TokenRefresher({required this._dio, required this._storage});

  /// Dio sem interceptors, para a renovação nunca disparar outra renovação.
  final Dio _dio;
  final TokenStorage _storage;
  Future<String?>? _inflight;

  /// Novo access token, ou `null` quando a sessão acabou de verdade.
  /// Falhas transitórias (rede, 5xx) são relançadas: não derrubam a sessão.
  Future<String?> refresh() =>
      _inflight ??= _run().whenComplete(() => _inflight = null);

  Future<String?> _run() async {
    final refreshToken = await _storage.readRefreshToken();
    if (refreshToken == null || refreshToken.isEmpty) return null;

    try {
      final response = await _dio.post(
        '/auth/refresh',
        data: {'refreshToken': refreshToken},
      );
      final payload = _unwrap(response.data);
      final access = payload is Map ? payload['accessToken'] as String? : null;
      final refresh = payload is Map ? payload['refreshToken'] as String? : null;
      if (access == null || refresh == null) return null;

      await _storage.saveTokens(access, refresh);
      return access;
    } on DioException catch (error) {
      final status = error.response?.statusCode;
      if (status != null && status >= 400 && status < 500) return null;
      rethrow;
    }
  }
}

/// Anexa o access token e, num 401, renova a sessão e repete a requisição.
class AuthInterceptor extends Interceptor {
  AuthInterceptor({
    required this.dio,
    required this.storage,
    required this.refresher,
    required this.onSessionExpired,
  });

  final Dio dio;
  final TokenStorage storage;
  final TokenRefresher refresher;

  /// Chamado quando não há mais como renovar (refresh inválido/expirado).
  final Future<void> Function() onSessionExpired;

  static const _retriedKey = 'auth_retried';

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    final token = await storage.readToken();
    if (token != null && token.isNotEmpty) {
      options.headers['Authorization'] = 'Bearer $token';
    }
    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final request = err.requestOptions;
    final isAuthCall = request.path.startsWith('/auth/');
    final alreadyRetried = request.extra[_retriedKey] == true;

    if (err.response?.statusCode != 401 || isAuthCall || alreadyRetried) {
      return handler.next(err);
    }

    try {
      // Outra requisição pode já ter renovado enquanto esta voava com o token
      // antigo: então basta repetir com o token atual, sem gastar outro refresh.
      final sent = request.headers['Authorization'];
      final current = await storage.readToken();
      final alreadyRenewed =
          current != null && current.isNotEmpty && sent != 'Bearer $current';

      final token = alreadyRenewed ? current : await refresher.refresh();
      if (token == null) {
        await onSessionExpired();
        return handler.next(err);
      }

      request.extra[_retriedKey] = true;
      request.headers['Authorization'] = 'Bearer $token';
      return handler.resolve(await dio.fetch<dynamic>(request));
    } on DioException catch (retryError) {
      return handler.next(retryError);
    }
  }
}
