import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_card.dart';
import '../../../widgets/async_body.dart';
import '../../../widgets/run_action.dart';
import '../../health/dose_state.dart';
import '../../health/health_models.dart';
import '../../health/health_providers.dart';
import '../../health/health_repository.dart';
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

  Future<void> _log(Medication med, MedicationStatus status) async {
    if (_busyId != null) return;
    setState(() => _busyId = med.id);

    final ok = await runAction(
      context,
      () => ref.read(healthRepositoryProvider).logMedication(med.id, status),
      successTitle: switch (status) {
        MedicationStatus.taken => 'Dose registrada!',
        MedicationStatus.skipped => 'Dose pulada',
        MedicationStatus.missed => 'Marcado como atrasado',
      },
      successMessage: med.name,
    );
    if (ok) {
      ref.invalidate(medicationsTodayProvider);
      ref.invalidate(gamificationProvider);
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

              return Column(
                children: [
                  for (final med in sortForToday(data.items, data.logs))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: MedicationTile(
                        med: med,
                        state: doseStateFor(med.id, data.logs),
                        busy: _busyId == med.id,
                        onTake: () => _log(med, MedicationStatus.taken),
                        onSkip: () => _log(med, MedicationStatus.skipped),
                        onLate: () => _log(med, MedicationStatus.missed),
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

  String _subtitle(AsyncValue<MedicationsToday> data) {
    if (!data.hasValue) return 'Doses de hoje';
    final (:items, :logs) = data.requireValue;
    if (items.isEmpty) return 'Nenhum medicamento cadastrado';
    final pending = items.where((m) => !doseStateFor(m.id, logs).isDone).length;
    return pending == 0 ? 'Tudo em dia!' : 'Doses pendentes para hoje: $pending';
  }
}

class MedicationTile extends StatelessWidget {
  const MedicationTile({
    super.key,
    required this.med,
    required this.state,
    required this.busy,
    required this.onTake,
    required this.onSkip,
    required this.onLate,
  });

  final Medication med;
  final DoseState state;
  final bool busy;
  final VoidCallback onTake;
  final VoidCallback onSkip;
  final VoidCallback onLate;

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
                          med.timeOfDay,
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
                tooltip: 'Mais opções para ${med.name}',
                enabled: !busy,
                icon: const Icon(Icons.more_vert, color: AppColors.mutedForeground),
                onSelected: (value) => value == 'skip' ? onSkip() : onLate(),
                itemBuilder: (_) => [
                  const PopupMenuItem(value: 'skip', child: Text('Pular hoje')),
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
                      tooltip: 'Tomar ${med.name}',
                      onPressed: outOfStock ? null : onTake,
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
