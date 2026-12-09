import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import 'incidents_view.dart';
import 'metrics_view.dart';
import 'simulator_view.dart';
import 'support_view.dart';

/// Operation panel shell: incidents, support lookup, simulator and Demo Day metrics.
class OpsShell extends StatefulWidget {
  const OpsShell({required this.api, required this.email, required this.onSignOut, super.key});

  final ApiClient api;
  final String email;
  final VoidCallback onSignOut;

  @override
  State<OpsShell> createState() => _OpsShellState();
}

class _OpsShellState extends State<OpsShell> {
  int _index = 0;

  static const _destinations = [
    (Icons.warning_amber_rounded, 'Incidentes'),
    (Icons.support_agent, 'Atendimento'),
    (Icons.science_outlined, 'Simulador'),
    (Icons.insights, 'Métricas'),
  ];

  @override
  Widget build(BuildContext context) {
    final views = [
      IncidentsView(api: widget.api),
      SupportView(api: widget.api),
      SimulatorView(api: widget.api),
      MetricsView(api: widget.api),
    ];
    final wide = MediaQuery.sizeOf(context).width >= 900;
    return Scaffold(
      appBar: AppBar(
        title: const Row(children: [
          Icon(Icons.graphic_eq, color: Color(0xff18c9f4)),
          SizedBox(width: 10),
          Text('SignalX · Painel de operação'),
        ]),
        actions: [
          if (wide)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Center(child: Text(widget.email, style: const TextStyle(color: Colors.white60))),
            ),
          IconButton(tooltip: 'Sair', onPressed: widget.onSignOut, icon: const Icon(Icons.logout)),
          const SizedBox(width: 8),
        ],
      ),
      body: Row(children: [
        if (wide)
          NavigationRail(
            selectedIndex: _index,
            labelType: NavigationRailLabelType.all,
            onDestinationSelected: (index) => setState(() => _index = index),
            destinations: [
              for (final (icon, label) in _destinations)
                NavigationRailDestination(icon: Icon(icon), label: Text(label)),
            ],
          ),
        Expanded(child: IndexedStack(index: _index, children: views)),
      ]),
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: _index,
              onDestinationSelected: (index) => setState(() => _index = index),
              destinations: [
                for (final (icon, label) in _destinations) NavigationDestination(icon: Icon(icon), label: label),
              ],
            ),
    );
  }
}
