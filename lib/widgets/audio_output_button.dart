import 'package:mornye/providers/settings_provider.dart';
import 'package:mornye/providers/music_player_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:audio_service/audio_service.dart';
// ignore_for_file: experimental_member_use
import 'dart:async';
import 'dart:math' as math;
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mornye/l10n/l10n.dart';
import 'package:mornye/services/cast_output.dart';
import 'package:mornye/services/local_network_access.dart';
import 'package:mornye/services/music_player_service.dart';
import 'package:mornye/theme/mornye_theme.dart';
import 'package:mornye/utils/logger.dart';
import 'package:mornye/widgets/app_bottom_sheet.dart';
import 'package:mornye/widgets/app_icon_button.dart';
import 'package:mornye/widgets/cast_device_picker.dart';
import 'package:mornye/widgets/expressive_icon_button.dart';

enum _OutputChoice { system, cast, disconnect }

enum _AppleRouteKind { airplay, overEar, tws, speaker }

class AudioOutputButton extends StatefulWidget {
  const AudioOutputButton({
    super.key,
    this.color,
    this.backgroundColor,
    this.width = 48,
    this.onPickerChanged,
    this.output,
    this.fadeAlpha = 1.0,
  });
  final Color? color;
  final Color? backgroundColor;
  final double width;
  final ValueChanged<bool>? onPickerChanged;
  final CastOutput? output;
  final double fadeAlpha;
  @override
  State<AudioOutputButton> createState() => _AudioOutputButtonState();
}

class _AudioOutputButtonState extends State<AudioOutputButton> {
  static const _systemChannel = MethodChannel('com.zarz.mornye/audio_output');
  bool _opening = false;
  StreamSubscription<Set<AudioDevice>>? _devSub;
  _AppleRouteKind _routeKind = _AppleRouteKind.airplay;
  String? _btName;

  CastOutput get _output => widget.output ?? CastOutput.instance;
  bool get _ios => defaultTargetPlatform == TargetPlatform.iOS;

  @override
  void initState() {
    super.initState();
    _initAudioMonitor();
  }

  Future<void> _initAudioMonitor() async {
    if (kIsWeb ||
        (defaultTargetPlatform != TargetPlatform.android &&
            defaultTargetPlatform != TargetPlatform.iOS)) {
      return;
    }
    try {
      final session = await AudioSession.instance;
      if (!mounted) {
        return;
      }
      _updateDevices(await session.getDevices());
      _devSub = session.devicesStream.listen(_updateDevices);
    } catch (_) {}
  }

  void _updateDevices(Set<AudioDevice> devices) {
    if (!mounted) {
      return;
    }
    AudioDevice? bt;
    for (final d in devices) {
      if (!d.isOutput) {
        continue;
      }
      if (d.type == AudioDeviceType.bluetoothA2dp ||
          d.type == AudioDeviceType.bluetoothLe ||
          d.type == AudioDeviceType.hearingAid) {
        bt = d;
        break;
      }
    }
    if (bt == null) {
      if (_routeKind != _AppleRouteKind.airplay || _btName != null) {
        setState(() {
          _routeKind = _AppleRouteKind.airplay;
          _btName = null;
        });
      }
      return;
    }
    final rawName = bt.name.trim();
    final low = rawName.toLowerCase();
    const spkWords = [
      'flip',
      'charge',
      'boombox',
      'xtreme',
      'clip',
      'pulse',
      'partybox',
      'go 2',
      'go 3',
      'go 4',
      'soundlink',
      'soundcore',
      'motion',
      'wonderboom',
      'megaboom',
      'marshall',
      'emberton',
      'acton',
      'sonos',
      'srs-',
      'ult ',
      'speaker',
      'parlante',
      'altavoz',
    ];
    const overWords = [
      'tune 7',
      'tune7',
      '700',
      '710',
      '720',
      '750',
      '760',
      '770',
      'live 6',
      'live 7',
      'tour one',
      'max',
      'wh-',
      'xm3',
      'xm4',
      'xm5',
      'qc',
      'quietcomfort',
      'momentum',
      'major',
      'crusher',
      'hesh',
      'studio',
      'space ',
      'headphone',
      'diadema',
    ];
    var kind = _AppleRouteKind.tws;
    if (spkWords.any(low.contains)) {
      kind = _AppleRouteKind.speaker;
    } else if (overWords.any(low.contains)) {
      kind = _AppleRouteKind.overEar;
    }
    final label = rawName.isEmpty ? 'Bluetooth' : rawName;
    if (kind != _routeKind || label != _btName) {
      setState(() {
        _routeKind = kind;
        _btName = label;
      });
    }
  }

  @override
  void dispose() {
    _devSub?.cancel();
    super.dispose();
  }

  Future<void> _showPicker() async {
    if (_opening) {
      return;
    }
    _opening = true;
    widget.onPickerChanged?.call(true);
    var opened = false, casting = false;
    try {
      final out = _output;
      final ch = await showAppBottomSheet<_OutputChoice>(
        context: context,
        title: context.l10n.nowPlayingAudioOutput,
        builder: (ctx) => ListenableBuilder(
          listenable: out,
          builder: (ctx, _) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppSheetOption(
                title: Text(
                  _ios
                      ? ctx.l10n.audioOutputAirPlay
                      : ctx.l10n.audioOutputSystem,
                ),
                leading: Icon(
                  _ios ? Icons.airplay : Icons.speaker_group_outlined,
                ),
                onTap: () => Navigator.pop(ctx, _OutputChoice.system),
              ),
              AppSheetOption(
                title: Text(out.deviceName ?? ctx.l10n.audioOutputCast),
                subtitle: Text(ctx.l10n.audioOutputCastDescription),
                leading: Icon(
                  out.connected ? Icons.cast_connected : Icons.cast,
                ),
                onTap: () => Navigator.pop(ctx, _OutputChoice.cast),
              ),
              if (out.connected)
                AppSheetOption(
                  title: Text(ctx.l10n.audioOutputStopCasting),
                  leading: const Icon(Icons.stop_circle_outlined),
                  onTap: () => Navigator.pop(ctx, _OutputChoice.disconnect),
                ),
            ],
          ),
        ),
      );
      if (ch == null || !mounted) {
        return;
      }
      casting = ch != _OutputChoice.system;
      if (ch == _OutputChoice.system) {
        opened = await _systemChannel.invokeMethod<bool>('show') ?? false;
      } else if (ch == _OutputChoice.cast && out.nativePicker) {
        await LocalNetworkAccess.instance.ensureGranted();
        await initMusicPlayer();
        opened = await out.showPicker();
      } else if (ch == _OutputChoice.cast) {
        await showCastDevicePicker(context, output: out);
        opened = true;
      } else {
        await out.command('disconnect');
        opened = true;
      }
    } on Object catch (e) {
      AppLogger('AudioOutput').w('Output picker: $e');
    } finally {
      _opening = false;
      if (mounted) {
        widget.onPickerChanged?.call(false);
      }
    }
    if (mounted && !opened) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            casting
                ? context.l10n.audioOutputCastUnavailable
                : context.l10n.nowPlayingAudioOutputUnavailable,
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) =>
      (kIsWeb ||
          (defaultTargetPlatform != TargetPlatform.android &&
              defaultTargetPlatform != TargetPlatform.iOS))
      ? const SizedBox.shrink()
      : ListenableBuilder(
          listenable: _output,
          builder: (ctx, _) => _button(ctx),
        );
  Widget _button(BuildContext context) {
    final stdIc = _output.connected
        ? Icons.cast_connected
        : (_ios ? Icons.airplay : Icons.speaker_group_outlined);
    if (widget.backgroundColor case final bg?) {
      return ExpressiveIconButton(
        tooltip: context.l10n.nowPlayingAudioOutput,
        width: widget.width,
        foregroundColor: widget.color,
        backgroundColor: bg,
        icon: Icon(stdIc),
        onPressed: _showPicker,
      );
    }
    if (!context.isMornye) {
      return AppIconButton(
        tooltip: context.l10n.nowPlayingAudioOutput,
        color: widget.color,
        icon: Icon(stdIc),
        onPressed: _showPicker,
      );
    }
    final lbl = _output.connected ? _output.deviceName : _btName;
    final k = _output.connected ? _AppleRouteKind.speaker : _routeKind;
    final fa = widget.fadeAlpha.clamp(0.0, 1.0);
    if (fa <= 0.005) return const SizedBox(width: 48, height: 48);
    final lblStyle = TextStyle(
      fontSize: 11.5, fontWeight: FontWeight.w600, letterSpacing: -0.15, height: 1.05,
      foreground: Paint()..blendMode = BlendMode.plus..color = Color.fromRGBO(255, 255, 255, 0.57 * fa),
    );
    return Tooltip(
      message: context.l10n.nowPlayingAudioOutput,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _showPicker,
        child: SizedBox(
          width: 48, height: 48,
          child: Stack(
            clipBehavior: Clip.none, alignment: Alignment.center,
            children: [
              CustomPaint(size: const Size(25, 25), painter: _AppleAudioRoutePainter(kind: k, fadeAlpha: fa)),
              if (lbl != null)
                Positioned(
                  bottom: -9, width: 128,
                  child: Text(lbl, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: lblStyle),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
class _AppleAudioRoutePainter extends CustomPainter {
  const _AppleAudioRoutePainter({required this.kind, this.fadeAlpha = 1.0});
  final _AppleRouteKind kind;
  final double fadeAlpha;

  Path _tri(double s) {
    final p0 = Offset(12.0 * s, 13.3 * s), p1 = Offset(17.4 * s, 20.5 * s), p2 = Offset(6.6 * s, 20.5 * s);
    final r = 1.15 * s;
    Offset lp(Offset x, Offset y) => x + (y - x) * (r / (y - x).distance);
    return Path()
      ..moveTo(lp(p0, p1).dx, lp(p0, p1).dy)
      ..lineTo(lp(p1, p0).dx, lp(p1, p0).dy)..quadraticBezierTo(p1.dx, p1.dy, lp(p1, p2).dx, lp(p1, p2).dy)
      ..lineTo(lp(p2, p1).dx, lp(p2, p1).dy)..quadraticBezierTo(p2.dx, p2.dy, lp(p2, p0).dx, lp(p2, p0).dy)
      ..lineTo(lp(p0, p2).dx, lp(p0, p2).dy)..quadraticBezierTo(p0.dx, p0.dy, lp(p0, p1).dx, lp(p0, p1).dy)
      ..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24.0;
    final fg = Color.fromRGBO(255, 255, 255, 0.596 * fadeAlpha.clamp(0.0, 1.0));
    if (kind == _AppleRouteKind.airplay) {
      final arcP = Paint()..isAntiAlias = true..style = PaintingStyle.stroke..strokeWidth = 1.85 * s..strokeCap = StrokeCap.round..blendMode = BlendMode.plus..color = fg;
      for (final r in const [3.1, 6.0, 8.9]) {
        canvas.drawArc(Rect.fromCircle(center: Offset(12.0 * s, 10.6 * s), radius: r * s), 140.0 * math.pi / 180.0, 260.0 * math.pi / 180.0, false, arcP);
      }
      canvas.drawPath(_tri(s), Paint()..isAntiAlias = true..style = PaintingStyle.fill..blendMode = BlendMode.plus..color = fg);
      return;
    }
    canvas.saveLayer(Offset.zero & size, Paint()..blendMode = BlendMode.plus);
    final fill = Paint()
      ..isAntiAlias = true
      ..color = fg;
    final cut = Paint()
      ..isAntiAlias = true
      ..blendMode = BlendMode.dstOut
      ..color = Colors.white;
    if (kind == _AppleRouteKind.overEar) {
      canvas.drawArc(
        Rect.fromLTRB(4.1 * s, 2.8 * s, 19.9 * s, 18.6 * s),
        166.0 * math.pi / 180.0,
        208.0 * math.pi / 180.0,
        false,
        Paint()
          ..isAntiAlias = true
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2 * s
          ..strokeCap = StrokeCap.round
          ..color = fg,
      );
      canvas.drawRect(
        Rect.fromLTWH(2.0 * s, 10.4 * s, 20.0 * s, 1.15 * s),
        cut,
      );
      for (final dir in const [-1.0, 1.0]) {
        canvas.save();
        canvas.translate(12.0 * s + dir * 6.35 * s, 15.6 * s);
        canvas.rotate(dir * 0.25);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset(dir * 0.4 * s, -4.3 * s),
              width: 2.2 * s,
              height: 1.4 * s,
            ),
            Radius.circular(0.5 * s),
          ),
          fill,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset.zero,
              width: 4.5 * s,
              height: 8.8 * s,
            ),
            Radius.circular(2.25 * s),
          ),
          fill,
        );
        canvas.drawRect(
          Rect.fromCenter(
            center: Offset(-dir * 0.55 * s, 0),
            width: 0.72 * s,
            height: 9.2 * s,
          ),
          cut,
        );
        canvas.restore();
      }
    } else if (kind == _AppleRouteKind.tws) {
      canvas.drawCircle(
        Offset(8.7 * s, 14.8 * s),
        4.7 * s,
        Paint()
          ..isAntiAlias = true
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.95 * s
          ..color = fg,
      );
      canvas.save();
      canvas.translate(13.1 * s, 11.4 * s);
      canvas.rotate(0.46);
      canvas.drawOval(
        Rect.fromCenter(center: Offset.zero, width: 12.8 * s, height: 15.6 * s),
        Paint()
          ..isAntiAlias = true
          ..blendMode = BlendMode.dstOut
          ..color = Colors.white,
      );
      canvas.drawOval(
        Rect.fromCenter(center: Offset.zero, width: 11.4 * s, height: 14.2 * s),
        fill,
      );
      canvas.restore();
      canvas.save();
      canvas.translate(13.4 * s, 14.3 * s);
      canvas.rotate(-0.26);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset.zero,
            width: 3.6 * s,
            height: 1.45 * s,
          ),
          Radius.circular(0.72 * s),
        ),
        cut,
      );
      canvas.restore();
    } else {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(5.2 * s, 2.8 * s, 13.6 * s, 18.4 * s),
          Radius.circular(2.8 * s),
        ),
        fill,
      );
      canvas.drawCircle(Offset(12.0 * s, 7.5 * s), 1.7 * s, cut);
      canvas.drawCircle(Offset(12.0 * s, 14.8 * s), 3.65 * s, cut);
      canvas.drawCircle(Offset(12.0 * s, 14.8 * s), 1.45 * s, fill);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _AppleAudioRoutePainter old) => old.kind != kind || old.fadeAlpha != fadeAlpha;
}

class MornyeBottomCircleToggle extends ConsumerWidget {
  const MornyeBottomCircleToggle({
    super.key,
    required this.isLyrics,
    required this.active,
    this.enabled = true,
    this.fadeAlpha = 1.0,
    required this.tooltip,
    required this.onPressed,
  });
  final bool isLyrics, active, enabled;
  final double fadeAlpha;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    IconData? badgeIcon;
    if (!isLyrics && !active) {
      final mode = ref.watch(
        playbackStateProvider.select(
          (s) => (
            shuffle: s.value?.shuffleMode == AudioServiceShuffleMode.all,
            repeat: s.value?.repeatMode ?? AudioServiceRepeatMode.none,
          ),
        ),
      );
      final autoplay = ref.watch(settingsProvider.select((s) => s.autoplay));
      if (mode.repeat == AudioServiceRepeatMode.one) {
        badgeIcon = CupertinoIcons.repeat_1;
      } else if (mode.repeat == AudioServiceRepeatMode.all) {
        badgeIcon = CupertinoIcons.repeat;
      } else if (mode.shuffle) {
        badgeIcon = CupertinoIcons.shuffle;
      } else if (autoplay) {
        badgeIcon = CupertinoIcons.infinite;
      }
    }
    final fa = fadeAlpha.clamp(0.0, 1.0);
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? onPressed : null,
        child: SizedBox.square(
          dimension: 44,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              CustomPaint(
                size: const Size.square(40),
                painter: _AccordRoundTogglePainter(
                  isLyrics: isLyrics,
                  active: active,
                  enabled: enabled,
                  fadeAlpha: fadeAlpha,
                ),
              ),
              if (badgeIcon != null && fa > 0.01)
                Positioned(
                  top: -2,
                  right: -3,
                  child: IgnorePointer(
                    child: Container(
                      width: 21,
                      height: 21,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: 0.22 * fa),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        badgeIcon,
                        size: 11.5,
                        color: Colors.white.withValues(alpha: 0.96 * fa),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AccordRoundTogglePainter extends CustomPainter {
  const _AccordRoundTogglePainter({
    required this.isLyrics,
    required this.active,
    this.enabled = true,
    this.fadeAlpha = 1.0,
  });
  final bool isLyrics, active, enabled;
  final double fadeAlpha;

  Path _bubble(double ox, double oy, double s) => Path()
    ..moveTo(ox + 6.4 * s, oy + 4.0 * s)
    ..lineTo(ox + 17.6 * s, oy + 4.0 * s)
    ..cubicTo(
      ox + 19.5 * s,
      oy + 4.0 * s,
      ox + 20.5 * s,
      oy + 5.0 * s,
      ox + 20.5 * s,
      oy + 6.9 * s,
    )
    ..lineTo(ox + 20.5 * s, oy + 13.9 * s)
    ..cubicTo(
      ox + 20.5 * s,
      oy + 15.8 * s,
      ox + 19.5 * s,
      oy + 16.8 * s,
      ox + 17.6 * s,
      oy + 16.8 * s,
    )
    ..lineTo(ox + 10.8 * s, oy + 16.8 * s)
    ..lineTo(ox + 6.9 * s, oy + 20.2 * s)
    ..cubicTo(
      ox + 6.4 * s,
      oy + 20.6 * s,
      ox + 5.7 * s,
      oy + 20.3 * s,
      ox + 5.7 * s,
      oy + 19.6 * s,
    )
    ..lineTo(ox + 5.7 * s, oy + 16.8 * s)
    ..cubicTo(
      ox + 4.3 * s,
      oy + 16.5 * s,
      ox + 3.5 * s,
      oy + 15.5 * s,
      ox + 3.5 * s,
      oy + 13.9 * s,
    )
    ..lineTo(ox + 3.5 * s, oy + 6.9 * s)
    ..cubicTo(
      ox + 3.5 * s,
      oy + 5.0 * s,
      ox + 4.5 * s,
      oy + 4.0 * s,
      ox + 6.4 * s,
      oy + 4.0 * s,
    )
    ..close();

  Path _quotes(double ox, double oy, double s) {
    final p = Path();
    for (final dx in const [0.0, 5.19]) {
      p
        ..moveTo(ox + (9.18 + dx) * s, oy + 13.3 * s)
        ..cubicTo(
          ox + (8.5 + dx) * s,
          oy + 13.3 * s,
          ox + (8.23 + dx) * s,
          oy + 13.02 * s,
          ox + (8.23 + dx) * s,
          oy + 12.66 * s,
        )
        ..cubicTo(
          ox + (8.23 + dx) * s,
          oy + 12.37 * s,
          ox + (8.43 + dx) * s,
          oy + 12.21 * s,
          ox + (8.75 + dx) * s,
          oy + 12.13 * s,
        )
        ..cubicTo(
          ox + (9.57 + dx) * s,
          oy + 11.91 * s,
          ox + (10.02 + dx) * s,
          oy + 11.36 * s,
          ox + (10.07 + dx) * s,
          oy + 10.57 * s,
        )
        ..cubicTo(
          ox + (9.84 + dx) * s,
          oy + 10.78 * s,
          ox + (9.52 + dx) * s,
          oy + 10.9 * s,
          ox + (9.15 + dx) * s,
          oy + 10.9 * s,
        )
        ..cubicTo(
          ox + (8.27 + dx) * s,
          oy + 10.9 * s,
          ox + (7.6 + dx) * s,
          oy + 10.24 * s,
          ox + (7.6 + dx) * s,
          oy + 9.3 * s,
        )
        ..cubicTo(
          ox + (7.6 + dx) * s,
          oy + 8.31 * s,
          ox + (8.33 + dx) * s,
          oy + 7.57 * s,
          ox + (9.33 + dx) * s,
          oy + 7.57 * s,
        )
        ..cubicTo(
          ox + (10.52 + dx) * s,
          oy + 7.57 * s,
          ox + (11.26 + dx) * s,
          oy + 8.52 * s,
          ox + (11.26 + dx) * s,
          oy + 9.99 * s,
        )
        ..cubicTo(
          ox + (11.26 + dx) * s,
          oy + 11.94 * s,
          ox + (10.22 + dx) * s,
          oy + 13.3 * s,
          ox + (9.18 + dx) * s,
          oy + 13.3 * s,
        )
        ..close();
    }
    return p;
  }

  void _queueLines(Canvas canvas, double ox, double oy, double s, Paint p) {
    for (final cy in const [6.2, 12.0, 17.8]) {
      canvas.drawCircle(Offset(ox + 4.2 * s, oy + cy * s), 1.55 * s, p);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(ox + 8.0 * s, oy + (cy - 1.25) * s, 12.8 * s, 2.5 * s),
          Radius.circular(1.25 * s),
        ),
        p,
      );
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    const gSize = 26.8;
    const s = gSize / 24.0;
    final ox = (size.width - gSize) / 2, oy = (size.height - gSize) / 2;
    final fa = fadeAlpha.clamp(0.0, 1.0); if (fa <= 0.005) return; final fg = Color.fromRGBO(255, 255, 255, (enabled ? 0x96 / 255.0 : 0x36 / 255.0) * fa);
    if (!active) {
      if (isLyrics) {
        canvas.drawPath(
          _bubble(ox, oy, s),
          Paint()
            ..isAntiAlias = true
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.05 * s
            ..strokeJoin = StrokeJoin.round
            ..blendMode = BlendMode.plus
            ..color = fg,
        );
        canvas.drawPath(
          _quotes(ox, oy, s),
          Paint()
            ..isAntiAlias = true
            ..blendMode = BlendMode.plus
            ..color = fg,
        );
      } else {
        _queueLines(
          canvas,
          ox,
          oy,
          s,
          Paint()
            ..isAntiAlias = true
            ..blendMode = BlendMode.plus
            ..color = fg,
        );
      }
      return;
    }
    canvas.saveLayer(Offset.zero & size, Paint()..blendMode = BlendMode.plus);
    final circleFill = Paint()
      ..isAntiAlias = true
      ..color = Color.fromRGBO(255, 255, 255, 0.40 * fa);
    canvas.drawCircle(
      Offset(size.width / 2, size.height / 2),
      size.width / 2,
      circleFill,
    );
    final cut = Paint()
      ..isAntiAlias = true
      ..blendMode = BlendMode.dstOut
      ..color = Colors.white;
    if (isLyrics) {
      canvas.drawPath(_bubble(ox, oy, s), cut);
      canvas.drawPath(_quotes(ox, oy, s), circleFill);
    } else {
      _queueLines(canvas, ox, oy, s, cut);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _AccordRoundTogglePainter o) =>
      o.isLyrics != isLyrics || o.active != active || o.enabled != enabled || o.fadeAlpha != fadeAlpha;
}
