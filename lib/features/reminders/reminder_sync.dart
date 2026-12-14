import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/app_user.dart';
import '../../core/router/app_router.dart';
import '../../widgets/run_action.dart';
import '../../widgets/value_sheet.dart';
import '../auth/auth_controller.dart';
import '../health/health_providers.dart';
import '../health/health_repository.dart';
import '../home/widgets/weight_card.dart';
import 'care_alarms.dart';
import 'medication_alarms.dart';
import 'reminder_controller.dart';

bool _sameReminderInputs(Profile a, Profile b) =>
    a.petName == b.petName &&
    a.setupCompleted == b.setupCompleted &&
    a.fastingPlan == b.fastingPlan &&
    a.fastingStartTime == b.fastingStartTime &&
    a.fastingCustomHours == b.fastingCustomHours &&
    mapEquals(a.fastingWeekPlan, b.fastingWeekPlan) &&
    a.bodyGoal == b.bodyGoal &&
    a.activeModules.length == b.activeModules.length &&
    a.activeModules.containsAll(b.activeModules);

/// Fica por cima do app e mantém os lembretes em dia: refaz a agenda quando a
/// sessão começa, o perfil muda ou um hábito é registrado, apaga tudo quando a
/// pessoa sai da conta, manda o que foi respondido nos avisos e abre a tela do
/// aviso em que a pessoa tocou.
class ReminderSync extends ConsumerStatefulWidget {
  const ReminderSync({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<ReminderSync> createState() => _ReminderSyncState();
}

class _ReminderSyncState extends ConsumerState<ReminderSync> {
  late final AppLifecycleListener _lifecycle;

  /// Aviso tocado, à espera de o app estar pronto para abrir a tela.
  OpenedReminder? _opened;

  /// O mesmo, para os demais avisos (`tela|ação`).
  String? _openedCare;
  GoRouter? _router;

  ReminderController get _reminders =>
      ref.read(reminderControllerProvider.notifier);

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () {
        if (ref.read(authControllerProvider).user == null) return;
        _reminders.resumed();
      },
    );
    ref
        .read(medicationAlarmsProvider)
        .listen(
          onReplies: () => _reminders.sendReplies(),
          onOpened: _takeOpened,
        );
    ref
        .read(careAlarmsProvider)
        .listen(
          onReplies: () => _reminders.sendReplies(),
          onOpened: _takeOpenedCare,
        );
    _takeOpened();
    _takeOpenedCare();
  }

  @override
  void dispose() {
    _router?.routerDelegate.removeListener(_showOpenedSoon);
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _takeOpened() async {
    final opened = await ref.read(medicationAlarmsProvider).takeOpened();
    if (opened == null || !mounted) return;
    _opened = opened;
    _showOpenedSoon();
  }

  Future<void> _takeOpenedCare() async {
    final opened = await ref.read(careAlarmsProvider).takeOpened();
    if (opened == null || !mounted) return;
    _openedCare = opened;
    _showOpenedSoon();
  }

  void _showOpenedSoon() {
    if (_opened == null && _openedCare == null) return;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) => _showOpened())
      ..scheduleFrame();
  }

  /// Só abre depois de a sessão começar e a primeira tela aparecer; antes
  /// disso o redirecionamento desfaria a navegação.
  void _showOpened() {
    final opened = _opened;
    final care = _openedCare;
    if ((opened == null && care == null) || !mounted) return;
    final auth = ref.read(authControllerProvider);
    if (auth.user?.hasCompletedOnboarding != true) return;

    final router = ref.read(routerProvider);
    if (_router != router) {
      _router?.routerDelegate.removeListener(_showOpenedSoon);
      _router = router..routerDelegate.addListener(_showOpenedSoon);
    }
    final path = router.routerDelegate.currentConfiguration.uri.path;
    const notReady = {'', AppRoutes.splash, AppRoutes.login};
    if (notReady.contains(path)) return;

    if (care != null) {
      _openedCare = null;
      _showCare(router, care);
    }
    if (opened == null) return;
    _opened = null;
    router.push(
      opened.slot == null
          ? AppRoutes.medications
          : Uri(
              path: AppRoutes.dose,
              queryParameters: {
                'med': opened.medicationId,
                'slot': opened.slot,
                'title': opened.title,
              },
            ).toString(),
    );
  }

  void _showCare(GoRouter router, String opened) {
    final parts = opened.split('|');
    final action = parts.length > 1 ? parts[1] : '';
    switch (parts.first) {
      case 'fasting':
        router.push(
          action.isEmpty
              ? AppRoutes.fasting
              : '${AppRoutes.fasting}?do=$action',
        );
      case 'pet':
        router.go(AppRoutes.pet);
      case 'weight':
        router.go(AppRoutes.home);
        if (action.isNotEmpty) _askWeight(router);
      default:
        router.go(AppRoutes.home);
    }
  }

  /// "Registrar" no aviso do peso: abre direto o campo, por cima do Início.
  void _askWeight(GoRouter router) {
    WidgetsBinding.instance
      ..addPostFrameCallback((_) async {
        final context = router.routerDelegate.navigatorKey.currentContext;
        if (context == null || !context.mounted) return;
        final text = await showValueSheet(
          context,
          title: 'Registrar peso',
          hint: 'Ex: 68,5',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
        );
        final kg = text == null ? null : parseWeight(text);
        if (kg == null || !context.mounted) return;
        final ok = await runAction(
          context,
          () => ref.read(healthRepositoryProvider).addWeight(kg),
          successTitle: 'Peso registrado',
          successMessage: formatKg(kg),
        );
        if (!ok || !mounted) return;
        ref.invalidate(weightHistoryProvider);
        ref.invalidate(gamificationProvider);
        ref.read(habitsChangedProvider.notifier).bump();
      })
      ..scheduleFrame();
  }

  @override
  Widget build(BuildContext context) {
    // O que foi feito no app sai dos próximos avisos.
    ref.listen(habitsChangedProvider, (_, _) {
      _reminders.resync().catchError((_) {});
    });
    ref.listen(authControllerProvider, (previous, next) {
      final before = previous?.user;
      final now = next.user;
      if (before != null && now == null) {
        if (!next.expired) _reminders.signedOut();
      } else if (now != null &&
          (before == null ||
              !_sameReminderInputs(before.profile, now.profile))) {
        _reminders.sendReplies().then((_) => _reminders.resync());
        _showOpenedSoon();
      }
    });
    return widget.child;
  }
}
