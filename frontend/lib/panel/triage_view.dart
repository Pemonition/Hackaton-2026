import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import 'widgets.dart';

/// Triage board: support tickets grouped by root cause. The team works one group
/// instead of one ticket at a time, and solving the root cause closes the group.
class TriageView extends StatefulWidget {
  const TriageView({required this.api, super.key});

  final ApiClient api;

  @override
  State<TriageView> createState() => _TriageViewState();
}

class _TriageViewState extends State<TriageView> with Polling {
  Map<String, dynamic>? _board;
  String? _error;
  bool _loading = true;
  final Set<String> _resolving = {};

  @override
  Future<void> refresh() async {
    try {
      final board = await widget.api.get('/api/triage') as Map<String, dynamic>;
      if (mounted) {
        setState(() {
          _board = board;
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

  Future<void> _resolve(Map<String, dynamic> group) async {
    final id = group['incidentId'] as String;
    setState(() => _resolving.add(id));
    final messenger = ScaffoldMessenger.of(context);
    try {
      final result = await widget.api.post('/api/triage/groups/$id/resolve')
          as Map<String, dynamic>;
      messenger.showSnackBar(
        SnackBar(content: Text('${result['code']}: ${result['message']}')),
      );
      await refresh();
    } on Exception catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(error.toString())));
    } finally {
      if (mounted) setState(() => _resolving.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _board == null && _error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _board == null) {
      return Padding(
        padding: const EdgeInsets.all(22),
        child: ErrorBanner(_error!, onRetry: refresh),
      );
    }
    final board = _board!;
    final quality = board['quality'] as Map<String, dynamic>? ?? const {};
    final groups = (board['groups'] as List? ?? const [])
        .cast<Map<String, dynamic>>();
    final individual = board['individual'] as Map<String, dynamic>? ?? const {};
    final inTriage = board['inTriage'] as Map<String, dynamic>? ?? const {};
    final followUp = board['followUp'] as Map<String, dynamic>? ?? const {};
    final received = (board['ticketsReceived'] as num? ?? 0).toInt();
    final workItems = (board['workItems'] as num? ?? 0).toInt();

    return ListView(
      padding: const EdgeInsets.all(22),
      children: [
        if (_error != null) ErrorBanner(_error!, onRetry: refresh),
        const Text(
          'AGENTE DE TRIAGEM',
          style: TextStyle(
            color: accent,
            fontSize: 9,
            letterSpacing: 1.1,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Chamados agrupados por causa raiz',
          style: TextStyle(
            color: ink,
            fontSize: 23,
            height: 1.12,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 3),
        const Text(
          'Cada chamado é classificado pela falha detectada na rede (regras determinísticas, sem IA generativa). '
          'A equipe resolve um grupo, não um chamado por vez: ao resolver a causa raiz, todos os chamados do grupo são encerrados juntos. '
          'O agente de acompanhamento responde cada chamado na hora e, ao fechar o grupo, confere se cada cliente voltou: quem segue offline vira pendência, não é encerrado.',
          style: TextStyle(color: mutedInk, fontSize: 11),
        ),
        const SizedBox(height: 14),
        _Headline(received: received, workItems: workItems),
        const SizedBox(height: 10),
        _Grid(
          minTileWidth: 220,
          children: [
            StatTile(
              label: 'Chamados recebidos',
              value: formatCount(received),
              hint: '${formatCount((board['groupedTickets'] as num? ?? 0).toInt())} agrupados por causa raiz',
              icon: Icons.forum_outlined,
            ),
            StatTile(
              label: 'Grupos por causa raiz',
              value: '${board['rootCauseGroups'] ?? 0}',
              hint: '${board['activeGroups'] ?? 0} ativos agora',
              color: (board['activeGroups'] ?? 0) == 0 ? statusNormal : statusCritical,
              icon: Icons.hub_outlined,
            ),
            StatTile(
              label: 'Encerrados com o grupo',
              value: formatCount((board['closedByGroup'] as num? ?? 0).toInt()),
              hint: 'sem atendimento individual',
              color: statusNormal,
              icon: Icons.task_alt,
            ),
            StatTile(
              label: 'Qualidade da triagem',
              value: formatPercent(quality['accuracy'] as num?),
              hint: '${quality['wrongGroup'] ?? 0} agrupados indevidamente · '
                  '${quality['missedGroup'] ?? 0} fora do grupo',
              color: _qualityColor(quality['accuracy'] as num?),
              icon: Icons.verified_outlined,
            ),
            StatTile(
              label: 'Tempo até a 1ª resposta',
              value: formatSeconds(board['avgFirstResponseSeconds'] as num?),
              hint: 'média dos chamados agrupados · resposta automática',
              icon: Icons.quickreply_outlined,
            ),
            StatTile(
              label: 'Tempo até o encerramento',
              value: formatSeconds(board['avgCloseSeconds'] as num?),
              hint: 'maior fechamento em bloco: ${board['largestGroupClosed'] ?? 0} chamados',
              icon: Icons.done_all,
            ),
          ],
        ),
        const SizedBox(height: 18),
        const SectionHeading(
          'Grupos por causa raiz',
          detail: 'Núcleo = causa raiz · cada ponto é um chamado · atualizado a cada 3 segundos',
          trailing: _Legend(),
        ),
        const SizedBox(height: 8),
        if (groups.isEmpty)
          const PanelCard(
            child: EmptyState(
              title: 'Nenhum grupo ativo',
              detail: 'Injete uma falha no Simulador: os chamados dos clientes afetados aparecem aqui agrupados.',
            ),
          )
        else
          _Grid(
            minTileWidth: 420,
            children: [
              for (final group in groups)
                _GroupCard(
                  group: group,
                  resolving: _resolving.contains(group['incidentId']),
                  onResolve: () => _resolve(group),
                ),
            ],
          ),
        const SizedBox(height: 18),
        const SectionHeading(
          'Fora dos grupos',
          detail: 'Chamados em acompanhamento, ainda em análise ou em atendimento individual',
        ),
        const SizedBox(height: 8),
        _Grid(
          minTileWidth: 320,
          children: [
            _QueueCard(
              title: 'Pendências pós-normalização',
              detail: 'Grupo encerrado, mas o cliente segue offline: acompanhamento individual',
              color: statusInvestigating,
              icon: Icons.track_changes,
              queue: followUp,
            ),
            _QueueCard(
              title: 'Em triagem',
              detail: 'Queda recente: aguardando correlação com outros clientes',
              color: accent,
              icon: Icons.manage_search,
              queue: inTriage,
            ),
            _QueueCard(
              title: 'Chamados individuais',
              detail: 'Queda isolada: diagnóstico um a um',
              color: statusAttention,
              icon: Icons.support_agent_outlined,
              queue: individual,
            ),
          ],
        ),
      ],
    );
  }
}

Color _qualityColor(num? accuracy) {
  if (accuracy == null) return mutedInk;
  if (accuracy >= 0.95) return statusNormal;
  if (accuracy >= 0.8) return statusInvestigating;
  return statusCritical;
}

class _Headline extends StatelessWidget {
  const _Headline({required this.received, required this.workItems});

  final int received;
  final int workItems;

  @override
  Widget build(BuildContext context) {
    final saved = received - workItems;
    return PanelCard(
      color: const Color(0xffe8f1f1),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          const Icon(Icons.call_merge, color: accent, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Text.rich(
              TextSpan(
                style: const TextStyle(color: ink, fontSize: 13),
                children: [
                  TextSpan(
                    text: '${formatCount(received)} chamados',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const TextSpan(text: ' viraram '),
                  TextSpan(
                    text: '${formatCount(workItems)} frentes de trabalho',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: accent,
                    ),
                  ),
                  if (saved > 0)
                    TextSpan(
                      text: ' — ${formatCount(saved)} atendimentos individuais evitados.',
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

class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) => const Wrap(
        spacing: 12,
        children: [
          _LegendDot(color: statusCritical, label: 'Aberto'),
          _LegendDot(color: statusNormal, label: 'Encerrado'),
          _LegendDot(color: statusInvestigating, label: 'Pendente'),
          _LegendDot(color: statusAttention, label: 'A conferir'),
        ],
      );
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.circle, color: color, size: 9),
          const SizedBox(width: 4),
          Text(label, style: const TextStyle(color: mutedInk, fontSize: 11)),
        ],
      );
}

class _GroupCard extends StatelessWidget {
  const _GroupCard({
    required this.group,
    required this.resolving,
    required this.onResolve,
  });

  final Map<String, dynamic> group;
  final bool resolving;
  final VoidCallback onResolve;

  @override
  Widget build(BuildContext context) {
    final status = group['status'] as String?;
    final active = status == 'ACTIVE';
    final cause = group['cause'] as String?;
    final tickets = (group['tickets'] as num? ?? 0).toInt();
    final open = (group['openTickets'] as num? ?? 0).toInt();
    final confirmed = (group['confirmed'] as num? ?? 0).toInt();
    final questioned = (group['questioned'] as num? ?? 0).toInt();
    final followUps = (group['followUps'] as num? ?? 0).toInt();
    final sample = (group['sample'] as List? ?? const [])
        .cast<Map<String, dynamic>>();

    return PanelCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(causeIcon(cause), color: causeColor(cause), size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${group['code']} · ${group['causeLabel']}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: ink,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Pill(
                active ? 'Aberto' : 'Encerrado',
                color: incidentStatusColor(status),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Raiz: ${group['rootNodeName']} (${group['rootNodeType']}) · ${group['areaNames']}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: mutedInk, fontSize: 11),
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              SizedBox(
                width: 150,
                height: 150,
                child: CustomPaint(
                  painter: _ClusterPainter(
                    tickets: sample,
                    hub: causeColor(cause),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _Fact(
                      value: formatCount(tickets),
                      label: tickets == 1 ? 'chamado no grupo' : 'chamados no grupo',
                    ),
                    _Fact(
                      value: formatCount(open),
                      label: 'abertos',
                      color: open == 0 ? statusNormal : statusCritical,
                    ),
                    _Fact(
                      value: formatCount((group['affectedCustomers'] as num? ?? 0).toInt()),
                      label: 'clientes afetados',
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(
                          questioned == 0 ? Icons.verified : Icons.report_outlined,
                          size: 15,
                          color: questioned == 0 ? statusNormal : statusAttention,
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            tickets == 0
                                ? 'Sem chamados ainda: clientes já avisados'
                                : 'Triagem conferida: $confirmed de $tickets'
                                    '${questioned > 0 ? ' · $questioned a conferir' : ''}',
                            style: const TextStyle(color: mutedInk, fontSize: 11),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (active)
            FilledButton.icon(
              onPressed: resolving ? null : onResolve,
              icon: resolving
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.build_circle_outlined, size: 18),
              label: Text(
                tickets == 0
                    ? 'Resolver causa raiz'
                    : 'Resolver causa raiz · encerra $tickets chamado${tickets == 1 ? '' : 's'}',
              ),
            )
          else ...[
            Text(
              'Encerrado às ${formatTime(group['resolvedAt'] as String?)}: '
              '${tickets - followUps} de $tickets chamado${tickets == 1 ? '' : 's'} encerrado${tickets == 1 ? '' : 's'} com uma única ação.',
              style: const TextStyle(color: statusNormal, fontSize: 12, fontWeight: FontWeight.w600),
            ),
            if (followUps > 0)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  '$followUps cliente${followUps == 1 ? '' : 's'} ainda offline: chamado${followUps == 1 ? '' : 's'} mantido${followUps == 1 ? '' : 's'} em acompanhamento.',
                  style: const TextStyle(color: statusInvestigating, fontSize: 11),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.value, required this.label, this.color});

  final String value;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 3),
        child: Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: '$value ',
                style: TextStyle(
                  color: color ?? ink,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              TextSpan(
                text: label,
                style: const TextStyle(color: mutedInk, fontSize: 11),
              ),
            ],
          ),
        ),
      );
}

/// Draws the group as a cluster: the root cause in the middle, one dot per ticket
/// on a sunflower spiral around it, linked by a faint line.
class _ClusterPainter extends CustomPainter {
  _ClusterPainter({required this.tickets, required this.hub});

  final List<Map<String, dynamic>> tickets;
  final Color hub;

  static const _golden = 2.399963229728653;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.shortestSide / 2 - 6;
    const hubRadius = 15.0;
    final count = tickets.length;
    final dot = count > 80 ? 3.0 : count > 30 ? 4.0 : 5.0;
    final line = Paint()
      ..color = hub.withValues(alpha: 0.18)
      ..strokeWidth = 1;
    final positions = <Offset>[];
    for (var i = 0; i < count; i++) {
      final t = count == 1 ? 0.6 : math.sqrt((i + 0.5) / count);
      final r = hubRadius + 8 + t * (radius - hubRadius - 8);
      final angle = i * _golden;
      positions.add(center + Offset(math.cos(angle) * r, math.sin(angle) * r));
    }
    for (final position in positions) {
      canvas.drawLine(center, position, line);
    }
    for (var i = 0; i < count; i++) {
      final ticket = tickets[i];
      final color = ticket['verdict'] == 'WRONG_GROUP'
          ? statusAttention
          : ticket['status'] == 'OPEN_IN_GROUP'
              ? statusCritical
              : ticket['status'] == 'FOLLOW_UP'
                  ? statusInvestigating
                  : statusNormal;
      canvas.drawCircle(positions[i], dot, Paint()..color = color);
    }
    canvas.drawCircle(center, hubRadius, Paint()..color = hub);
    canvas.drawCircle(
      center,
      hubRadius + 4,
      Paint()
        ..color = hub.withValues(alpha: 0.25)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_ClusterPainter oldDelegate) =>
      oldDelegate.tickets != tickets || oldDelegate.hub != hub;
}

class _QueueCard extends StatelessWidget {
  const _QueueCard({
    required this.title,
    required this.detail,
    required this.color,
    required this.icon,
    required this.queue,
  });

  final String title;
  final String detail;
  final Color color;
  final IconData icon;
  final Map<String, dynamic> queue;

  @override
  Widget build(BuildContext context) {
    final count = (queue['tickets'] as num? ?? 0).toInt();
    final sample = (queue['sample'] as List? ?? const [])
        .cast<Map<String, dynamic>>();
    return PanelCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    color: ink,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Pill('$count', color: color),
            ],
          ),
          const SizedBox(height: 3),
          Text(detail, style: const TextStyle(color: mutedInk, fontSize: 11)),
          const SizedBox(height: 10),
          if (sample.isEmpty)
            const Text(
              'Nenhum chamado nesta fila.',
              style: TextStyle(color: mutedInk, fontSize: 12),
            )
          else
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final ticket in sample.take(24))
                  Tooltip(
                    message: 'Contato às ${formatTime(ticket['occurredAt'] as String?)}'
                        '${ticket['verdict'] == 'MISSED_GROUP' ? ' · cliente estava em falha massiva' : ''}',
                    child: Pill(
                      ticket['customerId'] as String? ?? '—',
                      color: ticket['verdict'] == 'MISSED_GROUP' ? statusCritical : color,
                    ),
                  ),
                if (count > 24)
                  Pill('+${formatCount(count - 24)}', color: mutedInk),
              ],
            ),
        ],
      ),
    );
  }
}

class _Grid extends StatelessWidget {
  const _Grid({required this.children, required this.minTileWidth});

  final List<Widget> children;
  final double minTileWidth;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          const gap = 10.0;
          final width = constraints.maxWidth;
          final columns = math.max(1, ((width + gap) / (minTileWidth + gap)).floor());
          final tileWidth = (width - gap * (columns - 1)) / columns;
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (final child in children) SizedBox(width: tileWidth, child: child),
            ],
          );
        },
      );
}
