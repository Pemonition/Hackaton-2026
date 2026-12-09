import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import 'widgets.dart';

/// Demo Day numbers: detection time, detected faults, false alarms, cause accuracy, contacts after notice.
class MetricsView extends StatefulWidget {
  const MetricsView({required this.api, super.key});

  final ApiClient api;

  @override
  State<MetricsView> createState() => _MetricsViewState();
}

class _MetricsViewState extends State<MetricsView> with Polling {
  Map<String, dynamic>? _m;
  String? _error;

  @override
  Future<void> refresh() async {
    try {
      final metrics = await widget.api.get('/api/metrics') as Map<String, dynamic>;
      if (mounted) {
        setState(() {
          _m = metrics;
          _error = null;
        });
      }
    } on Exception catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = _m;
    final stream = m?['stream'] as Map<String, dynamic>?;
    return ListView(padding: const EdgeInsets.all(20), children: [
      Text('Métricas do Demo Day', style: Theme.of(context).textTheme.headlineSmall),
      const SizedBox(height: 6),
      const Text('Comparação automática entre os incidentes detectados e as falhas que o simulador realmente gerou.',
          style: TextStyle(color: Colors.white60)),
      const SizedBox(height: 16),
      if (_error != null) ErrorBanner(_error!),
      Wrap(spacing: 12, runSpacing: 12, children: [
        StatTile(label: 'Tempo médio de detecção', value: formatSeconds(m?['avgDetectionSeconds'] as num?),
            hint: 'máx. ${formatSeconds(m?['maxDetectionSeconds'] as num?)}'),
        StatTile(label: 'Falhas detectadas', value: '${m?['faultsDetected'] ?? '—'} / ${m?['faultsInjected'] ?? '—'}',
            hint: '${m?['faultsPending'] ?? 0} em análise'),
        StatTile(label: 'Falsos alarmes', value: '${m?['falseAlarms'] ?? '—'}', hint: 'de ${m?['incidentsOpened'] ?? '—'} incidentes',
            color: (m?['falseAlarms'] ?? 0) == 0 ? Colors.greenAccent : Colors.orangeAccent),
        StatTile(label: 'Acerto da causa', value: formatPercent(m?['causeAccuracy'] as num?)),
        StatTile(label: 'Contatos após o aviso', value: formatPercent(m?['contactsAfterNoticeShare'] as num?),
            hint: '${m?['contactsAfterNotice'] ?? 0} de ${m?['contactsLinked'] ?? 0} contatos vinculados'),
        StatTile(label: 'Chamados individuais', value: '${m?['individualTickets'] ?? '—'}', hint: 'quedas isoladas'),
        StatTile(label: 'Avisos enviados', value: '${m?['notificationsSent'] ?? '—'}', hint: 'SMS simulado'),
      ]),
      const SizedBox(height: 24),
      Text('Fluxo de eventos', style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 8),
      Wrap(spacing: 12, runSpacing: 12, children: [
        StatTile(label: 'Eventos recebidos da fila', value: '${stream?['eventsReceived'] ?? '—'}'),
        StatTile(label: 'Telemetria normal', value: '${stream?['telemetry'] ?? '—'}'),
        StatTile(label: 'Duplicados ignorados', value: '${stream?['duplicatesIgnored'] ?? '—'}'),
        StatTile(label: 'Quedas isoladas', value: '${stream?['isolatedOutages'] ?? '—'}'),
        StatTile(label: 'Clientes offline agora', value: '${stream?['offlineNow'] ?? '—'}'),
      ]),
    ]);
  }
}
