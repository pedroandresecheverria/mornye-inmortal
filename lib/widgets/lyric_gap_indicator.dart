import 'dart:math' as math;
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mornye/l10n/l10n.dart';
import 'package:mornye/providers/music_player_provider.dart';
import 'package:mornye/theme/mornye_theme.dart';
import 'package:mornye/utils/synced_lyrics_scroll.dart';

class LyricGapIndicator extends ConsumerStatefulWidget {
  const LyricGapIndicator({
    super.key,
    required this.start,
    required this.end,
    required this.color,
    this.position,
  });
  final Duration start, end;
  final Color color;
  final Duration? position;

  @override
  ConsumerState<LyricGapIndicator> createState() => _LyricGapIndicatorState();
}

class _LyricGapIndicatorState extends ConsumerState<LyricGapIndicator>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  Duration _anchorPos = Duration.zero;
  Duration _anchorTick = Duration.zero;
  Duration _lastTick = Duration.zero;
  bool _playing = false;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
  }

  void _onTick(Duration elapsed) {
    _lastTick = elapsed;
    if (mounted) setState(() {});
  }

  void _syncClock(Duration reported, bool playing) {
    final predicted = _livePos();
    if (!_playing || !playing || (reported - predicted).abs() > const Duration(milliseconds: 220)) {
      _anchorPos = reported;
      _anchorTick = _lastTick;
    } else {
      // Correccion suave sin saltos hacia la posicion real del audio
      final diffUs = (reported - predicted).inMicroseconds;
      _anchorPos += Duration(microseconds: (diffUs * 0.25).round());
    }
    _playing = playing;
    if (playing && !_ticker.isActive) {
      _anchorTick = Duration.zero;
      _lastTick = Duration.zero;
      _ticker.start();
    } else if (!playing && _ticker.isActive) {
      _ticker.stop();
    }
  }

  Duration _livePos() {
    if (widget.position != null) return widget.position!;
    if (!_playing || !_ticker.isActive) return _anchorPos;
    final dt = _lastTick - _anchorTick;
    return dt.isNegative ? _anchorPos : _anchorPos + dt;
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Duration reported = widget.position ?? ref.watch(playbackPositionProvider);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final playing = ref.watch(playbackPlayingProvider) &&
        !ref.watch(playbackLoadingProvider) &&
        !reduce &&
        widget.position == null &&
        TickerMode.valuesOf(context).enabled;

    _syncClock(reported, playing);

    final pos = _livePos();
    final mornye = context.isMornye;
    final totalMs = math.max(1, (widget.end - widget.start).inMilliseconds);
    final remMs = (widget.end - pos).inMilliseconds;

    // Ventana de salida rapida, suave y fluida a 120 FPS (ultimos 340ms, adaptada si el hueco es corto)
    final exitWindowMs = math.min(340.0, totalMs * 0.35).clamp(160.0, 340.0);
    final exitRaw = widget.position != null
        ? 0.0
        : ((exitWindowMs - remMs) / exitWindowMs).clamp(0.0, 1.0);
    final exitEased = Curves.easeInOutCubic.transform(exitRaw);

    if (exitEased >= 0.995) {
      return const SizedBox(width: 52, height: 16);
    }

    // Llenado completo un pelin antes de empezar a ocultarse (como en 00:05 de Mastodon)
    final fillEnd = widget.end - Duration(milliseconds: exitWindowMs.round());
    final progress = syncedLyricSegmentProgress(
      position: pos,
      start: widget.start,
      end: fillEnd > widget.start ? fillEnd : widget.end,
    );

    // Respiracion continua a 120 FPS desde el propio reloj de la cancion
    final elapsedSec = (pos - widget.start).inMicroseconds / 1e6;
    final wave = (!playing || reduce)
        ? 0.5
        : (0.5 - 0.5 * math.cos(2 * math.pi * (elapsedSec / 2.5)));
    final breatheScale = 0.82 + 0.32 * wave;

    // Igual a tus capturas 00:05 -> 00:07: se encoge rapido hacia el centro Y baja su luz a la vez!
    final liveScale = breatheScale * (1.0 - 0.72 * exitEased);
    final exitFade = (1.0 - exitEased).clamp(0.0, 1.0);

    return Semantics(
      label: context.l10n.nowPlayingInstrumental,
      value: '${(progress * 100).round()}%',
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: SizedBox(
          width: 52,
          height: 16,
          child: Center(
            child: Transform.scale(
              alignment: Alignment.center,
              scale: liveScale.clamp(0.0, 1.25),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < 3; i++) ...[
                    if (i > 0) const SizedBox(width: 6.0),
                    CustomPaint(
                      size: const Size(10.5, 10.5),
                      painter: _AppleGapExitPainter(
                        fill: (progress * 3.0 - i).clamp(0.0, 1.0),
                        exitFade: exitFade,
                        blendPlus: mornye,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AppleGapExitPainter extends CustomPainter {
  const _AppleGapExitPainter({
    required this.fill,
    required this.exitFade,
    required this.blendPlus,
  });
  final double fill;
  final double exitFade;
  final bool blendPlus;

  @override
  void paint(Canvas canvas, Size size) {
    final baseAlpha = 0.25 + 0.75 * Curves.easeInOut.transform(fill);
    // A medida que se encoge (00:07 en tus fotos), tambien se atenua suave en BlendMode.plus!
    final alpha = (baseAlpha * (0.22 + 0.78 * exitFade) * exitFade).clamp(0.0, 1.0);
    final usePlus = blendPlus && (fill < 0.96 || exitFade < 0.92);
    canvas.drawCircle(
      size.center(Offset.zero),
      size.width * 0.5,
      Paint()
        ..isAntiAlias = true
        ..blendMode = usePlus ? BlendMode.plus : BlendMode.srcOver
        ..color = Colors.white.withValues(alpha: alpha),
    );
  }

  @override
  bool shouldRepaint(covariant _AppleGapExitPainter old) =>
      old.fill != fill || old.exitFade != exitFade || old.blendPlus != blendPlus;
}
