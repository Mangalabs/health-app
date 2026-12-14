import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_card.dart';
import '../../../widgets/async_body.dart';
import '../../../widgets/run_action.dart';
import '../../health/dose_plan.dart';
import '../../health/dose_state.dart';
import '../../health/health_models.dart';
import '../../health/health_providers.dart';
import '../../health/health_repository.dart';
import '../../reminders/medication_alarms.dart';
import '../../reminders/reminder_controller.dart';
import 'card_header.dart';

/// Estoque a partir do qual o aviso de "acabando" aparece.
const lowStockThreshold = 3;

class MedicationsCard extends ConsumerStatefulWidget {
  const MedicationsCard({super.key});

  @override
  ConsumerState<MedicationsCard> createState() => _MedicationsCardState();
}

class _MedicationsCardState extends ConsumerState<MedicationsCard> {
  String? _busyId;

  Future<void> _log(Dose dose, MedicationStatus status) => _logAll(
        [dose],
        status,
        switch (status) {
          MedicationStatus.taken => 'Dose registrada!',
          MedicationStatus.skipped => 'Dose pulada',
          MedicationStatus.missed => 'Marcado como atrasado',
        },
      );

  Future<void> _logAll(
    List<Dose> doses,
    MedicationStatus status,
    String title,
  ) async {
    if (_busyId != null) return;
    setState(() => _busyId = doses.first.id);
    final repo = ref.read(healthRepositoryProvider);
    final alarms = ref.read(medicationAlarmsProvider);

    final ok = await runAction(
      context,
      () async {
        for (final dose in doses) {
          await repo.logMedication(dose.med.id, status, scheduledFor: dose.slot);
          // Respondida aqui: o aviso dela para de tocar.
          if (status != MedicationStatus.missed) {
            await alarms.answered(dose.med.id, dose.slot);
          }
        }
      },
      successTitle: title,
      successMessage: doses.first.med.name,
    );
    if (ok && mounted) {
      ref.invalidate(medicationsTodayProvider);
      refreshProgress(ref);
      // Atualiza o estoque dos avisos.
      unawaited(ref.read(reminderControllerProvider.notifier).resync());
    }
    if (mounted) setState(() => _busyId = null);
  }

  @override
  Widget build(BuildContext context) {
    final today = ref.watch(medicationsTodayProvider);

    return AppCard(
      radius: const BorderRadius.only(
        topLeft: Radius.circular(32),
        topRight: Radius.circular(48),
        bottomRight: Radius.circular(24),
        bottomLeft: Radius.circular(40),
      ),
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CardHeader(
            icon: Icons.medication_outlined,
            title: 'Vitaminas & Meds',
            subtitle: _subtitle(today),
            color: AppColors.successDark,
            trailing: TextButton(
              onPressed: () => context.push(AppRoutes.medications),
              child: const Text('Gerenciar'),
            ),
          ),
          const SizedBox(height: 12),
          AsyncBody<MedicationsToday>(
            value: today,
            onRetry: () => ref.invalidate(medicationsTodayProvider),
            builder: (data) {
              if (data.items.isEmpty) {
                return _Empty(onAdd: () => context.push(AppRoutes.medications));
              }
              final doses = _dosesOfToday(data.items);
              if (doses.isEmpty) {
                return const Text(
                  'Nenhuma dose para hoje.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.mutedForeground),
                );
              }
              final states = doseStates(doses, data.logs);
              List<Dose> openOf(Medication med) => [
                    for (final dose in doses)
                      if (dose.med.id == med.id && !states[dose.id]!.isDone)
                        dose,
                  ];

              return Column(
                children: [
                  for (final dose in sortForToday(doses, states))
                    Padding(
                      key: ValueKey('dose-${dose.id}'),
                      padding: const EdgeInsets.only(bottom: 12),
                      child: MedicationTile(
                        med: dose.med,
                        time: dose.time,
                        state: states[dose.id]!,
                        busy: _busyId == dose.id,
                        onTake: () => _log(dose, MedicationStatus.taken),
                        onSkip: () => _log(dose, MedicationStatus.skipped),
                        onLate: () => _log(dose, MedicationStatus.missed),
                        onSkipAll: openOf(dose.med).length > 1
                            ? () => _logAll(
                                  openOf(dose.med),
                                  MedicationStatus.skipped,
                                  'Doses de hoje puladas',
                                )
                            : null,
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  List<Dose> _dosesOfToday(List<Medication> meds) {
    final now = DateTime.now();
    return [for (final med in meds) ...dosesOn(med, now)];
  }

  String _subtitle(AsyncValue<MedicationsToday> data) {
    if (!data.hasValue) return 'Doses de hoje';
    final (:items, :logs) = data.requireValue;
    if (items.isEmpty) return 'Nenhum medicamento cadastrado';
    final doses = _dosesOfToday(items);
    if (doses.isEmpty) return 'Nada para tomar hoje';
    final states = doseStates(doses, logs);
    final pending = doses.where((d) => !states[d.id]!.isDone).length;
    return pending == 0 ? 'Tudo em dia!' : 'Doses pendentes para hoje: $pending';
  }
}

class MedicationTile extends StatelessWidget {
  const MedicationTile({
    super.key,
    required this.med,
    required this.time,
    required this.state,
    required this.busy,
    required this.onTake,
    required this.onSkip,
    required this.onLate,
    this.onSkipAll,
  });

  final Medication med;

  /// Horário desta dose.
  final String time;
  final DoseState state;
  final bool busy;
  final VoidCallback onTake;
  final VoidCallback onSkip;
  final VoidCallback onLate;

  /// Só quando há mais de uma dose em aberto hoje.
  final VoidCallback? onSkipAll;

  @override
  Widget build(BuildContext context) {
    final outOfStock = med.stockCount == 0;
    final lowStock = !outOfStock && med.stockCount <= lowStockThreshold;
    final stockColor = outOfStock
        ? AppColors.destructive
        : lowStock
            ? AppColors.warning
            : AppColors.mutedForeground;

    return Opacity(
      opacity: state.isDone ? 0.65 : 1,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        decoration: BoxDecoration(
          color: AppColors.surfaceSecondary,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        med.name,
                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                      ),
                      Text(
                        '(${med.dosage})',
                        style: const TextStyle(color: AppColors.mutedForeground, fontSize: 12),
                      ),
                      if (state != DoseState.pending) _Badge(state: state),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Text(
                          time,
                          style: const TextStyle(color: AppColors.mutedForeground, fontSize: 12),
                        ),
                      ),
                      Text(
                        stockLabel(med.stockCount),
                        style: TextStyle(
                          color: stockColor,
                          fontSize: 12,
                          fontWeight: outOfStock || lowStock ? FontWeight.w600 : FontWeight.w400,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (!state.isDone) ...[
              PopupMenuButton<String>(
                tooltip: 'Mais opções para ${med.name} das $time',
                enabled: !busy,
                icon: const Icon(Icons.more_vert, color: AppColors.mutedForeground),
                onSelected: (value) => switch (value) {
                  'skip' => onSkip(),
                  'skipAll' => onSkipAll?.call(),
                  _ => onLate(),
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(value: 'skip', child: Text('Pular esta')),
                  if (onSkipAll != null)
                    const PopupMenuItem(
                      value: 'skipAll',
                      child: Text('Pular todas de hoje'),
                    ),
                  if (state != DoseState.late)
                    const PopupMenuItem(value: 'late', child: Text('Marcar como atrasado')),
                ],
              ),
              busy
                  ? const SizedBox(
                      width: 48,
                      height: 48,
                      child: Padding(
                        padding: EdgeInsets.all(12),
                        child: CircularProgressIndicator(strokeWidth: 2.5),
                      ),
                    )
                  : IconButton.filled(
                      tooltip: 'Tomar ${med.name} das $time',
                      onPressed: onTake,
                      style: IconButton.styleFrom(
                        backgroundColor: AppColors.successDark,
                        foregroundColor: Colors.white,
                        fixedSize: const Size(48, 48),
                      ),
                      icon: const Icon(Icons.check),
                    ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.state});

  final DoseState state;

  @override
  Widget build(BuildContext context) {
    final (label, bg, fg) = switch (state) {
      DoseState.taken => ('Tomado', AppColors.successLight, AppColors.successDark),
      DoseState.skipped => ('Pulado', AppColors.muted, AppColors.mutedForeground),
      DoseState.late => ('Atrasado', const Color(0xFFFEF3C7), const Color(0xFFB45309)),
      DoseState.pending => ('', Colors.transparent, Colors.transparent),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (state == DoseState.taken) ...[
            Icon(Icons.check, size: 12, color: fg),
            const SizedBox(width: 2),
          ],
          Text(label, style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const Text(
          'Cadastre seus medicamentos e vitaminas para o seu pet acompanhar.',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.mutedForeground),
        ),
        const SizedBox(height: 12),
        AppButton(label: 'Adicionar medicamento', variant: AppButtonVariant.outline, onPressed: onAdd),
      ],
    );
  }
}
