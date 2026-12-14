import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_input.dart';
import '../health/dose_plan.dart';
import '../health/health_models.dart';

final _timeRegex = RegExp(r'^([01]\d|2[0-3]):[0-5]\d$');

/// Completa "9:00" para "09:00"; qualquer outro texto volta só sem espaços.
String normalizeTime(String value) {
  final text = value.trim();
  return RegExp(r'^\d:[0-5]\d$').hasMatch(text) ? '0$text' : text;
}

/// Valida `HH:MM`; retorna a mensagem de erro ou null.
String? validateTime(String value) => _timeRegex.hasMatch(normalizeTime(value))
    ? null
    : 'Use o formato HH:MM (ex: 08:00).';

/// O que o formulário devolve ao salvar.
class MedicationDraft {
  const MedicationDraft({
    required this.name,
    required this.dosage,
    required this.times,
    required this.frequency,
    required this.weekdays,
    required this.monthDay,
    required this.stock,
  });

  final String name;
  final String dosage;
  final List<String> times;
  final MedicationFrequency frequency;
  final Set<int> weekdays;
  final int? monthDay;
  final int stock;
}

/// Sugestões para o segundo horário em diante.
const _moreTimes = ['20:00', '14:00', '22:00', '12:00'];
const _maxTimes = 12;

/// Folha de cadastro e edição de um remédio.
class MedicationForm extends StatefulWidget {
  const MedicationForm({super.key, this.initial});

  /// O remédio em edição; nulo para um novo.
  final Medication? initial;

  @override
  State<MedicationForm> createState() => _MedicationFormState();
}

class _MedicationFormState extends State<MedicationForm> {
  late final Medication? _med = widget.initial;
  late final _name = TextEditingController(text: _med?.name);
  late final _dosage = TextEditingController(text: _med?.dosage);
  late final _stock = TextEditingController(text: '${_med?.stockCount ?? 30}');
  late final _monthDay = TextEditingController(
    text: '${_med?.monthDay ?? DateTime.now().day}',
  );
  late final _times = [
    for (final time in _med?.times ?? const ['08:00'])
      TextEditingController(text: time),
  ];
  late var _frequency = _med?.frequency ?? MedicationFrequency.daily;
  late final _weekdays = {..._med?.weekdays ?? const <int>{}};

  // Erros ficam nos campos: um toast apareceria atrás da folha modal.
  String? _nameError;
  String? _dosageError;
  String? _stockError;
  String? _weekdaysError;
  String? _monthDayError;
  var _timeErrors = <int, String>{};

  @override
  void dispose() {
    for (final controller in [_name, _dosage, _stock, _monthDay, ..._times]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _pickTime(TextEditingController field) async {
    final current = parseTimeOfDay(field.text) ?? (8, 0);
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: current.$1, minute: current.$2),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      field.text =
          '${picked.hour.toString().padLeft(2, '0')}:'
          '${picked.minute.toString().padLeft(2, '0')}';
      _timeErrors = {};
    });
  }

  void _addTime() {
    final used = {for (final field in _times) normalizeTime(field.text)};
    final suggestion = _moreTimes.firstWhere(
      (time) => !used.contains(time),
      orElse: () => '',
    );
    setState(() => _times.add(TextEditingController(text: suggestion)));
  }

  void _removeTime(int index) {
    final removed = _times[index];
    setState(() {
      _times.removeAt(index);
      _timeErrors = {};
    });
    // O campo ainda usa o controle neste quadro.
    WidgetsBinding.instance.addPostFrameCallback((_) => removed.dispose());
  }

  void _submit() {
    final stock = int.tryParse(_stock.text.trim());
    final monthDay = int.tryParse(_monthDay.text.trim());
    final times = [for (final field in _times) normalizeTime(field.text)];
    final timeErrors = <int, String>{
      for (var i = 0; i < times.length; i++)
        if (validateTime(times[i]) != null)
          i: validateTime(times[i])!
        else if (times.indexOf(times[i]) != i)
          i: 'Horário repetido.',
    };
    setState(() {
      _nameError = _name.text.trim().isEmpty ? 'Informe o nome.' : null;
      _dosageError = _dosage.text.trim().isEmpty ? 'Informe a dosagem.' : null;
      _stockError = stock == null || stock < 0 ? 'Informe 0 ou mais.' : null;
      _weekdaysError =
          _frequency == MedicationFrequency.weekly && _weekdays.isEmpty
          ? 'Escolha ao menos um dia.'
          : null;
      _monthDayError =
          _frequency == MedicationFrequency.monthly &&
              (monthDay == null || monthDay < 1 || monthDay > 31)
          ? 'Informe um dia de 1 a 31.'
          : null;
      _timeErrors = timeErrors;
    });

    final errors = [
      _nameError,
      _dosageError,
      _stockError,
      _weekdaysError,
      _monthDayError,
    ];
    if (errors.any((e) => e != null) || timeErrors.isNotEmpty) return;

    Navigator.of(context).pop(
      MedicationDraft(
        name: _name.text.trim(),
        dosage: _dosage.text.trim(),
        times: times..sort(),
        frequency: _frequency,
        weekdays: _weekdays,
        monthDay: monthDay,
        stock: stock!,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const label = TextStyle(fontWeight: FontWeight.w600, fontSize: 13);
    const errorStyle = TextStyle(color: AppColors.destructive, fontSize: 12);

    return Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        20,
        24,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _med == null ? 'Novo medicamento' : 'Editar medicamento',
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 16),
            AppInput(
              controller: _name,
              label: 'Nome',
              errorText: _nameError,
              onChanged: (_) => setState(() => _nameError = null),
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 12),
            AppInput(
              controller: _dosage,
              label: 'Dosagem',
              hint: 'Ex: 1 comprimido, 500mg',
              errorText: _dosageError,
              onChanged: (_) => setState(() => _dosageError = null),
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 16),
            const Text('Com que frequência', style: label),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final frequency in MedicationFrequency.values)
                  ChoiceChip(
                    key: ValueKey('med-freq-${frequency.name}'),
                    label: Text(frequency.label),
                    selected: _frequency == frequency,
                    onSelected: (_) => setState(() => _frequency = frequency),
                  ),
              ],
            ),
            if (_frequency == MedicationFrequency.weekly) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (var day = 1; day <= 7; day++)
                    FilterChip(
                      key: ValueKey('med-weekday-$day'),
                      label: Text(weekdayNames[day - 1]),
                      showCheckmark: false,
                      selected: _weekdays.contains(day),
                      onSelected: (on) => setState(() {
                        on ? _weekdays.add(day) : _weekdays.remove(day);
                        _weekdaysError = null;
                      }),
                    ),
                ],
              ),
              if (_weekdaysError != null)
                Text(_weekdaysError!, style: errorStyle),
            ],
            if (_frequency == MedicationFrequency.monthly) ...[
              const SizedBox(height: 12),
              AppInput(
                key: const ValueKey('med-month-day'),
                controller: _monthDay,
                label: 'Dia do mês',
                errorText: _monthDayError,
                onChanged: (_) => setState(() => _monthDayError = null),
                keyboardType: TextInputType.number,
              ),
            ],
            const SizedBox(height: 16),
            const Text('Horários', style: label),
            const SizedBox(height: 8),
            for (var i = 0; i < _times.length; i++)
              Padding(
                key: ObjectKey(_times[i]),
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: AppInput(
                        key: ValueKey('med-time-$i'),
                        controller: _times[i],
                        label: i == 0 ? 'Horário' : 'Horário ${i + 1}',
                        hint: 'HH:MM',
                        errorText: _timeErrors[i],
                        onChanged: (_) => setState(() => _timeErrors = {}),
                        keyboardType: TextInputType.datetime,
                        suffix: IconButton(
                          tooltip: 'Escolher no relógio',
                          onPressed: () => _pickTime(_times[i]),
                          icon: const Icon(Icons.schedule),
                        ),
                      ),
                    ),
                    if (_times.length > 1)
                      IconButton(
                        tooltip: 'Tirar horário ${i + 1}',
                        onPressed: () => _removeTime(i),
                        icon: const Icon(Icons.close),
                      ),
                  ],
                ),
              ),
            if (_times.length < _maxTimes)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  key: const ValueKey('med-add-time'),
                  onPressed: _addTime,
                  icon: const Icon(Icons.add),
                  label: const Text('Outro horário'),
                ),
              ),
            const SizedBox(height: 8),
            AppInput(
              controller: _stock,
              label: 'Estoque',
              errorText: _stockError,
              onChanged: (_) => setState(() => _stockError = null),
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 20),
            AppButton(label: 'Salvar', onPressed: _submit),
          ],
        ),
      ),
    );
  }
}
