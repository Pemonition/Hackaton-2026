import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import 'widgets.dart';

/// Live fault injection: the judges choose the failure type and place. Shows the simulator's ground truth.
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
  static const _typeLabels = {'CTO': 'CTO (caixa)', 'PON': 'Porta PON', 'OLT': 'OLT', 'AREA': 'Área/bairro'};

  Map<String, dynamic>? _topology;
  List<dynamic> _faults = [];
  String _cause = 'FIBER_CUT';
  String? _type;
  String? _nodeId;
  int _duration = 120;
  String? _message;
  String? _error;

  @override
  Future<void> refresh() async {
    try {
      final topology = _topology ?? await widget.api.get('/api/topology') as Map<String, dynamic>;
      final faults = await widget.api.get('/api/simulator/faults') as List<dynamic>;
      if (!mounted) return;
      setState(() {
        _topology = topology;
        _faults = faults;
        _error = null;
      });
    } on Exception catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  List<String> get _validTypes =>
      ((_topology?['validLocations'] as Map<String, dynamic>?)?[_cause] as List<dynamic>? ?? []).cast<String>();

  List<Map<String, dynamic>> get _nodes {
    final type = _type ?? (_validTypes.isEmpty ? null : _validTypes.first);
    if (type == null) return [];
    return ((_topology?['nodes'] as Map<String, dynamic>?)?[type] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
  }

  Future<void> _inject() async {
    final nodeId = _nodeId ?? (_nodes.isEmpty ? null : _nodes.first['id'] as String);
    if (nodeId == null) return;
    try {
      await widget.api.post('/api/simulator/faults', {'cause': _cause, 'nodeId': nodeId, 'durationSeconds': _duration});
      setState(() => _message = 'Falha enviada ao simulador: ${_causes[_cause]} em $nodeId. Acompanhe a aba Incidentes.');
      Future.delayed(const Duration(seconds: 1), refresh);
    } on Exception catch (error) {
      setState(() => _error = error.toString());
    }
  }

  Future<void> _end(String faultId) async {
    try {
      await widget.api.post('/api/simulator/faults/$faultId/end');
      setState(() => _message = 'Normalização enviada para $faultId.');
      Future.delayed(const Duration(seconds: 1), refresh);
    } on Exception catch (error) {
      setState(() => _error = error.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final type = _type ?? (_validTypes.isEmpty ? null : _validTypes.first);
    final nodes = _nodes;
    final nodeId = nodes.any((n) => n['id'] == _nodeId) ? _nodeId : (nodes.isEmpty ? null : nodes.first['id'] as String);
    return ListView(padding: const EdgeInsets.all(20), children: [
      Text('Simulador de rede', style: Theme.of(context).textTheme.headlineSmall),
      const SizedBox(height: 6),
      Text('Topologia sintética com ${_topology?['customers'] ?? '…'} clientes · semente ${_topology?['seed'] ?? '…'}. '
          'O simulador gera operação normal, quedas isoladas e falhas massivas automáticas; aqui a banca escolhe uma falha ao vivo.',
          style: const TextStyle(color: Colors.white60)),
      const SizedBox(height: 16),
      if (_error != null) ErrorBanner(_error!),
      Card(
        color: panelCard,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Wrap(spacing: 16, runSpacing: 16, crossAxisAlignment: WrapCrossAlignment.end, children: [
            SizedBox(
              width: 240,
              child: DropdownButtonFormField<String>(
                initialValue: _cause,
                decoration: const InputDecoration(labelText: 'Tipo de falha'),
                items: [for (final e in _causes.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
                onChanged: (value) => setState(() {
                  _cause = value ?? _cause;
                  _type = null;
                  _nodeId = null;
                }),
              ),
            ),
            SizedBox(
              width: 200,
              child: DropdownButtonFormField<String>(
                key: ValueKey('type-$_cause'),
                initialValue: type,
                decoration: const InputDecoration(labelText: 'Nível'),
                items: [for (final t in _validTypes) DropdownMenuItem(value: t, child: Text(_typeLabels[t] ?? t))],
                onChanged: (value) => setState(() {
                  _type = value;
                  _nodeId = null;
                }),
              ),
            ),
            SizedBox(
              width: 300,
              child: DropdownButtonFormField<String>(
                key: ValueKey('node-$_cause-$type'),
                initialValue: nodeId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Local'),
                items: [
                  for (final n in nodes)
                    DropdownMenuItem(value: n['id'] as String, child: Text('${n['name']} · ${n['customers']} clientes')),
                ],
                onChanged: (value) => setState(() => _nodeId = value),
              ),
            ),
            SizedBox(
              width: 160,
              child: DropdownButtonFormField<int>(
                initialValue: _duration,
                decoration: const InputDecoration(labelText: 'Duração'),
                items: const [
                  DropdownMenuItem(value: 60, child: Text('1 min')),
                  DropdownMenuItem(value: 120, child: Text('2 min')),
                  DropdownMenuItem(value: 300, child: Text('5 min')),
                ],
                onChanged: (value) => setState(() => _duration = value ?? _duration),
              ),
            ),
            FilledButton.icon(
              onPressed: _topology == null ? null : _inject,
              icon: const Icon(Icons.bolt),
              label: const Padding(padding: EdgeInsets.all(12), child: Text('Injetar falha')),
            ),
          ]),
        ),
      ),
      if (_message != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_message!, style: const TextStyle(color: accent))),
      const SizedBox(height: 20),
      Text('Falhas simuladas (verdade do simulador)', style: Theme.of(context).textTheme.titleMedium),
      const Text('Usado só para medir acertos; o detector não recebe esta informação.', style: TextStyle(color: Colors.white38)),
      const SizedBox(height: 8),
      for (final fault in _faults.cast<Map<String, dynamic>>())
        Card(
          color: panelCard,
          child: ListTile(
            leading: Icon(causeIcon(fault['cause'] as String?), color: causeColor(fault['cause'] as String?)),
            title: Text('${fault['causeLabel']} · ${fault['nodeName']} · ${fault['affectedCustomers']} clientes'),
            subtitle: Text('${fault['faultId']} · ${fault['origin'] == 'MANUAL' ? 'manual' : 'automática'} · '
                'início ${formatTime(fault['startedAt'] as String?)} · fim ${formatTime(fault['endedAt'] as String?)}'),
            trailing: fault['endedAt'] == null
                ? OutlinedButton(onPressed: () => _end(fault['faultId'] as String), child: const Text('Normalizar'))
                : const Pill('encerrada', color: Colors.greenAccent),
          ),
        ),
    ]);
  }
}
