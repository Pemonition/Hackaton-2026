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
  Map<String, dynamic>? _feed;
  List<Map<String, dynamic>> _suggestions = const [];
  String? _error;
  bool _sending = false;

  @override
  void dispose() {
    _customer.dispose();
    _text.dispose();
    super.dispose();
  }

  @override
  Future<void> refresh() async {
    try {
      final feed =
          await widget.api.get('/api/central/feed') as Map<String, dynamic>;
      final suggestions =
          (await widget.api.get('/api/portal/suggestions') as List)
              .cast<Map<String, dynamic>>();
      if (mounted) {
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

  @override
  Widget build(BuildContext context) {
    final feed = _feed;
    final stats = (feed?['stats'] as Map?)?.cast<String, dynamic>() ?? const {};
    final conversations =
        (feed?['conversations'] as List? ?? const []).cast<Map<String, dynamic>>();
    final aiActive = feed?['aiActive'] == true;
    return ListView(
      padding: const EdgeInsets.all(22),
      children: [
        if (_error != null) ErrorBanner(_error!, onRetry: refresh, quiet: true),
        Row(
          children: [
            const Text(
              'CENTRAL SIGNALX · EXTRA PÓS-DEMO',
              style: TextStyle(
                color: accent,
                fontSize: 9,
                letterSpacing: 1.1,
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
          ],
        ),
        const SizedBox(height: 4),
        const Text(
          'Clientes falando com a central',
          style: TextStyle(
            color: ink,
            fontSize: 23,
            height: 1.12,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 3),
        const Text(
          'Conversas simuladas no estilo WhatsApp. Quem escreve são clientes fictícios do simulador (ou você, '
          'abaixo). A resposta usa só os fatos do sistema — falha massiva, queda isolada, em análise ou '
          'conexão normal, com ocorrência e previsão. Com a IA ligada, o Claude apenas redige o texto.',
          style: TextStyle(color: mutedInk, fontSize: 11),
        ),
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
        else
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
                        style: const TextStyle(fontSize: 11),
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
            decoration: const BoxDecoration(
              color: accent,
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
                          fontSize: 10,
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
    final ai = line['ai'] == true ? ' · IA' : '';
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
                fontSize: 10,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              line['text'] as String? ?? '',
              style: const TextStyle(color: ink, fontSize: 12),
            ),
            const SizedBox(height: 2),
            Text(
              formatTime(line['at'] as String?),
              style: const TextStyle(color: mutedInk, fontSize: 9),
            ),
          ],
        ),
      ),
    );
  }
}
