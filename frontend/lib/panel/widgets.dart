import 'dart:async';

import 'package:material_ui/material_ui.dart';

const accent = Color(0xff18c9f4);
const panelCard = Color(0xff111923);

Color causeColor(String? cause) => switch (cause) {
      'FIBER_CUT' => const Color(0xffff8a3d),
      'POWER_OUTAGE' => const Color(0xfff5c518),
      'EQUIPMENT_FAILURE' => const Color(0xffb38cff),
      _ => Colors.blueGrey,
    };

IconData causeIcon(String? cause) => switch (cause) {
      'FIBER_CUT' => Icons.cable,
      'POWER_OUTAGE' => Icons.power_off,
      'EQUIPMENT_FAILURE' => Icons.router,
      _ => Icons.help_outline,
    };

String statusLabel(String? status) => switch (status) {
      'ACTIVE' => 'Ativo',
      'RESOLVED' => 'Normalizado',
      'MERGED' => 'Agrupado',
      _ => status ?? '—',
    };

/// Refreshes a view every few seconds while it is on screen.
mixin Polling<T extends StatefulWidget> on State<T> {
  Timer? _timer;

  Duration get pollEvery => const Duration(seconds: 3);

  Future<void> refresh();

  @override
  void initState() {
    super.initState();
    refresh();
    _timer = Timer.periodic(pollEvery, (_) => refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

class StatTile extends StatelessWidget {
  const StatTile({required this.label, required this.value, this.hint, this.color, super.key});

  final String label;
  final String value;
  final String? hint;
  final Color? color;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 210,
        child: Card(
          color: panelCard,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: const TextStyle(color: Colors.white60, fontSize: 13)),
              const SizedBox(height: 6),
              Text(value,
                  style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: color ?? Colors.white)),
              if (hint != null) ...[
                const SizedBox(height: 4),
                Text(hint!, style: const TextStyle(color: Colors.white38, fontSize: 12)),
              ],
            ]),
          ),
        ),
      );
}

class Pill extends StatelessWidget {
  const Pill(this.text, {this.color = accent, super.key});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: color.withValues(alpha: 0.6)),
        ),
        child: Text(text, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600)),
      );
}

class ErrorBanner extends StatelessWidget {
  const ErrorBanner(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Text(message, style: const TextStyle(color: Colors.redAccent)),
      );
}
