import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import 'widgets.dart';

/// Demo Day metrics based on the detector and simulator's existing JSON response.
class MetricsView extends StatefulWidget {
  const MetricsView({required this.api, super.key});

  final ApiClient api;

  @override
  State<MetricsView> createState() => _MetricsViewState();
}

class _MetricsViewState extends State<MetricsView> with Polling {
  Map<String, dynamic>? _m;
  String? _error;
  bool _loading = true;

  @override
  Future<void> refresh() async {
    try {
      final metrics =
          await widget.api.get('/api/metrics') as Map<String, dynamic>;
      if (mounted) {
        setState(() {
          _m = metrics;
          _error = null;
          _loading = false;
        });
      }
    } on Exception catch (error) {
      if (mounted) {
        setState(() {
          _error = error.toString();
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _m == null && _error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _m == null) {
      return Padding(
        padding: const EdgeInsets.all(22),
        child: ErrorBanner(_error!, onRetry: refresh),
      );
    }
    final metrics = _m!;
    final stream = metrics['stream'] as Map<String, dynamic>?;
    return ListView(
      padding: const EdgeInsets.all(22),
      children: [
        if (_error != null) ErrorBanner(_error!, onRetry: refresh),
        const Text(
          'INDICADORES DE OPERAÇÃO',
          style: TextStyle(
            color: accent,
            fontSize: 9,
            letterSpacing: 1.1,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Métricas do Demo Day',
          style: TextStyle(
            color: ink,
            fontSize: 23,
            height: 1.12,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 3),
        const Text(
          'Detecção, classificação da causa e avisos, comparados com as falhas registradas pelo simulador.',
          style: TextStyle(color: mutedInk, fontSize: 11),
        ),
        const SizedBox(height: 14),
        const SectionHeading(
          'Desempenho do detector',
          detail: 'Atualizado automaticamente a cada 3 segundos',
        ),
        const SizedBox(height: 8),
        _MetricGrid(
          tiles: [
            StatTile(
              label: 'Tempo médio de detecção',
              value: formatSeconds(metrics['avgDetectionSeconds'] as num?),
              hint:
                  'máx. ${formatSeconds(metrics['maxDetectionSeconds'] as num?)}',
              icon: Icons.timer_outlined,
            ),
            StatTile(
              label: 'Falhas detectadas',
              value:
                  '${metrics['faultsDetected'] ?? '—'} / ${metrics['faultsInjected'] ?? '—'}',
              hint: '${metrics['faultsPending'] ?? 0} em análise',
              icon: Icons.bolt_outlined,
            ),
            StatTile(
              label: 'Falsos alarmes',
              value: '${metrics['falseAlarms'] ?? '—'}',
              hint: 'de ${metrics['incidentsOpened'] ?? '—'} incidentes',
              color: (metrics['falseAlarms'] ?? 0) == 0
                  ? statusNormal
                  : statusAttention,
              icon: Icons.notification_important_outlined,
            ),
            StatTile(
              label: 'Acerto da causa',
              value: formatPercent(metrics['causeAccuracy'] as num?),
              hint: 'classificação provável',
              icon: Icons.fact_check_outlined,
            ),
            StatTile(
              label: 'Contatos após aviso',
              value: formatPercent(metrics['contactsAfterNoticeShare'] as num?),
              hint:
                  '${metrics['contactsAfterNotice'] ?? 0} de ${metrics['contactsLinked'] ?? 0} contatos',
              icon: Icons.forum_outlined,
            ),
            StatTile(
              label: 'Chamados evitados',
              value: '${metrics['ticketsAvoided'] ?? '—'}',
              hint:
                  '${formatPercent(metrics['ticketsAvoidedShare'] as num?)} dos contatos',
              color: statusNormal,
              icon: Icons.savings_outlined,
            ),
            StatTile(
              label: 'Chamados individuais',
              value: '${metrics['individualTickets'] ?? '—'}',
              hint: 'quedas isoladas',
              icon: Icons.support_agent_outlined,
            ),
            StatTile(
              label: 'Avisos enviados',
              value: '${metrics['notificationsSent'] ?? '—'}',
              hint: 'notificações simuladas',
              icon: Icons.campaign_outlined,
            ),
          ],
        ),
        const SizedBox(height: 16),
        const SectionHeading(
          'Fluxo de eventos',
          detail: 'Fila e estado atual da rede',
        ),
        const SizedBox(height: 8),
        _MetricGrid(
          tiles: [
            StatTile(
              label: 'Eventos recebidos',
              value: '${stream?['eventsReceived'] ?? '—'}',
              icon: Icons.input_outlined,
            ),
            StatTile(
              label: 'Telemetria normal',
              value: '${stream?['telemetry'] ?? '—'}',
              icon: Icons.monitor_heart_outlined,
            ),
            StatTile(
              label: 'Duplicados ignorados',
              value: '${stream?['duplicatesIgnored'] ?? '—'}',
              icon: Icons.filter_alt_outlined,
            ),
            StatTile(
              label: 'Quedas isoladas',
              value: '${stream?['isolatedOutages'] ?? '—'}',
              icon: Icons.router_outlined,
            ),
            StatTile(
              label: 'Clientes offline agora',
              value: '${stream?['offlineNow'] ?? '—'}',
              color: (stream?['offlineNow'] ?? 0) == 0
                  ? statusNormal
                  : statusCritical,
              icon: Icons.wifi_off_outlined,
            ),
          ],
        ),
      ],
    );
  }
}

class _MetricGrid extends StatelessWidget {
  const _MetricGrid({required this.tiles});
  final List<Widget> tiles;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final tileWidth = width < 580
              ? width
              : width < 900
                  ? (width - 10) / 2
                  : (width - 30) / 4;
          return Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final tile in tiles) SizedBox(width: tileWidth, child: tile),
            ],
          );
        },
      );
}
