import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import 'widgets.dart';

/// Post-demo extra "Central SignalX": simulated WhatsApp-style conversations
/// between synthetic customers and the support desk. Customers who contact the
/// operator (from the simulator or typed here) get an answer built from the
/// same facts as the Atendimento screen; Claude writes the text when enabled.
class CentralView extends StatefulWidget {
  const CentralView({required this.api, super.key});

  final ApiClient api;

  @override
  State<CentralView> createState() => _CentralViewState();
}

class _CentralViewState extends State<CentralView> with Polling {
  final _customer = TextEditingController();
  final _text = TextEditingController();
  final _update = TextEditingController();
  Map<String, dynamic>? _feed;
  List<Map<String, dynamic>> _suggestions = const [];
  String? _error;
  bool _sending = false;
  bool _informing = false;

  /// Incident whose conversations are shown (null: all of them).
  String? _incidentId;

  @override
  void dispose() {
    _customer.dispose();
    _text.dispose();
    _update.dispose();
    super.dispose();
  }

  @override
  Future<void> refresh() async {
    final selected = _incidentId;
    try {
      final feed = await widget.api.get(selected == null
          ? '/api/central/feed'
          : '/api/central/feed?incidentId=$selected') as Map<String, dynamic>;
      final suggestions =
          (await widget.api.get('/api/portal/suggestions') as List)
              .cast<Map<String, dynamic>>();
      // A poll started before the filter changed must not overwrite it.
      if (mounted && selected == _incidentId) {
        setState(() {
          _feed = feed;
          _suggestions = suggestions;
          _error = null;
        });
      }
    } on Exception catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  Future<void> _send({required bool persona}) async {
    final id = _customer.text.trim();
    if (id.isEmpty) {
      setState(() => _error = 'Informe o código de um cliente (ex.: 42).');
      return;
    }
    setState(() => _sending = true);
    try {
      await widget.api.post('/api/central/customers/$id/messages', {
        'text': persona ? '' : _text.text.trim(),
      });
      _text.clear();
      await refresh();
    } on Exception catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _select(String? incidentId) {
    if (incidentId == _incidentId) return;
    setState(() => _incidentId = incidentId);
    refresh();
  }

  /// The team informs the agents: the text goes to the incident timeline and
  /// is relayed to every open conversation of the incident.
  Future<void> _inform() async {
    final id = _incidentId;
    final text = _update.text.trim();
    if (id == null) return;
    final messenger = ScaffoldMessenger.of(context);
    if (text.length < 3) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Escreva a atualização para os agentes.')),
      );
      return;
    }
    setState(() => _informing = true);
    try {
      final result = await widget.api.post(
        '/api/central/incidents/$id/updates',
        {'text': text},
      ) as Map<String, dynamic>;
      _update.clear();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            result['message'] as String? ?? 'Atualização enviada aos agentes.',
          ),
        ),
      );
      // The agents relay it on their next pass (well under a second).
      await Future<void>.delayed(const Duration(milliseconds: 700));
      await refresh();
    } on Exception catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(error.toString())));
    } finally {
      if (mounted) setState(() => _informing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final feed = _feed;
    final stats = (feed?['stats'] as Map?)?.cast<String, dynamic>() ?? const {};
    final conversations =
        (feed?['conversations'] as List? ?? const []).cast<Map<String, dynamic>>();
    final aiActive = feed?['aiActive'] == true;
    final incidents =
        (feed?['incidents'] as List? ?? const []).cast<Map<String, dynamic>>();
    Map<String, dynamic>? selected;
    for (final incident in incidents) {
      if (incident['incidentId'] == _incidentId) selected = incident;
    }
    final kept = (feed?['keptConversations'] as num?)?.toInt() ?? 0;
    final localAgent =
        (feed?['localAgent'] as Map?)?.cast<String, dynamic>() ?? const {};
    final localAgentOn = localAgent['enabled'] == true;
    final localAgentConnected = localAgent['connected'] == true;
    return ListView(
      padding: const EdgeInsets.all(22),
      children: [
        if (_error != null) ErrorBanner(_error!, onRetry: refresh, quiet: true),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          runSpacing: 6,
          children: [
            Text(
              'CENTRAL SIGNALX · EXTRA PÓS-DEMO',
              style: TextStyle(
                color: accent,
                fontSize: 12,
                letterSpacing: 0.6,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(width: 8),
            Pill(
              aiActive
                  ? 'IA ativa · ${feed?['agentModel'] ?? ''}'
                  : 'Modelos fixos (IA desligada)',
              color: aiActive ? statusNormal : mutedInk,
            ),
            // Demo-only bridge: Claude on the presenter's PC adds a follow-up.
            if (localAgentOn) ...[
              const SizedBox(width: 8),
              Pill(
                localAgentConnected
                    ? 'Agente local: conectado · ${localAgent['replies'] ?? 0} respostas'
                    : 'Agente local: desligado',
                color: localAgentConnected ? statusNormal : mutedInk,
              ),
            ],
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Clientes falando com a central',
          style: TextStyle(
            color: ink,
            fontSize: 23,
            height: 1.12,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          'Conversas simuladas no estilo WhatsApp. Quem escreve são clientes fictícios do simulador (ou você, '
          'abaixo). Todo cliente é respondido na hora, mesmo no pico: a resposta usa só os fatos do sistema — '
          'falha massiva, queda isolada, em análise ou conexão normal, com ocorrência, previsão e equipe acionada. '
          'Com a IA ligada, o Claude redige só algumas conversas por minuto; as demais usam modelos fixos.',
          style: TextStyle(color: mutedInk, fontSize: 12),
        ),
        const SizedBox(height: 14),
        _PeakStrip(stats: stats, aiActive: aiActive),
        const SizedBox(height: 14),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            _stat('Conversas', stats['conversations'], Icons.forum_outlined,
                accent),
            _stat('Falha massiva', stats['massive'], Icons.warning_amber,
                statusCritical),
            _stat('Queda isolada', stats['isolated'], Icons.router,
                statusAttention),
            _stat('Já tinham o SMS', stats['noticedBefore'], Icons.sms_outlined,
                statusNormal),
            _stat('Textos pela IA', stats['aiMessages'], Icons.auto_awesome,
                accent),
          ],
        ),
        if (incidents.isNotEmpty) ...[
          const SizedBox(height: 14),
          _IncidentDesk(
            incidents: incidents,
            selectedId: _incidentId,
            selected: selected,
            total: (stats['openConversations'] as num?)?.toInt() ?? 0,
            controller: _update,
            sending: _informing,
            onSelect: _select,
            onInform: _inform,
          ),
        ],
        const SizedBox(height: 14),
        _Composer(
          customer: _customer,
          text: _text,
          suggestions: _suggestions,
          sending: _sending,
          onPick: (id) => setState(() => _customer.text = id),
          onSend: () => _send(persona: false),
          onPersona: () => _send(persona: true),
        ),
        const SizedBox(height: 14),
        if (feed == null)
          const Center(child: CircularProgressIndicator())
        else if (conversations.isEmpty)
          const EmptyState(
            title: 'Nenhuma conversa ainda',
            detail:
                'Injete uma falha no Simulador ou escreva como um cliente acima.',
            icon: Icons.forum_outlined,
          )
        else ...[
          if (kept > conversations.length)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'Mostrando as ${conversations.length} conversas mais recentes'
                '${selected == null ? '' : ' de ${selected['code'] ?? 'esta ocorrência'}'}. '
                'Os contadores acima incluem todas.',
                style: TextStyle(color: mutedInk, fontSize: 12),
              ),
            ),
          Wrap(
            spacing: 14,
            runSpacing: 14,
            children: [
              for (final conversation in conversations)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 360),
                  child: _ConversationCard(conversation),
                ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _stat(String label, Object? value, IconData icon, Color color) =>
      SizedBox(
        width: 190,
        child: StatTile(
          label: label,
          value: '${value ?? 0}',
          icon: icon,
          color: color,
        ),
      );
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.customer,
    required this.text,
    required this.suggestions,
    required this.sending,
    required this.onPick,
    required this.onSend,
    required this.onPersona,
  });

  final TextEditingController customer;
  final TextEditingController text;
  final List<Map<String, dynamic>> suggestions;
  final bool sending;
  final ValueChanged<String> onPick;
  final VoidCallback onSend;
  final VoidCallback onPersona;

  @override
  Widget build(BuildContext context) => PanelCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SectionHeading(
              'Escrever como um cliente',
              detail:
                  'Digite a mensagem, ou deixe o perfil do cliente escrever por você.',
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 160,
                  child: TextField(
                    controller: customer,
                    decoration: const InputDecoration(
                      labelText: 'Cliente (ex.: 42)',
                      isDense: true,
                    ),
                  ),
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 380),
                  child: TextField(
                    controller: text,
                    maxLength: 280,
                    decoration: const InputDecoration(
                      labelText: 'Mensagem (opcional)',
                      isDense: true,
                      counterText: '',
                    ),
                    onSubmitted: (_) {
                      if (!sending) onSend();
                    },
                  ),
                ),
                FilledButton.icon(
                  onPressed: sending ? null : onSend,
                  icon: sending
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.send, size: 16),
                  label: const Text('Enviar'),
                ),
                OutlinedButton.icon(
                  onPressed: sending ? null : onPersona,
                  icon: const Icon(Icons.person_outline, size: 16),
                  label: const Text('O cliente escreve'),
                ),
              ],
            ),
            if (suggestions.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final suggestion in suggestions)
                    ActionChip(
                      label: Text(
                        '${suggestion['name']} · ${suggestion['hint']}',
                        style: const TextStyle(fontSize: 12),
                      ),
                      onPressed: () =>
                          onPick(suggestion['customerId'] as String? ?? ''),
                    ),
                ],
              ),
            ],
          ],
        ),
      );
}

/// "0,02 s", "1,4 s", "2 min 05 s".
String _seconds(num? value) {
  if (value == null) return '—';
  if (value < 10) {
    return '${value.toStringAsFixed(value < 1 ? 2 : 1).replaceAll('.', ',')} s';
  }
  return formatSeconds(value);
}

String _deskStatus(String? status) => switch (status) {
      'ROOT_CAUSE_FIXED' => 'causa corrigida',
      'CLOSED' => 'encerrada',
      _ => 'em andamento',
    };

Color _deskColor(String? status) => switch (status) {
      'ROOT_CAUSE_FIXED' => statusInvestigating,
      'CLOSED' => statusNormal,
      _ => statusCritical,
    };

/// Live counters of the peak: everyone answered at once, nobody waiting.
class _PeakStrip extends StatelessWidget {
  const _PeakStrip({required this.stats, required this.aiActive});

  final Map<String, dynamic> stats;
  final bool aiActive;

  int _int(String key) => (stats[key] as num?)?.toInt() ?? 0;

  @override
  Widget build(BuildContext context) {
    final answered = _int('conversations');
    final queue = _int('queueWaiting');
    final ai = _int('aiConversations');
    final open = _int('openConversations');
    final closed = _int('closedConversations');
    final relayed = _int('updatesRelayed');
    return PanelCard(
      color: accentWash,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 18,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _Figure(
                icon: Icons.support_agent,
                value: formatCount(answered),
                label: answered == 1
                    ? 'cliente atendido agora'
                    : 'clientes atendidos agora',
                color: accent,
              ),
              _Figure(
                icon: Icons.bolt,
                value: _seconds(stats['avgFirstResponseSeconds'] as num?),
                label: 'resposta média',
                color: accent,
              ),
              _Figure(
                icon: Icons.hourglass_empty,
                value: formatCount(queue),
                label: 'na fila',
                color: queue == 0 ? statusNormal : statusAttention,
              ),
              _Figure(
                icon: Icons.auto_awesome,
                value: formatCount(ai),
                label: aiActive ? 'pela IA' : 'pela IA (desligada)',
                color: aiActive ? accent : mutedInk,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Máx. ${_seconds(stats['maxFirstResponseSeconds'] as num?)} entre ler a mensagem e responder · '
            'contato → resposta ${_seconds(stats['avgSinceContactSeconds'] as num?)} '
            '(inclui a espera para correlacionar a falha) · '
            '${plural(open, 'conversa aberta', 'conversas abertas')} · '
            '${plural(closed, 'encerrada', 'encerradas')} · '
            '${plural(relayed, 'atualização repassada', 'atualizações repassadas')} pelos agentes',
            style: TextStyle(color: mutedInk, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure({
    required this.icon,
    required this.value,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 6),
          Text(
            value,
            style: TextStyle(
              color: color,
              fontSize: 19,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(width: 5),
          Text(label, style: TextStyle(color: ink, fontSize: 12)),
        ],
      );
}

/// Conversations grouped by incident, and the box where the team informs
/// the agents of the selected incident.
class _IncidentDesk extends StatelessWidget {
  const _IncidentDesk({
    required this.incidents,
    required this.selectedId,
    required this.selected,
    required this.total,
    required this.controller,
    required this.sending,
    required this.onSelect,
    required this.onInform,
  });

  final List<Map<String, dynamic>> incidents;
  final String? selectedId;
  final Map<String, dynamic>? selected;
  final int total;
  final TextEditingController controller;
  final bool sending;
  final ValueChanged<String?> onSelect;
  final VoidCallback onInform;

  @override
  Widget build(BuildContext context) {
    final incident = selected;
    final open = (incident?['openConversations'] as num?)?.toInt() ?? 0;
    final closed = incident?['status'] == 'CLOSED';
    final lastUpdate = incident?['lastUpdate'] as String?;
    return PanelCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeading(
            'Atendimentos por ocorrência',
            detail:
                'Escolha uma ocorrência para ver só as conversas dela e informar os agentes.',
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              ChoiceChip(
                label: Text(
                  'Todas · ${plural(total, 'aberta', 'abertas')}',
                  style: const TextStyle(fontSize: 12),
                ),
                selected: selectedId == null,
                onSelected: (_) => onSelect(null),
                visualDensity: VisualDensity.compact,
              ),
              for (final item in incidents)
                ChoiceChip(
                  avatar: Icon(
                    Icons.circle,
                    size: 10,
                    color: _deskColor(item['status'] as String?),
                  ),
                  label: Text(
                    '${item['code'] ?? 'Ocorrência'} · '
                    '${plural((item['openConversations'] as num?)?.toInt() ?? 0, 'aberta', 'abertas')} · '
                    '${_deskStatus(item['status'] as String?)}',
                    style: const TextStyle(fontSize: 12),
                  ),
                  selected: selectedId == item['incidentId'],
                  onSelected: (_) => onSelect(item['incidentId'] as String?),
                  visualDensity: VisualDensity.compact,
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (incident == null)
            Text(
              'Selecione uma ocorrência acima para informar os agentes.',
              style: TextStyle(color: mutedInk, fontSize: 12),
            )
          else ...[
            Text(
              'Informar os agentes · ${incident['code'] ?? ''}'
              '${incident['causeLabel'] == null ? '' : ' · ${incident['causeLabel']}'}',
              style: TextStyle(
                color: ink,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              closed
                  ? 'Ocorrência encerrada: os clientes já receberam a mensagem de normalização.'
                  : 'A atualização entra na linha do tempo e os agentes a repassam na hora para '
                      '${plural(open, 'conversa aberta', 'conversas abertas')} desta ocorrência.',
              style: TextStyle(color: mutedInk, fontSize: 12),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: TextField(
                    controller: controller,
                    enabled: !closed,
                    maxLength: 240,
                    decoration: const InputDecoration(
                      labelText:
                          'Atualização da equipe (ex.: equipe já está no local)',
                      isDense: true,
                      counterText: '',
                    ),
                    onSubmitted: (_) {
                      if (!sending && !closed) onInform();
                    },
                  ),
                ),
                FilledButton.icon(
                  onPressed: sending || closed ? null : onInform,
                  icon: sending
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.campaign_outlined, size: 16),
                  label: const Text('Informar os agentes'),
                ),
              ],
            ),
            if (lastUpdate != null) ...[
              const SizedBox(height: 8),
              Text(
                'Última atualização (${formatTime(incident['lastUpdateAt'] as String?)}): $lastUpdate',
                style: TextStyle(color: mutedInk, fontSize: 12),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

String _situationLabel(String? situation) => switch (situation) {
      'MASSIVE_INCIDENT' => 'Falha massiva',
      'ISOLATED_OUTAGE' => 'Queda isolada',
      'UNDER_ANALYSIS' => 'Em análise',
      _ => 'Conexão normal',
    };

class _ConversationCard extends StatelessWidget {
  const _ConversationCard(this.conversation);

  final Map<String, dynamic> conversation;

  @override
  Widget build(BuildContext context) {
    final facts =
        (conversation['facts'] as Map?)?.cast<String, dynamic>() ?? const {};
    final lines =
        (conversation['lines'] as List? ?? const []).cast<Map<String, dynamic>>();
    final situation = facts['situation'] as String?;
    final code = facts['incidentCode'] as String?;
    return PanelCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: accentFill,
              borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
            ),
            child: Row(
              children: [
                const CircleAvatar(
                  radius: 14,
                  backgroundColor: Colors.white24,
                  child: Icon(Icons.person, size: 16, color: Colors.white),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${facts['customerName'] ?? facts['customerId']}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        '${conversation['persona']} · ${facts['area'] ?? ''}'
                        '${conversation['source'] == 'MANUAL' ? ' · digitado' : ''}',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
            child: Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                Pill(
                  _situationLabel(situation),
                  color: situationColor(situation),
                ),
                if (code != null) Pill(code, color: statusCritical),
                if (conversation['status'] == 'CLOSED')
                  Pill('Encerrada', color: statusNormal),
                if (conversation['firstResponseSeconds'] is num)
                  Pill(
                    'respondida em '
                    '${_seconds(conversation['firstResponseSeconds'] as num)}',
                    color: mutedInk,
                  ),
              ],
            ),
          ),
          Container(
            color: pageBackground,
            margin: const EdgeInsets.all(10),
            padding: const EdgeInsets.all(8),
            child: Column(
              children: [for (final line in lines) _ChatLine(line)],
            ),
          ),
        ],
      ),
    );
  }
}

class _ChatLine extends StatelessWidget {
  const _ChatLine(this.line);

  final Map<String, dynamic> line;

  @override
  Widget build(BuildContext context) {
    final from = line['from'] as String?;
    final customer = from == 'CUSTOMER';
    final sms = from == 'SMS';
    final author = switch (from) {
      'CUSTOMER' => 'Cliente',
      'SMS' => 'SMS automático (simulado)',
      _ => 'Central SignalX',
    };
    final localAgent = line['source'] == 'LOCAL_AGENT';
    final ai = localAgent
        ? ' · Claude (agente local)'
        : line['ai'] == true
            ? ' · IA'
            : '';
    return Align(
      alignment: customer ? Alignment.centerLeft : Alignment.centerRight,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 280),
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: customer
              ? panelCard
              : sms
                  ? statusInvestigating.withValues(alpha: 0.12)
                  : accent.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: panelBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$author$ai',
              style: TextStyle(
                color: sms ? statusInvestigating : accent,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              line['text'] as String? ?? '',
              style: TextStyle(color: ink, fontSize: 12),
            ),
            const SizedBox(height: 2),
            Text(
              formatTime(line['at'] as String?),
              style: TextStyle(color: mutedInk, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}
