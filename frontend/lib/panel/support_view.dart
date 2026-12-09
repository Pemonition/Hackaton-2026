import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import 'widgets.dart';

/// Support desk: check whether a customer is linked to an active incident and what to tell them.
class SupportView extends StatefulWidget {
  const SupportView({required this.api, super.key});

  final ApiClient api;

  @override
  State<SupportView> createState() => _SupportViewState();
}

class _SupportViewState extends State<SupportView> {
  final _query = TextEditingController();
  Map<String, dynamic>? _result;
  List<String> _examples = [];
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadExamples();
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _loadExamples() async {
    try {
      final active = await widget.api.get('/api/incidents?status=active&limit=3') as List<dynamic>;
      final examples = <String>[];
      for (final incident in active.cast<Map<String, dynamic>>()) {
        final detail = await widget.api.get('/api/incidents/${incident['id']}') as Map<String, dynamic>;
        examples.addAll((detail['customers'] as List<dynamic>).take(2).map((c) => c['customerId'] as String));
      }
      if (mounted) setState(() => _examples = examples);
    } on Exception {
      // Examples are a convenience only.
    }
  }

  Future<void> _lookup([String? value]) async {
    final id = (value ?? _query.text).trim();
    if (id.isEmpty) return;
    _query.text = id;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await widget.api.get('/api/support/customers/${Uri.encodeComponent(id)}') as Map<String, dynamic>;
      if (mounted) setState(() => _result = result);
    } on Exception catch (error) {
      if (mounted) {
        setState(() {
          _result = null;
          _error = error.toString();
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(20), children: [
        Text('Consulta do atendimento', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 6),
        const Text('Digite o código do cliente (ex.: 42 ou CLI-00042) para saber se ele está em um incidente ativo e qual mensagem repassar.',
            style: TextStyle(color: Colors.white60)),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(
            child: TextField(
              controller: _query,
              decoration: const InputDecoration(labelText: 'Cliente', prefixIcon: Icon(Icons.person_search)),
              onSubmitted: _lookup,
            ),
          ),
          const SizedBox(width: 12),
          FilledButton.icon(
            onPressed: _busy ? null : _lookup,
            icon: const Icon(Icons.search),
            label: const Padding(padding: EdgeInsets.all(12), child: Text('Consultar')),
          ),
        ]),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          const Text('Exemplos:', style: TextStyle(color: Colors.white60)),
          for (final example in _examples) ActionChip(label: Text(example), onPressed: () => _lookup(example)),
          ActionChip(label: const Text('CLI-00007'), onPressed: () => _lookup('CLI-00007')),
          IconButton(tooltip: 'Atualizar exemplos', onPressed: _loadExamples, icon: const Icon(Icons.refresh, size: 18)),
        ]),
        const SizedBox(height: 16),
        if (_error != null) ErrorBanner(_error!),
        if (_result != null) _ResultCard(result: _result!),
      ]);
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({required this.result});

  final Map<String, dynamic> result;

  @override
  Widget build(BuildContext context) {
    final situation = result['situation'] as String;
    final (color, title) = switch (situation) {
      'MASSIVE_INCIDENT' => (Colors.orangeAccent, 'Cliente vinculado a incidente ativo'),
      'ISOLATED_OUTAGE' => (Colors.redAccent, 'Queda isolada: atendimento individual'),
      'UNDER_ANALYSIS' => (Colors.amber, 'Queda recente em análise'),
      _ => (Colors.greenAccent, 'Conexão normal'),
    };
    final incident = result['activeIncident'] as Map<String, dynamic>?;
    final notices = result['recentNotices'] as List<dynamic>;
    final message = result['messageToRelay'] as String;
    return Card(
      color: panelCard,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.circle, color: color, size: 14),
            const SizedBox(width: 10),
            Expanded(child: Text(title, style: Theme.of(context).textTheme.titleLarge?.copyWith(color: color))),
            if (incident != null) Pill('${incident['code']}', color: color),
          ]),
          const SizedBox(height: 12),
          Text('${result['customerId']} · ${result['name']} · ${result['phone']}'),
          Text('Área ${result['area']} · ${result['cto']} · ${result['pon']} · ${result['olt']}',
              style: const TextStyle(color: Colors.white60)),
          if (result['offline'] == true)
            Text('Sem conexão desde ${formatTime(result['offlineSince'] as String?)} (${result['offlineReason']})',
                style: const TextStyle(color: Colors.white60)),
          const SizedBox(height: 16),
          Row(children: [
            Text('Mensagem para repassar', style: Theme.of(context).textTheme.titleMedium),
            const Spacer(),
            TextButton.icon(
              onPressed: () => Clipboard.setData(ClipboardData(text: message)),
              icon: const Icon(Icons.copy, size: 16),
              label: const Text('Copiar'),
            ),
          ]),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.05), borderRadius: BorderRadius.circular(10)),
            child: SelectableText(message),
          ),
          if (notices.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text('Avisos recebidos pelo cliente', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 6),
            for (final notice in notices.cast<Map<String, dynamic>>())
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(notice['kind'] == 'START' ? Icons.campaign : Icons.check_circle,
                    color: notice['kind'] == 'START' ? Colors.orangeAccent : Colors.greenAccent),
                title: Text('${notice['kind'] == 'START' ? 'Início da falha' : 'Normalização'} · ${notice['channel']}'),
                subtitle: Text(formatTime(notice['sentAt'] as String?)),
              ),
          ],
        ]),
      ),
    );
  }
}
