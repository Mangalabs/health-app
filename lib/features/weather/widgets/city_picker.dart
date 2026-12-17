import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/theme/app_colors.dart';
import '../weather_controller.dart';
import '../weather_models.dart';
import '../weather_repository.dart';

/// Escolher de onde vem o clima: a localização aproximada ou uma cidade.
/// Fecha sozinha quando dá certo.
Future<void> showCityPicker(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  useSafeArea: true,
  builder: (_) => const _CityPicker(),
);

class _CityPicker extends ConsumerStatefulWidget {
  const _CityPicker();

  @override
  ConsumerState<_CityPicker> createState() => _CityPickerState();
}

class _CityPickerState extends ConsumerState<_CityPicker> {
  Timer? _debounce;
  List<City>? _results;
  String _query = '';
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _typed(String text) {
    _debounce?.cancel();
    _query = text.trim();
    if (_query.length < 2) {
      setState(() => _results = null);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), () => _search(_query));
  }

  Future<void> _search(String query) async {
    try {
      final found = await ref.read(weatherRepositoryProvider).cities(query);
      if (!mounted || query != _query) return;
      setState(() {
        _results = found;
        _error = null;
      });
    } catch (error) {
      if (!mounted || query != _query) return;
      setState(() => _error = apiErrorMessage(error));
    }
  }

  Future<void> _choose(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = apiErrorMessage(
          error,
          fallback: 'Não consegui buscar o clima. Tente de novo.',
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = ref.read(weatherControllerProvider.notifier);
    final results = _results;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Clima na sua cidade',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                color: AppColors.brandPurple,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Para mostrar o tempo e os avisos oficiais do seu município. A '
              'localização é aproximada (cerca de 1 km), fica guardada só no '
              'seu celular e não é acompanhada.',
              style: TextStyle(color: AppColors.mutedForeground, height: 1.35),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              key: const ValueKey('weather-use-location'),
              onPressed: _busy
                  ? null
                  : () => _choose(controller.useMyLocation),
              icon: const Icon(Icons.my_location_rounded),
              label: const Text('Usar minha localização'),
            ),
            const SizedBox(height: 16),
            TextField(
              key: const ValueKey('weather-city-field'),
              enabled: !_busy,
              onChanged: _typed,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                labelText: 'Ou escolha a cidade',
                hintText: 'Ex: Altamira',
                prefixIcon: const Icon(Icons.search_rounded),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
            if (_busy) ...[
              const SizedBox(height: 16),
              const Center(child: CircularProgressIndicator()),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                key: const ValueKey('weather-picker-error'),
                style: const TextStyle(color: AppColors.destructive),
              ),
            ],
            if (results != null && results.isEmpty) ...[
              const SizedBox(height: 12),
              const Text('Nenhum município com esse nome.'),
            ],
            for (final city in results ?? const <City>[])
              ListTile(
                key: ValueKey('weather-city-${city.ibge}'),
                enabled: !_busy,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.location_city_rounded),
                title: Text('${city.name}/${city.uf}'),
                onTap: () => _choose(() => controller.useCity(city)),
              ),
          ],
        ),
      ),
    );
  }
}
