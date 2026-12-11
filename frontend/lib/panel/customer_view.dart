import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import 'widgets.dart';

/// Simulated customer view: pick a synthetic customer, open a ticket and watch
/// the triage and follow-up agents answer it. Lets the judges act as customers.
class CustomerView extends StatefulWidget {
  const CustomerView({required this.api, super.key});

  final ApiClient api;

  @override
  State<CustomerView> createState() => _CustomerViewState();
}

class _CustomerViewState extends State<CustomerView> with Polling {
  final _input = TextEditingController();
  String? _customerId;
  Map<String, dynamic>? _view;
  List<Map<String, dynamic>> _suggestions = const [];
  String? _error;
  bool _sending = false;

  @override
  Duration get pollEvery => const Duration(seconds: 2);

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  @override
  Future<void> refresh() async {
    try {
      final suggestions =
          (await widget.api.get('/api/portal/suggestions') as List)
              .cast<Map<String, dynamic>>();
      Map<String, dynamic>? view;
      if (_customerId != null) {
        view = await widget.api.get('/api/portal/customers/$_customerId')
            as Map<String, dynamic>;
      }
      if (mounted) {
        setState(() {
          _suggestions = suggestions;
          if (_customerId != null) _view = view;
          _error = null;
        });
      }
    } on Exception catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  Future<void> _select(String id) async {
    final value = id.trim();
    if (value.isEmpty) return;
    setState(() {
      _customerId = value;
      _view = null;
    });
    await refresh();
  }

  Future<void> _openTicket() async {
    final id = _view?['customerId'] as String?;
    if (id == null) return;
    setState(() => _sending = true);
    try {
      await widget.api.post('/api/portal/customers/$id/contact');
      await Future<void>.delayed(const Duration(milliseconds: 700));
      await refresh();
    } on Exception catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final picker = _Picker(
      input: _input,
      suggestions: _suggestions,
      selected: _customerId,
      onSelect: _select,
    );
    final phone = _Phone(
      view: _view,
      loading: _customerId != null && _view == null && _error == null,
      sending: _sending,
      onOpenTicket: _openTicket,
    );
    return ListView(
      padding: const EdgeInsets.all(22),
      children: [
        if (_error != null) ErrorBanner(_error!, onRetry: refresh, quiet: true),
        Text(
          'VISÃO DO CLIENTE (SIMULADA)',
          style: TextStyle(
            color: accent,
            fontSize: 12,
            letterSpacing: 0.6,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'O que o cliente vê',
          style: TextStyle(
            color: ink,
            fontSize: 23,
            height: 1.12,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          'Escolha um cliente fictício e abra um chamado: o agente de triagem vincula o chamado à causa raiz e '
          'o agente de acompanhamento responde e avisa quando o serviço volta. Clientes e mensagens são simulados.',
          style: TextStyle(color: mutedInk, fontSize: 12),
        ),
        const SizedBox(height: 14),
        if (wide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 320, child: picker),
              const SizedBox(width: 18),
              Expanded(
                child: Align(
                  alignment: Alignment.topLeft,
                  child: SizedBox(width: 400, child: phone),
                ),
              ),
            ],
          )
        else ...[
          picker,
          const SizedBox(height: 14),
          phone,
        ],
      ],
    );
  }
}

class _Picker extends StatelessWidget {
  const _Picker({
    required this.input,
    required this.suggestions,
    required this.selected,
    required this.onSelect,
  });

  final TextEditingController input;
  final List<Map<String, dynamic>> suggestions;
  final String? selected;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) => PanelCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SectionHeading(
              'Entrar como cliente',
              detail: 'Código do cliente (ex.: CLI-00042 ou 42)',
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: input,
                    decoration: const InputDecoration(
                      isDense: true,
                      hintText: 'CLI-00042',
                      border: OutlineInputBorder(),
                    ),
                    onSubmitted: onSelect,
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: () => onSelect(input.text),
                  child: const Text('Entrar'),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              'Sugestões',
              style: TextStyle(
                color: ink,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              'Injete uma falha no Simulador para ver clientes afetados aqui.',
              style: TextStyle(color: mutedInk, fontSize: 12),
            ),
            const SizedBox(height: 8),
            for (final suggestion in suggestions)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: _SuggestionTile(
                  suggestion: suggestion,
                  selected: suggestion['customerId'] == selected,
                  onTap: () {
                    input.text = suggestion['customerId'] as String;
                    onSelect(input.text);
                  },
                ),
              ),
          ],
        ),
      );
}

class _SuggestionTile extends StatelessWidget {
  const _SuggestionTile({
    required this.suggestion,
    required this.selected,
    required this.onTap,
  });

  final Map<String, dynamic> suggestion;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final affected = (suggestion['hint'] as String? ?? '').startsWith('Afetado');
    return Material(
      color: selected ? accentSoft : pageBackground,
      borderRadius: BorderRadius.circular(6),
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            children: [
              Icon(
                affected ? Icons.wifi_off : Icons.wifi,
                size: 16,
                color: affected ? statusCritical : statusNormal,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${suggestion['customerId']} · ${suggestion['name']}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: ink,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      '${suggestion['hint']} · ${suggestion['area']}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: mutedInk, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Phone extends StatelessWidget {
  const _Phone({
    required this.view,
    required this.loading,
    required this.sending,
    required this.onOpenTicket,
  });

  final Map<String, dynamic>? view;
  final bool loading;
  final bool sending;
  final VoidCallback onOpenTicket;

  @override
  Widget build(BuildContext context) {
    final data = view;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        // Device bezel: stays dark in both themes, like a real phone.
        color: lightPalette.ink,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Container(
        height: 640,
        decoration: BoxDecoration(
          color: pageBackground,
          borderRadius: BorderRadius.circular(20),
        ),
        clipBehavior: Clip.antiAlias,
        child: data == null
            ? Center(
                child: loading
                    ? const CircularProgressIndicator()
                    : Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'Escolha um cliente para ver o app dele.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: mutedInk, fontSize: 12),
                        ),
                      ),
              )
            : _PhoneContent(
                data: data,
                sending: sending,
                onOpenTicket: onOpenTicket,
              ),
      ),
    );
  }
}

class _PhoneContent extends StatelessWidget {
  const _PhoneContent({
    required this.data,
    required this.sending,
    required this.onOpenTicket,
  });

  final Map<String, dynamic> data;
  final bool sending;
  final VoidCallback onOpenTicket;

  @override
  Widget build(BuildContext context) {
    final offline = data['offline'] == true;
    final chat = (data['chat'] as List? ?? const []).cast<Map<String, dynamic>>();
    final tickets =
        (data['tickets'] as List? ?? const []).cast<Map<String, dynamic>>();
    final group = data['activeGroupCode'] as String?;
    final estimate = data['restorationLabel'] as String?;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          color: accentFill,
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Olá, ${data['name']}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                '${data['customerId']} · ${data['area']}',
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
              const SizedBox(height: 10),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: panelCard,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Icon(
                      offline ? Icons.wifi_off : Icons.wifi,
                      color: offline ? statusCritical : statusNormal,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            offline ? 'Sem conexão' : 'Internet funcionando',
                            style: TextStyle(
                              color: offline ? statusCritical : statusNormal,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (group != null)
                            Text(
                              'Falha $group já identificada${estimate == null ? '' : ' · $estimate'}',
                              style: TextStyle(
                                color: mutedInk,
                                fontSize: 12,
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
        ),
        if (tickets.isNotEmpty)
          Container(
            color: panelCard,
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: Row(
              children: [
                Icon(Icons.confirmation_number_outlined,
                    size: 16, color: mutedInk),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Chamado: ${tickets.first['statusLabel']}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: _ticketColor(tickets.first['status'] as String?),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        Expanded(
          child: chat.isEmpty
              ? Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'Nenhuma mensagem ainda.',
                      style: TextStyle(color: mutedInk, fontSize: 12),
                    ),
                  ),
                )
              : ListView(
                  reverse: true,
                  padding: const EdgeInsets.all(10),
                  children: [
                    for (final message in chat.reversed) _Bubble(message),
                  ],
                ),
        ),
        Container(
          color: panelCard,
          padding: const EdgeInsets.all(10),
          child: FilledButton.icon(
            onPressed: sending ? null : onOpenTicket,
            icon: sending
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.support_agent, size: 18),
            label: const Text('Abrir chamado: estou sem internet'),
          ),
        ),
      ],
    );
  }
}

Color _ticketColor(String? status) => switch (status) {
      'OPEN_IN_GROUP' || 'OPEN_INDIVIDUAL' => statusCritical,
      'FOLLOW_UP' || 'IN_TRIAGE' => statusInvestigating,
      _ => statusNormal,
    };

class _Bubble extends StatelessWidget {
  const _Bubble(this.message);

  final Map<String, dynamic> message;

  @override
  Widget build(BuildContext context) {
    final mine = message['from'] == 'CUSTOMER';
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 300),
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: mine ? accentFill : panelCard,
          borderRadius: BorderRadius.circular(10),
          border: mine ? null : Border.all(color: panelBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!mine)
              Text(
                'Agente SignalX · ${message['channel']}',
                style: TextStyle(
                  color: accent,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            Text(
              message['text'] as String? ?? '',
              style: TextStyle(
                color: mine ? Colors.white : ink,
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              formatTime(message['at'] as String?),
              style: TextStyle(
                color: mine ? Colors.white70 : mutedInk,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
