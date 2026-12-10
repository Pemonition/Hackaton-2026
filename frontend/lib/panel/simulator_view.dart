import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import 'widgets.dart';

/// Live fault injection for a judge-selected scenario.
class SimulatorView extends StatefulWidget {
  const SimulatorView({required this.api, super.key});

  final ApiClient api;

  @override
  State<SimulatorView> createState() => _SimulatorViewState();
}

class _SimulatorViewState extends State<SimulatorView> with Polling {
  static const _causes = {
    'FIBER_CUT': 'Rompimento de fibra',
    'POWER_OUTAGE': 'Falta de energia',
    'EQUIPMENT_FAILURE': 'Falha de equipamento',
  };
  static const _typeLabels = {
    'CTO': 'CTO (caixa)',
    'PON': 'Porta PON',
    'OLT': 'OLT',
    'AREA': 'Área / bairro',
  };

  Map<String, dynamic>? _topology;
  List<dynamic> _faults = [];
  String _cause = 'FIBER_CUT';
  String? _type;
  String? _nodeId;
  int _duration = 120;
  String? _message;
  String? _error;
  bool _loading = true;

  @override
  Future<void> refresh() async {
    try {
      final responses = await Future.wait([
        _topology == null
            ? widget.api.get('/api/topology')
            : Future.value(_topology),
        widget.api.get('/api/simulator/faults'),
      ]);
      if (!mounted) return;
      setState(() {
        _topology = responses[0] as Map<String, dynamic>;
        _faults = responses[1] as List<dynamic>;
        _error = null;
        _loading = false;
      });
    } on Exception catch (error) {
      if (mounted) {
        setState(() {
          _error = error.toString();
          _loading = false;
        });
      }
    }
  }

  List<String> get _validTypes =>
      ((_topology?['validLocations'] as Map<String, dynamic>?)?[_cause]
                  as List<dynamic>? ??
              [])
          .cast<String>();

  List<Map<String, dynamic>> get _nodes {
    final type = _type ?? (_validTypes.isEmpty ? null : _validTypes.first);
    if (type == null) return [];
    return ((_topology?['nodes'] as Map<String, dynamic>?)?[type]
                as List<dynamic>? ??
            [])
        .cast<Map<String, dynamic>>();
  }

  Future<void> _inject() async {
    final nodeId =
        _nodeId ?? (_nodes.isEmpty ? null : _nodes.first['id'] as String);
    if (nodeId == null) return;
    try {
      await widget.api.post('/api/simulator/faults', {
        'cause': _cause,
        'nodeId': nodeId,
        'durationSeconds': _duration,
      });
      if (!mounted) return;
      setState(
        () => _message =
            'Falha enviada ao simulador: ${_causes[_cause]} em $nodeId. Acompanhe a aba Incidentes.',
      );
      Future.delayed(const Duration(seconds: 1), refresh);
    } on Exception catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  Future<void> _end(String faultId) async {
    try {
      await widget.api.post('/api/simulator/faults/$faultId/end');
      if (!mounted) return;
      setState(
        () => _message = 'Solicitação de normalização enviada para $faultId.',
      );
      Future.delayed(const Duration(seconds: 1), refresh);
    } on Exception catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _topology == null && _error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final type = _type ?? (_validTypes.isEmpty ? null : _validTypes.first);
    final nodes = _nodes;
    final nodeId = nodes.any((node) => node['id'] == _nodeId)
        ? _nodeId
        : (nodes.isEmpty ? null : nodes.first['id'] as String);
    return ListView(
      padding: EdgeInsets.all(MediaQuery.sizeOf(context).width < 650 ? 14 : 22),
      children: [
        if (_error != null) ErrorBanner(_error!, onRetry: refresh),
        const Text(
          'AMBIENTE SINTÉTICO',
          style: TextStyle(
            color: accent,
            fontSize: 9,
            letterSpacing: 1.1,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Simulador de rede',
          style: TextStyle(
            color: ink,
            fontSize: 23,
            height: 1.12,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          'Gere um cenário para acompanhar a detecção automática. Use os dados da topologia carregada pela API.',
          style: const TextStyle(color: mutedInk, fontSize: 11),
        ),
        const SizedBox(height: 12),
        if (_topology != null)
          LayoutBuilder(
            builder: (context, constraints) {
              final tiles = [
                StatTile(
                  label: 'Clientes na topologia',
                  value: formatCount((_topology!['customers'] as num).toInt()),
                  icon: Icons.people_outline,
                ),
                StatTile(
                  label: 'Semente de execução',
                  value: '${_topology!['seed']}',
                  icon: Icons.tag,
                ),
                StatTile(
                  label: 'Falhas recentes',
                  value: '${_faults.length}',
                  hint: 'até 25 registros da API',
                  icon: Icons.bolt_outlined,
                ),
              ];
              final width = constraints.maxWidth;
              final tileWidth = width < 600 ? width : (width - 16) / 3;
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final tile in tiles)
                    SizedBox(width: tileWidth, child: tile),
                ],
              );
            },
          ),
        const SizedBox(height: 10),
        PanelCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SectionHeading(
                'Configurar falha',
                detail: 'Escolha causa, ponto da rede e duração.',
              ),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (context, constraints) {
                  final fieldWidth = constraints.maxWidth < 540
                      ? constraints.maxWidth
                      : (constraints.maxWidth - 24) / 3;
                  return Wrap(
                    spacing: 12,
                    runSpacing: 10,
                    crossAxisAlignment: WrapCrossAlignment.end,
                    children: [
                      SizedBox(
                        width: fieldWidth,
                        child: DropdownButtonFormField<String>(
                          initialValue: _cause,
                          decoration: const InputDecoration(
                            labelText: 'Tipo de falha',
                          ),
                          items: [
                            for (final entry in _causes.entries)
                              DropdownMenuItem(
                                value: entry.key,
                                child: Text(entry.value),
                              ),
                          ],
                          onChanged: (value) => setState(() {
                            _cause = value ?? _cause;
                            _type = null;
                            _nodeId = null;
                          }),
                        ),
                      ),
                      SizedBox(
                        width: fieldWidth,
                        child: DropdownButtonFormField<String>(
                          key: ValueKey('type-$_cause'),
                          initialValue: type,
                          decoration: const InputDecoration(labelText: 'Nível'),
                          items: [
                            for (final location in _validTypes)
                              DropdownMenuItem(
                                value: location,
                                child: Text(_typeLabels[location] ?? location),
                              ),
                          ],
                          onChanged: (value) => setState(() {
                            _type = value;
                            _nodeId = null;
                          }),
                        ),
                      ),
                      SizedBox(
                        width: fieldWidth,
                        child: DropdownButtonFormField<String>(
                          key: ValueKey('node-$_cause-$type'),
                          initialValue: nodeId,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'Local'),
                          items: [
                            for (final node in nodes)
                              DropdownMenuItem(
                                value: node['id'] as String,
                                child: Text(
                                  '${node['name']} · ${node['customers']} clientes',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: (value) => setState(() => _nodeId = value),
                        ),
                      ),
                      SizedBox(
                        width: fieldWidth,
                        child: DropdownButtonFormField<int>(
                          initialValue: _duration,
                          decoration: const InputDecoration(
                            labelText: 'Duração',
                          ),
                          items: const [
                            DropdownMenuItem(
                              value: 60,
                              child: Text('1 minuto'),
                            ),
                            DropdownMenuItem(
                              value: 120,
                              child: Text('2 minutos'),
                            ),
                            DropdownMenuItem(
                              value: 300,
                              child: Text('5 minutos'),
                            ),
                          ],
                          onChanged: (value) =>
                              setState(() => _duration = value ?? _duration),
                        ),
                      ),
                      FilledButton.icon(
                        onPressed:
                            _topology == null || nodes.isEmpty ? null : _inject,
                        icon: const Icon(Icons.bolt, size: 17),
                        label: const Text('Injetar falha'),
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
        if (_message != null)
          Container(
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xffeef5f5),
              borderRadius: BorderRadius.circular(5),
            ),
            child: Row(
              children: [
                const Icon(Icons.check_circle_outline, color: accent, size: 16),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    _message!,
                    style: const TextStyle(color: accent, fontSize: 11),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 15),
        SectionHeading(
          'Falhas simuladas',
          detail: 'Registro de cenários para avaliar o detector',
        ),
        const SizedBox(height: 3),
        const Text(
          'Esta informação é a verdade do simulador e não é enviada ao detector.',
          style: TextStyle(color: mutedInk, fontSize: 10),
        ),
        const SizedBox(height: 8),
        if (_faults.isEmpty)
          const PanelCard(
            padding: EdgeInsets.all(20),
            child: EmptyState(
              title: 'Nenhuma falha registrada',
              detail: 'Injete um cenário acima para começar.',
              icon: Icons.bolt_outlined,
            ),
          )
        else
          PanelCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (var i = 0; i < _faults.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  _FaultRow(
                    fault: _faults[i] as Map<String, dynamic>,
                    onEnd: _end,
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _FaultRow extends StatelessWidget {
  const _FaultRow({required this.fault, required this.onEnd});
  final Map<String, dynamic> fault;
  final ValueChanged<String> onEnd;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Wrap(
          spacing: 10,
          runSpacing: 7,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Icon(
              causeIcon(fault['cause'] as String?),
              color: causeColor(fault['cause'] as String?),
              size: 18,
            ),
            SizedBox(
              width: 260,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${fault['causeLabel']} · ${fault['nodeName']} · ${formatCount((fault['affectedCustomers'] as num).toInt())} clientes',
                    style: const TextStyle(
                      color: ink,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    '${fault['faultId']} · ${fault['origin'] == 'MANUAL' ? 'manual' : 'automática'} · início ${formatTime(fault['startedAt'] as String?)} · fim ${formatTime(fault['endedAt'] as String?)}',
                    style: const TextStyle(color: mutedInk, fontSize: 9),
                  ),
                ],
              ),
            ),
            if (fault['endedAt'] == null)
              OutlinedButton(
                onPressed: () => onEnd(fault['faultId'] as String),
                child: const Text('Normalizar'),
              )
            else
              const Pill('Encerrada', color: statusNormal),
          ],
        ),
      );
}
