import 'dart:async' as async;

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/auth_controller.dart';
import '../config/env.dart';
import '../storage/token_storage.dart';
import 'auth_interceptor.dart';

/// As respostas da API vêm embrulhadas em `{ data: ... }`.
dynamic unwrap(dynamic body) =>
    body is Map<String, dynamic> && body.containsKey('data')
        ? body['data']
        : body;

BaseOptions _baseOptions() => BaseOptions(
      baseUrl: Env.apiUrl,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 10),
      headers: {'Content-Type': 'application/json'},
    );

final dioProvider = Provider<Dio>((ref) {
  final dio = Dio(_baseOptions());
  final storage = ref.watch(tokenStorageProvider);

  dio.interceptors.add(
    AuthInterceptor(
      dio: dio,
      storage: storage,
      // Dio separado, sem interceptors: a renovação não pode se renovar.
      refresher: TokenRefresher(dio: Dio(_baseOptions()), storage: storage),
      onSessionExpired: () =>
          ref.read(authControllerProvider.notifier).sessionExpired(),
    ),
  );

  return dio;
});

/// Extrai uma mensagem amigável de um erro do Dio.
/// Erro com uma mensagem já pronta para a pessoa ler (validação local etc.).
class FriendlyException implements Exception {
  const FriendlyException(this.message);

  final String message;

  @override
  String toString() => message;
}

String apiErrorMessage(
  Object error, {
  String fallback = 'Algo deu errado. Tente novamente.',
}) {
  if (error is FriendlyException) return error.message;
  // `Future.wait` em records embrulha os erros; mostramos o primeiro.
  if (error is ParallelWaitError) {
    final errors = error.errors;
    final Object? first = switch (errors) {
      (final async.AsyncError a, _) => a.error,
      (_, final async.AsyncError b) => b.error,
      _ => null,
    };
    if (first != null) return apiErrorMessage(first, fallback: fallback);
  }
  if (error is DioException) {
    final data = error.response?.data;
    // O filtro de exceções do backend usa `error`; `message` é o formato padrão do Nest.
    final message = data is Map ? (data['error'] ?? data['message']) : null;
    if (message is String && message.isNotEmpty) return message;
    if (message is List && message.isNotEmpty) return message.first.toString();
    if (error.type == DioExceptionType.connectionError ||
        error.type == DioExceptionType.connectionTimeout) {
      return 'Sem conexão com o servidor.';
    }
  }
  return fallback;
}
