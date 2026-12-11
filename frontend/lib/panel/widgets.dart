import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api_client.dart';

/// SignalX colors for one appearance. The light set is the team's original palette; the dark set is the same
/// identity at night (teal and status hues kept, lightened for text on dark surfaces, every text pair ≥ 4.5:1).
@immutable
class SignalXPalette {
  const SignalXPalette({
    required this.brightness,
    required this.accent,
    required this.accentFill,
    required this.onAccentFill,
    required this.accentSoft,
    required this.accentWash,
    required this.panelCard,
    required this.pageBackground,
    required this.subtleSurface,
    required this.inputFill,
    required this.ink,
    required this.mutedInk,
    required this.panelBorder,
    required this.skeletonHighlight,
    required this.statusCritical,
    required this.statusAttention,
    required this.statusInvestigating,
    required this.statusNormal,
    required this.fiberCut,
    required this.powerOutage,
  });

  final Brightness brightness;

  /// Teal for text, icons and outlines.
  final Color accent;

  /// Teal behind white text (filled buttons, own chat bubbles, headers).
  final Color accentFill;
  final Color onAccentFill;

  /// Teal-tinted surfaces: selected navigation, the simulator notice.
  final Color accentSoft;
  final Color accentWash;
  final Color panelCard;
  final Color pageBackground;

  /// Table headers and quoted messages.
  final Color subtleSurface;
  final Color inputFill;
  final Color ink;
  final Color mutedInk;
  final Color panelBorder;
  final Color skeletonHighlight;
  final Color statusCritical;
  final Color statusAttention;
  final Color statusInvestigating;
  final Color statusNormal;
  final Color fiberCut;
  final Color powerOutage;

  bool get isDark => brightness == Brightness.dark;
}

const lightPalette = SignalXPalette(
  brightness: Brightness.light,
  accent: Color(0xff176d70),
  accentFill: Color(0xff176d70),
  onAccentFill: Color(0xffffffff),
  accentSoft: Color(0xffe8f1f1),
  accentWash: Color(0xffeef5f5),
  panelCard: Color(0xffffffff),
  pageBackground: Color(0xfff3f5f7),
  subtleSurface: Color(0xfff7f9fa),
  inputFill: Color(0xffffffff),
  ink: Color(0xff25313b),
  mutedInk: Color(0xff63707b),
  panelBorder: Color(0xffdce2e7),
  skeletonHighlight: Color(0xffeef1f4),
  statusCritical: Color(0xffb43842),
  statusAttention: Color(0xffa9521b),
  statusInvestigating: Color(0xff8a6a15),
  statusNormal: Color(0xff28704b),
  fiberCut: Color(0xff9b541d),
  powerOutage: Color(0xff856810),
);

const darkPalette = SignalXPalette(
  brightness: Brightness.dark,
  accent: Color(0xff5fb2b4),
  accentFill: Color(0xff1d7477),
  onAccentFill: Color(0xffffffff),
  accentSoft: Color(0xff1b3133),
  accentWash: Color(0xff18292b),
  panelCard: Color(0xff161d22),
  pageBackground: Color(0xff0e1316),
  subtleSurface: Color(0xff1b2329),
  inputFill: Color(0xff11181c),
  ink: Color(0xffe4eaee),
  mutedInk: Color(0xff9babb6),
  panelBorder: Color(0xff2a353d),
  skeletonHighlight: Color(0xff24303a),
  statusCritical: Color(0xffee7d86),
  statusAttention: Color(0xffe39a62),
  statusInvestigating: Color(0xffd5b45a),
  statusNormal: Color(0xff63c08f),
  fiberCut: Color(0xffdd9a62),
  powerOutage: Color(0xffcdb055),
);

/// Fixed fill for critical map markers and alert banners: white text on it passes 5.9:1 in both themes.
const criticalFill = Color(0xffb43842);

/// The palette the panel is drawn with; set by the app shell (see `SignalXApp` in main.dart).
SignalXPalette palette = lightPalette;

/// Light, dark or follow the system. Saved in the browser (localStorage) so a reload keeps the choice.
enum ThemeChoice { system, light, dark }

class ThemeController extends ValueNotifier<ThemeChoice> {
  ThemeController() : super(ThemeChoice.system);

  static const _key = 'ui.theme';

  Future<void> load() async {
    try {
      final saved = (await SharedPreferences.getInstance()).getString(_key);
      value = ThemeChoice.values.firstWhere(
        (choice) => choice.name == saved,
        orElse: () => ThemeChoice.system,
      );
    } on Exception {
      // Storage unavailable: keep following the system.
    }
  }

  Future<void> choose(ThemeChoice choice) async {
    value = choice;
    try {
      await (await SharedPreferences.getInstance()).setString(_key, choice.name);
    } on Exception {
      // The choice still applies for this visit.
    }
  }
}

final themeController = ThemeController();

Color get accent => palette.accent;
Color get accentFill => palette.accentFill;
Color get onAccentFill => palette.onAccentFill;
Color get accentSoft => palette.accentSoft;
Color get accentWash => palette.accentWash;
Color get panelCard => palette.panelCard;
Color get pageBackground => palette.pageBackground;
Color get subtleSurface => palette.subtleSurface;
Color get inputFill => palette.inputFill;
Color get ink => palette.ink;
Color get mutedInk => palette.mutedInk;
Color get panelBorder => palette.panelBorder;
Color get skeletonHighlight => palette.skeletonHighlight;
Color get statusCritical => palette.statusCritical;
Color get statusAttention => palette.statusAttention;
Color get statusInvestigating => palette.statusInvestigating;
Color get statusNormal => palette.statusNormal;

Color causeColor(String? cause) => switch (cause) {
      'FIBER_CUT' => palette.fiberCut,
      'POWER_OUTAGE' => palette.powerOutage,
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
    this.count,
    this.format = formatCount,
    super.key,
  });

  final String label;
  final String value;
  final String? hint;
  final Color? color;
  final IconData? icon;

  /// When set, the figure counts from its previous value to this one instead of jumping.
  final num? count;
  final String Function(int value) format;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: 23,
      height: 1.1,
      fontWeight: FontWeight.w700,
      color: color ?? ink,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return PanelCard(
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
                    style: TextStyle(color: mutedInk, fontSize: 12),
                  ),
                  const SizedBox(height: 4),
                  if (count != null)
                    AnimatedCount(count!, style: style, format: format)
                  else
                    Text(
                      value,
                      style: style,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  if (hint != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      hint!,
                      style: TextStyle(color: mutedInk, fontSize: 12),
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
}

class Pill extends StatelessWidget {
  const Pill(this.text, {Color? color, super.key}) : _color = color;

  final String text;
  final Color? _color;

  /// Defaults to the theme's accent.
  Color get color => _color ?? accent;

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
            fontSize: 12,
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
                  style: TextStyle(
                    color: ink,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (detail != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    detail!,
                    style: TextStyle(color: mutedInk, fontSize: 12),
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
  const ErrorBanner(this.message, {this.onRetry, this.quiet = false, super.key});

  final String message;
  final VoidCallback? onRetry;

  /// For a view that still shows data: stay hidden until the API fails several polls in a row,
  /// so one slow answer does not flash a red banner (the "Reconectando…" pill covers it).
  final bool quiet;

  @override
  Widget build(BuildContext context) {
    if (!quiet) return _banner();
    return ValueListenableBuilder<ApiHealth>(
      valueListenable: apiHealth,
      builder: (context, health, _) =>
          health.failures >= 3 ? _banner() : const SizedBox.shrink(),
    );
  }

  Widget _banner() => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: statusCritical.withValues(alpha: 0.07),
          border: Border.all(color: statusCritical.withValues(alpha: 0.24)),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          children: [
            Icon(Icons.error_outline, color: statusCritical, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                message,
                style: TextStyle(color: statusCritical, fontSize: 12),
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
                style: TextStyle(color: ink, fontWeight: FontWeight.w600),
              ),
              if (detail != null) ...[
                const SizedBox(height: 4),
                Text(
                  detail!,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: mutedInk, fontSize: 12),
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

/// Short pt-BR text for the `restoration` estimate of an active incident, or
/// null when the API sent none. Past or overdue estimates read "em revisão"
/// instead of showing a time that is already late.
String? restorationText(Map<String, dynamic>? restoration) {
  if (restoration == null) return null;
  if (restorationOverdue(restoration)) return 'Previsão: em revisão';
  final expectedAt = DateTime.tryParse('${restoration['expectedAt']}');
  if (expectedAt == null) return null;
  final time = expectedAt.toLocal();
  String two(int value) => value.toString().padLeft(2, '0');
  return 'Previsão: ~${two(time.hour)}:${two(time.minute)} (estimativa)';
}

bool restorationOverdue(Map<String, dynamic> restoration) {
  if (restoration['overdue'] == true) return true;
  final expectedAt = DateTime.tryParse('${restoration['expectedAt']}');
  return expectedAt != null && !expectedAt.isAfter(DateTime.now());
}

String restorationBasis(Map<String, dynamic> restoration) {
  if (restorationOverdue(restoration)) {
    return 'O reparo está levando mais que o normal.';
  }
  final samples = (restoration['samples'] as num?)?.toInt() ?? 0;
  return restoration['basis'] == 'HISTORY' && samples > 0
      ? 'Mediana de $samples incidentes com a mesma causa.'
      : 'Estimativa padrão, sem histórico suficiente.';
}

/// Restoration estimate strip shown on the incident detail and in support.
class RestorationEstimate extends StatelessWidget {
  const RestorationEstimate(this.restoration, {super.key});

  final Map<String, dynamic> restoration;

  @override
  Widget build(BuildContext context) {
    final text = restorationText(restoration);
    if (text == null) return const SizedBox.shrink();
    final overdue = restorationOverdue(restoration);
    final color = overdue ? statusAttention : accent;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Row(
        children: [
          Icon(
            overdue ? Icons.update : Icons.schedule,
            color: color,
            size: 16,
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'PREVISÃO DE NORMALIZAÇÃO',
                  style: TextStyle(
                    color: color,
                    fontSize: 12,
                    letterSpacing: 0.6,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  text,
                  style: TextStyle(
                    color: ink,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                Text(
                  restorationBasis(restoration),
                  style: TextStyle(color: mutedInk, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Motion and feedback. Every animation here collapses to zero duration when the
// person asked the system for less motion (MediaQuery.disableAnimations).

const motionFast = Duration(milliseconds: 160);
const motionMedium = Duration(milliseconds: 240);
const motionCurve = Curves.easeOutCubic;

/// [duration], or zero when the platform asks for reduced motion.
Duration motionOf(BuildContext context, Duration duration) =>
    MediaQuery.of(context).disableAnimations ? Duration.zero : duration;

/// "1 ocorrência" / "3 ocorrências".
String plural(int count, String one, String many) =>
    '$count ${count == 1 ? one : many}';

/// A number that counts from its previous value to the new one, so a change
/// such as 412 → 724 shows its direction and size instead of a silent jump.
class AnimatedCount extends StatelessWidget {
  const AnimatedCount(
    this.value, {
    this.style,
    this.format = formatCount,
    super.key,
  });

  final num value;
  final TextStyle? style;
  final String Function(int value) format;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        // With no `begin`, the first build shows the value as is; later
        // changes animate from whatever is on screen to the new value.
        tween: Tween<double>(end: value.toDouble()),
        duration: motionOf(context, const Duration(milliseconds: 900)),
        curve: motionCurve,
        builder: (context, current, _) => Text(
          format(current.round()),
          style: style,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      );
}

/// Slides a newly arrived item in and washes it with a short tint that fades
/// out, so the eye notices what changed between two polls. Items that were
/// already there when the view loaded ([fresh] false) render still.
class FreshEntry extends StatefulWidget {
  const FreshEntry({
    required this.fresh,
    required this.child,
    this.tint,
    super.key,
  });

  final bool fresh;
  final Widget child;

  /// Defaults to the critical status color.
  final Color? tint;

  @override
  State<FreshEntry> createState() => _FreshEntryState();
}

class _FreshEntryState extends State<FreshEntry>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller.isAnimating || _controller.value > 0) return;
    if (widget.fresh && !MediaQuery.of(context).disableAnimations) {
      _controller.forward();
    } else {
      _controller.value = 1;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _controller,
        child: widget.child,
        builder: (context, child) {
          final t = _controller.value;
          // Entry: first 450 ms of the 2.4 s run.
          final enter = Curves.easeOutCubic.transform((t / 0.19).clamp(0, 1));
          // Tint: holds for a moment, then fades to nothing.
          final tint = t < 0.3 ? 1.0 : 1 - Curves.easeOut.transform((t - 0.3) / 0.7);
          return Opacity(
            opacity: enter,
            child: Transform.translate(
              offset: Offset(0, -10 * (1 - enter)),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: (widget.tint ?? statusCritical)
                      .withValues(alpha: 0.10 * tint),
                ),
                child: child,
              ),
            ),
          );
        },
      );
}

/// A status pill with a dot that pulses only until [until], then sits still:
/// attention for what is new, no endless blinking (alarm fatigue).
class PulsingPill extends StatefulWidget {
  const PulsingPill(this.text, {required this.color, this.until, super.key});

  final String text;
  final Color color;
  final DateTime? until;

  @override
  State<PulsingPill> createState() => _PulsingPillState();
}

class _PulsingPillState extends State<PulsingPill>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );
  Timer? _stop;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _schedule();
  }

  @override
  void didUpdateWidget(PulsingPill oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.until != widget.until) _schedule();
  }

  void _schedule() {
    _stop?.cancel();
    final until = widget.until;
    final left = until?.difference(DateTime.now());
    if (left == null ||
        left <= Duration.zero ||
        MediaQuery.of(context).disableAnimations) {
      _controller
        ..stop()
        ..value = 0;
      return;
    }
    if (!_controller.isAnimating) _controller.repeat();
    _stop = Timer(left, () {
      if (mounted) {
        _controller
          ..stop()
          ..value = 0;
      }
    });
  }

  @override
  void dispose() {
    _stop?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: widget.color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(5),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedBuilder(
              animation: _controller,
              builder: (context, _) => _PingDot(
                color: widget.color,
                progress: _controller.isAnimating ? _controller.value : null,
              ),
            ),
            const SizedBox(width: 5),
            Text(
              widget.text,
              style: TextStyle(
                color: widget.color,
                fontSize: 12,
                height: 1.1,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      );
}

/// A 6 px dot with an expanding ring while [progress] is not null.
class _PingDot extends StatelessWidget {
  const _PingDot({required this.color, this.progress, this.size = 6});

  final Color color;
  final double? progress;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = progress;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          if (p != null)
            Transform.scale(
              scale: 1 + 1.6 * p,
              child: Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: color.withValues(alpha: 0.5 * (1 - p)),
                ),
              ),
            ),
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(shape: BoxShape.circle, color: color),
          ),
        ],
      ),
    );
  }
}

/// "Ao vivo · atualizado há 2 s" while the API answers; "Reconectando…" in
/// amber after two failed calls in a row. Reads [apiHealth], fed by ApiClient.
class LivePill extends StatefulWidget {
  const LivePill({this.compact = false, super.key});

  /// Only the dot, for narrow app bars.
  final bool compact;

  @override
  State<LivePill> createState() => _LivePillState();
}

class _LivePillState extends State<LivePill>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ping = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2000),
  );
  late final Timer _clock;

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(
      const Duration(seconds: 1),
      (_) => mounted ? setState(() {}) : null,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations) {
      _ping.stop();
    } else if (!_ping.isAnimating) {
      _ping.repeat();
    }
  }

  @override
  void dispose() {
    _clock.cancel();
    _ping.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<ApiHealth>(
        valueListenable: apiHealth,
        builder: (context, health, _) {
          final reconnecting = health.failures >= 2;
          final color = reconnecting ? statusAttention : statusNormal;
          final ago = health.lastOk == null
              ? null
              : DateTime.now().difference(health.lastOk!).inSeconds;
          final text = reconnecting
              ? 'Reconectando…'
              : ago == null
                  ? 'Conectando…'
                  : ago < 2
                      ? 'Ao vivo · atualizado agora'
                      : 'Ao vivo · atualizado há $ago s';
          final dot = AnimatedBuilder(
            animation: _ping,
            builder: (context, _) => _PingDot(
              color: color,
              size: 7,
              progress: _ping.isAnimating ? _ping.value : null,
            ),
          );
          if (widget.compact) {
            return Tooltip(
              message: text,
              child: Padding(padding: const EdgeInsets.all(8), child: dot),
            );
          }
          return Semantics(
            liveRegion: reconnecting,
            label: text,
            child: AnimatedContainer(
              duration: motionOf(context, motionMedium),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: panelCard,
                border: Border.all(
                  color: reconnecting
                      ? statusAttention.withValues(alpha: 0.4)
                      : panelBorder,
                ),
                borderRadius: BorderRadius.circular(99),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  dot,
                  const SizedBox(width: 7),
                  AnimatedSwitcher(
                    duration: motionOf(context, motionFast),
                    child: Text(
                      text,
                      key: ValueKey(reconnecting),
                      style: TextStyle(
                        color: reconnecting ? statusAttention : mutedInk,
                        fontSize: 12,
                        fontWeight:
                            reconnecting ? FontWeight.w600 : FontWeight.w400,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
}

/// A grey block with a light sweeping across it: the shape of what is loading.
class SkeletonBox extends StatefulWidget {
  const SkeletonBox({this.width, this.height = 14, this.radius = 4, super.key});

  final double? width;
  final double height;
  final double radius;

  @override
  State<SkeletonBox> createState() => _SkeletonBoxState();
}

class _SkeletonBoxState extends State<SkeletonBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final x = -1.5 + 3 * _controller.value;
          // Align keeps the requested width inside a ListView, which stretches its children.
          final box = Container(
            width: widget.width,
            height: widget.height,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(widget.radius),
              gradient: LinearGradient(
                begin: Alignment(x - 1, 0),
                end: Alignment(x + 1, 0),
                colors: [panelBorder, skeletonHighlight, panelBorder],
              ),
            ),
          );
          return widget.width == null
              ? box
              : Align(
                  alignment: AlignmentDirectional.centerStart,
                  widthFactor: 1,
                  heightFactor: 1,
                  child: box,
                );
        },
      );
}

/// Placeholder for a view whose first answer has not arrived: a heading, a
/// row of figure tiles and a list, in the panel's own proportions.
class ViewSkeleton extends StatelessWidget {
  const ViewSkeleton({this.tiles = 3, this.rows = 4, super.key});

  final int tiles;
  final int rows;

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 650;
    return Semantics(
      label: 'Carregando',
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: EdgeInsets.all(compact ? 14 : 22),
        children: [
          const SkeletonBox(width: 110, height: 9),
          const SizedBox(height: 8),
          const SkeletonBox(width: 230, height: 22),
          const SizedBox(height: 8),
          const SkeletonBox(width: 300, height: 10),
          const SizedBox(height: 18),
          if (tiles > 0)
            LayoutBuilder(
              builder: (context, constraints) {
                final width = compact
                    ? constraints.maxWidth
                    : (constraints.maxWidth - 8 * (tiles - 1)) / tiles;
                return Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (var i = 0; i < tiles; i++)
                      SizedBox(
                        width: width,
                        child: const PanelCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SkeletonBox(width: 100, height: 10),
                              SizedBox(height: 10),
                              SkeletonBox(width: 60, height: 22),
                            ],
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          const SizedBox(height: 12),
          PanelCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SkeletonBox(width: 160, height: 13),
                const SizedBox(height: 16),
                for (var i = 0; i < rows; i++) ...[
                  SkeletonBox(height: 12, width: i.isEven ? null : 420),
                  const SizedBox(height: 14),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Copy button that confirms in place ("Copiado ✓" for 1.5 s), where the
/// person is already looking, instead of a snackbar at the bottom.
class CopyButton extends StatefulWidget {
  const CopyButton({
    required this.onCopy,
    this.label = 'Copiar mensagem',
    super.key,
  });

  final Future<void> Function() onCopy;
  final String label;

  @override
  State<CopyButton> createState() => _CopyButtonState();
}

class _CopyButtonState extends State<CopyButton> {
  bool _copied = false;
  Timer? _reset;

  Future<void> _copy() async {
    await widget.onCopy();
    if (!mounted) return;
    setState(() => _copied = true);
    _reset?.cancel();
    _reset = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  void dispose() {
    _reset?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
        onPressed: _copy,
        style: OutlinedButton.styleFrom(
          foregroundColor: _copied ? statusNormal : ink,
          side: BorderSide(color: _copied ? statusNormal : panelBorder),
          animationDuration: motionOf(context, motionMedium),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
        icon: AnimatedSwitcher(
          duration: motionOf(context, motionFast),
          child: Icon(
            _copied ? Icons.check : Icons.copy,
            key: ValueKey(_copied),
            size: 14,
          ),
        ),
        label: AnimatedSwitcher(
          duration: motionOf(context, motionFast),
          child: Text(
            _copied ? 'Copiado' : widget.label,
            key: ValueKey(_copied),
          ),
        ),
      );
}


/// Sun/moon button in the app bar: switches between light and dark and remembers the choice.
class ThemeToggle extends StatelessWidget {
  const ThemeToggle({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<ThemeChoice>(
        valueListenable: themeController,
        builder: (context, choice, child) {
          final dark = palette.isDark;
          return IconButton(
            tooltip: dark ? 'Modo claro' : 'Modo escuro',
            onPressed: () => themeController
                .choose(dark ? ThemeChoice.light : ThemeChoice.dark),
            icon: AnimatedSwitcher(
              duration: motionOf(context, motionMedium),
              transitionBuilder: (child, animation) => RotationTransition(
                turns: Tween<double>(begin: 0.75, end: 1).animate(animation),
                child: FadeTransition(opacity: animation, child: child),
              ),
              child: Icon(
                dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
                key: ValueKey(dark),
                size: 19,
              ),
            ),
          );
        },
      );
}
