import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:healthy_app/core/api/auth_interceptor.dart';
import 'package:healthy_app/core/storage/token_storage.dart';

typedef _Handler = ResponseBody Function(RequestOptions options);

ResponseBody _json(int status, Object body) => ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.handler);

  final _Handler handler;
  final calls = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls.add(options);
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

class _Rig {
  _Rig({required this.api, required this.auth});

  final _FakeAdapter api;
  final _FakeAdapter auth;
  final storage = TokenStorage();
  var expired = 0;
  late final Dio dio;

  List<RequestOptions> get refreshCalls =>
      auth.calls.where((c) => c.path == '/auth/refresh').toList();
}

/// Monta um Dio com o interceptor real e servidores falsos.
Future<_Rig> _rig({
  required _Handler api,
  required _Handler auth,
  String? access = 'old-access',
  String? refresh = 'refresh-1',
}) async {
  FlutterSecureStorage.setMockInitialValues({
    'healthy_access_token': ?access,
    'healthy_refresh_token': ?refresh,
  });

  final rig = _Rig(api: _FakeAdapter(api), auth: _FakeAdapter(auth));
  final refresherDio = Dio(BaseOptions(baseUrl: 'http://x'))
    ..httpClientAdapter = rig.auth;

  rig.dio = Dio(BaseOptions(baseUrl: 'http://x'))
    ..httpClientAdapter = rig.api;
  rig.dio.interceptors.add(
    AuthInterceptor(
      dio: rig.dio,
      storage: rig.storage,
      refresher: TokenRefresher(dio: refresherDio, storage: rig.storage),
      onSessionExpired: () async => rig.expired++,
    ),
  );
  return rig;
}

ResponseBody _okRefresh(RequestOptions _) => _json(200, {
      'data': {'accessToken': 'new-access', 'refreshToken': 'refresh-2'},
    });

void main() {
  test('401 renova o token e repete a requisição com o token novo', () async {
    final rig = await _rig(
      api: (o) => o.headers['Authorization'] == 'Bearer new-access'
          ? _json(200, {'data': 'ok'})
          : _json(401, {'error': 'Unauthorized'}),
      auth: _okRefresh,
    );

    final response = await rig.dio.get('/medications');

    expect(response.data['data'], 'ok');
    expect(rig.api.calls, hasLength(2));
    expect(rig.refreshCalls, hasLength(1));
    expect(rig.refreshCalls.single.data, {'refreshToken': 'refresh-1'});
    expect(rig.expired, 0);
    expect(await rig.storage.readToken(), 'new-access');
    expect(await rig.storage.readRefreshToken(), 'refresh-2');
  });

  test('várias requisições com 401 renovam uma única vez', () async {
    final rig = await _rig(
      api: (o) => o.headers['Authorization'] == 'Bearer new-access'
          ? _json(200, {'data': o.path})
          : _json(401, {'error': 'Unauthorized'}),
      auth: _okRefresh,
    );

    final results = await Future.wait([
      rig.dio.get('/a'),
      rig.dio.get('/b'),
      rig.dio.get('/c'),
    ]);

    expect(results.map((r) => r.data['data']), ['/a', '/b', '/c']);
    expect(rig.refreshCalls, hasLength(1));
    expect(rig.expired, 0);
  });

  test('refresh recusado (401) encerra a sessão uma vez', () async {
    final rig = await _rig(
      api: (_) => _json(401, {'error': 'Unauthorized'}),
      auth: (_) => _json(401, {'error': 'Sessão expirada. Faça login novamente.'}),
    );

    await expectLater(
      rig.dio.get('/medications'),
      throwsA(isA<DioException>()),
    );

    expect(rig.expired, 1);
    expect(rig.api.calls, hasLength(1));
  });

  test('sem refresh token guardado encerra a sessão sem chamar a API', () async {
    final rig = await _rig(
      api: (_) => _json(401, {'error': 'Unauthorized'}),
      auth: _okRefresh,
      refresh: null,
    );

    await expectLater(rig.dio.get('/x'), throwsA(isA<DioException>()));

    expect(rig.expired, 1);
    expect(rig.refreshCalls, isEmpty);
  });

  test('falha de servidor na renovação NÃO derruba a sessão', () async {
    final rig = await _rig(
      api: (_) => _json(401, {'error': 'Unauthorized'}),
      auth: (_) => _json(503, {'error': 'indisponível'}),
    );

    await expectLater(rig.dio.get('/x'), throwsA(isA<DioException>()));

    expect(rig.expired, 0);
    expect(await rig.storage.readRefreshToken(), 'refresh-1');
  });

  test('não repete em loop: 401 após a renovação vira erro', () async {
    final rig = await _rig(
      api: (_) => _json(401, {'error': 'Unauthorized'}),
      auth: _okRefresh,
    );

    await expectLater(rig.dio.get('/x'), throwsA(isA<DioException>()));

    expect(rig.api.calls, hasLength(2));
    expect(rig.refreshCalls, hasLength(1));
  });

  test('401 de rotas /auth/ não tenta renovar (ex.: senha errada)', () async {
    final rig = await _rig(
      api: (_) => _json(401, {'error': 'Credenciais inválidas.'}),
      auth: _okRefresh,
    );

    await expectLater(
      rig.dio.post('/auth/login', data: {}),
      throwsA(isA<DioException>()),
    );

    expect(rig.refreshCalls, isEmpty);
    expect(rig.expired, 0);
  });

  test('requisição que voou com token antigo reaproveita a renovação já feita',
      () async {
    final rig = await _rig(
      api: (o) => o.headers['Authorization'] == 'Bearer new-access'
          ? _json(200, {'data': 'ok'})
          : _json(401, {'error': 'Unauthorized'}),
      auth: _okRefresh,
    );

    // Primeira renovação já aconteceu antes de a segunda resposta 401 chegar.
    await rig.dio.get('/a');
    final stale = RequestOptions(
      path: '/b',
      headers: {'Authorization': 'Bearer old-access'},
    );
    final handler = _CaptureHandler();
    await rig.dio.interceptors
        .whereType<AuthInterceptor>()
        .single
        .onError(
          DioException(
            requestOptions: stale,
            response: Response(requestOptions: stale, statusCode: 401),
          ),
          handler,
        );

    expect(handler.resolved, isTrue);
    expect(rig.refreshCalls, hasLength(1)); // nenhum refresh extra
  });
}

class _CaptureHandler extends ErrorInterceptorHandler {
  bool resolved = false;

  @override
  void resolve(Response response) => resolved = true;
}
