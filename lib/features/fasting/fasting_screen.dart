import 'package:flutter/material.dart';

import '../../core/router/app_routes.dart';
import '../../widgets/app_back_button.dart';
import 'fasting_diary_tab.dart';
import 'fasting_panel_tab.dart';
import 'fasting_timer_tab.dart';

/// A área do jejum, com as abas Jejum, Diário e Painel.
class FastingScreen extends StatefulWidget {
  const FastingScreen({super.key, this.clock = DateTime.now, this.action});

  final DateTime Function() clock;

  /// O que o botão de um aviso pediu: `end` ou `unwell`.
  final String? action;

  @override
  State<FastingScreen> createState() => _FastingScreenState();
}

class _FastingScreenState extends State<FastingScreen> {
  int _tab = 0;

  static const _titles = ['Jejum', 'Diário', 'Painel'];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(fallback: AppRoutes.home),
        title: Text(_titles[_tab]),
        centerTitle: true,
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: switch (_tab) {
              0 => FastingTimerTab(
                clock: widget.clock,
                action: widget.action,
              ),
              1 => FastingDiaryTab(clock: widget.clock),
              _ => FastingPanelTab(clock: widget.clock),
            },
          ),
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(
            key: ValueKey('fasting-tab-timer'),
            icon: Icon(Icons.hourglass_empty),
            selectedIcon: Icon(Icons.hourglass_bottom),
            label: 'Jejum',
          ),
          NavigationDestination(
            key: ValueKey('fasting-tab-diary'),
            icon: Icon(Icons.event_note_outlined),
            selectedIcon: Icon(Icons.event_note),
            label: 'Diário',
          ),
          NavigationDestination(
            key: ValueKey('fasting-tab-panel'),
            icon: Icon(Icons.bar_chart_outlined),
            selectedIcon: Icon(Icons.bar_chart),
            label: 'Painel',
          ),
        ],
      ),
    );
  }
}
