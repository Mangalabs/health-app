import 'package:flutter/material.dart';

import '../../core/models/fasting_plan.dart';
import '../../core/theme/app_colors.dart';
import '../../widgets/app_button.dart';
import 'fasting_models.dart';

/// O que a pessoa está preenchendo na folha de horários.
enum FastEntryMode {
  add('Adicionar jejum passado'),
  edit('Corrigir jejum'),
  startEarlier('Quando você começou?'),
  endEarlier('Quando você encerrou?');

  const FastEntryMode(this.title);
  final String title;

  bool get asksStart => this != endEarlier;
  bool get asksEnd => this == add || this == endEarlier || this == edit;
  bool get asksPlan => this == add || this == edit;
}

class FastEntry {
  const FastEntry({
    this.startedAt,
    this.endedAt,
    this.plan,
    this.delete = false,
  });

  final DateTime? startedAt;
  final DateTime? endedAt;
  final FastingPlan? plan;
  final bool delete;
}

/// Quantos dias atrás a lista de datas vai (o mesmo limite do servidor).
const _backfillDays = 90;

Future<T?> _showSheet<T>(BuildContext context, Widget child) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      constraints: const BoxConstraints(maxWidth: 520),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (context) => Padding(
        padding: EdgeInsets.fromLTRB(
          24,
          16,
          24,
          24 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(child: child),
      ),
    );

/// Horários de um jejum. Devolve null se a pessoa desistir.
Future<FastEntry?> showFastEntrySheet(
  BuildContext context, {
  required FastEntryMode mode,
  required DateTime now,
  required DateTime startedAt,
  required DateTime endedAt,
  required FastingPlan plan,
}) => _showSheet<FastEntry>(
  context,
  _EntrySheet(
    mode: mode,
    now: now,
    startedAt: startedAt,
    endedAt: endedAt,
    plan: plan,
  ),
);

class _EntrySheet extends StatefulWidget {
  const _EntrySheet({
    required this.mode,
    required this.now,
    required this.startedAt,
    required this.endedAt,
    required this.plan,
  });

  final FastEntryMode mode;
  final DateTime now;
  final DateTime startedAt;
  final DateTime endedAt;
  final FastingPlan plan;

  @override
  State<_EntrySheet> createState() => _EntrySheetState();
}

class _EntrySheetState extends State<_EntrySheet> {
  late DateTime _start = widget.startedAt;
  late DateTime _end = widget.endedAt;
  late FastingPlan _plan = widget.plan;
  String? _error;

  void _submit() {
    final mode = widget.mode;
    final latest = widget.now.add(const Duration(minutes: 1));
    final error = switch (mode) {
      _ when mode.asksStart && _start.isAfter(latest) =>
        'O início não pode ser no futuro.',
      _ when mode.asksEnd && _end.isAfter(latest) =>
        'O fim não pode ser no futuro.',
      _ when mode.asksEnd && !_end.isAfter(_start) =>
        'O fim precisa ser depois do início.',
      _ => null,
    };
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.of(context).pop(
      FastEntry(
        startedAt: mode.asksStart ? _start : null,
        endedAt: mode.asksEnd ? _end : null,
        plan: mode.asksPlan ? _plan : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final mode = widget.mode;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(mode.title, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 16),
        if (mode.asksStart)
          _DateTimeRow(
            id: 'start',
            label: 'Início',
            value: _start,
            now: widget.now,
            onChanged: (v) => setState(() {
              _start = v;
              _error = null;
            }),
          ),
        if (mode.asksStart && mode.asksEnd) const SizedBox(height: 14),
        if (mode.asksEnd)
          _DateTimeRow(
            id: 'end',
            label: 'Fim',
            value: _end,
            now: widget.now,
            onChanged: (v) => setState(() {
              _end = v;
              _error = null;
            }),
          ),
        if (mode.asksPlan) ...[
          const SizedBox(height: 14),
          DropdownButtonFormField<FastingPlan>(
            key: const ValueKey('fast-entry-plan'),
            initialValue: _plan,
            decoration: const InputDecoration(labelText: 'Plano'),
            items: [
              for (final plan in FastingPlan.values)
                DropdownMenuItem(value: plan, child: Text(plan.label)),
            ],
            onChanged: (v) => setState(() => _plan = v ?? _plan),
          ),
        ],
        if (mode.asksStart && mode.asksEnd) ...[
          const SizedBox(height: 10),
          Text(
            'Duração: ${formatDuration(_end.difference(_start))}',
            key: const ValueKey('fast-entry-duration'),
            style: const TextStyle(color: AppColors.mutedForeground),
          ),
        ],
        if (_error != null) ...[
          const SizedBox(height: 10),
          Text(
            _error!,
            key: const ValueKey('fast-entry-error'),
            style: const TextStyle(color: AppColors.destructive),
          ),
        ],
        const SizedBox(height: 18),
        AppButton(
          key: const ValueKey('fast-entry-save'),
          label: 'Salvar',
          onPressed: _submit,
        ),
        if (mode == FastEntryMode.edit)
          TextButton.icon(
            key: const ValueKey('fast-entry-delete'),
            onPressed: () =>
                Navigator.of(context).pop(const FastEntry(delete: true)),
            icon: const Icon(Icons.delete_outline),
            label: const Text('Apagar este jejum'),
          ),
      ],
    );
  }
}

/// Dia (lista) e hora (relógio) de um dos lados do jejum.
class _DateTimeRow extends StatelessWidget {
  const _DateTimeRow({
    required this.id,
    required this.label,
    required this.value,
    required this.now,
    required this.onChanged,
  });

  final String id;
  final String label;
  final DateTime value;
  final DateTime now;
  final ValueChanged<DateTime> onChanged;

  DateTime _date(DateTime t) => DateTime(t.year, t.month, t.day);

  Future<void> _pickTime(BuildContext context) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(value),
      helpText: 'Escolha o horário',
      cancelText: 'Cancelar',
      confirmText: 'OK',
      hourLabelText: 'Hora',
      minuteLabelText: 'Minuto',
      errorInvalidText: 'Horário inválido',
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked == null) return;
    onChanged(
      DateTime(value.year, value.month, value.day, picked.hour, picked.minute),
    );
  }

  @override
  Widget build(BuildContext context) {
    final selected = _date(value);
    final days = [
      for (var i = 0; i <= _backfillDays; i++)
        DateTime(now.year, now.month, now.day - i),
    ];
    if (!days.contains(selected)) days.add(selected);

    return Row(
      children: [
        Expanded(
          child: DropdownButtonFormField<DateTime>(
            key: ValueKey('fast-$id-day'),
            initialValue: selected,
            decoration: InputDecoration(labelText: label),
            menuMaxHeight: 320,
            items: [
              for (final day in days)
                DropdownMenuItem(
                  value: day,
                  child: Text(formatDay(day, now: now)),
                ),
            ],
            onChanged: (day) {
              if (day == null) return;
              onChanged(
                DateTime(
                  day.year,
                  day.month,
                  day.day,
                  value.hour,
                  value.minute,
                ),
              );
            },
          ),
        ),
        const SizedBox(width: 12),
        OutlinedButton.icon(
          key: ValueKey('fast-$id-time'),
          onPressed: () => _pickTime(context),
          icon: const Icon(Icons.schedule, size: 18),
          label: Text(formatClock(value)),
        ),
      ],
    );
  }
}

/// Uma anotação nova do diário.
typedef NoteDraft = ({String text, Mood? mood});

Future<NoteDraft?> showNoteSheet(BuildContext context) =>
    _showSheet<NoteDraft>(context, const _NoteSheet());

class _NoteSheet extends StatefulWidget {
  const _NoteSheet();

  @override
  State<_NoteSheet> createState() => _NoteSheetState();
}

class _NoteSheetState extends State<_NoteSheet> {
  final _controller = TextEditingController();
  Mood? _mood;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _controller.text.trim();
    if (text.isEmpty) {
      setState(() => _error = 'Escreva alguma coisa.');
      return;
    }
    Navigator.of(context).pop((text: text, mood: _mood));
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Nova nota', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          children: [
            for (final mood in Mood.values)
              ChoiceChip(
                key: ValueKey('mood-${mood.name}'),
                label: Text('${mood.emoji} ${mood.label}'),
                selected: _mood == mood,
                onSelected: (on) => setState(() => _mood = on ? mood : null),
              ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('note-text'),
          controller: _controller,
          maxLength: 500,
          minLines: 2,
          maxLines: 4,
          decoration: InputDecoration(
            hintText: 'Como foi o dia?',
            errorText: _error,
          ),
        ),
        const SizedBox(height: 8),
        AppButton(
          key: const ValueKey('note-save'),
          label: 'Salvar',
          onPressed: _submit,
        ),
      ],
    );
  }
}

/// Calendário do diário: um mês por vez, até [first] para trás.
Future<DateTime?> showDaySheet(
  BuildContext context, {
  required DateTime selected,
  required DateTime now,
  required DateTime first,
}) => _showSheet<DateTime>(
  context,
  _Calendar(selected: selected, now: now, first: first),
);

class _Calendar extends StatefulWidget {
  const _Calendar({
    required this.selected,
    required this.now,
    required this.first,
  });

  final DateTime selected;
  final DateTime now;
  final DateTime first;

  @override
  State<_Calendar> createState() => _CalendarState();
}

class _CalendarState extends State<_Calendar> {
  late DateTime _month = DateTime(widget.selected.year, widget.selected.month);

  bool _allowed(DateTime day) =>
      !day.isAfter(widget.now) && !day.isBefore(widget.first);

  void _move(int months) =>
      setState(() => _month = DateTime(_month.year, _month.month + months));

  @override
  Widget build(BuildContext context) {
    final days = DateTime(_month.year, _month.month + 1, 0).day;
    final blanks = _month.weekday - 1;
    final hasPrevious = DateTime(
      _month.year,
      _month.month,
      0,
    ).isAfter(widget.first);
    final hasNext = DateTime(
      _month.year,
      _month.month + 1,
    ).isBefore(widget.now);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            IconButton(
              tooltip: 'Mês anterior',
              icon: const Icon(Icons.chevron_left),
              onPressed: hasPrevious ? () => _move(-1) : null,
            ),
            Expanded(
              child: Text(
                '${monthShort[_month.month - 1]}. ${_month.year}',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            IconButton(
              tooltip: 'Próximo mês',
              icon: const Icon(Icons.chevron_right),
              onPressed: hasNext ? () => _move(1) : null,
            ),
          ],
        ),
        GridView.count(
          crossAxisCount: 7,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            for (final name in weekdayShort)
              Center(
                child: Text(
                  name,
                  style: const TextStyle(
                    color: AppColors.mutedForeground,
                    fontSize: 12,
                  ),
                ),
              ),
            for (var i = 0; i < blanks; i++) const SizedBox(),
            for (var d = 1; d <= days; d++)
              _dayButton(DateTime(_month.year, _month.month, d)),
          ],
        ),
      ],
    );
  }

  Widget _dayButton(DateTime day) {
    final selected =
        day.year == widget.selected.year &&
        day.month == widget.selected.month &&
        day.day == widget.selected.day;
    return TextButton(
      key: ValueKey('calendar-${day.day}'),
      style: TextButton.styleFrom(
        padding: EdgeInsets.zero,
        shape: const CircleBorder(),
        backgroundColor: selected ? AppColors.brandLilac : null,
      ),
      onPressed: _allowed(day) ? () => Navigator.of(context).pop(day) : null,
      child: Text('${day.day}'),
    );
  }
}
