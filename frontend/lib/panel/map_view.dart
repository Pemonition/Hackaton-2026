import 'dart:async';

import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import 'widgets.dart';

/// Real-time geographic network map (NOC / TV view) with region alerts.
class MapView extends StatefulWidget {
  const MapView({
    required this.api,
    this.tvMode = false,
    this.onTvModeChanged,
    super.key,
  });

  final ApiClient api;
  final bool tvMode;
  final ValueChanged<bool>? onTvModeChanged;

  @override
  State<MapView> createState() => _MapViewState();
}

class _MapViewState extends State<MapView>
    with Polling, SingleTickerProviderStateMixin {
  static const _defaultCenter = LatLng(-26.9194, -49.0661);
  static const _defaultZoom = 12.7;

  final MapController _mapController = MapController();
  late final AnimationController _pulseController;

  /// Active incident ids from the last poll; a new one makes the alert areas pulse for 10 s.
  Set<String>? _knownIncidentIds;
  Timer? _pulseStop;

  Map<String, dynamic>? _topology;
  List<Map<String, dynamic>> _activeIncidents = [];
  DateTime? _lastUpdated;
  String? _selectedNodeId;
  String? _error;
  bool _loading = true;
  bool _showLinks = true;
  bool _showCtos = true;
  bool _showPons = true;
  bool _showAreas = true;

  void _setTvMode(bool enabled) {
    widget.onTvModeChanged?.call(enabled);
  }

  @override
  void initState() {
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
      // Still at mid intensity: affected areas stay clearly red without blinking forever.
      value: 0.5,
    );
    super.initState();
  }

  @override
  void dispose() {
    _pulseStop?.cancel();
    _pulseController.dispose();
    _mapController.dispose();
    super.dispose();
  }

  @override
  Future<void> refresh() async {
    try {
      final responses = await Future.wait([
        _topology == null
            ? widget.api.get('/api/topology')
            : Future.value(_topology),
        widget.api.get('/api/incidents?status=active&limit=50'),
      ]);
      if (!mounted) return;
      final incidents = (responses[1] as List<dynamic>)
          .cast<Map<String, dynamic>>();
      _pulseForNew(incidents);
      setState(() {
        _topology = responses[0] as Map<String, dynamic>;
        _activeIncidents = incidents;
        _lastUpdated = DateTime.now();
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

  /// Pulses only while an incident is new (10 s), then rests: attention for the change,
  /// no endless blinking on the NOC screen.
  void _pulseForNew(List<Map<String, dynamic>> incidents) {
    final ids = {for (final incident in incidents) incident['id'] as String};
    final known = _knownIncidentIds;
    _knownIncidentIds = ids;
    if (known == null || ids.difference(known).isEmpty) return;
    if (MediaQuery.of(context).disableAnimations) return;
    _pulseController.repeat(reverse: true);
    _pulseStop?.cancel();
    _pulseStop = Timer(const Duration(seconds: 10), () {
      if (!mounted) return;
      _pulseController.animateTo(0.5, duration: motionMedium);
    });
  }

  List<Map<String, dynamic>> _nodesOf(String type) {
    final nodes = _topology?['nodes'] as Map<String, dynamic>?;
    return (nodes?[type] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
  }

  Map<String, Map<String, dynamic>> _allNodesById() {
    final map = <String, Map<String, dynamic>>{};
    for (final type in const ['OLT', 'PON', 'CTO', 'AREA']) {
      for (final node in _nodesOf(type)) {
        map[node['id'] as String] = node;
      }
    }
    return map;
  }

  _AlertState _computeAlertState(Map<String, Map<String, dynamic>> byId) {
    final nodeIncidents = <String, Map<String, dynamic>>{};
    final ctos = _nodesOf('CTO');
    final pons = _nodesOf('PON');

    void mark(String id, Map<String, dynamic> incident) {
      nodeIncidents.putIfAbsent(id, () => incident);
    }

    for (final incident in _activeIncidents) {
      final rootId = incident['rootNodeId'] as String?;
      final rootType = incident['rootNodeType'] as String?;
      if (rootId == null || rootType == null) continue;
      mark(rootId, incident);

      if (rootType == 'OLT') {
        final childPons = <String>{};
        for (final pon in pons) {
          if (pon['parentId'] == rootId) {
            final ponId = pon['id'] as String;
            childPons.add(ponId);
            mark(ponId, incident);
          }
        }
        for (final cto in ctos) {
          if (childPons.contains(cto['parentId'])) {
            mark(cto['id'] as String, incident);
            final areaId = cto['areaId'] as String?;
            if (areaId != null) mark(areaId, incident);
          }
        }
      } else if (rootType == 'PON') {
        final ponNode = byId[rootId];
        final oltId = ponNode?['parentId'] as String?;
        if (oltId != null) mark(oltId, incident);
        for (final cto in ctos) {
          if (cto['parentId'] == rootId) {
            mark(cto['id'] as String, incident);
            final areaId = cto['areaId'] as String?;
            if (areaId != null) mark(areaId, incident);
          }
        }
      } else if (rootType == 'CTO') {
        final ctoNode = byId[rootId];
        final ponId = ctoNode?['parentId'] as String?;
        if (ponId != null) mark(ponId, incident);
        final areaId = ctoNode?['areaId'] as String?;
        if (areaId != null) mark(areaId, incident);
      } else if (rootType == 'AREA') {
        for (final cto in ctos) {
          if (cto['areaId'] == rootId) {
            mark(cto['id'] as String, incident);
          }
        }
      }
    }

    return _AlertState(nodeIncidents);
  }

  LatLng? _latLngOf(Map<String, dynamic>? node) {
    if (node == null) return null;
    final lat = (node['latitude'] as num?)?.toDouble();
    final lng = (node['longitude'] as num?)?.toDouble();
    if (lat == null || lng == null) return null;
    return LatLng(lat, lng);
  }

  void _focusNode(String nodeId, Map<String, Map<String, dynamic>> byId,
      {double zoom = 14.2}) {
    final point = _latLngOf(byId[nodeId]);
    if (point != null) {
      _mapController.move(point, zoom);
    }
    setState(() => _selectedNodeId = nodeId);
  }

  void _resetView() {
    _mapController.move(_defaultCenter, _defaultZoom);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _topology == null && _error == null) {
      return const ViewSkeleton();
    }

    final byId = _allNodesById();
    final alertState = _computeAlertState(byId);
    final selectedNode =
        _selectedNodeId == null ? null : byId[_selectedNodeId];
    final selectedIncident =
        _selectedNodeId == null ? null : alertState.incidentFor(_selectedNodeId!);

    final mapSurface = _buildMapCanvas(byId, alertState, selectedNode, selectedIncident);

    if (widget.tvMode) {
      return Container(
        color: pageBackground,
        child: mapSurface,
      );
    }

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error != null) ErrorBanner(_error!, onRetry: refresh, quiet: true),
          _buildHeaderBar(byId),
          const SizedBox(height: 12),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(color: panelBorder),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: mapSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeaderBar(Map<String, Map<String, dynamic>> byId) {
    final activeCount = _activeIncidents.length;
    final affectedTotal = _activeIncidents.fold<int>(
      0,
      (sum, item) => sum + ((item['affectedCount'] as num?)?.toInt() ?? 0),
    );
    return PanelCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Wrap(
        spacing: 10,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                activeCount > 0
                    ? Icons.notifications_active
                    : Icons.verified_user_outlined,
                color: activeCount > 0 ? statusCritical : statusNormal,
                size: 20,
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    activeCount > 0
                        ? '$activeCount incidente(s) ativo(s) · $affectedTotal clientes afetados'
                        : 'Rede operando normalmente (Vale do Itajaí / SC)',
                    style: TextStyle(
                      color: activeCount > 0 ? statusCritical : ink,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    _lastUpdated == null
                        ? 'Carregando telemetria...'
                        : 'Atualização automática a cada 3 s · último sync ${_formatClock(_lastUpdated!)}',
                    style: TextStyle(color: mutedInk, fontSize: 12),
                  ),
                ],
              ),
            ],
          ),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _LayerToggle(
                label: 'Links',
                selected: _showLinks,
                onTap: () => setState(() => _showLinks = !_showLinks),
              ),
              _LayerToggle(
                label: 'Áreas',
                selected: _showAreas,
                onTap: () => setState(() => _showAreas = !_showAreas),
              ),
              _LayerToggle(
                label: 'PONs',
                selected: _showPons,
                onTap: () => setState(() => _showPons = !_showPons),
              ),
              _LayerToggle(
                label: 'CTOs',
                selected: _showCtos,
                onTap: () => setState(() => _showCtos = !_showCtos),
              ),
              OutlinedButton.icon(
                onPressed: _resetView,
                icon: const Icon(Icons.center_focus_strong, size: 16),
                label: const Text('Centralizar'),
              ),
              FilledButton.icon(
                onPressed: () => _setTvMode(true),
                style: FilledButton.styleFrom(backgroundColor: accentFill),
                icon: const Icon(Icons.tv, size: 16),
                label: const Text('Modo TV'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMapCanvas(
    Map<String, Map<String, dynamic>> byId,
    _AlertState alertState,
    Map<String, dynamic>? selectedNode,
    Map<String, dynamic>? selectedIncident,
  ) {
    final areas = _nodesOf('AREA');
    final olts = _nodesOf('OLT');
    final pons = _nodesOf('PON');
    final ctos = _nodesOf('CTO');

    return Stack(
      children: [
        FlutterMap(
          mapController: _mapController,
          options: const MapOptions(
            initialCenter: _defaultCenter,
            initialZoom: _defaultZoom,
            minZoom: 10,
            maxZoom: 18,
          ),
          children: [
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.pemonition.signalx',
              // Night version of the OpenStreetMap tiles, so the map does not glare in dark mode.
              tileBuilder: palette.isDark ? darkModeTileBuilder : null,
            ),
            if (_showAreas)
              AnimatedBuilder(
                animation: _pulseController,
                builder: (context, _) => CircleLayer(
                  circles: [
                    for (final area in areas)
                      _buildAreaCircle(area, alertState),
                  ],
                ),
              ),
            if (_showLinks)
              PolylineLayer(
                polylines: _buildFiberLinks(byId, pons, ctos, alertState),
              ),
            if (_showCtos)
              MarkerLayer(
                markers: [
                  for (final cto in ctos)
                    _buildCtoMarker(cto, alertState, byId),
                ],
              ),
            if (_showPons)
              MarkerLayer(
                markers: [
                  for (final pon in pons)
                    _buildPonMarker(pon, alertState, byId),
                ],
              ),
            MarkerLayer(
              markers: [
                for (final olt in olts) _buildOltMarker(olt, alertState, byId),
              ],
            ),
            if (_showAreas)
              MarkerLayer(
                markers: [
                  for (final area in areas)
                    _buildAreaBadgeMarker(area, alertState, byId),
                ],
              ),
          ],
        ),
        if (_activeIncidents.isNotEmpty)
          Positioned(
            top: 12,
            left: 12,
            right: widget.tvMode ? 150 : 12,
            child: _buildLiveAlertBanner(byId),
          ),
        if (widget.tvMode)
          Positioned(
            top: 12,
            right: 12,
            child: FilledButton.icon(
              onPressed: () => _setTvMode(false),
              style: FilledButton.styleFrom(
                backgroundColor: lightPalette.ink,
                foregroundColor: Colors.white,
              ),
              icon: const Icon(Icons.fullscreen_exit, size: 16),
              label: const Text('Sair Modo TV'),
            ),
          ),
        Positioned(
          bottom: 12,
          left: 12,
          child: _buildLegend(),
        ),
        if (selectedNode != null)
          Positioned(
            bottom: 12,
            right: 12,
            child: _buildNodeInspector(selectedNode, selectedIncident),
          ),
      ],
    );
  }

  CircleMarker _buildAreaCircle(
    Map<String, dynamic> area,
    _AlertState alertState,
  ) {
    final id = area['id'] as String;
    final point = _latLngOf(area) ?? _defaultCenter;
    final affected = alertState.isAffected(id);
    final pulse = _pulseController.value;
    return CircleMarker(
      point: point,
      radius: affected ? 680 + (pulse * 120) : 560,
      useRadiusInMeter: true,
      color: affected
          ? statusCritical.withValues(alpha: 0.14 + pulse * 0.10)
          : statusNormal.withValues(alpha: 0.06),
      borderColor: affected
          ? statusCritical.withValues(alpha: 0.72)
          : accent.withValues(alpha: 0.22),
      borderStrokeWidth: affected ? 2.2 : 1,
    );
  }

  List<Polyline> _buildFiberLinks(
    Map<String, Map<String, dynamic>> byId,
    List<Map<String, dynamic>> pons,
    List<Map<String, dynamic>> ctos,
    _AlertState alertState,
  ) {
    final lines = <Polyline>[];
    for (final pon in pons) {
      final ponId = pon['id'] as String;
      final parentId = pon['parentId'] as String?;
      final p1 = _latLngOf(pon);
      final p2 = parentId == null ? null : _latLngOf(byId[parentId]);
      if (p1 != null && p2 != null) {
        final affected = alertState.isAffected(ponId);
        lines.add(
          Polyline(
            points: [p2, p1],
            strokeWidth: affected ? 2.8 : 1.7,
            color: affected
                ? statusCritical.withValues(alpha: 0.85)
                : accent.withValues(alpha: 0.45),
          ),
        );
      }
    }
    if (_showCtos) {
      for (final cto in ctos) {
        final ctoId = cto['id'] as String;
        final parentId = cto['parentId'] as String?;
        final p1 = _latLngOf(cto);
        final p2 = parentId == null ? null : _latLngOf(byId[parentId]);
        if (p1 != null && p2 != null) {
          final affected = alertState.isAffected(ctoId);
          lines.add(
            Polyline(
              points: [p2, p1],
              strokeWidth: affected ? 1.8 : 0.9,
              color: affected
                  ? statusCritical.withValues(alpha: 0.7)
                  : statusNormal.withValues(alpha: 0.28),
            ),
          );
        }
      }
    }
    return lines;
  }

  Marker _buildCtoMarker(
    Map<String, dynamic> cto,
    _AlertState alertState,
    Map<String, Map<String, dynamic>> byId,
  ) {
    final id = cto['id'] as String;
    final affected = alertState.isAffected(id);
    final selected = _selectedNodeId == id;
    return Marker(
      point: _latLngOf(cto) ?? _defaultCenter,
      width: selected ? 18 : 12,
      height: selected ? 18 : 12,
      child: GestureDetector(
        onTap: () => _focusNode(id, byId, zoom: 15),
        child: Tooltip(
          message: '${cto['name']} (${cto['customers']} clientes)',
          child: Container(
            decoration: BoxDecoration(
              color: affected ? statusCritical : statusNormal,
              shape: BoxShape.circle,
              border: Border.all(
                color: selected ? ink : Colors.white,
                width: selected ? 2.5 : 1.5,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Marker _buildPonMarker(
    Map<String, dynamic> pon,
    _AlertState alertState,
    Map<String, Map<String, dynamic>> byId,
  ) {
    final id = pon['id'] as String;
    final affected = alertState.isAffected(id);
    final selected = _selectedNodeId == id;
    return Marker(
      point: _latLngOf(pon) ?? _defaultCenter,
      width: 24,
      height: 24,
      child: GestureDetector(
        onTap: () => _focusNode(id, byId, zoom: 14.5),
        child: Tooltip(
          message: '${pon['name']} (${pon['customers']} clientes)',
          child: Container(
            decoration: BoxDecoration(
              color: affected ? criticalFill : accentFill,
              shape: BoxShape.circle,
              border: Border.all(
                color: selected ? ink : Colors.white,
                width: selected ? 2.5 : 2,
              ),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x28000000),
                  blurRadius: 4,
                  offset: Offset(0, 1),
                ),
              ],
            ),
            child: const Icon(Icons.hub, size: 12, color: Colors.white),
          ),
        ),
      ),
    );
  }

  Marker _buildOltMarker(
    Map<String, dynamic> olt,
    _AlertState alertState,
    Map<String, Map<String, dynamic>> byId,
  ) {
    final id = olt['id'] as String;
    final affected = alertState.isAffected(id);
    final selected = _selectedNodeId == id;
    return Marker(
      point: _latLngOf(olt) ?? _defaultCenter,
      width: 82,
      height: 46,
      child: GestureDetector(
        onTap: () => _focusNode(id, byId, zoom: 13.8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
              decoration: BoxDecoration(
                color: affected ? criticalFill : lightPalette.ink,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: selected ? Colors.amber : Colors.white,
                  width: selected ? 2.2 : 1.5,
                ),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x33000000),
                    blurRadius: 6,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.router, size: 13, color: Colors.white),
                  const SizedBox(width: 4),
                  Text(
                    id,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Marker _buildAreaBadgeMarker(
    Map<String, dynamic> area,
    _AlertState alertState,
    Map<String, Map<String, dynamic>> byId,
  ) {
    final id = area['id'] as String;
    final name = area['name'] as String;
    final affected = alertState.isAffected(id);
    return Marker(
      point: _latLngOf(area) ?? _defaultCenter,
      width: 145,
      height: 28,
      child: GestureDetector(
        onTap: () => _focusNode(id, byId, zoom: 14),
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: affected
                  ? criticalFill
                  : panelCard.withValues(alpha: 0.92),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: affected ? Colors.white : panelBorder,
              ),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x1f000000),
                  blurRadius: 4,
                  offset: Offset(0, 1),
                ),
              ],
            ),
            child: Text(
              affected ? 'ALERTA · $name' : name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: affected ? Colors.white : ink,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLiveAlertBanner(Map<String, Map<String, dynamic>> byId) {
    return AnimatedBuilder(
      animation: _pulseController,
      builder: (context, _) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: criticalFill.withValues(alpha: 0.96),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.35 + _pulseController.value * 0.4),
            width: 1.5,
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x3a000000),
              blurRadius: 12,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.warning_amber_rounded,
                  color: Colors.white,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'OCORRÊNCIA EM TEMPO REAL · ${_activeIncidents.length} incidente(s) ativo(s)',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.3,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final incident in _activeIncidents.take(4))
                  InkWell(
                    onTap: () {
                      final rootId = incident['rootNodeId'] as String?;
                      if (rootId != null) _focusNode(rootId, byId, zoom: 14.3);
                    },
                    borderRadius: BorderRadius.circular(6),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.28),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            causeIcon(incident['cause'] as String?),
                            color: Colors.white,
                            size: 14,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '${incident['code']} · ${incident['causeLabel']} · ${incident['areaNames']} (${incident['affectedCount']} clientes)',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLegend() => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: panelCard.withValues(alpha: 0.94),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: panelBorder),
          boxShadow: const [
            BoxShadow(
              color: Color(0x1f000000),
              blurRadius: 8,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Wrap(
          spacing: 12,
          runSpacing: 4,
          children: [
            _LegendItem(color: ink, label: 'OLT'),
            _LegendItem(color: accent, label: 'PON'),
            _LegendItem(color: statusNormal, label: 'CTO normal'),
            _LegendItem(color: statusCritical, label: 'Erro / incidente ativo'),
          ],
        ),
      );

  Widget _buildNodeInspector(
    Map<String, dynamic> node,
    Map<String, dynamic>? incident,
  ) {
    final lat = (node['latitude'] as num?)?.toStringAsFixed(5) ?? '—';
    final lng = (node['longitude'] as num?)?.toStringAsFixed(5) ?? '—';
    return SizedBox(
      width: 300,
      child: PanelCard(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Pill(
                  incident == null ? 'Normal' : 'Em incidente',
                  color: incident == null ? statusNormal : statusCritical,
                ),
                const SizedBox(width: 6),
                Pill(node['type'] as String, color: accent),
                const Spacer(),
                IconButton(
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  icon: Icon(Icons.close, size: 18, color: mutedInk),
                  onPressed: () => setState(() => _selectedNodeId = null),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '${node['name']} (${node['id']})',
              style: TextStyle(
                color: ink,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Clientes vinculados: ${node['customers']}',
              style: TextStyle(color: mutedInk, fontSize: 12),
            ),
            Text(
              'Coordenadas: $lat, $lng',
              style: TextStyle(color: mutedInk, fontSize: 12),
            ),
            if (incident != null) ...[
              const Divider(height: 16),
              Text(
                '${incident['code']} · ${incident['causeLabel']}',
                style: TextStyle(
                  color: statusCritical,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Região: ${incident['areaNames']}',
                style: TextStyle(color: ink, fontSize: 12),
              ),
              Text(
                'Afetados: ${incident['affectedCount']} · Normalizados: ${incident['restoredCount'] ?? 0} · Abertura: ${formatTime(incident['openedAt'] as String?)}',
                style: TextStyle(color: mutedInk, fontSize: 12),
              ),
            ],
          ],
        ),
      ),
    );
  }

  static String _formatClock(DateTime time) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(time.hour)}:${two(time.minute)}:${two(time.second)}';
  }
}

class _AlertState {
  _AlertState(this._byNode);

  final Map<String, Map<String, dynamic>> _byNode;

  bool isAffected(String nodeId) => _byNode.containsKey(nodeId);

  Map<String, dynamic>? incidentFor(String nodeId) => _byNode[nodeId];
}

class _LayerToggle extends StatelessWidget {
  const _LayerToggle({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => FilterChip(
        label: Text(label, style: const TextStyle(fontSize: 12)),
        selected: selected,
        onSelected: (_) => onTap(),
        visualDensity: VisualDensity.compact,
      );
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              color: ink,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      );
}
