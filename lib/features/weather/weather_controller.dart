import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/api/api_client.dart';
import '../auth/auth_controller.dart';
import '../pet/pet_providers.dart';
import 'location_service.dart';
import 'weather_models.dart';
import 'weather_repository.dart';

class WeatherState {
  const WeatherState({
    this.loaded = false,
    this.place,
    this.report,
    this.fetchedAt,
    this.busy = false,
    this.error,
  });

  final bool loaded;

  /// Nulo: a pessoa ainda não ligou o clima.
  final WeatherPlace? place;

  /// O último relatório recebido, mesmo que já esteja antigo.
  final WeatherReport? report;
  final DateTime? fetchedAt;
  final bool busy;

  /// Por que a última atualização falhou.
  final String? error;

  WeatherState copyWith({bool? busy, String? error, bool clearError = false}) =>
      WeatherState(
        loaded: loaded,
        place: place,
        report: report,
        fetchedAt: fetchedAt,
        busy: busy ?? this.busy,
        error: clearError ? null : (error ?? this.error),
      );
}

/// Guarda o município escolhido e o último relatório no celular e os mantém em
/// dia enquanto o app está aberto. Nada roda em segundo plano.
class WeatherController extends Notifier<WeatherState> {
  static const refreshEvery = Duration(minutes: 15);
  static const relocateEvery = Duration(hours: 6);
  static const storeKey = 'weather';

  Future<void>? _loading;
  Future<void>? _refreshing;
  String? _user;

  /// Refaz as regras que dependem da hora (noite, pijama, validade). Só existe
  /// com uma cidade escolhida.
  Timer? _tick;

  /// Muda quando a pessoa troca de cidade: respostas antigas são ignoradas.
  int _generation = 0;

  @override
  WeatherState build() {
    _user = ref.watch(authControllerProvider.select((a) => a.user?.id));
    _generation++;
    _refreshing = null;
    final user = _user;
    if (user == null) return const WeatherState();

    final lifecycle = AppLifecycleListener(onResume: refreshIfOld);
    ref.onDispose(() {
      lifecycle.dispose();
      _stopClock();
    });
    _loading = _load(user);
    return const WeatherState();
  }

  DateTime get _now => ref.read(petClockProvider)();

  void _startClock() =>
      _tick ??= Timer.periodic(const Duration(minutes: 5), (_) => _onTick());

  void _stopClock() {
    _tick?.cancel();
    _tick = null;
  }

  Future<void> _load(String user) async {
    var loaded = const WeatherState(loaded: true);
    try {
      final store = await SharedPreferences.getInstance();
      final saved = store.getString(storeKey);
      if (saved != null) {
        final data = Map<String, dynamic>.from(jsonDecode(saved) as Map);
        if (data['user'] == user) {
          final report = data['report'];
          loaded = WeatherState(
            loaded: true,
            place: WeatherPlace.fromJson(
              Map<String, dynamic>.from(data['place'] as Map),
            ),
            report: report is Map
                ? WeatherReport.fromJson(Map<String, dynamic>.from(report))
                : null,
            fetchedAt: DateTime.tryParse('${data['fetchedAt']}'),
          );
        }
      }
    } catch (_) {
      // Sem armazenamento ou dado estragado: começa sem cidade.
    }
    if (!ref.mounted || _user != user) return;
    state = loaded;
    if (loaded.place != null) {
      _startClock();
      unawaited(refreshIfOld());
    }
  }

  void _onTick() {
    if (state.place == null) return;
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle != null && lifecycle != AppLifecycleState.resumed) return;
    state = state.copyWith();
    unawaited(refreshIfOld());
  }

  /// Atualiza se o que há tem mais de 15 minutos ou se a última falhou.
  Future<void> refreshIfOld() async {
    await _loading;
    if (!ref.mounted || state.place == null) return;
    final at = state.fetchedAt;
    if (at != null && state.error == null && _now.difference(at) < refreshEvery) {
      return;
    }
    await refresh();
  }

  Future<void> refresh() =>
      _refreshing ??= _refresh().whenComplete(() => _refreshing = null);

  Future<void> _refresh() async {
    await _loading;
    if (!ref.mounted) return;
    final place = state.place;
    if (place == null) return;
    final generation = _generation;
    state = state.copyWith(busy: true);
    try {
      final moved = await _movedTo(place);
      final raw = await ref
          .read(weatherRepositoryProvider)
          .report(
            moved == null
                ? place.toQuery()
                : {'lat': moved.lat, 'lon': moved.lon, 'source': 'gps'},
          );
      if (!ref.mounted || generation != _generation) return;
      await _accept(
        raw,
        locatedAt: moved == null ? place.locatedAt : _now,
        approximate: moved == null && place.approximate,
      );
    } catch (error) {
      if (!ref.mounted || generation != _generation) return;
      state = state.copyWith(
        busy: false,
        error: apiErrorMessage(
          error,
          fallback: 'Não consegui atualizar o clima.',
        ),
      );
    }
  }

  /// Quem usa a própria localização é relido de tempos em tempos, só se a
  /// permissão continuar dada. Sem perguntar nada.
  Future<Point?> _movedTo(WeatherPlace place) async {
    if (!place.fromGps) return null;
    final at = place.locatedAt;
    if (at != null && _now.difference(at) < relocateEvery) return null;
    final location = ref.read(locationServiceProvider);
    if (!await location.allowed()) return null;
    try {
      return await location.current();
    } catch (_) {
      return null;
    }
  }

  /// Pede a permissão e passa a usar o município onde o aparelho está.
  Future<void> useMyLocation() async {
    final point = await ref.read(locationServiceProvider).current();
    await _change({
      'lat': point.lat,
      'lon': point.lon,
      'source': 'gps',
    }, locatedAt: _now);
  }

  Future<void> useCity(City city) =>
      _change({'ibge': city.ibge, 'source': 'manual'});

  /// Troca de lugar. Se falhar, o anterior continua e o erro sobe.
  Future<void> _change(
    Map<String, dynamic> query, {
    DateTime? locatedAt,
  }) async {
    await _loading;
    final raw = await ref.read(weatherRepositoryProvider).report(query);
    if (!ref.mounted) return;
    _generation++;
    _refreshing = null;
    await _accept(raw, locatedAt: locatedAt);
  }

  Future<void> _accept(
    Map<String, dynamic> raw, {
    DateTime? locatedAt,
    bool? approximate,
  }) async {
    final now = _now;
    final report = WeatherReport.fromJson(
      WeatherReport.keepingAlerts(raw, state.report, now),
    );
    final place = report.place.copyWith(
      locatedAt: locatedAt,
      approximate: approximate == true ? true : null,
    );
    state = WeatherState(
      loaded: true,
      place: place,
      report: report,
      fetchedAt: now,
    );
    _startClock();
    final user = _user;
    try {
      final store = await SharedPreferences.getInstance();
      await store.setString(
        storeKey,
        jsonEncode({
          'user': user,
          'place': place.toJson(),
          'report': report.raw,
          'fetchedAt': now.toIso8601String(),
        }),
      );
    } catch (_) {
      // Sem armazenamento, vale enquanto o app estiver aberto.
    }
  }

  /// Desliga o clima e apaga o que estava guardado no celular.
  Future<void> turnOff() async {
    await _loading;
    _generation++;
    _refreshing = null;
    _stopClock();
    state = const WeatherState(loaded: true);
    try {
      final store = await SharedPreferences.getInstance();
      await store.remove(storeKey);
    } catch (_) {}
  }
}

final weatherControllerProvider =
    NotifierProvider<WeatherController, WeatherState>(WeatherController.new);
