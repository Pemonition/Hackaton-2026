import 'dart:async';

import 'package:flutter/services.dart';

import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import 'widgets.dart';

/// Support desk lookup: status, incident link and the message to relay.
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
  bool _searched = false;
  String? _error;
  DateTime? _resultFetchedAt;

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
      final active = await widget.api.get(
        '/api/incidents?status=active&limit=3',
      ) as List<dynamic>;
      final examples = <String>[];
      for (final incident in active.cast<Map<String, dynamic>>()) {
        final detail = await widget.api.get(
          '/api/incidents/${incident['id']}',
        ) as Map<String, dynamic>;
        examples.addAll(
          (detail['customers'] as List<dynamic>)
              .take(2)
              .map((c) => c['customerId'] as String),
        );
      }
      if (mounted) setState(() => _examples = examples.toSet().toList());
    } on Exception {
      // Examples are a convenience only.
    }
  }

  Future<void> _lookup([String? value]) async {
    final id = (value ?? _query.text).trim();
    if (id.isEmpty || _busy) return;
    _query.text = id;
    setState(() {
      _busy = true;
      _searched = true;
      _result = null;
      _resultFetchedAt = null;
      _error = null;
    });
    try {
      final result = await widget.api.get(
        '/api/support/customers/${Uri.encodeComponent(id)}',
      ) as Map<String, dynamic>;
      final activeIncident = result['activeIncident'] as Map<String, dynamic>?;
      if (activeIncident != null) {
        result['activeIncidentDetail'] = await widget.api.get(
          '/api/incidents/${activeIncident['id']}',
        ) as Map<String, dynamic>;
      }
      if (mounted) {
        setState(() {
          _result = result;
          _resultFetchedAt = DateTime.now();
        });
      }
    } on Exception catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 650;
    return ListView(
      padding: EdgeInsets.all(compact ? 14 : 22),
      children: [
        const Text(
          'SUPORTE AO CLIENTE',
          style: TextStyle(
            color: accent,
            fontSize: 9,
            letterSpacing: 1.1,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Atendimento',
          style: TextStyle(
            color: ink,
            fontSize: 23,
            height: 1.12,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 3),
        const Text(
          'Consulte a conexão do cliente e repasse a atualização mais recente.',
          style: TextStyle(color: mutedInk, fontSize: 11),
        ),
        const SizedBox(height: 14),
        PanelCard(
          padding: const EdgeInsets.all(13),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SectionHeading(
                'Buscar cliente',
                detail: 'Pesquise pelo nome ou código do assinante.',
              ),
              const SizedBox(height: 9),
              LayoutBuilder(
                builder: (context, constraints) {
                  final button = FilledButton.icon(
                    onPressed: _busy ? null : _lookup,
                    icon: _busy
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.search, size: 16),
                    label: const Text('Buscar cliente'),
                  );
                  if (constraints.maxWidth < 520) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _searchField(),
                        const SizedBox(height: 8),
                        button,
                      ],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(child: _searchField()),
                      const SizedBox(width: 10),
                      button,
                    ],
                  );
                },
              ),
              if (_examples.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 5,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const Text(
                      'Consultas recentes:',
                      style: TextStyle(color: mutedInk, fontSize: 10),
                    ),
                    for (final example in _examples.take(4))
                      TextButton(
                        onPressed: _busy ? null : () => _lookup(example),
                        style: TextButton.styleFrom(
                          minimumSize: const Size(0, 30),
                          padding: const EdgeInsets.symmetric(horizontal: 7),
                        ),
                        child: Text(
                          example,
                          style: const TextStyle(
                            fontSize: 10,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    IconButton(
                      tooltip: 'Atualizar sugestões',
                      onPressed: _loadExamples,
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.refresh, size: 16),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (_error != null) ErrorBanner(_error!),
        if (_busy && _result == null)
          const PanelCard(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_result != null)
          _ResultLayout(result: _result!, fetchedAt: _resultFetchedAt!)
        else if (_searched && _error != null)
          const PanelCard(
            padding: EdgeInsets.all(24),
            child: EmptyState(
              title: 'Consulta não concluída',
              detail: 'Confira o código do cliente e tente novamente.',
              icon: Icons.error_outline,
            ),
          )
        else if (_searched && _error == null)
          const PanelCard(
            padding: EdgeInsets.all(24),
            child: EmptyState(
              title: 'Cliente não encontrado',
              detail: 'Confira o código digitado e tente novamente.',
              icon: Icons.person_search_outlined,
            ),
          )
        else
          const PanelCard(
            padding: EdgeInsets.all(24),
            child: EmptyState(
              title: 'Pronto para consultar',
              detail:
                  'Digite o código de um assinante para verificar se existe incidente ativo.',
              icon: Icons.person_search_outlined,
            ),
          ),
      ],
    );
  }

  Widget _searchField() => TextField(
        controller: _query,
        textInputAction: TextInputAction.search,
        decoration: const InputDecoration(
          labelText: 'Nome ou código do assinante',
          hintText: 'Ex.: CLI-00482',
          prefixIcon: Icon(Icons.search, size: 18),
        ),
        onSubmitted: _lookup,
      );
}

class _ResultLayout extends StatelessWidget {
  const _ResultLayout({required this.result, required this.fetchedAt});
  final Map<String, dynamic> result;
  final DateTime fetchedAt;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final narrow = width < 980;
    final left = _CustomerAndIncident(result: result, fetchedAt: fetchedAt);
    final right = _RelayMessage(result: result);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeading(
          'RESULTADO DA BUSCA',
          detail: '1 cliente encontrado',
          trailing: Pill(
            result['offline'] == true
                ? 'Conexão indisponível'
                : 'Conexão normal',
            color: result['offline'] == true ? statusCritical : statusNormal,
          ),
        ),
        const SizedBox(height: 8),
        if (narrow) ...[
          left,
          const SizedBox(height: 10),
          right,
        ] else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 6, child: left),
              const SizedBox(width: 10),
              Expanded(flex: 4, child: right),
            ],
          ),
        const SizedBox(height: 10),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: const Color(0xfff7f9fa),
            border: Border.all(color: panelBorder),
            borderRadius: BorderRadius.circular(5),
          ),
          child: const Row(
            children: [
              Icon(Icons.info_outline, color: accent, size: 16),
              SizedBox(width: 7),
              Expanded(
                child: Text(
                  'A previsão de normalização é uma estimativa baseada em incidentes anteriores, não um prazo garantido. A equipe informará quando houver nova atualização.',
                  style: TextStyle(color: mutedInk, fontSize: 10),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _CustomerAndIncident extends StatelessWidget {
  const _CustomerAndIncident({required this.result, required this.fetchedAt});
  final Map<String, dynamic> result;
  final DateTime fetchedAt;

  @override
  Widget build(BuildContext context) {
    final incident = result['activeIncident'] as Map<String, dynamic>?;
    final detail = result['activeIncidentDetail'] as Map<String, dynamic>?;
    final incidentSummary = detail?['incident'] as Map<String, dynamic>?;
    return Column(
      children: [
        PanelCard(
          padding: const EdgeInsets.all(13),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.person_outline, color: accent, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${result['name']}',
                          style: const TextStyle(
                            color: ink,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          '${result['customerId']} · ${result['phone']}',
                          style: const TextStyle(
                            color: mutedInk,
                            fontSize: 10,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const Divider(height: 16),
              LayoutBuilder(
                builder: (context, constraints) {
                  final two = constraints.maxWidth > 440;
                  final facts = [
                    _CustomerFact('ÁREA DE ATENDIMENTO', '${result['area']}'),
                    _CustomerFact('NÓ DE DISTRIBUIÇÃO', '${result['cto']}'),
                    _CustomerFact('PORTA PON', '${result['pon']}'),
                    _CustomerFact('OLT', '${result['olt']}'),
                  ];
                  final width = two
                      ? (constraints.maxWidth - 14) / 2
                      : constraints.maxWidth;
                  return Wrap(
                    spacing: 14,
                    runSpacing: 10,
                    children: [
                      for (final fact in facts)
                        SizedBox(width: width, child: fact),
                    ],
                  );
                },
              ),
              if (result['offline'] == true) ...[
                const SizedBox(height: 11),
                Text(
                  'Sem conexão desde ${formatTime(result['offlineSince'] as String?)} · ${result['offlineReason']}',
                  style: const TextStyle(color: statusCritical, fontSize: 10),
                ),
              ],
            ],
          ),
        ),
        if (incident != null) ...[
          const SizedBox(height: 9),
          PanelCard(
            padding: const EdgeInsets.all(13),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.link, color: statusCritical, size: 17),
                    const SizedBox(width: 7),
                    const Expanded(
                      child: SectionHeading(
                        'Incidente vinculado',
                        detail: 'Falha coletiva na região do cliente',
                      ),
                    ),
                    const Pill('Ativo', color: statusCritical),
                  ],
                ),
                const Divider(height: 15),
                Row(
                  children: [
                    Expanded(
                      child: _CustomerFact(
                        'INCIDENTE',
                        '${incident['code']}',
                        color: accent,
                      ),
                    ),
                    Expanded(
                      child: _CustomerFact(
                        'CAUSA PROVÁVEL',
                        '${incident['causeLabel']}',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Icon(Icons.people_outline, color: accent, size: 14),
                    const SizedBox(width: 5),
                    Text(
                      '${formatCount((incidentSummary?['affectedCount'] as num?)?.toInt() ?? 0)} clientes impactados',
                      style: const TextStyle(
                        color: ink,
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    _UpdateAgeLabel(updatedAt: fetchedAt),
                  ],
                ),
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: const Color(0xfff7f9fa),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.schedule, color: accent, size: 15),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Incidente aberto às ${formatTime(incident['openedAt'] as String?)} BRT',
                          style: const TextStyle(color: mutedInk, fontSize: 10),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
        if (incident == null && result['offline'] == true) ...[
          const SizedBox(height: 9),
          PanelCard(
            padding: const EdgeInsets.all(13),
            child: const Row(
              children: [
                Icon(Icons.build_outlined, color: statusAttention),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Não há incidente massivo vinculado. Seguir o diagnóstico individual.',
                    style: TextStyle(color: ink, fontSize: 11),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _UpdateAgeLabel extends StatefulWidget {
  const _UpdateAgeLabel({required this.updatedAt});

  final DateTime updatedAt;

  @override
  State<_UpdateAgeLabel> createState() => _UpdateAgeLabelState();
}

class _UpdateAgeLabelState extends State<_UpdateAgeLabel> {
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final seconds = DateTime.now().difference(widget.updatedAt).inSeconds;
    return Text(
      'Atualizado há ${seconds < 0 ? 0 : seconds} s',
      style: const TextStyle(color: mutedInk, fontSize: 9),
    );
  }
}

class _CustomerFact extends StatelessWidget {
  const _CustomerFact(this.label, this.value, {this.color});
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
              fontSize: 8,
              letterSpacing: 0.6,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: color ?? ink,
              fontSize: 11,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      );
}

class _RelayMessage extends StatelessWidget {
  const _RelayMessage({required this.result});
  final Map<String, dynamic> result;

  @override
  Widget build(BuildContext context) {
    final notices = result['recentNotices'] as List<dynamic>;
    final message = result['messageToRelay'] as String;
    final incident = result['activeIncident'] as Map<String, dynamic>?;
    final restoration = incident == null
        ? null
        : result['restoration'] as Map<String, dynamic>?;
    return PanelCard(
      padding: const EdgeInsets.all(13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeading(
            'Mensagem pronta para repassar',
            detail: 'Comunicado para o cliente',
            trailing: const Icon(Icons.mail_outline, color: accent, size: 17),
          ),
          const SizedBox(height: 10),
          if (restoration != null)
            RestorationEstimate(restoration)
          else if (incident != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              decoration: BoxDecoration(
                color: const Color(0xffeef5f5),
                borderRadius: BorderRadius.circular(5),
              ),
              child: Row(
                children: [
                  const Icon(Icons.schedule, color: accent, size: 16),
                  const SizedBox(width: 7),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'PRÓXIMA ATUALIZAÇÃO',
                          style: TextStyle(
                            color: accent,
                            fontSize: 8,
                            letterSpacing: 0.6,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Horário ainda não informado pela operação',
                          style: TextStyle(color: mutedInk, fontSize: 9),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 9),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              color: const Color(0xfff7f9fa),
              border: Border.all(color: panelBorder),
              borderRadius: BorderRadius.circular(5),
            ),
            child: SelectableText(
              message,
              style: const TextStyle(color: ink, fontSize: 11, height: 1.5),
            ),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: message));
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Mensagem copiada.')),
                );
              },
              icon: const Icon(Icons.copy, size: 14),
              label: const Text('Copiar mensagem'),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                textStyle: const TextStyle(fontSize: 10),
              ),
            ),
          ),
          if (notices.isNotEmpty) ...[
            const Divider(height: 16),
            SectionHeading(
              'Avisos enviados',
              detail: '${notices.length} registros do cliente',
            ),
            const SizedBox(height: 5),
            for (final notice in notices.cast<Map<String, dynamic>>())
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Icon(
                      notice['kind'] == 'START'
                          ? Icons.campaign_outlined
                          : Icons.check_circle_outline,
                      color: notice['kind'] == 'START'
                          ? statusAttention
                          : statusNormal,
                      size: 15,
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${notice['kind'] == 'START' ? 'Início da falha' : 'Normalização'} · ${notice['channel']}',
                            style: const TextStyle(
                              color: ink,
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            formatTime(notice['sentAt'] as String?),
                            style: const TextStyle(
                              color: mutedInk,
                              fontSize: 9,
                            ),
                          ),
                        ],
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
}
