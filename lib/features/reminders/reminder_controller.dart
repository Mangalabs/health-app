import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/models/body_goal.dart';
import '../auth/auth_controller.dart';
import '../health/health_models.dart';
import '../health/health_repository.dart';
import 'reminder_models.dart';
import 'reminder_planner.dart';
import 'reminder_scheduler.dart';

const _enabledKey = 'reminders.enabled';
const _kindsKey = 'reminders.kinds';

class ReminderState {
  const ReminderState({
    this.loaded = false,
    this.prefs = ReminderPrefs.off,
    this.permissionDenied = false,
  });

  final bool loaded;
  final ReminderPrefs prefs;

  /// A pessoa recusou a permissão de notificações no aparelho.
  final bool permissionDenied;

  ReminderState copyWith({
    bool? loaded,
    ReminderPrefs? prefs,
    bool? permissionDenied,
  }) => ReminderState(
    loaded: loaded ?? this.loaded,
    prefs: prefs ?? this.prefs,
    permissionDenied: permissionDenied ?? this.permissionDenied,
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

  Future<void> _load() async {
    final store = await SharedPreferences.getInstance();
    final saved = store.getStringList(_kindsKey);
    final kinds = saved == null
        ? {...ReminderKind.values}
        : {for (final name in saved) ?ReminderKind.fromName(name)};
    state = ReminderState(
      loaded: true,
      prefs: ReminderPrefs(
        enabled: store.getBool(_enabledKey) ?? false,
        kinds: kinds,
      ),
    );
  }

  Future<void> _save(ReminderPrefs prefs) async {
    final store = await SharedPreferences.getInstance();
    await store.setBool(_enabledKey, prefs.enabled);
    await store.setStringList(_kindsKey, [for (final k in prefs.kinds) k.name]);
  }

  /// Liga os lembretes depois de pedir permissão. Devolve false se negada.
  Future<bool> enable() async {
    await _loading;
    final granted = await _scheduler.requestPermission();
    if (!granted) {
      state = state.copyWith(permissionDenied: true);
      return false;
    }
    final prefs = state.prefs.copyWith(enabled: true);
    state = state.copyWith(prefs: prefs, permissionDenied: false);
    await _save(prefs);
    await resync();
    return true;
  }

  Future<void> disable() async {
    await _loading;
    final prefs = state.prefs.copyWith(enabled: false);
    state = state.copyWith(prefs: prefs, permissionDenied: false);
    await _save(prefs);
    await _scheduler.cancelAll();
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

  /// Refaz a agenda do sistema a partir do estado atual. Se não for possível
  /// ler os remédios (sem rede), mantém a agenda que já existia.
  Future<void> resync() async {
    await _loading;
    final prefs = state.prefs;
    if (!prefs.enabled) return;
    final profile = ref.read(authControllerProvider).user?.profile;
    if (profile == null) return;

    final modules = profile.activeModules;
    var medications = const <Medication>[];
    if (prefs.kinds.contains(ReminderKind.medication) &&
        modules.contains(TrackedModule.medication)) {
      try {
        medications = await ref.read(healthRepositoryProvider).medications();
      } catch (_) {
        return;
      }
    }

    await _scheduler.replaceAll(
      planReminders(
        prefs: prefs,
        modules: modules,
        medications: medications,
        petName: profile.petName,
      ),
    );
  }

  /// Ao sair da conta: os lembretes dela não devem tocar para a próxima pessoa.
  Future<void> signedOut() async {
    await _loading;
    if (!state.prefs.enabled) return;
    await disable();
  }

  Future<void> sendTest() => _scheduler.showTest(
    'Lembretes funcionando',
    'É assim que os seus lembretes vão aparecer.',
  );
}

final reminderControllerProvider =
    NotifierProvider<ReminderController, ReminderState>(ReminderController.new);
