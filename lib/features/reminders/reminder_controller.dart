import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/models/body_goal.dart';
import '../auth/auth_controller.dart';
import '../fasting/fasting_repository.dart';
import '../goals/goals_repository.dart';
import '../health/health_models.dart';
import '../health/health_providers.dart';
import '../health/health_repository.dart';
import 'care_alarms.dart';
import 'care_plan.dart';
import 'medication_alarms.dart';
import 'medication_plan.dart';
import 'reminder_models.dart';
import 'reminder_planner.dart';
import 'reminder_scheduler.dart';

const _enabledKey = 'reminders.enabled';
const _kindsKey = 'reminders.kinds';
const _timesKey = 'reminders.times';
const _cupKey = 'reminders.cup';

/// Tipos que existiam quando a pessoa escolheu; um tipo novo já entra ligado.
const _knownKey = 'reminders.known';

/// Conta que escolheu os lembretes deste aparelho.
const _ownerKey = 'reminders.owner';

class ReminderState {
  const ReminderState({
    this.loaded = false,
    this.prefs = ReminderPrefs.off,
    this.permissionDenied = false,
    this.exactDenied = false,
  });

  final bool loaded;
  final ReminderPrefs prefs;

  /// A pessoa recusou a permissão de notificações no aparelho.
  final bool permissionDenied;

  /// O aparelho não deixa agendar na hora exata: os avisos podem atrasar.
  final bool exactDenied;

  ReminderState copyWith({
    bool? loaded,
    ReminderPrefs? prefs,
    bool? permissionDenied,
    bool? exactDenied,
  }) => ReminderState(
    loaded: loaded ?? this.loaded,
    prefs: prefs ?? this.prefs,
    permissionDenied: permissionDenied ?? this.permissionDenied,
    exactDenied: exactDenied ?? this.exactDenied,
  );
}

/// Lembretes locais deste aparelho: liga/desliga, escolhe os tipos e mantém a
/// agenda do sistema em dia com os módulos e os remédios da pessoa.
class ReminderController extends Notifier<ReminderState> {
  late Future<void> _loading;

  @override
  ReminderState build() {
    _loading = _load();
    return const ReminderState();
  }

  ReminderScheduler get _scheduler => ref.read(reminderSchedulerProvider);
  MedicationAlarms get _alarms => ref.read(medicationAlarmsProvider);
  CareAlarms get _care => ref.read(careAlarmsProvider);

  Future<void> _load() async {
    final store = await SharedPreferences.getInstance();
    final saved = store.getStringList(_kindsKey);
    final known =
        store.getStringList(_knownKey) ??
        [
          for (final kind in ReminderKind.values)
            if (kind != ReminderKind.fasting) kind.name,
        ];
    final kinds = saved == null
        ? {...ReminderKind.values}
        : {
            for (final name in saved) ?ReminderKind.fromName(name),
            for (final kind in ReminderKind.values)
              if (!known.contains(kind.name)) kind,
          };
    state = ReminderState(
      loaded: true,
      prefs: ReminderPrefs(
        enabled: store.getBool(_enabledKey) ?? false,
        kinds: kinds,
        times: _readTimes(store.getString(_timesKey)),
        cupMl: store.getInt(_cupKey),
      ),
    );
  }

  ReminderTimes _readTimes(String? raw) {
    if (raw == null) return const ReminderTimes();
    try {
      return ReminderTimes.fromJson(
        Map<String, dynamic>.from(jsonDecode(raw) as Map),
      );
    } catch (_) {
      return const ReminderTimes();
    }
  }

  Future<void> setTimes(ReminderTimes times) async {
    await _loading;
    state = state.copyWith(prefs: state.prefs.copyWith(times: times));
    final store = await SharedPreferences.getInstance();
    await store.setString(_timesKey, jsonEncode(times.toJson()));
    await resync();
  }

  Future<void> setCup(int ml) async {
    await _loading;
    state = state.copyWith(prefs: state.prefs.copyWith(cupMl: ml));
    final store = await SharedPreferences.getInstance();
    await store.setInt(_cupKey, ml);
    await resync();
  }

  Future<void> _save(ReminderPrefs prefs) async {
    final store = await SharedPreferences.getInstance();
    await store.setBool(_enabledKey, prefs.enabled);
    await store.setStringList(_kindsKey, [for (final k in prefs.kinds) k.name]);
    await store.setStringList(_knownKey, [
      for (final k in ReminderKind.values) k.name,
    ]);
  }

  /// Liga os lembretes depois de pedir permissão. Devolve false se negada.
  Future<bool> enable({Set<ReminderKind>? kinds}) async {
    await _loading;
    final granted = await _scheduler.requestPermission();
    if (!granted) {
      state = state.copyWith(permissionDenied: true);
      return false;
    }
    final prefs = state.prefs.copyWith(enabled: true, kinds: kinds);
    state = state.copyWith(prefs: prefs, permissionDenied: false);
    await _save(prefs);
    final user = ref.read(authControllerProvider).user;
    if (user != null) {
      final store = await SharedPreferences.getInstance();
      await store.setString(_ownerKey, user.id);
    }
    await resync();
    return true;
  }

  /// Liga o aviso de remédio. Quem estava com tudo desligado liga só ele.
  Future<bool> enableMedication() async {
    await _loading;
    return enable(
      kinds: {
        if (state.prefs.enabled) ...state.prefs.kinds,
        ReminderKind.medication,
      },
    );
  }

  /// Abre o ajuste do sistema para permitir a hora exata e refaz a agenda.
  Future<void> allowExact() async {
    await _loading;
    await _scheduler.requestExact();
    await resync();
  }

  /// Ao voltar para o app: manda o que foi respondido nos avisos e refaz a
  /// agenda (a pessoa pode ter mexido nos ajustes do aparelho).
  Future<void> resumed() async {
    await sendReplies();
    await resync();
  }

  Future<void>? _sending;

  /// Manda ao servidor o que foi respondido nos avisos. O que não der para
  /// enviar agora fica guardado no aparelho.
  Future<void> sendReplies() => _sending ??= () async {
    await _sendDoseReplies();
    await _sendCareReplies();
  }().whenComplete(() => _sending = null);

  /// Verdadeiro se o envio foi aceito ou se não adianta tentar de novo; falso
  /// para parar e tentar mais tarde.
  Future<bool> _deliver(Future<void> Function() send) async {
    try {
      await send();
      return true;
    } on DioException catch (error) {
      final code = error.response?.statusCode;
      // Recusado de vez (remédio removido, jejum já em andamento).
      return code == 400 || code == 404;
    } catch (_) {
      return false;
    }
  }

  Future<void> _sendCareReplies() async {
    final user = ref.read(authControllerProvider).user;
    if (user == null) return;
    final replies = await _care.replies();
    if (replies.isEmpty) return;

    final repo = ref.read(healthRepositoryProvider);
    final sent = <String>[];
    for (final reply in replies) {
      // Registros de outra conta esperam por ela.
      if (reply.owner != user.id) continue;
      final delivered = await _deliver(() async {
        switch (reply.type) {
          case 'water':
            final ml = int.tryParse(reply.value);
            if (ml != null) await repo.addHydration(ml, at: reply.at);
          case 'meal':
            final type = MealType.fromApi(reply.value);
            if (type != null) await repo.logMeal(type, at: reply.at);
          case 'exercise':
            await repo.logExercise(
              didExercise: reply.value == 'true',
              at: reply.at,
            );
          case 'fastStart':
            await ref.read(fastingRepositoryProvider).start(reply.at);
        }
      });
      if (!delivered) break;
      sent.add(reply.id);
    }
    if (sent.isEmpty) return;
    await _care.acknowledge(sent);
    ref.invalidate(hydrationTodayProvider);
    ref.invalidate(mealsTodayProvider);
    ref.invalidate(exerciseTodayProvider);
    ref.invalidate(fastingProvider);
    ref.invalidate(gamificationProvider);
    ref.invalidate(dailyGoalProvider);
  }

  Future<void> _sendDoseReplies() async {
    final user = ref.read(authControllerProvider).user;
    if (user == null) return;
    final replies = await _alarms.replies();
    if (replies.isEmpty) return;

    final repo = ref.read(healthRepositoryProvider);
    final sent = <String>[];
    for (final reply in replies) {
      // Respostas de outra conta esperam por ela.
      if (reply.owner != user.id) continue;
      final delivered = await _deliver(
        () => repo.logMedication(
          reply.medicationId,
          reply.status,
          scheduledFor: reply.slot,
          at: reply.at,
        ),
      );
      if (!delivered) break;
      sent.add(reply.id);
    }
    if (sent.isEmpty) return;
    await _alarms.acknowledge(sent);
    ref.invalidate(medicationsTodayProvider);
    ref.invalidate(gamificationProvider);
    ref.invalidate(dailyGoalProvider);
  }

  Future<void> _checkPermissions() async {
    final allowed = await _scheduler.notificationsAllowed();
    final exact = await _scheduler.canScheduleExact();
    state = state.copyWith(permissionDenied: !allowed, exactDenied: !exact);
  }

  Future<void> disable() async {
    await _loading;
    final prefs = state.prefs.copyWith(enabled: false);
    state = state.copyWith(prefs: prefs, permissionDenied: false);
    await _save(prefs);
    await _scheduler.cancelAll();
    await _alarms.clear();
    await _care.clear();
  }

  Future<void> setKind(ReminderKind kind, bool on) async {
    await _loading;
    final kinds = {...state.prefs.kinds};
    on ? kinds.add(kind) : kinds.remove(kind);
    final prefs = state.prefs.copyWith(kinds: kinds);
    state = state.copyWith(prefs: prefs);
    await _save(prefs);
    await resync();
  }

  Future<void>? _resyncing;
  bool _stale = false;

  /// Refaz a agenda do sistema a partir do estado atual. Se não for possível
  /// ler os dados (sem rede), mantém a agenda que já existia. Pedidos feitos
  /// durante uma rodada viram mais uma, no fim.
  Future<void> resync() {
    _stale = true;
    return _resyncing ??= () async {
      while (_stale) {
        _stale = false;
        await _resync();
      }
    }().whenComplete(() => _resyncing = null);
  }

  Future<void> _resync() async {
    await _loading;
    final prefs = state.prefs;
    if (!prefs.enabled) return;
    final user = ref.read(authControllerProvider).user;
    if (user == null) return;
    final profile = user.profile;

    final store = await SharedPreferences.getInstance();
    final owner = store.getString(_ownerKey);
    // Outra conta neste aparelho: a escolha de quem saiu não vale para ela.
    if (owner != null && owner != user.id) return disable();
    await store.setString(_ownerKey, user.id);
    await _checkPermissions();

    final modules = profile.activeModules;
    var medications = const <Medication>[];
    var logs = const <MedicationLog>[];
    final insist = _alarms.supported;
    if (prefs.kinds.contains(ReminderKind.medication) &&
        modules.contains(TrackedModule.medication)) {
      try {
        final repo = ref.read(healthRepositoryProvider);
        medications = await repo.medications();
        if (insist && medications.isNotEmpty) {
          await sendReplies();
          logs = await repo.medicationLogsToday();
        }
      } catch (_) {
        return;
      }
    }

    FastingSchedule? fasting;
    if (modules.contains(TrackedModule.fasting) &&
        (prefs.kinds.contains(ReminderKind.fasting) ||
            prefs.kinds.contains(ReminderKind.meals))) {
      try {
        fasting = await _fastingSchedule();
      } catch (_) {
        return;
      }
    }

    // Com os avisos com botões, os lembretes comuns ficam vazios.
    CarePlan? care;
    if (_care.supported) {
      try {
        await sendReplies();
        care = planCare(
          owner: user.id,
          prefs: prefs,
          modules: modules,
          petName: profile.petName,
          now: DateTime.now(),
          done: await _done(prefs, modules),
          waterGoal: profile.dailyHydrationGoal,
          fasting: fasting,
          weighing: profile.bodyGoal != BodyGoal.recover,
        );
      } catch (_) {
        return;
      }
    }

    await _scheduler.replaceAll(
      care != null
          ? const []
          : planReminders(
              prefs: prefs,
              modules: modules,
              medications: medications,
              petName: profile.petName,
              fasting: fasting,
              includeMedication: !insist,
            ),
    );
    if (care != null) await _care.sync(care);
    if (insist) {
      await _alarms.sync(
        MedicationPlan(
          owner: user.id,
          doses: planDoseAlarms(medications: medications, logs: logs),
          medications: medications,
        ),
      );
    }
  }

  /// O que já foi feito, só para os tipos ligados.
  Future<CareDone> _done(
    ReminderPrefs prefs,
    Set<TrackedModule> modules,
  ) async {
    final repo = ref.read(healthRepositoryProvider);
    bool wants(ReminderKind kind) =>
        prefs.kinds.contains(kind) && kind.availableFor(modules);
    final exercise = wants(ReminderKind.exercise);
    final (water, meals, today, workout, weights) = await (
      wants(ReminderKind.water) ? repo.hydrationToday() : Future.value(0),
      wants(ReminderKind.meals)
          ? repo.mealsToday()
          : Future.value(const <MealLog>[]),
      exercise ? repo.exerciseToday() : Future<ExerciseLog?>.value(),
      exercise ? repo.lastWorkout() : Future<DateTime?>.value(),
      wants(ReminderKind.weight)
          ? repo.weightHistory()
          : Future.value(const <WeightLog>[]),
    ).wait;
    DateTime? weighed;
    for (final log in weights) {
      final at = log.loggedAt.toLocal();
      if (weighed == null || at.isAfter(weighed)) weighed = at;
    }
    return CareDone(
      waterMl: water,
      meals: {for (final log in meals) log.type},
      exerciseLogged: today != null,
      lastWorkout: workout,
      lastWeighIn: weighed,
    );
  }

  /// null para quem não pode jejuar: os lembretes seguem os de sempre.
  Future<FastingSchedule?> _fastingSchedule() async {
    final data = await ref.read(fastingRepositoryProvider).overview();
    if (!data.available) return null;
    final time = parseTimeOfDay(data.startTime) ?? (20, 0);
    return FastingSchedule(
      plan: data.todayPlan,
      customHours: data.customHours,
      startHour: time.$1,
      startMinute: time.$2,
      activeStart: data.active?.startedAt,
      activePlan: data.active?.plan,
      targetHours: data.active?.targetHours,
    );
  }

  /// Ao sair da conta os lembretes dela param de tocar. A escolha fica
  /// guardada para quando a mesma pessoa voltar.
  Future<void> signedOut() async {
    await _loading;
    if (!state.prefs.enabled) return;
    await _scheduler.cancelAll();
    await _alarms.clear();
    await _care.clear();
  }

  Future<void> sendTest() => _scheduler.showTest(
    'Lembretes funcionando',
    'É assim que os seus lembretes vão aparecer.',
  );
}

final reminderControllerProvider =
    NotifierProvider<ReminderController, ReminderState>(ReminderController.new);
