import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import 'widgets.dart';

/// Operation overview and incident detail, backed by the existing API responses.
class IncidentsView extends StatefulWidget {
  const IncidentsView({
    required this.api,
    this.initialDetail = false,
    this.focusIncident,
    super.key,
  });

  final ApiClient api;
  final bool initialDetail;

  /// When it changes to an id, this view opens that incident (the simulator's "Ver incidente").
  final ValueListenable<String?>? focusIncident;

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

  /// Ids seen in the previous poll, and when each new one first appeared; drives the entry highlight.
  Set<String>? _knownIds;
  final Map<String, DateTime> _arrivedAt = {};

  /// Timeline events already shown for the selected incident, to highlight only the new ones.
  String? _eventsIncidentId;
  Set<String> _knownEvents = {};
  Set<String> _freshEvents = {};

  @override
  void initState() {
    _showDetail = widget.initialDetail;
    super.initState();
    widget.focusIncident?.addListener(_onFocusRequest);
  }

  @override
  void dispose() {
    widget.focusIncident?.removeListener(_onFocusRequest);
    super.dispose();
  }

  void _onFocusRequest() {
    final id = widget.focusIncident?.value;
    if (id != null) _select(id);
  }

  static String _eventKey(dynamic event) => '${event['at']}|${event['message']}';

  void _trackArrivals(List<dynamic> incidents, Map<String, dynamic>? detail) {
    final now = DateTime.now();
    final ids = {for (final incident in incidents) incident['id'] as String};
    final known = _knownIds;
    if (known != null) {
      for (final id in ids.difference(known)) {
        _arrivedAt[id] = now;
      }
    }
    _knownIds = ids;
    _arrivedAt.removeWhere(
      (id, at) => !ids.contains(id) || now.difference(at).inMinutes > 5,
    );

    final incidentId = detail?['incident']?['id'] as String?;
    final events = {
      for (final event in detail?['timeline'] as List<dynamic>? ?? [])
        _eventKey(event),
    };
    _freshEvents = incidentId != null && incidentId == _eventsIncidentId
        ? events.difference(_knownEvents)
        : {};
    _eventsIncidentId = incidentId;
    _knownEvents = events;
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
        _trackArrivals(incidents, detail);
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
      return const ViewSkeleton();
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
    final showDetail = _showDetail && _detail != null;
    // Fade-through between the list and an incident, keyed so polling inside
    // one of them does not replay the transition.
    return AnimatedSwitcher(
      duration: motionOf(context, motionMedium),
      switchInCurve: motionCurve,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.985, end: 1).animate(animation),
          child: child,
        ),
      ),
      child: KeyedSubtree(
        key: ValueKey(showDetail ? 'detail-$_selectedId' : 'overview'),
        child: showDetail ? _buildDetail(context) : _buildOverview(context),
      ),
    );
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
        if (_error != null) ErrorBanner(_error!, onRetry: refresh, quiet: true),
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
                count: active.length,
                hint: plural(
                  _incidents.where((i) => i['status'] == 'RESOLVED').length,
                  'normalizado',
                  'normalizados',
                ),
                icon: Icons.warning_amber_outlined,
                color: active.isEmpty ? statusNormal : statusCritical,
              ),
              StatTile(
                label: 'Clientes impactados',
                value: formatCount(impacted),
                count: impacted,
                hint: 'em ${plural(active.length, 'ocorrência', 'ocorrências')}',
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
              incidents: active,
              arrivedAt: _arrivedAt,
              onSelect: _select,
              compact: constraints.maxWidth < 650,
            );
            final activity = _RecentActivity(
              detail: _detail,
              freshEvents: _freshEvents,
            );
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
        _NetworkMap(incidents: active),
      ],
    );
  }

  Widget _buildDetail(BuildContext context) {
    final detail = _detail!;
    final incident = detail['incident'] as Map<String, dynamic>;
    final timeline = detail['timeline'] as List<dynamic>;
    final customers = detail['customers'] as List<dynamic>;
    final cause = incident['cause'] as String?;
    final restoration = incident['status'] == 'ACTIVE'
        ? detail['restoration'] as Map<String, dynamic>?
        : null;
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 720;
    return ListView(
      padding: EdgeInsets.all(compact ? 14 : 22),
      children: [
        if (_error != null) ErrorBanner(_error!, onRetry: refresh, quiet: true),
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
              _FieldOrderLine(detail['fieldOrder'] as Map<String, dynamic>?),
              const SizedBox(height: 10),
              Text(
                'Nó raiz: ${incident['rootNodeName']} (${incident['rootNodeId']}) · ${incident['rootNodeType']}',
                style: const TextStyle(color: mutedInk, fontSize: 11),
              ),
              if (restoration != null) ...[
                const SizedBox(height: 10),
                RestorationEstimate(restoration),
              ],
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

/// Single suggested field order of the incident: crew → place, with the reason.
class _FieldOrderLine extends StatelessWidget {
  const _FieldOrderLine(this.order);

  final Map<String, dynamic>? order;

  @override
  Widget build(BuildContext context) {
    final order = this.order;
    if (order == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.engineering_outlined, color: accent, size: 16),
          const SizedBox(width: 7),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  const TextSpan(
                    text: 'ORDEM DE CAMPO SUGERIDA  ',
                    style: TextStyle(
                      color: accent,
                      fontSize: 9,
                      letterSpacing: 0.6,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  TextSpan(
                    text: '${order['team']} → ${order['location']}',
                    style: const TextStyle(
                      color: ink,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  TextSpan(
                    text: '\n${order['reason']}',
                    style: const TextStyle(color: mutedInk, fontSize: 10),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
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
    required this.arrivedAt,
    required this.onSelect,
    required this.compact,
  });

  final List<dynamic> incidents;
  final Map<String, DateTime> arrivedAt;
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
              detail: plural(
                incidents.where((i) => i['status'] == 'ACTIVE').length,
                'ocorrência aberta',
                'ocorrências abertas',
              ),
              trailing: const Text(
                'Por severidade',
                style: TextStyle(color: mutedInk, fontSize: 11),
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
                  vertical: 8,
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
              _arrivingRow(incident as Map<String, dynamic>),
            if (incidents.length > visible.length)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 9),
                child: Text(
                  '${plural(incidents.length - visible.length, 'ocorrência recente também disponível', 'ocorrências recentes também disponíveis')} na lista.',
                  style: const TextStyle(color: mutedInk, fontSize: 11),
                ),
              ),
          ],
          const Divider(height: 1),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            child: Text(
              'Horários em BRT · duração desde a detecção',
              style: TextStyle(color: mutedInk, fontSize: 10),
            ),
          ),
        ],
      ),
    );
  }

  /// A row keyed by incident id, so polling keeps its state; a row for an incident that appeared
  /// after the view loaded slides in with a short tint, and its "Crítico" dot pulses for 10 s.
  Widget _arrivingRow(Map<String, dynamic> incident) {
    final id = incident['id'] as String;
    final arrived = arrivedAt[id];
    final fresh =
        arrived != null && DateTime.now().difference(arrived).inSeconds < 10;
    return FreshEntry(
      key: ValueKey(id),
      fresh: fresh,
      child: _IncidentRow(
        incident: incident,
        compact: compact,
        pulseUntil: arrived?.add(const Duration(seconds: 10)),
        onTap: () => onSelect(id),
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
          fontSize: 10,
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
    this.pulseUntil,
  });
  final Map<String, dynamic> incident;
  final bool compact;
  final VoidCallback onTap;
  final DateTime? pulseUntil;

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
        hoverColor: accent.withValues(alpha: 0.05),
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
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  PulsingPill(
                  statusLabel(status),
                  color: statusColor,
                  until: status == 'ACTIVE' ? pulseUntil : null,
                ),
                  const SizedBox(width: 5),
                  const Icon(Icons.chevron_right, size: 17, color: mutedInk),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '${incident['causeLabel']} · ${incident['rootNodeName']}',
                style: const TextStyle(
                  color: ink,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                '${incident['areaNames']} · $affected clientes · ${duration < 1 ? '<1' : duration} min',
                style: const TextStyle(color: mutedInk, fontSize: 12),
              ),
            ],
          ),
        ),
      );
    }
    return InkWell(
      onTap: onTap,
      hoverColor: accent.withValues(alpha: 0.05),
      mouseCursor: SystemMouseCursors.click,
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
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ),
            Expanded(
              flex: 13,
              child: Align(
                alignment: Alignment.centerLeft,
                child: PulsingPill(
                  statusLabel(status),
                  color: statusColor,
                  until: status == 'ACTIVE' ? pulseUntil : null,
                ),
              ),
            ),
            Expanded(
              flex: 19,
              child: Text(
                '${incident['causeLabel']}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: ink, fontSize: 12),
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
                    style: const TextStyle(color: ink, fontSize: 12),
                  ),
                  Text(
                    '${incident['rootNodeName']}',
                    style: const TextStyle(color: mutedInk, fontSize: 11),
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
                  fontSize: 13,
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
                  fontSize: 13,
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
                  fontSize: 13,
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
  const _RecentActivity({required this.detail, required this.freshEvents});
  final Map<String, dynamic>? detail;
  final Set<String> freshEvents;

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
              FreshEntry(
                key: ValueKey(_IncidentsViewState._eventKey(raw)),
                fresh: freshEvents
                    .contains(_IncidentsViewState._eventKey(raw)),
                tint: accent,
                child: Padding(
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
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                formatTime(raw['at'] as String?),
                                style: const TextStyle(
                                  color: mutedInk,
                                  fontSize: 11,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ],
                          ),
                          Text(
                            '${detail?['incident']?['code'] ?? ''}',
                            style: const TextStyle(
                              color: mutedInk,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              ),
        ],
      ),
    );
  }
}

class _NetworkMap extends StatelessWidget {
  const _NetworkMap({required this.incidents});
  final List<dynamic> incidents;

  @override
  Widget build(BuildContext context) => PanelCard(
        padding: const EdgeInsets.all(13),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionHeading(
              'Mapa esquemático da rede',
              detail: 'Backbone e distribuição · Vale do Itajaí / SC',
              trailing: Wrap(
                spacing: 10,
                children: [
                  _Legend('Normalizado', statusNormal),
                  _Legend('Em análise', statusInvestigating),
                  _Legend('Atenção', statusAttention),
                  _Legend('Crítico', statusCritical),
                ],
              ),
            ),
            const SizedBox(height: 10),
            if (incidents.isEmpty)
              const EmptyState(
                title: 'Sem segmentos afetados',
                detail: 'Todos os nós monitorados estão operando normalmente.',
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final item in incidents.take(5))
                    Container(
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
                ],
              ),
          ],
        ),
      );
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
