import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_card.dart';
import 'fasting_actions.dart';
import 'fasting_confetti.dart';
import 'fasting_models.dart';
import 'fasting_ring.dart';
import 'fasting_sheets.dart';

/// Resumo de um jejum que acabou de ser encerrado.
class FastingSummaryScreen extends ConsumerStatefulWidget {
  const FastingSummaryScreen({
    super.key,
    required this.result,
    required this.fast,
    this.clock = DateTime.now,
  });

  /// A resposta do encerramento, com o que o jejum rendeu.
  final FastingOverview result;
  final Fast fast;
  final DateTime Function() clock;

  @override
  ConsumerState<FastingSummaryScreen> createState() => _SummaryState();
}

class _SummaryState extends ConsumerState<FastingSummaryScreen>
    with FastingActions {
  late FastingOverview _result = widget.result;
  late Fast _fast = widget.fast;

  @override
  DateTime now() => widget.clock();

  /// Troféu só para plano diário cumprido e dentro do limite.
  bool get _trophy =>
      _fast.metTarget && !_fast.overLimit && !_fast.plan.isExtended;

  Future<void> _correct() async {
    final entry = await showFastEntrySheet(
      context,
      mode: FastEntryMode.edit,
      now: now(),
      startedAt: _fast.startedAt,
      endedAt: _fast.endedAt!,
      plan: _fast.plan,
    );
    if (entry == null || !mounted) return;
    if (entry.delete) return _delete();
    final result = await run(
      () => repo.update(
        _fast.id,
        startedAt: entry.startedAt!,
        endedAt: entry.endedAt,
        plan: entry.plan!,
      ),
      message: null,
    );
    final fast = result?.find(_fast.id);
    if (fast == null || !mounted) return;
    setState(() {
      _result = result!;
      _fast = fast;
    });
  }

  Future<void> _delete() async {
    final result = await run(
      () => repo.remove(_fast.id),
      message: (_) => ('Jejum apagado', null),
    );
    if (result != null && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final duration = _fast.duration(now());
    final (title, text) = fastResultMessage(_result);
    const muted = TextStyle(color: AppColors.mutedForeground);

    return Scaffold(
      appBar: AppBar(title: const Text('Jejum encerrado')),
      body: Stack(
        children: [
          ListView(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
            children: [
              FastingRing(
                targetHours: _fast.targetHours,
                elapsed: duration,
                over: _fast.overLimit,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _trophy
                          ? Icons.emoji_events
                          : _fast.plan.isExtended
                          ? Icons.restaurant
                          : Icons.check_circle_outline,
                      key: ValueKey(
                        _trophy ? 'summary-trophy' : 'summary-icon',
                      ),
                      size: 64,
                      color: _trophy
                          ? AppColors.warning
                          : AppColors.brandPurple,
                    ),
                    const SizedBox(height: 8),
                    const Text('Você jejuou por', style: muted),
                    Text(
                      formatShort(duration),
                      key: const ValueKey('summary-duration'),
                      style: Theme.of(context).textTheme.headlineLarge
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Text(
                title,
                key: const ValueKey('summary-title'),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              if (text != null)
                Text(text, textAlign: TextAlign.center, style: muted),
              if (_fast.plan.isExtended || duration.inHours >= 24) ...[
                const SizedBox(height: 12),
                const AppCard(
                  child: Text(
                    'Volte a comer devagar: comece com uma refeição leve e '
                    'pequena e beba água. Se sentir mal-estar, procure '
                    'atendimento.',
                    key: ValueKey('summary-refeed'),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              AppCard(
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Início: '
                            '${formatMoment(_fast.startedAt, now: now())}',
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Fim: ${formatMoment(_fast.endedAt!, now: now())}',
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      key: const ValueKey('summary-edit'),
                      tooltip: 'Corrigir horários',
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: busy ? null : _correct,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              AppButton(
                key: const ValueKey('summary-keep'),
                label: 'Guardar',
                onPressed: () => Navigator.of(context).pop(),
              ),
              TextButton(
                key: const ValueKey('summary-delete'),
                onPressed: busy ? null : _delete,
                child: const Text('Apagar este jejum'),
              ),
            ],
          ),
          if (_trophy) const Positioned.fill(child: Confetti()),
        ],
      ),
    );
  }
}
