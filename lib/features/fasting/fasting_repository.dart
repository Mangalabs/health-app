import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../../core/models/fasting_plan.dart';
import 'fasting_models.dart';

/// Chamadas do jejum. Toda ação sobre um jejum devolve o estado novo.
class FastingRepository {
  FastingRepository(this._dio);

  final Dio _dio;

  Map<String, dynamic> _map(Response<dynamic> response) =>
      Map<String, dynamic>.from(unwrap(response.data) as Map);

  FastingOverview _read(Response<dynamic> response) =>
      FastingOverview.fromJson(_map(response));

  String _iso(DateTime time) => time.toUtc().toIso8601String();

  Future<FastingOverview> overview() async => _read(await _dio.get('/fasting'));

  Future<FastingStats> stats() async =>
      FastingStats.fromJson(_map(await _dio.get('/fasting/stats')));

  Future<FastingOverview> start([
    DateTime? startedAt,
    FastingPlan? plan,
  ]) async => _read(
    await _dio.post(
      '/fasting/start',
      data: {
        if (startedAt != null) 'startedAt': _iso(startedAt),
        'plan': ?plan?.api,
      },
    ),
  );

  Future<FastingOverview> end([DateTime? endedAt]) async => _read(
    await _dio.post(
      '/fasting/end',
      data: {if (endedAt != null) 'endedAt': _iso(endedAt)},
    ),
  );

  Future<FastingOverview> add(
    DateTime startedAt,
    DateTime endedAt,
    FastingPlan plan,
  ) async => _read(
    await _dio.post(
      '/fasting',
      data: {
        'startedAt': _iso(startedAt),
        'endedAt': _iso(endedAt),
        'plan': plan.api,
      },
    ),
  );

  Future<FastingOverview> update(
    String id, {
    required DateTime startedAt,
    DateTime? endedAt,
    required FastingPlan plan,
  }) async => _read(
    await _dio.patch(
      '/fasting/$id',
      data: {
        'startedAt': _iso(startedAt),
        if (endedAt != null) 'endedAt': _iso(endedAt),
        'plan': plan.api,
      },
    ),
  );

  Future<FastingOverview> remove(String id) async =>
      _read(await _dio.delete('/fasting/$id'));

  Future<List<JournalNote>> notes(String day) async {
    final response = await _dio.get(
      '/fasting/notes',
      queryParameters: {'date': day},
    );
    final data = unwrap(response.data);
    return [
      if (data is List)
        for (final item in data)
          JournalNote.fromJson(Map<String, dynamic>.from(item as Map)),
    ];
  }

  Future<void> addNote(String day, String text, Mood? mood) => _dio.post(
    '/fasting/notes',
    data: {'date': day, 'text': text, 'mood': ?mood?.api},
  );

  Future<void> removeNote(String id) => _dio.delete('/fasting/notes/$id');
}

final fastingRepositoryProvider = Provider<FastingRepository>(
  (ref) => FastingRepository(ref.watch(dioProvider)),
);

final fastingProvider = FutureProvider.autoDispose<FastingOverview>(
  (ref) => ref.watch(fastingRepositoryProvider).overview(),
);

final fastingStatsProvider = FutureProvider.autoDispose<FastingStats>(
  (ref) => ref.watch(fastingRepositoryProvider).stats(),
);

final journalNotesProvider = FutureProvider.autoDispose
    .family<List<JournalNote>, String>(
      (ref, day) => ref.watch(fastingRepositoryProvider).notes(day),
    );
