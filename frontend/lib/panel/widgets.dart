import 'dart:async';

import 'package:material_ui/material_ui.dart';

const accent = Color(0xff176d70);
const panelCard = Color(0xffffffff);
const pageBackground = Color(0xfff3f5f7);
const ink = Color(0xff25313b);
const mutedInk = Color(0xff687580);
const panelBorder = Color(0xffdce2e7);
const statusCritical = Color(0xffb43842);
const statusAttention = Color(0xffa9521b);
const statusInvestigating = Color(0xff8a6a15);
const statusNormal = Color(0xff28704b);

Color causeColor(String? cause) => switch (cause) {
      'FIBER_CUT' => const Color(0xff9b541d),
      'POWER_OUTAGE' => const Color(0xff856810),
      'EQUIPMENT_FAILURE' => accent,
      _ => mutedInk,
    };

Color incidentStatusColor(String? status) => switch (status) {
      'ACTIVE' => statusCritical,
      'RESOLVED' => statusNormal,
      'MERGED' => mutedInk,
      _ => statusInvestigating,
    };

Color situationColor(String? situation) => switch (situation) {
      'MASSIVE_INCIDENT' => statusCritical,
      'ISOLATED_OUTAGE' => statusAttention,
      'UNDER_ANALYSIS' => statusInvestigating,
      _ => statusNormal,
    };

IconData causeIcon(String? cause) => switch (cause) {
      'FIBER_CUT' => Icons.cable,
      'POWER_OUTAGE' => Icons.power_off,
      'EQUIPMENT_FAILURE' => Icons.router,
      _ => Icons.help_outline,
    };

String statusLabel(String? status) => switch (status) {
      'ACTIVE' => 'Crítico',
      'RESOLVED' => 'Normalizado',
      'MERGED' => 'Agrupado',
      _ => 'Em análise',
    };

/// Refreshes a view every few seconds while it is on screen.
mixin Polling<T extends StatefulWidget> on State<T> {
  Timer? _timer;

  Duration get pollEvery => const Duration(seconds: 3);

  Future<void> refresh();

  @override
  void initState() {
    super.initState();
    unawaited(refresh());
    _timer = Timer.periodic(pollEvery, (_) => unawaited(refresh()));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

class PanelCard extends StatelessWidget {
  const PanelCard({
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.color,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;

  @override
  Widget build(BuildContext context) => Card(
        color: color ?? panelCard,
        margin: EdgeInsets.zero,
        child: Padding(padding: padding, child: child),
      );
}

class StatTile extends StatelessWidget {
  const StatTile({
    required this.label,
    required this.value,
    this.hint,
    this.color,
    this.icon,
    super.key,
  });

  final String label;
  final String value;
  final String? hint;
  final Color? color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => PanelCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (icon != null) ...[
              Icon(icon, color: color ?? accent, size: 19),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(color: mutedInk, fontSize: 12),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    value,
                    style: TextStyle(
                      fontSize: 23,
                      height: 1.1,
                      fontWeight: FontWeight.w700,
                      color: color ?? ink,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (hint != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      hint!,
                      style: const TextStyle(color: mutedInk, fontSize: 11),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      );
}

class Pill extends StatelessWidget {
  const Pill(this.text, {this.color = accent, super.key});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(5),
        ),
        child: Text(
          text,
          style: TextStyle(
            color: color,
            fontSize: 11,
            height: 1.1,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
}

class SectionHeading extends StatelessWidget {
  const SectionHeading(this.title, {this.detail, this.trailing, super.key});

  final String title;
  final String? detail;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: ink,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (detail != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    detail!,
                    style: const TextStyle(color: mutedInk, fontSize: 11),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) trailing!,
        ],
      );
}

class ErrorBanner extends StatelessWidget {
  const ErrorBanner(this.message, {this.onRetry, super.key});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: statusCritical.withValues(alpha: 0.07),
          border: Border.all(color: statusCritical.withValues(alpha: 0.24)),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          children: [
            const Icon(Icons.error_outline, color: statusCritical, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(color: statusCritical, fontSize: 12),
              ),
            ),
            if (onRetry != null)
              TextButton(
                  onPressed: onRetry, child: const Text('Tentar novamente')),
          ],
        ),
      );
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    required this.title,
    this.detail,
    this.icon = Icons.check_circle_outline,
    super.key,
  });

  final String title;
  final String? detail;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: statusNormal, size: 28),
              const SizedBox(height: 8),
              Text(
                title,
                style: const TextStyle(color: ink, fontWeight: FontWeight.w600),
              ),
              if (detail != null) ...[
                const SizedBox(height: 4),
                Text(
                  detail!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: mutedInk, fontSize: 12),
                ),
              ],
            ],
          ),
        ),
      );
}

String formatCount(int value) {
  final raw = value.toString();
  final out = StringBuffer();
  for (var i = 0; i < raw.length; i++) {
    if (i > 0 && (raw.length - i) % 3 == 0) out.write('.');
    out.write(raw[i]);
  }
  return out.toString();
}
