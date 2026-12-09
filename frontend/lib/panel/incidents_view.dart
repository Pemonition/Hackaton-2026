import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import 'widgets.dart';

/// Active and recent incidents: probable cause, affected area, impacted customers and timeline.
class IncidentsView extends StatefulWidget {
  const IncidentsView({required this.api, super.key});

  final ApiClient api;

  @override
  State<IncidentsView> createState() => _IncidentsViewState();
}

class _IncidentsViewState extends State<IncidentsView> with Polling {
  List<dynamic> _incidents = [];
  Map<String, dynamic>? _metrics;
  Map<String, dynamic>? _detail;
  String? _selectedId;
  String? _error;

  @override
  Future<void> refresh() async {
    try {
      final incidents = await widget.api.get('/api/incidents?status=all&limit=40') as List<dynamic>;
      final metrics = await widget.api.get('/api/metrics') as Map<String, dynamic>;
      Map<String, dynamic>? detail;
      final selected = _selectedId ?? (incidents.isEmpty ? null : incidents.first['id'] as String);
      if (selected != null) {
        detail = await widget.api.get('/api/incidents/$selected') as Map<String, dynamic>;
      }
      if (!mounted) return;
      setState(() {
        _incidents = incidents;
        _metrics = metrics;
        _detail = detail;
        _error = null;
      });
    } on Exception catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  void _select(String id) {
    setState(() => _selectedId = id);
    refresh();
  }

  @override
  Widget build(BuildContext context) {
    final active = _incidents.where((i) => i['status'] == 'ACTIVE').toList();
    final impacted = active.fold<int>(0, (sum, i) => sum + (i['affectedCount'] as int));
    final wide = MediaQuery.sizeOf(context).width >= 1100;
    final list = _IncidentList(incidents: _incidents, selectedId: _detail?['incident']?['id'] as String?, onSelect: _select);
    final detail = _detail == null
        ? const Center(child: Text('Nenhum incidente ainda. Aguarde o simulador ou injete uma falha.'))
        : _IncidentDetail(detail: _detail!);

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (_error != null) ErrorBanner(_error!),
        Wrap(spacing: 12, runSpacing: 12, children: [
          StatTile(label: 'Incidentes ativos', value: '${active.length}', color: active.isEmpty ? Colors.greenAccent : Colors.orangeAccent),
          StatTile(label: 'Clientes impactados agora', value: '$impacted'),
          StatTile(label: 'Avisos enviados', value: '${_metrics?['notificationsSent'] ?? '—'}', hint: 'SMS simulado'),
          StatTile(label: 'Tempo médio de detecção', value: formatSeconds(_metrics?['avgDetectionSeconds'] as num?)),
          StatTile(label: 'Quedas isoladas (sem incidente)', value: '${_metrics?['stream']?['isolatedOutages'] ?? '—'}'),
        ]),
        const SizedBox(height: 16),
        Expanded(
          child: wide
              ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(width: 420, child: list),
                  const SizedBox(width: 16),
                  Expanded(child: detail),
                ])
              : ListView(children: [
                  SizedBox(height: 360, child: list),
                  const SizedBox(height: 16),
                  SizedBox(height: 640, child: detail),
                ]),
        ),
      ]),
    );
  }
}

class _IncidentList extends StatelessWidget {
  const _IncidentList({required this.incidents, required this.selectedId, required this.onSelect});

  final List<dynamic> incidents;
  final String? selectedId;
  final void Function(String id) onSelect;

  @override
  Widget build(BuildContext context) {
    if (incidents.isEmpty) {
      return const Card(child: Center(child: Text('Rede operando sem falhas massivas.')));
    }
    return ListView.separated(
      itemCount: incidents.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final incident = incidents[index] as Map<String, dynamic>;
        final cause = incident['cause'] as String?;
        final active = incident['status'] == 'ACTIVE';
        final affected = incident['affectedCount'] as int;
        final restored = incident['restoredCount'] as int;
        return Card(
          color: incident['id'] == selectedId ? const Color(0xff1b2836) : panelCard,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => onSelect(incident['id'] as String),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(children: [
                Icon(causeIcon(cause), color: causeColor(cause), size: 30),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Text('${incident['code']}', style: const TextStyle(fontWeight: FontWeight.bold)),
                      const SizedBox(width: 8),
                      Pill(statusLabel(incident['status'] as String?), color: active ? Colors.orangeAccent : Colors.greenAccent),
                    ]),
                    const SizedBox(height: 4),
                    Text('${incident['causeLabel']} · ${incident['rootNodeName']}'),
                    Text('${incident['areaNames']}', style: const TextStyle(color: Colors.white60, fontSize: 12)),
                    const SizedBox(height: 6),
                    LinearProgressIndicator(
                      value: affected == 0 ? 0 : restored / affected,
                      color: Colors.greenAccent,
                      backgroundColor: Colors.white12,
                    ),
                  ]),
                ),
                const SizedBox(width: 12),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text('$affected', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                  const Text('clientes', style: TextStyle(color: Colors.white60, fontSize: 12)),
                  Text(formatTime(incident['openedAt'] as String?), style: const TextStyle(color: Colors.white38, fontSize: 12)),
                ]),
              ]),
            ),
          ),
        );
      },
    );
  }
}

class _IncidentDetail extends StatelessWidget {
  const _IncidentDetail({required this.detail});

  final Map<String, dynamic> detail;

  @override
  Widget build(BuildContext context) {
    final incident = detail['incident'] as Map<String, dynamic>;
    final timeline = detail['timeline'] as List<dynamic>;
    final customers = detail['customers'] as List<dynamic>;
    final cause = incident['cause'] as String?;
    return Card(
      color: panelCard,
      child: ListView(padding: const EdgeInsets.all(20), children: [
        Row(children: [
          Icon(causeIcon(cause), color: causeColor(cause), size: 36),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${incident['code']} · ${incident['causeLabel']}', style: Theme.of(context).textTheme.titleLarge),
              Text('Local: ${incident['rootNodeName']} (${incident['rootNodeId']}) · Área: ${incident['areaNames']}',
                  style: const TextStyle(color: Colors.white70)),
            ]),
          ),
          Pill(statusLabel(incident['status'] as String?),
              color: incident['status'] == 'ACTIVE' ? Colors.orangeAccent : Colors.greenAccent),
        ]),
        const SizedBox(height: 16),
        Wrap(spacing: 10, runSpacing: 10, children: [
          StatTile(label: 'Clientes afetados', value: '${incident['affectedCount']}'),
          StatTile(label: 'Reconectados', value: '${incident['restoredCount']}'),
          StatTile(label: 'Detectado em', value: formatSeconds(incident['detectionSeconds'] as num?), hint: 'desde o primeiro sinal'),
          StatTile(label: 'Contatos recebidos', value: '${incident['contactsReceived']}', hint: 'sem chamados duplicados'),
        ]),
        const SizedBox(height: 16),
        Text('Mensagem enviada aos clientes', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 6),
        SelectableText('${detail['customerMessage']}', style: const TextStyle(color: Colors.white70)),
        const SizedBox(height: 20),
        Text('Linha do tempo', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        for (final entry in timeline.cast<Map<String, dynamic>>())
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(
                width: 72,
                child: Text(formatTime(entry['at'] as String?), style: const TextStyle(color: accent)),
              ),
              Expanded(child: Text('${entry['message']}')),
            ]),
          ),
        const SizedBox(height: 12),
        Text('Clientes vinculados (amostra)', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final customer in customers.cast<Map<String, dynamic>>())
            Pill('${customer['customerId']}', color: customer['restoredAt'] == null ? Colors.orangeAccent : Colors.greenAccent),
        ]),
      ]),
    );
  }
}
