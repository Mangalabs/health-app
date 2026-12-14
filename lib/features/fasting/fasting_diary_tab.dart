import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/body_goal.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/day_utils.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_toast.dart';
import '../../widgets/async_body.dart';
import '../../widgets/run_action.dart';
import '../../widgets/value_sheet.dart';
import '../auth/auth_controller.dart';
import '../health/health_providers.dart';
import '../health/health_repository.dart';
import '../home/widgets/weight_card.dart' show formatKg, parseWeight;
import 'fasting_actions.dart';
import 'fasting_models.dart';
import 'fasting_repository.dart';
import 'fasting_sheets.dart';

/// Até quantos dias atrás o diário volta (o mesmo dos lançamentos).
const _diaryDays = 90;

/// Água de um dia do diário.
final diaryWaterProvider = FutureProvider.autoDispose.family<int, String>(
  (ref, day) => ref.watch(healthRepositoryProvider).hydrationOn(day),
);

/// Aba do diário: um dia por vez, com jejuns, água, peso e notas.
class FastingDiaryTab extends ConsumerStatefulWidget {
  const FastingDiaryTab({super.key, this.clock = DateTime.now});

  final DateTime Function() clock;

  @override
  ConsumerState<FastingDiaryTab> createState() => _DiaryState();
}

class _DiaryState extends ConsumerState<FastingDiaryTab> with FastingActions {
  late DateTime _day = startOfDay(widget.clock());

  @override
  DateTime now() => widget.clock();

  bool get _isToday => isSameLocalDay(_day, now());

  DateTime get _first {
    final today = startOfDay(now());
    return DateTime(today.year, today.month, today.day - _diaryDays);
  }

  Future<void> _openCalendar() async {
    final picked = await showDaySheet(
      context,
      selected: _day,
      now: now(),
      first: _first,
    );
    if (picked != null) setState(() => _day = picked);
  }

  Future<void> _addWater(int ml) async {
    final ok = await runAction(
      context,
      () => ref.read(healthRepositoryProvider).addHydration(ml),
      successTitle: 'Água registrada',
      successMessage: '+$ml ml',
    );
    if (!ok || !mounted) return;
    ref
      ..invalidate(diaryWaterProvider)
      ..invalidate(hydrationTodayProvider);
    refreshProgress(ref);
  }

  Future<void> _addWeight() async {
    final text = await showValueSheet(
      context,
      title: 'Peso de hoje',
      hint: 'Ex: 68,5',
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      formatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
    );
    if (text == null || !mounted) return;
    final kg = parseWeight(text);
    if (kg == null) {
      AppToast.show(
        context,
        title: 'Valor inválido',
        message: 'Insira um peso maior que zero (ex: 68,5).',
        type: ToastType.error,
      );
      return;
    }
    final ok = await runAction(
      context,
      () => ref.read(healthRepositoryProvider).addWeight(kg),
      successTitle: 'Peso registrado',
      successMessage: formatKg(kg),
    );
    if (!ok || !mounted) return;
    ref.invalidate(weightHistoryProvider);
    refreshProgress(ref);
  }

  Future<void> _addNote() async {
    final draft = await showNoteSheet(context);
    if (draft == null || !mounted) return;
    final key = dayKey(_day);
    final ok = await runAction(
      context,
      () => repo.addNote(key, draft.text, draft.mood),
    );
    if (ok && mounted) ref.invalidate(journalNotesProvider(key));
  }

  Future<void> _removeNote(JournalNote note) async {
    if (!await confirmDialog(context, 'Apagar esta nota?')) return;
    if (!mounted) return;
    final ok = await runAction(context, () => repo.removeNote(note.id));
    if (ok && mounted) ref.invalidate(journalNotesProvider(dayKey(_day)));
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(authControllerProvider).user?.profile;
    // Uma coluna só (sem lista preguiçosa): são poucos cartões.
    return SingleChildScrollView(
      key: const ValueKey('fasting-diary'),
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(context),
          const Divider(height: 24),
          Text(
            formatDay(_day, now: now()),
            key: const ValueKey('diary-day'),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          _fasts(),
          if (profile?.tracks(TrackedModule.hydration) ?? false) ...[
            const SizedBox(height: 12),
            _water(profile!.dailyHydrationGoal),
          ],
          if (profile?.tracks(TrackedModule.weight) ?? false) ...[
            const SizedBox(height: 12),
            _weight(),
          ],
          const SizedBox(height: 12),
          _notes(),
        ],
      ),
    );
  }

  /// Mês, atalho do calendário e a semana do dia escolhido.
  Widget _header(BuildContext context) {
    final monday = DateTime(
      _day.year,
      _day.month,
      _day.day - (_day.weekday - 1),
    );
    return Column(
      children: [
        Row(
          children: [
            Text(
              '${monthShort[_day.month - 1]}. ${_day.year}',
              style: const TextStyle(color: AppColors.mutedForeground),
            ),
            const Spacer(),
            IconButton(
              key: const ValueKey('diary-calendar'),
              tooltip: 'Calendário',
              icon: const Icon(Icons.calendar_month),
              onPressed: _openCalendar,
            ),
          ],
        ),
        Row(
          children: [
            for (var i = 0; i < 7; i++)
              Expanded(
                child: _weekDay(
                  DateTime(monday.year, monday.month, monday.day + i),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _weekDay(DateTime day) {
    final selected = isSameLocalDay(day, _day);
    final enabled = !day.isAfter(now()) && !day.isBefore(_first);
    final color = enabled ? AppColors.foreground : AppColors.mutedForeground;
    return InkWell(
      key: ValueKey('week-day-${day.day}'),
      borderRadius: BorderRadius.circular(20),
      onTap: enabled ? () => setState(() => _day = day) : null,
      child: Column(
        children: [
          Text(
            weekdayShort[day.weekday - 1],
            style: TextStyle(fontSize: 12, color: color),
          ),
          const SizedBox(height: 4),
          CircleAvatar(
            radius: 17,
            backgroundColor: selected
                ? AppColors.brandPurpleDark
                : Colors.transparent,
            child: Text(
              '${day.day}',
              style: TextStyle(color: selected ? Colors.white : color),
            ),
          ),
        ],
      ),
    );
  }

  Widget _card({
    required IconData icon,
    required String title,
    required Widget child,
    String? addKey,
    VoidCallback? onAdd,
  }) => AppCard(
    padding: const EdgeInsets.fromLTRB(16, 10, 12, 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(icon, size: 20, color: AppColors.brandPurpleDark),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (onAdd != null)
              IconButton.filledTonal(
                key: ValueKey<String>(addKey!),
                tooltip: 'Adicionar',
                icon: const Icon(Icons.add),
                onPressed: onAdd,
              )
            else
              const SizedBox(height: 48),
          ],
        ),
        child,
      ],
    ),
  );

  /// Os jejuns que terminaram no dia e, hoje, o que está em andamento.
  Widget _fasts() {
    final overview = ref.watch(fastingProvider);
    final data = overview.value;
    final canAdd = data != null && data.available;
    return _card(
      icon: Icons.hourglass_bottom,
      title: 'Jejuns',
      addKey: 'diary-add-fast',
      onAdd: canAdd ? () => addPastFast(data, _day) : null,
      child: AsyncBody<FastingOverview>(
        value: overview,
        onRetry: () => ref.invalidate(fastingProvider),
        builder: (data) {
          final fasts = [
            if (data.active != null && _isToday) data.active!,
            for (final fast in data.history)
              if (isSameLocalDay(fast.endedAt!, _day)) fast,
          ];
          final total = fasts.fold(
            Duration.zero,
            (sum, f) => sum + f.duration(now()),
          );
          final goal = fasts.isEmpty
              ? data.todayPlan.hoursWith(data.customHours)
              : fasts.first.targetHours;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Total do dia: ${formatShort(total)}',
                key: const ValueKey('diary-fast-total'),
                style: const TextStyle(color: AppColors.brandPurpleDark),
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: (total.inMinutes / (goal * 60)).clamp(0.0, 1.0),
                  minHeight: 10,
                  backgroundColor: AppColors.muted,
                ),
              ),
              for (final fast in fasts) _fastTile(fast, data),
            ],
          );
        },
      ),
    );
  }

  Widget _fastTile(Fast fast, FastingOverview data) {
    final end = fast.endedAt;
    final xp = fast.xp == 0 ? '' : ' · ${fast.xp > 0 ? '+' : ''}${fast.xp} XP';
    return Material(
      type: MaterialType.transparency,
      child: ListTile(
        key: ValueKey('fast-${fast.id}'),
        contentPadding: EdgeInsets.zero,
        leading: Icon(
          end == null
              ? Icons.timelapse
              : fast.overLimit
              ? Icons.error_outline
              : fast.metTarget
              ? Icons.check_circle
              : Icons.circle_outlined,
          color: fast.overLimit
              ? AppColors.destructive
              : fast.metTarget && end != null
              ? AppColors.successDark
              : AppColors.mutedForeground,
        ),
        title: Text(
          'Jejum ${fast.label} · ${formatShort(fast.duration(now()))}',
        ),
        subtitle: Text(
          '▷ ${formatMoment(fast.startedAt, now: now())}\n'
          '□ ${end == null ? 'em andamento' : formatMoment(end, now: now())}'
          '$xp',
        ),
        trailing: end == null || !data.available
            ? null
            : const Icon(Icons.edit, size: 18),
        onTap: end == null || !data.available ? null : () => editFast(fast),
      ),
    );
  }

  Widget _water(int goal) {
    final key = dayKey(_day);
    final water = ref.watch(diaryWaterProvider(key));
    return _card(
      icon: Icons.water_drop_outlined,
      title: 'Água',
      child: AsyncBody<int>(
        value: water,
        onRetry: () => ref.invalidate(diaryWaterProvider(key)),
        builder: (total) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '$total ml / $goal ml',
              key: const ValueKey('diary-water'),
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: goal <= 0 ? 0 : (total / goal).clamp(0.0, 1.0),
                minHeight: 10,
                backgroundColor: AppColors.muted,
              ),
            ),
            if (_isToday) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final ml in const [250, 200, 500])
                    OutlinedButton.icon(
                      key: ValueKey('diary-water-$ml'),
                      onPressed: () => _addWater(ml),
                      icon: const Icon(Icons.local_drink_outlined, size: 18),
                      label: Text('$ml ml'),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _weight() {
    final history = ref.watch(weightHistoryProvider);
    return _card(
      icon: Icons.monitor_weight_outlined,
      title: 'Peso',
      addKey: 'diary-add-weight',
      onAdd: _isToday ? _addWeight : null,
      child: history.when(
        skipLoadingOnReload: true,
        loading: () => const LinearProgressIndicator(),
        error: (_, _) => const Text('Não foi possível carregar o peso.'),
        data: (logs) {
          final ofDay = [
            for (final log in logs)
              if (isSameLocalDay(log.loggedAt, _day)) log,
          ]..sort((a, b) => b.loggedAt.compareTo(a.loggedAt));
          return Text(
            ofDay.isEmpty
                ? 'Sem peso registrado'
                : formatKg(ofDay.first.weightKg),
            key: const ValueKey('diary-weight'),
          );
        },
      ),
    );
  }

  Widget _notes() {
    final key = dayKey(_day);
    final notes = ref.watch(journalNotesProvider(key));
    return _card(
      icon: Icons.sticky_note_2_outlined,
      title: 'Notas',
      addKey: 'diary-add-note',
      onAdd: _addNote,
      child: AsyncBody<List<JournalNote>>(
        value: notes,
        onRetry: () => ref.invalidate(journalNotesProvider(key)),
        builder: (notes) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (notes.isEmpty)
              const Text(
                'Nada anotado neste dia.',
                style: TextStyle(color: AppColors.mutedForeground),
              ),
            for (final note in notes)
              Material(
                type: MaterialType.transparency,
                child: ListTile(
                  key: ValueKey('note-${note.id}'),
                  contentPadding: EdgeInsets.zero,
                  leading: Text(
                    note.mood?.emoji ?? '📝',
                    style: const TextStyle(fontSize: 22),
                  ),
                  title: Text(note.text),
                  trailing: IconButton(
                    tooltip: 'Apagar nota',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => _removeNote(note),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
