import 'package:mornye/widgets/album_detail_header.dart';
import 'package:flutter/services.dart';
import 'package:mornye/widgets/mornye_chrome.dart';
import 'dart:ui' as ui;
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

class MornyeAppleActionRow extends StatelessWidget {
  const MornyeAppleActionRow({
    super.key,
    required this.isPlaying,
    required this.playLabel,
    required this.isLoved,
    required this.onShuffle,
    required this.onPlay,
    required this.onToggleLove,
  });
  final bool isPlaying, isLoved;
  final String playLabel;
  final VoidCallback? onShuffle, onPlay, onToggleLove;

  Widget _liquidCircle(
    BuildContext context,
    IconData ic,
    VoidCallback? fn,
    bool hi,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final light = scheme.brightness == Brightness.light;
    final fg = light ? const Color(0xFF111113) : Colors.white;
    return HeaderCircleButton(
      icon: ic,
      tooltip: '',
      onPressed: fn,
      iconColor: fg.withValues(alpha: hi ? 1.0 : 0.94),
      glassTintOpacity: hi ? 0.78 : 0.62,
      buttonSize: 46,
      iconSize: 20,
    );
  }

  @override
  Widget build(BuildContext context) {
    final pillBg = Theme.of(context).brightness == Brightness.light
        ? const Color(0xFF111113)
        : Colors.white;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _liquidCircle(context, CupertinoIcons.shuffle, onShuffle, false),
        const SizedBox(width: 18),
        GestureDetector(
          onTap: onPlay,
          behavior: HitTestBehavior.opaque,
          child: RepaintBoundary(
            child: CustomPaint(
              size: const Size(158, 46),
              painter: _CutoutPlayPillPainter(
                pillBg: pillBg,
                isPlaying: isPlaying,
              ),
            ),
          ),
        ),
        const SizedBox(width: 18),
        _liquidCircle(
          context,
          isLoved ? CupertinoIcons.star_fill : CupertinoIcons.star,
          onToggleLove,
          isLoved,
        ),
      ],
    );
  }
}

class _CutoutPlayPillPainter extends CustomPainter {
  const _CutoutPlayPillPainter({required this.pillBg, required this.isPlaying});
  final Color pillBg;
  final bool isPlaying;
  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    canvas.saveLayer(bounds, Paint());
    canvas.drawRRect(
      RRect.fromRectAndRadius(bounds, Radius.circular(size.height / 2)),
      Paint()
        ..isAntiAlias = true
        ..color = pillBg,
    );
    canvas.saveLayer(bounds, Paint()..blendMode = BlendMode.dstOut);
    final tp = TextPainter(
      text: TextSpan(
        text: isPlaying ? 'Pause' : 'Play',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 16.5,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
        ),
      ),
      textDirection: ui.TextDirection.ltr,
    )..layout();
    const iconW = 15.0, gap = 7.5;
    final startX = (size.width - (iconW + gap + tp.width)) / 2,
        cy = size.height / 2;
    final cut = Paint()
      ..isAntiAlias = true
      ..color = Colors.white;
    if (isPlaying) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(startX + 1.5, cy - 6.8, 4.3, 13.6),
          const Radius.circular(1.3),
        ),
        cut,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(startX + 8.6, cy - 6.8, 4.3, 13.6),
          const Radius.circular(1.3),
        ),
        cut,
      );
    } else {
      final path = Path()
        ..moveTo(startX + 2.0, cy - 6.8)
        ..lineTo(startX + 14.2, cy)
        ..lineTo(startX + 2.0, cy + 6.8)
        ..close();
      canvas.drawPath(path, cut);
      canvas.drawPath(
        path,
        Paint()
          ..isAntiAlias = true
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2
          ..strokeJoin = StrokeJoin.round,
      );
    }
    tp.paint(
      canvas,
      Offset(startX + iconW + gap, (size.height - tp.height) / 2),
    );
    canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _CutoutPlayPillPainter old) =>
      old.pillBg != pillBg || old.isPlaying != isPlaying;
}

class MornyeAppleTrackRow extends StatelessWidget {
  const MornyeAppleTrackRow({
    super.key,
    required this.trackNumber,
    required this.title,
    this.guestArtist,
    this.isLoved = false,
    this.isCurrent = false,
    this.isPlaying = false,
    this.isSelectionMode = false,
    this.isSelected = false,
    this.showTopDivider = false,
    this.isLastTrack = false,
    this.showDivider = true,
    required this.onTap,
    this.onLongPress,
    required this.onMore,
    this.onMoreWithContext,
  });
  final int? trackNumber;
  final String title;
  final String? guestArtist;
  final bool isLoved,
      isCurrent,
      isPlaying,
      isSelectionMode,
      isSelected,
      showTopDivider,
      isLastTrack,
      showDivider;
  final VoidCallback onTap, onMore;
  final ValueChanged<BuildContext>? onMoreWithContext;
  final VoidCallback? onLongPress;

  TextStyle _plusStyle(bool light, double size, FontWeight w, double alpha) =>
      light
      ? TextStyle(
          fontSize: size,
          fontWeight: w,
          color: Colors.black.withValues(alpha: alpha),
        )
      : TextStyle(
          fontSize: size,
          fontWeight: w,
          foreground: Paint()
            ..blendMode = BlendMode.plus
            ..color = Colors.white.withValues(alpha: alpha),
        );

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final light = scheme.brightness == Brightness.light;
    final fg = scheme.onSurface;
    final hasGuest = guestArtist != null && guestArtist!.isNotEmpty;
    final lead = isSelectionMode
        ? Icon(
            isSelected
                ? CupertinoIcons.checkmark_circle_fill
                : CupertinoIcons.circle,
            size: 20,
            color: fg.withValues(alpha: isSelected ? 0.95 : 0.42),
          )
        : isCurrent
        ? Icon(
            isPlaying
                ? CupertinoIcons.speaker_2_fill
                : CupertinoIcons.pause_fill,
            size: 15,
            color: fg,
          )
        : Text(
            (trackNumber ?? '-').toString(),
            style: _plusStyle(light, 15.5, FontWeight.w500, 0.54),
          );
    return RepaintBoundary(
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (showTopDivider)
              _PlusHairline(indent: 20, light: light, strong: true),
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 46.5),
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(6, 5.5, 8, 5.5),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: 14,
                      child: isLoved
                          ? Center(
                              child: Text(
                                String.fromCharCode(CupertinoIcons.star_fill.codePoint),
                                style: TextStyle(
                                  fontFamily: CupertinoIcons.star_fill.fontFamily,
                                  package: CupertinoIcons.star_fill.fontPackage,
                                  fontSize: 9.8,
                                  height: 1.0,
                                  color: light ? Colors.black.withValues(alpha: 0.48) : null,
                                  foreground: light
                                      ? null
                                      : (Paint()
                                        ..blendMode = BlendMode.plus
                                        ..color = Colors.white.withValues(alpha: 0.52)),
                                ),
                              ),
                            )
                          : null,
                    ),
                    SizedBox(width: 24, child: Center(child: lead)),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15.6,
                              fontWeight: isCurrent
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                              color: fg.withValues(alpha: 0.96),
                              letterSpacing: -0.15,
                            ),
                          ),
                          if (hasGuest) ...[
                            const SizedBox(height: 2),
                            Text(
                              guestArtist!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: _plusStyle(
                                light,
                                13.4,
                                FontWeight.w500,
                                0.52,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (!isSelectionMode)
                      Builder(
                        builder: (btnCtx) => GestureDetector(
                          onTap: () => onMoreWithContext != null ? onMoreWithContext!(btnCtx) : onMore(),
                          behavior: HitTestBehavior.opaque,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(10, 7, 12, 7),
                            child: CustomPaint(
                              size: const Size(20, 5),
                              painter: _PlusDotsPainter(light: light),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (showDivider)
              _PlusHairline(
                indent: isLastTrack ? 20 : 48,
                light: light,
                strong: isLastTrack,
              ),
          ],
        ),
      ),
    );
  }
}

class _PlusHairline extends StatelessWidget {
  const _PlusHairline({required this.indent, required this.light, required this.strong});
  final double indent;
  final bool light, strong;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsetsDirectional.only(start: indent, end: 20),
      child: CustomPaint(
        size: const Size(double.infinity, 1),
        painter: _AppleCrispLinePainter(light: light, strong: strong),
      ),
    );
  }
}

class _AppleCrispLinePainter extends CustomPainter {
  const _AppleCrispLinePainter({required this.light, required this.strong});
  final bool light, strong;
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..strokeWidth = 0.8
      ..blendMode = light ? BlendMode.srcOver : BlendMode.plus
      ..color = light
          ? Color.fromRGBO(0, 0, 0, strong ? 0.17 : 0.13)
          : Color.fromRGBO(255, 255, 255, strong ? 0.25 : 0.20);
    canvas.drawLine(const Offset(0, 0.5), Offset(size.width, 0.5), p);
  }

  @override
  bool shouldRepaint(covariant _AppleCrispLinePainter o) =>
      o.light != light || o.strong != strong;
}

class _PlusDotsPainter extends CustomPainter {
  const _PlusDotsPainter({required this.light});
  final bool light;
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..isAntiAlias = true
      ..blendMode = light ? BlendMode.srcOver : BlendMode.plus
      ..color = light
          ? Colors.black.withValues(alpha: 0.56)
          : Colors.white.withValues(alpha: 0.56);
    final cy = size.height / 2;
    for (final cx in const [2.5, 10.0, 17.5]) {
      canvas.drawCircle(Offset(cx, cy), 2.15, p);
    }
  }

  @override
  bool shouldRepaint(covariant _PlusDotsPainter o) => o.light != light;
}

class MornyeAppleAlbumFooter extends StatelessWidget {
  const MornyeAppleAlbumFooter({
    super.key,
    this.releaseDate,
    required this.trackCount,
    required this.totalSeconds,
    this.copyright,
    this.label,
  });
  final String? releaseDate, copyright, label;
  final int trackCount, totalSeconds;
  String? _fmtDate(BuildContext context, String? raw) {
    final r = raw?.trim() ?? '';
    if (r.isEmpty) {
      return null;
    }
    final dt = DateTime.tryParse(r.length >= 10 ? r.substring(0, 10) : r);
    return dt != null
        ? DateFormat.yMMMMd(
            Localizations.localeOf(context).toString(),
          ).format(dt)
        : r;
  }

  @override
  Widget build(BuildContext context) {
    final light = Theme.of(context).brightness == Brightness.light;
    final st = light
        ? TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w500,
            color: Colors.black.withValues(alpha: 0.54),
            height: 1.46,
          )
        : TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w500,
            height: 1.46,
            foreground: Paint()
              ..blendMode = BlendMode.plus
              ..color = Colors.white.withValues(alpha: 0.50),
          );
    final mins = (totalSeconds / 60).round();
    final dateLine = _fmtDate(context, releaseDate);
    final copy = copyright?.trim() ?? '', lbl = label?.trim() ?? '';
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 110),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (dateLine != null) Text(dateLine, style: st),
          Text(
            mins > 0
                ? '$trackCount canciones, $mins minutos'
                : '$trackCount canciones',
            style: st,
          ),
          if (copy.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(copy, style: st),
          ],
          if (lbl.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              'SELLO DISCOGRÁFICO',
              style: st.copyWith(
                fontSize: 11.2,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.4,
              ),
            ),
            const SizedBox(height: 2),
            Text(lbl, style: st.copyWith(fontSize: 15.0)),
          ],
        ],
      ),
    );
  }
}

class MornyeAppleTrackSwipe extends StatefulWidget {
  const MornyeAppleTrackSwipe({
    super.key,
    required this.child,
    required this.onQueue,
    required this.onAddToPlaylist,
    required this.onMore,
    this.enabled = true,
  });

  final Widget child;
  final Future<void> Function(bool fullSwipe) onQueue;
  final VoidCallback onAddToPlaylist;
  final VoidCallback onMore;
  final bool enabled;

  @override
  State<MornyeAppleTrackSwipe> createState() => _MornyeAppleTrackSwipeState();
}

class _MornyeAppleTrackSwipeState extends State<MornyeAppleTrackSwipe>
    with SingleTickerProviderStateMixin {
  static const double _rightSnap = 84.0;
  static const double _leftSnap = 148.0;
  static const Color _purple = Color(0xFF5E5CE6);
  static const Color _addGray = Color(0xFFE5E7EA);
  static const Color _addBlue = Color(0xFF0A66C2);

  late final AnimationController _anim = AnimationController.unbounded(vsync: this);
  double _dx = 0.0;
  bool _hapticFired = false;

  @override
  void initState() {
    super.initState();
    _anim.addListener(() {
      if (mounted) setState(() => _dx = _anim.value);
    });
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  void _to(double target, {bool bounce = true}) {
    _anim.value = _dx;
    _anim.animateTo(
      target,
      duration: Duration(milliseconds: bounce ? 300 : 220),
      curve: bounce ? Curves.easeOutBack : Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth;
        final fullRight = _dx >= w * 0.52;
        final fullLeft = _dx <= -w * 0.54;
        final scheme = Theme.of(context).colorScheme;
        final moreBg = Color.lerp(scheme.surface, Colors.black, 0.14)!;
        return GestureDetector(
          behavior: HitTestBehavior.translucent,
          onHorizontalDragStart: (_) => _anim.stop(),
          onHorizontalDragUpdate: (d) {
            var next = _dx + (d.primaryDelta ?? 0.0);
            if (next > w * 0.90) next = w * 0.90;
            if (next < -w * 0.90) next = -w * 0.90;
            final fullNow = next >= w * 0.52 || next <= -w * 0.54;
            if (fullNow && !_hapticFired) {
              _hapticFired = true;
              HapticFeedback.mediumImpact();
            } else if (!fullNow && _hapticFired) {
              _hapticFired = false;
            }
            setState(() => _dx = next);
          },
          onHorizontalDragEnd: (d) {
            final vx = d.primaryVelocity ?? 0.0;
            if (fullRight || vx > 950) {
              _hapticFired = false;
              HapticFeedback.mediumImpact();
              widget.onQueue(true);
              _to(0.0, bounce: false);
            } else if (_dx >= 44.0 || vx > 360) {
              _to(_rightSnap, bounce: true);
            } else if (fullLeft || vx < -950) {
              _hapticFired = false;
              HapticFeedback.mediumImpact();
              widget.onAddToPlaylist();
              _to(0.0, bounce: false);
            } else if (_dx <= -48.0 || vx < -360) {
              _to(-_leftSnap, bounce: true);
            } else {
              _to(0.0, bounce: false);
            }
          },
          onTap: _dx.abs() > 2.0 ? () => _to(0.0, bounce: false) : null,
          child: ClipRect(
            child: Stack(
              children: [
                if (_dx > 0.5)
                  Positioned.fill(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          HapticFeedback.lightImpact();
                          widget.onQueue(false);
                          _to(0.0, bounce: false);
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 120),
                          curve: Curves.easeOutCubic,
                          width: fullRight ? w : _dx.clamp(0.0, w),
                          color: _purple,
                          alignment: Alignment.center,
                          child: const Icon(
                            Icons.playlist_play_rounded,
                            color: Colors.white,
                            size: 26,
                          ),
                        ),
                      ),
                    ),
                  ),
                if (_dx < -0.5)
                  Positioned.fill(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: SizedBox(
                        width: (-_dx).clamp(0.0, w),
                        child: fullLeft
                            ? Container(
                                color: _addBlue,
                                alignment: Alignment.center,
                                child: const Icon(
                                  Icons.add_rounded,
                                  color: Colors.white,
                                  size: 28,
                                ),
                              )
                            : Row(
                                children: [
                                  Expanded(
                                    flex: 36,
                                    child: GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onTap: () {
                                        _to(0.0, bounce: false);
                                        widget.onMore();
                                      },
                                      child: Container(
                                        color: moreBg,
                                        alignment: Alignment.center,
                                        child: Icon(
                                          Icons.more_vert,
                                          color: scheme.onSurface.withValues(alpha: 0.92),
                                          size: 22,
                                        ),
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    flex: 64,
                                    child: GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onTap: () {
                                        _to(0.0, bounce: false);
                                        widget.onAddToPlaylist();
                                      },
                                      child: Container(
                                        color: _addGray,
                                        alignment: Alignment.center,
                                        child: const Icon(
                                          Icons.add_rounded,
                                          color: _addBlue,
                                          size: 26,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    ),
                  ),
                Transform.translate(
                  offset: Offset(_dx, 0),
                  child: ColoredBox(
                    color: _dx.abs() > 0.5 ? scheme.surface : Colors.transparent,
                    child: IgnorePointer(
                      ignoring: _dx.abs() > 4.0,
                      child: widget.child,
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
}

class MornyeCascadeTile extends StatefulWidget {
  const MornyeCascadeTile({
    super.key,
    required this.index,
    required this.child,
  });
  final int index;
  final Widget child;

  @override
  State<MornyeCascadeTile> createState() => _MornyeCascadeTileState();
}

class _MornyeCascadeTileState extends State<MornyeCascadeTile>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
  );
  late final Animation<double> _curve = CurvedAnimation(
    parent: _c,
    curve: const Cubic(0.22, 1.0, 0.36, 1.0),
  );

  @override
  void initState() {
    super.initState();
    final delay = Duration(milliseconds: (widget.index.clamp(0, 10) * 34));
    if (delay == Duration.zero) {
      _c.forward();
    } else {
      Future.delayed(delay, () {
        if (mounted) _c.forward();
      });
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return widget.child;
    return AnimatedBuilder(
      animation: _curve,
      child: widget.child,
      builder: (context, child) {
        final t = _curve.value;
        if (t >= 0.999) return child!;
        return Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(-26.0 * (1.0 - t), 0),
            child: child,
          ),
        );
      },
    );
  }
}
