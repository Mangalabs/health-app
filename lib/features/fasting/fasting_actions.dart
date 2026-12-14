import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/fasting_plan.dart';
import '../../widgets/app_toast.dart';
import '../../widgets/run_action.dart';
import '../health/health_providers.dart';
import '../reminders/reminder_controller.dart';
import 'fasting_models.dart';
import 'fasting_repository.dart';
import 'fasting_sheets.dart';
import 'fasting_summary_screen.dart';

/// O que as telas do jejum fazem com um jejum: começar, encerrar e corrigir.
mixin FastingActions<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  bool busy = false;

  /// O relógio da tela (os testes trocam).
  DateTime now();

  FastingRepository get repo => ref.read(fastingRepositoryProvider);

  /// Chama o servidor, mostra o recado e atualiza o que depende do jejum.
  Future<FastingOverview?> run(
    Future<FastingOverview> Function() action, {
    (String, String?) Function(FastingOverview)? message = fastResultMessage,
  }) async {
    if (busy) return null;
    setState(() => busy = true);
    FastingOverview? result;
    final ok = await runAction(context, () async => result = await action());
    if (!mounted) return null;
    if (ok) {
      if (message != null) {
        final (title, text) = message(result!);
        AppToast.show(
          context,
          title: title,
          message: text,
          type: ToastType.success,
        );
      }
      refreshFasting();
    }
    setState(() => busy = false);
    return ok ? result : null;
  }

  void refreshFasting() {
    ref
      ..invalidate(fastingProvider)
      ..invalidate(fastingStatsProvider);
    refreshProgress(ref);
    // Os lembretes dependem do jejum em andamento.
    unawaited(
      ref.read(reminderControllerProvider.notifier).resync().catchError((_) {}),
    );
  }

  Future<void> startFast(
    FastingOverview data,
    FastingPlan plan, [
    DateTime? at,
  ]) async {
    if (plan.isExtended && !await confirmExtended(context)) return;
    await run(
      () => repo.start(at, plan),
      message: (_) => ('Jejum iniciado', 'O cronômetro está contando.'),
    );
  }

  Future<void> startEarlier(FastingOverview data, FastingPlan plan) async {
    final at = now();
    final entry = await showFastEntrySheet(
      context,
      mode: FastEntryMode.startEarlier,
      now: at,
      startedAt: at.subtract(const Duration(hours: 1)),
      endedAt: at,
      plan: plan,
    );
    if (entry != null) await startFast(data, plan, entry.startedAt);
  }

  /// Confirma (se preciso), encerra e abre o resumo.
  Future<void> endFast({DateTime? at, bool confirm = true}) async {
    if (confirm &&
        !await confirmDialog(
          context,
          'Tem certeza de que quer terminar o jejum atual?',
          yes: 'Sim',
          no: 'Não',
        )) {
      return;
    }
    if (!mounted) return;
    final result = await run(() => repo.end(at), message: null);
    final fast = result?.find(result.changedId);
    if (result == null || fast == null || !mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            FastingSummaryScreen(result: result, fast: fast, clock: now),
      ),
    );
    if (mounted) refreshFasting();
  }

  Future<void> endEarlier(Fast active) async {
    final at = now();
    final entry = await showFastEntrySheet(
      context,
      mode: FastEntryMode.endEarlier,
      now: at,
      startedAt: active.startedAt,
      endedAt: at,
      plan: active.plan,
    );
    if (entry != null) await endFast(at: entry.endedAt, confirm: false);
  }

  Future<void> adjustStart(Fast active) async {
    final at = now();
    final entry = await showFastEntrySheet(
      context,
      mode: FastEntryMode.startEarlier,
      now: at,
      startedAt: active.startedAt,
      endedAt: at,
      plan: active.plan,
    );
    if (entry == null) return;
    await run(
      () => repo.update(
        active.id,
        startedAt: entry.startedAt!,
        plan: active.plan,
      ),
      message: (_) => ('Início corrigido', null),
    );
  }

  /// Lança um jejum que já acabou, terminando em [day] (hoje: agora).
  Future<void> addPastFast(FastingOverview data, [DateTime? day]) async {
    final at = now();
    final today =
        day == null ||
        (day.year == at.year && day.month == at.month && day.day == at.day);
    final end = today
        ? DateTime(at.year, at.month, at.day, at.hour, at.minute)
        : DateTime(day.year, day.month, day.day, 12);
    final plan = data.todayPlan;
    final entry = await showFastEntrySheet(
      context,
      mode: FastEntryMode.add,
      now: at,
      startedAt: end.subtract(
        Duration(hours: plan.hoursWith(data.customHours)),
      ),
      endedAt: end,
      plan: plan,
    );
    if (entry == null) return;
    await run(() => repo.add(entry.startedAt!, entry.endedAt!, entry.plan!));
  }

  Future<void> editFast(Fast fast) async {
    final entry = await showFastEntrySheet(
      context,
      mode: FastEntryMode.edit,
      now: now(),
      startedAt: fast.startedAt,
      endedAt: fast.endedAt!,
      plan: fast.plan,
    );
    if (entry == null) return;
    if (entry.delete) {
      await run(
        () => repo.remove(fast.id),
        message: (_) => ('Jejum apagado', null),
      );
      return;
    }
    await run(
      () => repo.update(
        fast.id,
        startedAt: entry.startedAt!,
        endedAt: entry.endedAt,
        plan: entry.plan!,
      ),
    );
  }
}

/// Pergunta de sim ou não. Fechar a janela vale como não.
Future<bool> confirmDialog(
  BuildContext context,
  String question, {
  String yes = 'Sim',
  String no = 'Não',
  String? title,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: title == null ? null : Text(title),
        content: Text(question),
        actions: [
          TextButton(
            key: const ValueKey('confirm-no'),
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(no),
          ),
          FilledButton(
            key: const ValueKey('confirm-yes'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(yes),
          ),
        ],
      ),
    ) ??
    false;

/// O aviso antes de um jejum de 72 h.
Future<bool> confirmExtended(BuildContext context) => confirmDialog(
  context,
  'Três dias sem comer pedem acompanhamento médico, principalmente com '
  'diabetes, gravidez, amamentação, remédio de uso contínuo ou histórico de '
  'transtorno alimentar.\n\n'
  'Com tontura, desmaio, confusão, palpitação ou fraqueza forte, coma e '
  'procure atendimento.\n\n'
  'Este jejum não rende XP, moedas nem troféu.',
  title: 'Antes de começar 72 h',
  yes: 'Li e quero começar',
  no: 'Agora não',
);
