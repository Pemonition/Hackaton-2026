import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import 'central_view.dart';
import 'customer_view.dart';
import 'incidents_view.dart';
import 'map_view.dart';
import 'metrics_view.dart';
import 'simulator_view.dart';
import 'support_view.dart';
import 'triage_view.dart';
import 'widgets.dart';

/// Operation panel shell: incidents, root-cause triage, support lookup, simulator and Demo Day metrics.
class OpsShell extends StatefulWidget {
  const OpsShell({
    required this.api,
    required this.email,
    required this.onSignOut,
    super.key,
  });

  final ApiClient api;
  final String email;
  final VoidCallback onSignOut;

  @override
  State<OpsShell> createState() => _OpsShellState();
}

class _OpsShellState extends State<OpsShell>
    with SingleTickerProviderStateMixin {
  int _index = 0;
  int _dashboardRevision = 0;
  bool _tvMode = false;

  /// Incident the "Incidentes" tab should open, set from the simulator's "Ver incidente".
  final _focusIncident = ValueNotifier<String?>(null);

  /// Fade-through when the destination changes; starts complete so the first view shows at once.
  late final AnimationController _switch = AnimationController(
    vsync: this,
    duration: motionMedium,
    value: 1,
  );
  late final Animation<double> _switchCurve =
      CurvedAnimation(parent: _switch, curve: motionCurve);

  @override
  void dispose() {
    _switch.dispose();
    _focusIncident.dispose();
    super.dispose();
  }

  void _openIncident(String id) {
    _focusIncident.value = null;
    _focusIncident.value = id;
    _selectDestination(1);
  }

  static const _destinations = [
    (Icons.grid_view_outlined, Icons.grid_view_rounded, 'Painel de Operação'),
    (Icons.warning_amber_outlined, Icons.warning_amber_rounded, 'Incidentes'),
    (Icons.map_outlined, Icons.map_rounded, 'Mapa em Tempo Real'),
    (Icons.hub_outlined, Icons.hub, 'Triagem'),
    (Icons.smartphone_outlined, Icons.smartphone, 'Visão do cliente'),
    (Icons.headset_mic_outlined, Icons.headset_mic_rounded, 'Atendimento'),
    (Icons.science_outlined, Icons.science_rounded, 'Simulador'),
    (Icons.insights_outlined, Icons.insights, 'Métricas'),
    (Icons.forum_outlined, Icons.forum, 'Central (extra)'),
  ];

  List<Widget> get _views => [
        IncidentsView(
          key: ValueKey('dashboard-$_dashboardRevision'),
          api: widget.api,
        ),
        IncidentsView(
          api: widget.api,
          initialDetail: true,
          focusIncident: _focusIncident,
        ),
        MapView(
          api: widget.api,
          tvMode: _tvMode,
          onTvModeChanged: (value) => setState(() => _tvMode = value),
        ),
        TriageView(api: widget.api),
        CustomerView(api: widget.api),
        SupportView(api: widget.api),
        SimulatorView(api: widget.api, onOpenIncident: _openIncident),
        MetricsView(api: widget.api),
        CentralView(api: widget.api),
      ];

  void _selectDestination(int index) {
    if (index != _index) {
      _switch.duration = motionOf(context, motionMedium);
      _switch.forward(from: 0);
    }
    setState(() {
      _index = index;
      if (index != 2) _tvMode = false;
      if (index == 0) _dashboardRevision++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final label = _destinations[_index].$3;
    return Scaffold(
      appBar: _tvMode
          ? null
          : AppBar(
        toolbarHeight: 58,
        titleSpacing: wide ? 24 : 16,
        title: Row(
          children: [
            if (!wide) ...[
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: const Color(0xffe8f1f1),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: const Icon(Icons.graphic_eq, color: accent, size: 19),
              ),
              const SizedBox(width: 9),
            ],
            Expanded(
              child: Row(
                children: [
                  if (wide) ...[
                    const Text(
                      'Operações',
                      style: TextStyle(color: mutedInk, fontSize: 12),
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 10),
                      child: Icon(
                        Icons.chevron_right,
                        size: 16,
                        color: mutedInk,
                      ),
                    ),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: ink,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (wide) ...[const SizedBox(width: 20), const _TopContext()],
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: Center(child: LivePill(compact: !wide)),
          ),
          if (wide)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Center(
                child: Text(
                  widget.email,
                  style: const TextStyle(color: mutedInk, fontSize: 11),
                ),
              ),
            ),
          IconButton(
            tooltip: 'Sair',
            onPressed: widget.onSignOut,
            icon: const Icon(Icons.logout, size: 19),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Row(
        children: [
          if (wide && !_tvMode)
            _Sidebar(
              index: _index,
              onSelect: _selectDestination,
            ),
          Expanded(
            child: FadeTransition(
              opacity: _switchCurve,
              child: ScaleTransition(
                scale: Tween<double>(begin: 0.985, end: 1)
                    .animate(_switchCurve),
                child: IndexedStack(index: _index, children: _views),
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: (wide || _tvMode)
          ? null
          : NavigationBar(
              height: 66,
              selectedIndex: _index,
              onDestinationSelected: _selectDestination,
              destinations: [
                for (final destination in _destinations)
                  NavigationDestination(
                    icon: Icon(destination.$1, size: 19),
                    selectedIcon: Icon(destination.$2, size: 19),
                    label: destination.$3 == 'Painel de Operação'
                        ? 'Painel'
                        : destination.$3 == 'Mapa em Tempo Real'
                            ? 'Mapa'
                            : destination.$3 == 'Atendimento'
                                ? 'Suporte'
                                : destination.$3,
                  ),
              ],
            ),
    );
  }
}

class _TopContext extends StatelessWidget {
  const _TopContext();

  @override
  Widget build(BuildContext context) => Row(
        children: [
          const SizedBox(
            width: 1,
            height: 24,
            child: ColoredBox(color: panelBorder),
          ),
          const SizedBox(width: 18),
          const Text(
            'Vale do Itajaí / SC',
            style: TextStyle(
                color: ink, fontSize: 11, fontWeight: FontWeight.w600),
          ),
          const SizedBox(width: 24),
          Container(width: 1, height: 24, color: panelBorder),
          const SizedBox(width: 12),
          const Pill('Ambiente simulado', color: accent),
          const SizedBox(width: 14),
        ],
      );
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.index, required this.onSelect});

  final int index;
  final ValueChanged<int> onSelect;

  static const _items = [
    (Icons.grid_view_outlined, 'Painel de Operação'),
    (Icons.warning_amber_outlined, 'Incidentes'),
    (Icons.map_outlined, 'Mapa em Tempo Real'),
    (Icons.hub_outlined, 'Triagem'),
    (Icons.smartphone_outlined, 'Visão do cliente'),
    (Icons.headset_mic_outlined, 'Atendimento'),
    (Icons.science_outlined, 'Simulador'),
    (Icons.insights_outlined, 'Métricas'),
  ];

  @override
  Widget build(BuildContext context) => Container(
        width: 205,
        decoration: const BoxDecoration(
          color: panelCard,
          border: Border(right: BorderSide(color: panelBorder)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 17, 14, 20),
              child: Row(
                children: [
                  Container(
                    width: 31,
                    height: 31,
                    decoration: BoxDecoration(
                      color: const Color(0xffe8f1f1),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child:
                        const Icon(Icons.graphic_eq, color: accent, size: 20),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Red Signal Alert',
                          style: TextStyle(
                            color: ink,
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Operação de fibra',
                          style: TextStyle(color: mutedInk, fontSize: 10),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(18, 0, 12, 9),
              child: Text(
                'CENTRAL DE OPERAÇÕES',
                style: TextStyle(
                  color: mutedInk,
                  fontSize: 9,
                  letterSpacing: 1.05,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Stack(
              children: [
                // One highlight that slides to the selected item, so the eye
                // follows the move instead of seeing one box vanish and another appear.
                AnimatedPositioned(
                  duration: motionOf(context, motionMedium),
                  curve: motionCurve,
                  top: index * _NavItem.slot + 2,
                  left: 7,
                  right: 7,
                  height: _NavItem.height,
                  // Hidden when the selected destination has no sidebar item.
                  child: AnimatedOpacity(
                    opacity: index < _items.length ? 1 : 0,
                    duration: motionOf(context, motionFast),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: const Color(0xffe8f1f1),
                        borderRadius: BorderRadius.circular(5),
                      ),
                    ),
                  ),
                ),
                Column(
                  children: [
                    for (var i = 0; i < _items.length; i++)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        child: _NavItem(
                          icon: _items[i].$1,
                          label: _items[i].$2,
                          selected: index == i,
                          onTap: () => onSelect(i),
                        ),
                      ),
                  ],
                ),
              ],
            ),
            const Spacer(),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: pageBackground,
                  border: Border.all(color: panelBorder),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'TURNO ATUAL',
                      style: TextStyle(
                        color: mutedInk,
                        fontSize: 9,
                        letterSpacing: 0.8,
                      ),
                    ),
                    SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(Icons.circle, color: statusNormal, size: 7),
                        SizedBox(width: 6),
                        Text(
                          'Equipe NOC',
                          style: TextStyle(
                            color: ink,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 5),
                    Text(
                      '08:00–16:00 · BRT',
                      style: TextStyle(color: mutedInk, fontSize: 9),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  static const double height = 36;

  /// Item height plus its vertical padding: where the sliding highlight lands.
  static const double slot = height + 4;

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(5),
        child: InkWell(
          borderRadius: BorderRadius.circular(5),
          onTap: onTap,
          child: Container(
            height: height,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              children: [
                Icon(icon, color: selected ? accent : mutedInk, size: 17),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      color: selected ? accent : ink,
                      fontSize: 11,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}
