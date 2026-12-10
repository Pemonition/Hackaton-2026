import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import 'widgets.dart';

/// Operation overview and incident detail, backed by the existing API responses.
class IncidentsView extends StatefulWidget {
  const IncidentsView({
    required this.api,
    this.initialDetail = false,
    super.key,
  });

  final ApiClient api;
  final bool initialDetail;

  @override
  State<IncidentsView> createState() => _IncidentsViewState();
}

class _IncidentsViewState extends State<IncidentsView> with Polling {
  List<dynamic> _incidents = [];
  Map<String, dynamic>? _metrics;
  Map<String, dynamic>? _detail;
  String? _selectedId;
  String? _error;
  bool _loading = true;
  late bool _showDetail;

  @override
  void initState() {
    _showDetail = widget.initialDetail;
    super.initState();
  }

  @override
  Future<void> refresh() async {
    try {
      final responses = await Future.wait([
        widget.api.get('/api/incidents?status=all&limit=40'),
        widget.api.get('/api/metrics'),
      ]);
      final incidents = responses[0] as List<dynamic>;
      final metrics = responses[1] as Map<String, dynamic>;
      final currentExists = incidents.any(
        (incident) => incident['id'] == _selectedId,
      );
      final selected = currentExists
          ? _selectedId
          : (incidents.isEmpty
              ? null
              : (incidents.firstWhere(
                  (incident) => incident['status'] == 'ACTIVE',
                  orElse: () => incidents.first,
                )['id'] as String));
      final detail = selected == null
          ? null
          : await widget.api.get('/api/incidents/$selected')
              as Map<String, dynamic>;
      if (!mounted) return;
      setState(() {
        _incidents = incidents;
        _metrics = metrics;
        _selectedId = selected;
        _detail = detail;
        _loading = false;
        _error = null;
      });
    } on Exception catch (error) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = error.toString();
        });
      }
    }
  }

  void _select(String id) {
    setState(() {
      _selectedId = id;
      _showDetail = true;
      _loading = true;
    });
    unawaited(refresh());
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _incidents.isEmpty && _error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _incidents.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            ErrorBanner(_error!, onRetry: refresh),
            const Text(
              'Não foi possível carregar os dados do painel.',
              style: TextStyle(color: mutedInk),
            ),
          ],
        ),
      );
    }
    return _showDetail && _detail != null
        ? _buildDetail(context)
        : _buildOverview(context);
  }

  Widget _buildOverview(BuildContext context) {
    final active = _incidents.where((i) => i['status'] == 'ACTIVE').toList();
    final impacted = active.fold<int>(
      0,
      (sum, i) => sum + ((i['affectedCount'] as num?)?.toInt() ?? 0),
    );
    final size = MediaQuery.sizeOf(context).width;
    final compact = size < 650;
    return ListView(
      padding: EdgeInsets.all(compact ? 14 : 22),
      children: [
        if (_error != null) ErrorBanner(_error!, onRetry: refresh),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'MONITORAMENTO DE REDE',
                    style: TextStyle(
                      color: accent,
                      fontSize: 9,
                      letterSpacing: 1.1,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Painel de Operação',
                    style: TextStyle(
                      color: ink,
                      fontSize: 23,
                      height: 1.12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Rede de fibra no Vale do Itajaí, Santa Catarina.',
                    style: TextStyle(color: mutedInk, fontSize: 11),
                  ),
                ],
              ),
            ),
            if (!compact)
              const Padding(
                padding: EdgeInsets.only(top: 5),
                child: Pill('Dados simulados'),
              ),
            if (!compact)
              IconButton(
                tooltip: 'Atualizar dados',
                onPressed: refresh,
                icon: const Icon(Icons.refresh, size: 19),
              ),
          ],
        ),
        const SizedBox(height: 14),
        LayoutBuilder(
          builder: (context, constraints) {
            final gap = 8.0;
            final tileWidth = (constraints.maxWidth - (gap * 2)) / 3;
            final tiles = [
              StatTile(
                label: 'Incidentes ativos',
                value: '${active.length}',
                hint:
                    '${_incidents.where((i) => i['status'] == 'RESOLVED').length} normalizados',
                icon: Icons.warning_amber_outlined,
                color: active.isEmpty ? statusNormal : statusCritical,
              ),
              StatTile(
                label: 'Clientes impactados',
                value: formatCount(impacted),
                hint: 'em ${active.length} ocorrências',
                icon: Icons.people_outline,
              ),
              StatTile(
                label: 'Tempo médio de detecção',
                value: formatSeconds(_metrics?['avgDetectionSeconds'] as num?),
                hint: 'janela das últimas 24 h',
                icon: Icons.schedule_outlined,
              ),
            ];
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final tile in tiles)
                  SizedBox(
                    width: compact ? constraints.maxWidth : tileWidth,
                    child: tile,
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final narrow = constraints.maxWidth < 920;
            final table = _IncidentTable(
              incidents: _incidents,
              onSelect: _select,
              compact: constraints.maxWidth < 650,
            );
            final activity = _RecentActivity(detail: _detail);
            return narrow
                ? Column(
                    children: [table, const SizedBox(height: 10), activity],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 7, child: table),
                      const SizedBox(width: 10),
                      Expanded(flex: 3, child: activity),
                    ],
                  );
          },
        ),
        const SizedBox(height: 10),
        _NetworkMap(api: widget.api, incidents: active, onSelect: _select),
      ],
    );
  }

  Widget _buildDetail(BuildContext context) {
    final detail = _detail!;
    final incident = detail['incident'] as Map<String, dynamic>;
    final timeline = detail['timeline'] as List<dynamic>;
    final customers = detail['customers'] as List<dynamic>;
    final cause = incident['cause'] as String?;
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 720;
    return ListView(
      padding: EdgeInsets.all(compact ? 14 : 22),
      children: [
        if (_error != null) ErrorBanner(_error!, onRetry: refresh),
        TextButton.icon(
          onPressed: () => setState(() => _showDetail = false),
          icon: const Icon(Icons.arrow_back, size: 16),
          label: const Text('LISTA DE INCIDENTES'),
          style: TextButton.styleFrom(
            alignment: Alignment.centerLeft,
            padding: EdgeInsets.zero,
            foregroundColor: accent,
            textStyle: const TextStyle(
              fontSize: 10,
              letterSpacing: 0.8,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(height: 3),
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          '${incident['code']}',
                          style: const TextStyle(
                            color: ink,
                            fontSize: 24,
                            fontWeight: FontWeight.w700,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      const SizedBox(width: 9),
                      Pill(
                        statusLabel(incident['status'] as String?),
                        color: incidentStatusColor(
                          incident['status'] as String?,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Detalhe do incidente · ${incident['areaNames']}',
                    style: const TextStyle(color: mutedInk, fontSize: 11),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        PanelCard(
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SectionHeading(
                'Resumo do incidente',
                trailing: Pill(
                  statusLabel(incident['status'] as String?),
                  color: incidentStatusColor(incident['status'] as String?),
                ),
              ),
              const Divider(height: 15),
              LayoutBuilder(
                builder: (context, constraints) {
                  final metrics = [
                    _Fact(
                      'CAUSA PROVÁVEL',
                      '${incident['causeLabel']}',
                      color: causeColor(cause),
                    ),
                    _Fact('REGIÃO', '${incident['areaNames']}'),
                    _Fact(
                      'CLIENTES IMPACTADOS',
                      formatCount((incident['affectedCount'] as num).toInt()),
                    ),
                    _Fact(
                      'DETECÇÃO',
                      '${formatSeconds(incident['detectionSeconds'] as num?)} após o primeiro sinal',
                    ),
                  ];
                  final count = constraints.maxWidth < 560 ? 2 : 4;
                  final itemWidth =
                      (constraints.maxWidth - 20 * (count - 1)) / count;
                  return Wrap(
                    spacing: 20,
                    runSpacing: 14,
                    children: [
                      for (final fact in metrics)
                        SizedBox(width: itemWidth, child: fact),
                    ],
                  );
                },
              ),
              const SizedBox(height: 10),
              Text(
                'Nó raiz: ${incident['rootNodeName']} (${incident['rootNodeId']}) · ${incident['rootNodeType']}',
                style: const TextStyle(color: mutedInk, fontSize: 11),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, constraints) {
            final narrow = constraints.maxWidth < 950;
            final timelinePanel = _TimelinePanel(
              timeline: timeline,
              customerMessage: detail['customerMessage'] as String?,
            );
            final customersPanel = _AffectedPanel(
              incident: incident,
              customers: customers,
            );
            return narrow
                ? Column(
                    children: [
                      timelinePanel,
                      const SizedBox(height: 10),
                      customersPanel,
                    ],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 7, child: timelinePanel),
                      const SizedBox(width: 10),
                      Expanded(flex: 4, child: customersPanel),
                    ],
                  );
          },
        ),
      ],
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact(this.label, this.value, {this.color});

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: mutedInk,
              fontSize: 9,
              letterSpacing: 0.7,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            value,
            style: TextStyle(
              color: color ?? ink,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      );
}

class _IncidentTable extends StatelessWidget {
  const _IncidentTable({
    required this.incidents,
    required this.onSelect,
    required this.compact,
  });

  final List<dynamic> incidents;
  final ValueChanged<String> onSelect;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final visible = incidents.take(5).toList();
    return PanelCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(13, 11, 13, 10),
            child: SectionHeading(
              'Incidentes ativos',
              detail:
                  '${incidents.where((i) => i['status'] == 'ACTIVE').length} ocorrências abertas',
              trailing: const Text(
                'Por severidade',
                style: TextStyle(color: mutedInk, fontSize: 10),
              ),
            ),
          ),
          if (visible.isEmpty)
            const SizedBox(
              height: 136,
              child: EmptyState(
                title: 'Rede operando normalmente',
                detail: 'Nenhuma falha massiva ativa no momento.',
              ),
            )
          else ...[
            if (!compact)
              Container(
                color: const Color(0xfff7f9fa),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7,
                ),
                child: const Row(
                  children: [
                    Expanded(flex: 15, child: _TableLabel('INCIDENTE')),
                    Expanded(flex: 13, child: _TableLabel('SEVERIDADE')),
                    Expanded(flex: 19, child: _TableLabel('CAUSA PROVÁVEL')),
                    Expanded(flex: 20, child: _TableLabel('REGIÃO / NÓ')),
                    Expanded(
                      flex: 9,
                      child: _TableLabel('CLIENTES', align: TextAlign.right),
                    ),
                    Expanded(
                      flex: 9,
                      child: _TableLabel('DURAÇÃO', align: TextAlign.right),
                    ),
                    Expanded(
                      flex: 10,
                      child: _TableLabel('DETECÇÃO', align: TextAlign.right),
                    ),
                  ],
                ),
              ),
            for (final incident in visible)
              _IncidentRow(
                incident: incident as Map<String, dynamic>,
                compact: compact,
                onTap: () => onSelect(incident['id'] as String),
              ),
            if (incidents.length > visible.length)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 9),
                child: Text(
                  '${incidents.length - visible.length} ocorrências recentes também disponíveis na lista.',
                  style: const TextStyle(color: mutedInk, fontSize: 10),
                ),
              ),
          ],
          const Divider(height: 1),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            child: Text(
              'Horários em BRT · duração desde a detecção',
              style: TextStyle(color: mutedInk, fontSize: 9),
            ),
          ),
        ],
      ),
    );
  }
}

class _TableLabel extends StatelessWidget {
  const _TableLabel(this.text, {this.align = TextAlign.left});
  final String text;
  final TextAlign align;
  @override
  Widget build(BuildContext context) => Text(
        text,
        textAlign: align,
        style: const TextStyle(
          color: mutedInk,
          fontSize: 8,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.3,
        ),
      );
}

class _IncidentRow extends StatelessWidget {
  const _IncidentRow({
    required this.incident,
    required this.compact,
    required this.onTap,
  });
  final Map<String, dynamic> incident;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final status = incident['status'] as String?;
    final statusColor = incidentStatusColor(status);
    final affected = (incident['affectedCount'] as num?)?.toInt() ?? 0;
    final openedAt = DateTime.parse(incident['openedAt'] as String).toLocal();
    final duration = status == 'ACTIVE'
        ? DateTime.now().difference(openedAt).inMinutes
        : DateTime.parse(
            incident['resolvedAt'] as String? ?? incident['openedAt'] as String,
          ).toLocal().difference(openedAt).inMinutes;
    if (compact) {
      return InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${incident['code']}',
                      style: const TextStyle(
                        color: accent,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  Pill(statusLabel(status), color: statusColor),
                  const SizedBox(width: 5),
                  const Icon(Icons.chevron_right, size: 17, color: mutedInk),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '${incident['causeLabel']} · ${incident['rootNodeName']}',
                style: const TextStyle(
                  color: ink,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                '${incident['areaNames']} · $affected clientes · ${duration < 1 ? '<1' : duration} min',
                style: const TextStyle(color: mutedInk, fontSize: 10),
              ),
            ],
          ),
        ),
      );
    }
    return InkWell(
      onTap: onTap,
      child: Container(
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: panelBorder)),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            Expanded(
              flex: 15,
              child: Text(
                '${incident['code']}',
                style: const TextStyle(
                  color: accent,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ),
            Expanded(
              flex: 13,
              child: Align(
                alignment: Alignment.centerLeft,
                child: Pill(statusLabel(status), color: statusColor),
              ),
            ),
            Expanded(
              flex: 19,
              child: Text(
                '${incident['causeLabel']}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: ink, fontSize: 10),
              ),
            ),
            Expanded(
              flex: 20,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${incident['areaNames']}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: ink, fontSize: 10),
                  ),
                  Text(
                    '${incident['rootNodeName']}',
                    style: const TextStyle(color: mutedInk, fontSize: 9),
                  ),
                ],
              ),
            ),
            Expanded(
              flex: 9,
              child: Text(
                formatCount(affected),
                textAlign: TextAlign.right,
                style: const TextStyle(
                  color: ink,
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ),
            Expanded(
              flex: 9,
              child: Text(
                '${duration < 1 ? '<1' : duration} min',
                textAlign: TextAlign.right,
                style: const TextStyle(
                  color: ink,
                  fontSize: 10,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ),
            Expanded(
              flex: 10,
              child: Text(
                formatTime(incident['firstEventAt'] as String?),
                textAlign: TextAlign.right,
                style: const TextStyle(
                  color: ink,
                  fontSize: 10,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RecentActivity extends StatelessWidget {
  const _RecentActivity({required this.detail});
  final Map<String, dynamic>? detail;

  @override
  Widget build(BuildContext context) {
    final timeline =
        (detail?['timeline'] as List<dynamic>? ?? []).reversed.take(5).toList();
    return PanelCard(
      padding: const EdgeInsets.all(13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeading(
            'Atividade recente',
            detail: 'Eventos do incidente mais recente · BRT',
          ),
          const SizedBox(height: 11),
          if (timeline.isEmpty)
            const SizedBox(
              height: 96,
              child: EmptyState(
                title: 'Aguardando eventos',
                detail: 'As atualizações da rede aparecerão aqui.',
                icon: Icons.schedule_outlined,
              ),
            )
          else
            for (final raw in timeline)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Icon(
                        Icons.circle,
                        size: 7,
                        color:
                            raw['type'] == 'DETECTED' ? statusCritical : accent,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Text(
                                  '${raw['message']}',
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: ink,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                formatTime(raw['at'] as String?),
                                style: const TextStyle(
                                  color: mutedInk,
                                  fontSize: 9,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ],
                          ),
                          Text(
                            '${detail?['incident']?['code'] ?? ''}',
                            style: const TextStyle(
                              color: mutedInk,
                              fontSize: 9,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}

class _NetworkMap extends StatefulWidget {
  const _NetworkMap({
    required this.api,
    required this.incidents,
    required this.onSelect,
  });

  final ApiClient api;
  final List<dynamic> incidents;
  final ValueChanged<String> onSelect;

  @override
  State<_NetworkMap> createState() => _NetworkMapState();
}

/// Schematic grid of the fictitious areas from `GET /api/topology`. Each area
/// is coloured by the share of its customers that sit under the root node of an
/// active incident. There is no real geography: tiles are only ordered by id.
class _NetworkMapState extends State<_NetworkMap> {
  Map<String, dynamic>? _topology;
  bool _fetching = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadTopology());
  }

  @override
  void didUpdateWidget(covariant _NetworkMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_topology == null) unawaited(_loadTopology());
  }

  Future<void> _loadTopology() async {
    if (_fetching) return;
    _fetching = true;
    try {
      final topology =
          await widget.api.get('/api/topology') as Map<String, dynamic>;
      if (mounted) setState(() => _topology = topology);
    } catch (_) {
      // Keep the incident list below as a fallback; retry on the next poll.
    } finally {
      _fetching = false;
    }
  }

  List<Map<String, dynamic>> _nodes(String type) =>
      ((_topology?['nodes'] as Map<String, dynamic>?)?[type]
                  as List<dynamic>? ??
              [])
          .cast<Map<String, dynamic>>();

  /// CTO ids under an incident root node (the CTO is the smallest unit that
  /// has an area).
  Set<String> _ctosUnder(
    String? rootId,
    String? rootType,
    List<Map<String, dynamic>> ctos,
    Map<String, String?> ponParent,
  ) {
    if (rootId == null) return {};
    return {
      for (final cto in ctos)
        if (switch (rootType) {
          'CTO' => cto['id'] == rootId,
          'PON' => cto['parentId'] == rootId,
          'OLT' => ponParent[cto['parentId']] == rootId,
          'AREA' => cto['areaId'] == rootId,
          _ => false,
        })
          cto['id'] as String,
    };
  }

  @override
  Widget build(BuildContext context) {
    final incidents = widget.incidents;
    final areas = _nodes('AREA');
    final ctos = _nodes('CTO');
    final ponParent = {
      for (final pon in _nodes('PON'))
        pon['id'] as String: pon['parentId'] as String?,
    };
    final ctoById = {for (final cto in ctos) cto['id'] as String: cto};
    final affectedCtos = <String>{};
    final incidentsByArea = <String, List<Map<String, dynamic>>>{};
    for (final raw in incidents) {
      final incident = raw as Map<String, dynamic>;
      final under = _ctosUnder(
        incident['rootNodeId'] as String?,
        incident['rootNodeType'] as String?,
        ctos,
        ponParent,
      );
      affectedCtos.addAll(under);
      final areaIds = {
        for (final id in under) ctoById[id]?['areaId'] as String?
      };
      for (final areaId in areaIds.whereType<String>()) {
        incidentsByArea.putIfAbsent(areaId, () => []).add(incident);
      }
    }
    final affectedByArea = <String, int>{};
    for (final id in affectedCtos) {
      final cto = ctoById[id]!;
      final areaId = cto['areaId'] as String?;
      if (areaId == null) continue;
      affectedByArea[areaId] = (affectedByArea[areaId] ?? 0) +
          ((cto['customers'] as num?)?.toInt() ?? 0);
    }

    return PanelCard(
      padding: const EdgeInsets.all(13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeading(
            'Mapa esquemático da rede',
            detail: 'Áreas fictícias · topologia sintética',
            trailing: Wrap(
              spacing: 10,
              children: [
                _Legend('Normal', statusNormal),
                _Legend('Atenção (parte da área)', statusAttention),
                _Legend('Crítico (área inteira)', statusCritical),
              ],
            ),
          ),
          const SizedBox(height: 10),
          if (areas.isNotEmpty)
            LayoutBuilder(
              builder: (context, constraints) {
                const gap = 8.0;
                final columns = constraints.maxWidth < 480
                    ? 2
                    : (constraints.maxWidth < 760 ? 3 : 4);
                final width =
                    ((constraints.maxWidth - gap * (columns - 1)) / columns)
                        .floorToDouble();
                return Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  children: [
                    for (final area in areas)
                      SizedBox(
                        width: width,
                        child: _AreaTile(
                          area: area,
                          affected: affectedByArea[area['id']] ?? 0,
                          incidents: incidentsByArea[area['id']] ??
                              const <Map<String, dynamic>>[],
                          onSelect: widget.onSelect,
                        ),
                      ),
                  ],
                );
              },
            ),
          if (areas.isNotEmpty && incidents.isNotEmpty)
            const SizedBox(height: 10),
          if (incidents.isEmpty && areas.isEmpty)
            const SizedBox(
              height: 54,
              child: EmptyState(
                title: 'Sem segmentos afetados',
                detail: 'Todos os nós monitorados estão operando normalmente.',
              ),
            )
          else if (incidents.isNotEmpty)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final item in incidents.take(5))
                  InkWell(
                    onTap: () => widget.onSelect(item['id'] as String),
                    borderRadius: BorderRadius.circular(5),
                    child: Container(
                      constraints: const BoxConstraints(
                        minWidth: 180,
                        maxWidth: 320,
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xfff7f9fa),
                        border: Border.all(color: panelBorder),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            causeIcon(item['cause'] as String?),
                            color:
                                incidentStatusColor(item['status'] as String?),
                            size: 16,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${item['rootNodeName']}  →  ${item['areaNames']}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: ink,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  '${item['code']} · ${formatCount((item['affectedCount'] as num).toInt())} clientes',
                                  style: const TextStyle(
                                    color: mutedInk,
                                    fontSize: 9,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Icon(
                            Icons.chevron_right,
                            color: mutedInk,
                            size: 16,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _AreaTile extends StatelessWidget {
  const _AreaTile({
    required this.area,
    required this.affected,
    required this.incidents,
    required this.onSelect,
  });

  final Map<String, dynamic> area;
  final int affected;
  final List<Map<String, dynamic>> incidents;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final total = (area['customers'] as num?)?.toInt() ?? 0;
    final color = affected == 0
        ? statusNormal
        : (affected >= total ? statusCritical : statusAttention);
    final codes = incidents.map((incident) => '${incident['code']}').join(', ');
    final detail = affected == 0
        ? '${formatCount(total)} clientes'
        : '${formatCount(affected)} de ${formatCount(total)} clientes';
    final tile = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: affected == 0 ? 0.06 : 0.12),
        border: Border.all(color: color.withValues(alpha: 0.45)),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Row(
        children: [
          Icon(
            affected == 0 ? Icons.check_circle_outline : Icons.warning_amber,
            color: color,
            size: 16,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${area['name']}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: ink,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  '${area['id']} · $detail',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: affected == 0 ? mutedInk : color,
                    fontSize: 9,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    if (incidents.isEmpty) return tile;
    return Tooltip(
      message: 'Incidentes: $codes',
      child: InkWell(
        onTap: () => onSelect(incidents.first['id'] as String),
        borderRadius: BorderRadius.circular(5),
        child: tile,
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend(this.label, this.color);
  final String label;
  final Color color;
  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.circle, color: color, size: 6),
          const SizedBox(width: 4),
          Text(label, style: const TextStyle(color: mutedInk, fontSize: 9)),
        ],
      );
}

class _TimelinePanel extends StatelessWidget {
  const _TimelinePanel({required this.timeline, required this.customerMessage});
  final List<dynamic> timeline;
  final String? customerMessage;

  @override
  Widget build(BuildContext context) => PanelCard(
        padding: const EdgeInsets.all(13),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionHeading('Linha do tempo', detail: 'Horários locais · BRT'),
            const Divider(height: 15),
            if (timeline.isEmpty)
              const SizedBox(
                height: 100,
                child: EmptyState(title: 'Sem eventos registrados'),
              )
            else
              for (var i = timeline.length - 1; i >= 0; i--)
                _TimelineItem(
                  entry: timeline[i] as Map<String, dynamic>,
                  last: i == 0,
                ),
            if (customerMessage != null) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xfff7f9fa),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.mail_outline, color: accent, size: 15),
                        SizedBox(width: 6),
                        Text(
                          'Aviso enviado aos clientes',
                          style: TextStyle(
                            color: ink,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    SelectableText(
                      customerMessage!,
                      style: const TextStyle(
                        color: mutedInk,
                        fontSize: 11,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      );
}

class _TimelineItem extends StatelessWidget {
  const _TimelineItem({required this.entry, required this.last});
  final Map<String, dynamic> entry;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final type = entry['type'] as String?;
    final color = type == 'DETECTED' || type == 'FIRST_SIGNAL'
        ? statusCritical
        : type == 'RESTORED'
            ? statusNormal
            : accent;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 56,
            child: Text(
              formatTime(entry['at'] as String?),
              style: const TextStyle(
                color: mutedInk,
                fontSize: 10,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
          SizedBox(
            width: 16,
            child: Column(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  margin: const EdgeInsets.only(top: 3),
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
                if (!last)
                  Expanded(child: Container(width: 1, color: panelBorder)),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Text(
                '${entry['message']}',
                style: const TextStyle(color: ink, fontSize: 11, height: 1.4),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AffectedPanel extends StatelessWidget {
  const _AffectedPanel({required this.incident, required this.customers});
  final Map<String, dynamic> incident;
  final List<dynamic> customers;

  @override
  Widget build(BuildContext context) {
    final affected = (incident['affectedCount'] as num?)?.toInt() ?? 0;
    final restored = (incident['restoredCount'] as num?)?.toInt() ?? 0;
    return Column(
      children: [
        PanelCard(
          padding: const EdgeInsets.all(13),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SectionHeading(
                'Impacto nos clientes',
                detail:
                    '${customers.length} registros de amostra · até 60 por consulta',
              ),
              const SizedBox(height: 11),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${formatCount(affected)} afetados',
                      style: const TextStyle(
                        color: ink,
                        fontWeight: FontWeight.w700,
                        fontSize: 18,
                      ),
                    ),
                  ),
                  Text(
                    '$restored normalizados',
                    style: const TextStyle(color: statusNormal, fontSize: 10),
                  ),
                ],
              ),
              const SizedBox(height: 7),
              LinearProgressIndicator(
                value: affected == 0 ? 0 : restored / affected,
                minHeight: 5,
                color: statusNormal,
                backgroundColor: pageBackground,
                borderRadius: BorderRadius.circular(4),
              ),
              if (customers.isEmpty) ...[
                const SizedBox(height: 12),
                const EmptyState(
                  title: 'Aguardando vínculo de clientes',
                  icon: Icons.people_outline,
                ),
              ] else ...[
                const SizedBox(height: 10),
                for (final customer in customers.take(8))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${customer['customerId']}',
                            style: const TextStyle(
                              color: ink,
                              fontSize: 10,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                        Text(
                          customer['restoredAt'] == null
                              ? 'Sem sinal'
                              : 'Normalizado',
                          style: TextStyle(
                            color: customer['restoredAt'] == null
                                ? statusCritical
                                : statusNormal,
                            fontSize: 9,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),
        PanelCard(
          padding: const EdgeInsets.all(13),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SectionHeading(
                'Nó monitorado',
                detail:
                    '${incident['rootNodeType']} · ${incident['rootNodeId']}',
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  const Icon(Icons.hub_outlined, color: accent, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${incident['rootNodeName']}',
                      style: const TextStyle(
                        color: ink,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const Pill('Sem sinal', color: statusCritical),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
