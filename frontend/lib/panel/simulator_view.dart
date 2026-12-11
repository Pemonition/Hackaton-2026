import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import 'widgets.dart';

/// Live fault injection for a judge-selected scenario.
class SimulatorView extends StatefulWidget {
  const SimulatorView({required this.api, this.onOpenIncident, super.key});

  final ApiClient api;

  /// Opens an incident in the "Incidentes" tab (the detection card's "Ver incidente").
  final ValueChanged<String>? onOpenIncident;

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
  bool _sending = false;

  /// The injection being watched until the detector opens its incident.
  _Detection? _detection;
  Timer? _detectionClock;
  int _detectionRun = 0;

  @override
  void dispose() {
    _detectionClock?.cancel();
    _detectionRun++;
    super.dispose();
  }

  Future<Set<String>?> _incidentIdsOrNull() async {
    try {
      return await _incidentIds();
    } on Exception {
      return null;
    }
  }

  Future<Set<String>> _incidentIds() async => {
        for (final incident
            in await widget.api.get('/api/incidents?status=all&limit=40')
                as List<dynamic>)
          incident['id'] as String,
      };

  /// Polls the incidents until one that did not exist before the injection appears (same cause first,
  /// then same root node), so the card can say how long detection took as the audience watched it.
  Future<void> _watchDetection(int run, Set<String> before) async {
    final detection = _detection!;
    _detectionClock?.cancel();
    _detectionClock = Timer.periodic(const Duration(milliseconds: 100), (_) {
      if (mounted && run == _detectionRun) setState(() {});
    });
    try {
      while (mounted && run == _detectionRun) {
        final waited = DateTime.now().difference(detection.startedAt);
        if (waited > _Detection.giveUpAfter) {
          setState(() => _detection = detection.timedOut());
          return;
        }
        await Future<void>.delayed(const Duration(milliseconds: 500));
        if (!mounted || run != _detectionRun) return;
        final List<dynamic> incidents;
        try {
          incidents = await widget.api.get('/api/incidents?status=all&limit=40')
              as List<dynamic>;
        } on Exception {
          continue;
        }
        final fresh = incidents
            .cast<Map<String, dynamic>>()
            .where((incident) => !before.contains(incident['id']))
            .toList();
        if (fresh.isEmpty || !mounted || run != _detectionRun) continue;
        fresh.sort((a, b) => _match(b, detection) - _match(a, detection));
        setState(
          () => _detection = detection.found(
            fresh.first,
            DateTime.now().difference(detection.startedAt),
          ),
        );
        return;
      }
    } finally {
      if (run == _detectionRun) _detectionClock?.cancel();
    }
  }

  static int _match(Map<String, dynamic> incident, _Detection detection) =>
      (incident['cause'] == detection.cause ? 2 : 0) +
      (incident['rootNodeId'] == detection.nodeId ? 1 : 0);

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
    if (nodeId == null || _sending) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    final run = ++_detectionRun;
    _detectionClock?.cancel();
    try {
      // Snapshot first, so the card can tell the new incident apart; without it, inject anyway.
      final before = await _incidentIdsOrNull();
      final startedAt = DateTime.now();
      await widget.api.post('/api/simulator/faults', {
        'cause': _cause,
        'nodeId': nodeId,
        'durationSeconds': _duration,
      });
      if (!mounted) return;
      final node = _nodes.firstWhere(
        (candidate) => candidate['id'] == nodeId,
        orElse: () => {'name': nodeId},
      );
      setState(() {
        if (before == null) {
          _detection = null;
          _message =
              'Falha enviada ao simulador: ${_causes[_cause]} em $nodeId. Acompanhe a aba Incidentes.';
        } else {
          _message = null;
          _detection = _Detection(
            startedAt: startedAt,
            cause: _cause,
            causeLabel: _causes[_cause] ?? _cause,
            nodeId: nodeId,
            nodeName: '${node['name']}',
          );
        }
      });
      if (before != null) unawaited(_watchDetection(run, before));
      Future.delayed(const Duration(seconds: 1), refresh);
    } on Exception catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _sending = false);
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
      return const ViewSkeleton(rows: 3);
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
                        // Disabled while sending, so a double click cannot inject two faults.
                        onPressed: _topology == null || nodes.isEmpty || _sending
                            ? null
                            : _inject,
                        icon: _sending
                            ? const SizedBox(
                                width: 15,
                                height: 15,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.bolt, size: 17),
                        label: Text(_sending ? 'Enviando…' : 'Injetar falha'),
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
        AnimatedSwitcher(
          duration: motionOf(context, motionMedium),
          switchInCurve: motionCurve,
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: SizeTransition(
              sizeFactor: animation,
              alignment: Alignment.topCenter,
              child: child,
            ),
          ),
          child: _detection == null
              ? const SizedBox.shrink(key: ValueKey('no-detection'))
              : _DetectionCard(
                  key: ValueKey('detection-$_detectionRun'),
                  detection: _detection!,
                  onOpen: widget.onOpenIncident,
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


/// One fault injection being followed until the detector opens its incident.
class _Detection {
  const _Detection({
    required this.startedAt,
    required this.cause,
    required this.causeLabel,
    required this.nodeId,
    required this.nodeName,
    this.incident,
    this.took,
    this.gaveUp = false,
  });

  /// The panel's promise: a massive failure detected in under 10 s.
  static const target = Duration(seconds: 10);
  static const giveUpAfter = Duration(seconds: 25);

  final DateTime startedAt;
  final String cause;
  final String causeLabel;
  final String nodeId;
  final String nodeName;
  final Map<String, dynamic>? incident;
  final Duration? took;
  final bool gaveUp;

  _Detection found(Map<String, dynamic> incident, Duration took) => _Detection(
        startedAt: startedAt,
        cause: cause,
        causeLabel: causeLabel,
        nodeId: nodeId,
        nodeName: nodeName,
        incident: incident,
        took: took,
      );

  _Detection timedOut() => _Detection(
        startedAt: startedAt,
        cause: cause,
        causeLabel: causeLabel,
        nodeId: nodeId,
        nodeName: nodeName,
        gaveUp: true,
      );
}

String _seconds(Duration duration) =>
    '${(duration.inMilliseconds / 1000).toStringAsFixed(1).replaceAll('.', ',')} s';

/// "Detectando… 2,4 s de 10 s" with a filling bar, then "INC-… aberto em 4,2 s" and a shortcut to it.
class _DetectionCard extends StatelessWidget {
  const _DetectionCard({required this.detection, this.onOpen, super.key});

  final _Detection detection;
  final ValueChanged<String>? onOpen;

  @override
  Widget build(BuildContext context) {
    final incident = detection.incident;
    final elapsed =
        detection.took ?? DateTime.now().difference(detection.startedAt);
    final progress = (elapsed.inMilliseconds /
            _Detection.target.inMilliseconds)
        .clamp(0.0, 1.0);
    final overTarget = elapsed > _Detection.target;
    final Color color;
    final IconData icon;
    final String title;
    final String detail;
    if (incident != null) {
      color = overTarget ? statusAttention : statusNormal;
      icon = Icons.check_circle_outline;
      title = '${incident['code']} aberto em ${_seconds(elapsed)}';
      final affected = (incident['affectedCount'] as num?)?.toInt() ?? 0;
      final detected = incident['detectionSeconds'] as num?;
      detail = '${incident['causeLabel'] ?? detection.causeLabel} · '
          '${plural(affected, 'cliente', 'clientes')}'
          '${detected == null ? '' : ' · detecção ${formatSeconds(detected)} após o primeiro sinal'}';
    } else if (detection.gaveUp) {
      color = statusInvestigating;
      icon = Icons.info_outline;
      title = 'Nenhum incidente massivo em ${_Detection.giveUpAfter.inSeconds} s';
      detail = 'Se a falha atinge poucos clientes, ela pode ser tratada como '
          'queda isolada. Veja a aba Triagem.';
    } else {
      color = accent;
      icon = Icons.radar;
      title = 'Detectando falha…';
      detail = '${detection.causeLabel} em ${detection.nodeName}';
    }
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: panelCard,
        border: Border.all(color: color.withValues(alpha: 0.45)),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Semantics(
        liveRegion: true,
        label: '$title. $detail',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AnimatedSwitcher(
                  duration: motionOf(context, motionFast),
                  child: Icon(icon, key: ValueKey(icon), color: color, size: 20),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AnimatedSwitcher(
                        duration: motionOf(context, motionFast),
                        child: Text(
                          title,
                          key: ValueKey(incident == null && !detection.gaveUp),
                          style: const TextStyle(
                            color: ink,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        detail,
                        style: const TextStyle(color: mutedInk, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                if (incident != null && onOpen != null) ...[
                  const SizedBox(width: 10),
                  FilledButton.icon(
                    onPressed: () => onOpen!(incident['id'] as String),
                    icon: const Icon(Icons.arrow_forward, size: 16),
                    label: const Text('Ver incidente'),
                  ),
                ],
              ],
            ),
            if (!detection.gaveUp) ...[
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(end: progress),
                  duration: motionOf(
                    context,
                    const Duration(milliseconds: 100),
                  ),
                  builder: (context, value, _) => LinearProgressIndicator(
                    value: value,
                    minHeight: 4,
                    color: color,
                    backgroundColor: panelBorder,
                  ),
                ),
              ),
              const SizedBox(height: 5),
              Text(
                incident == null
                    ? '${_seconds(elapsed)} de ${_Detection.target.inSeconds} s'
                    : overTarget
                        ? 'Acima da meta de ${_Detection.target.inSeconds} s'
                        : 'Dentro da meta de ${_Detection.target.inSeconds} s',
                style: TextStyle(
                  color: incident == null ? mutedInk : color,
                  fontSize: 11,
                  fontWeight:
                      incident == null ? FontWeight.w400 : FontWeight.w600,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
