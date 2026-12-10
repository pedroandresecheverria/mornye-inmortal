part of 'player_lyrics.dart';

/// A compact timed line using the full player's word sweep and playback clock.
/// Supplements stay in the full lyrics view.
class WordTimedLyricLine extends StatelessWidget {
  const WordTimedLyricLine({
    super.key,
    required this.line,
    required this.initialPosition,
    required this.seekPreview,
    required this.style,
    this.maxLines,
  });

  final LyricLine line;
  final Duration initialPosition;
  final ValueListenable<Duration?> seekPreview;
  final TextStyle style;
  final int? maxLines;

  /// The line reads and sweeps in its own direction.
  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: strongTextDirection(line.text) ?? Directionality.of(context),
    child: _WordHighlightedLyricLine(
      line: line,
      colorScheme: Theme.of(context).colorScheme,
      animate: true,
      initialPosition: initialPosition,
      seekPreview: seekPreview,
      supplementVisibility: Offset.zero,
      pronunciationLayout: null,
      textAlign: TextAlign.start,
      textStyle: style,
      maxLines: maxLines,
    ),
  );
}

class _WordHighlightedLyricLine extends ConsumerStatefulWidget {
  final LyricLine line;
  final ColorScheme colorScheme;
  final bool animate;
  final Duration initialPosition;
  final ValueListenable<Duration?> seekPreview;
  final Offset supplementVisibility;
  final LyricPronunciationLayout? pronunciationLayout;
  final TextAlign textAlign;
  final TextStyle? textStyle;
  final int? maxLines;

  const _WordHighlightedLyricLine({
    required this.line,
    required this.colorScheme,
    required this.animate,
    required this.initialPosition,
    required this.seekPreview,
    required this.supplementVisibility,
    required this.pronunciationLayout,
    required this.textAlign,
    this.textStyle,
    this.maxLines,
  });

  @override
  ConsumerState<_WordHighlightedLyricLine> createState() =>
      _WordHighlightedLyricLineState();
}

class _WordHighlightedLyricLineState
    extends ConsumerState<_WordHighlightedLyricLine>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _animationClock;
  final Stopwatch _elapsedClock = Stopwatch();
  ProviderSubscription<Duration>? _positionSubscription;
  ProviderSubscription<bool>? _playingSubscription;
  ProviderSubscription<bool>? _loadingSubscription;
  ProviderSubscription<double>? _speedSubscription;

  late Duration _anchorPosition;
  Duration _anchorElapsed = Duration.zero;
  bool _playing = false;
  bool _loading = false;
  double _speed = 1;

  /// Runs the clock a little fast or slow toward the reported position;
  /// see [_follow].
  double _catchUp = 1;
  bool _tickerEnabled = true;
  bool _useInitialPosition = true;
  Duration _visualEnd = Duration.zero;
  Duration _displayLead = Duration.zero;

  // An inactive app is still on screen, as in [SyncedLyricsView]: the sweep
  // keeps pace with the lines behind another app's window.
  bool get _visible =>
      widget.animate &&
      _tickerEnabled &&
      switch (WidgetsBinding.instance.lifecycleState) {
        null || AppLifecycleState.resumed || AppLifecycleState.inactive => true,
        _ => false,
      };

  bool get _advancing =>
      _visible &&
      _playing &&
      !_loading &&
      _speed > 0 &&
      widget.seekPreview.value == null;

  bool get _shouldAnimate => _advancing && _currentPosition() < _visualEnd;

  Duration _positionAt({required bool advance}) {
    final elapsed = (_elapsedClock.elapsed - _anchorElapsed).inMicroseconds;
    // The catch-up pace has closed its gap after the window. Reports come
    // every half second; without one the clock keeps playback's pace.
    final paced = elapsed.clamp(0, syncedLyricsCatchUpWindow.inMicroseconds);
    return interpolatedSyncedLyricsPosition(
      anchorPosition: _anchorPosition,
      elapsedSinceAnchor: Duration(
        microseconds: ((elapsed + paced * (_catchUp - 1)) * _speed).round(),
      ),
      isPlaying: advance,
    );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _elapsedClock.start();
    _anchorElapsed = _elapsedClock.elapsed;
    _anchorPosition = widget.initialPosition;
    _playing = ref.read(playbackPlayingProvider);
    _loading = ref.read(playbackLoadingProvider);
    _animationClock = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 1),
    )..addListener(_animationTick);
    widget.seekPreview.addListener(_previewChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tickerEnabled = TickerMode.valuesOf(context).enabled;
    _displayLead = lyricsDisplayLead(
      displayOf(View.maybeOf(context))?.refreshRate,
    );
    _updateVisualEnd();
    _syncSubscriptions();
  }

  void _syncSubscriptions() {
    if (!_visible) {
      _useInitialPosition = false;
      _positionSubscription?.close();
      _playingSubscription?.close();
      _loadingSubscription?.close();
      _speedSubscription?.close();
      _positionSubscription = null;
      _playingSubscription = null;
      _loadingSubscription = null;
      _speedSubscription = null;
      _animationClock.stop();
      return;
    }
    if (_positionSubscription != null) {
      _syncAnimationClock();
      return;
    }
    _playing = ref.read(playbackPlayingProvider);
    _loading = ref.read(playbackLoadingProvider);
    final speed = ref.read(playbackStateProvider).value?.speed ?? 1;
    _speed = speed.isFinite && speed > 0 ? speed : 0;
    if (!_useInitialPosition) {
      _anchorAt(widget.seekPreview.value ?? ref.read(playbackPositionProvider));
    }
    _useInitialPosition = false;
    _positionSubscription = ref.listenManual<Duration>(
      playbackPositionProvider,
      (previous, next) => _updateReportedPosition(next),
    );
    _playingSubscription = ref.listenManual<bool>(
      playbackPlayingProvider,
      (previous, next) => _updateTransportState(playing: next),
    );
    _loadingSubscription = ref.listenManual<bool>(
      playbackLoadingProvider,
      (previous, next) => _updateTransportState(loading: next),
    );
    _speedSubscription = ref.listenManual<double>(
      playbackStateProvider.select((state) => state.value?.speed ?? 1),
      (previous, next) => _updateTransportState(speed: next),
    );
    _syncAnimationClock();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _syncSubscriptions();
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(covariant _WordHighlightedLyricLine oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.seekPreview != widget.seekPreview) {
      oldWidget.seekPreview.removeListener(_previewChanged);
      widget.seekPreview.addListener(_previewChanged);
      _previewChanged();
    }
    if (oldWidget.line != widget.line) {
      _anchorAt(widget.initialPosition);
      _updateVisualEnd();
      _syncAnimationClock();
    } else if (oldWidget.initialPosition != widget.initialPosition &&
        widget.seekPreview.value == null) {
      // A parent rebuilding passes the position again, like a playback
      // report.
      _follow(widget.initialPosition);
      _syncAnimationClock();
    }
    if (oldWidget.animate != widget.animate) {
      _syncSubscriptions();
    }
  }

  /// The audio position, which anchors and playback reports are kept in.
  Duration _audioPosition() =>
      widget.seekPreview.value ?? _positionAt(advance: _advancing);

  /// The position the sweep is drawn for: while it advances, the audio
  /// position plus the time a frame takes to reach the screen.
  Duration _currentPosition() {
    final position = _audioPosition();
    return _advancing ? position + _displayLead * _speed : position;
  }

  void _previewChanged() {
    if (!mounted || !_visible) return;
    _anchorAt(widget.seekPreview.value ?? ref.read(playbackPositionProvider));
    _syncAnimationClock();
    setState(() {});
  }

  void _anchorAt(Duration position) {
    _anchorPosition = position;
    _anchorElapsed = _elapsedClock.elapsed;
    _catchUp = 1;
  }

  /// Brings the clock to [reported]: at once for a seek or while it stands
  /// still, else from where it is at a slightly different pace, so the
  /// sweep never steps back.
  void _follow(Duration reported) {
    final predicted = _audioPosition();
    final rate = _advancing
        ? syncedLyricsCatchUpRate(
            predictedPosition: predicted,
            reportedPosition: reported,
          )
        : null;
    _anchorAt(rate == null ? reported : predicted);
    if (rate != null) _catchUp = rate;
  }

  void _updateReportedPosition(Duration position) {
    if (!mounted || widget.seekPreview.value != null) return;
    final predicted = _currentPosition();
    _follow(position);
    _syncAnimationClock();
    // A held line stays visible through an instrumental/outro. Once every
    // envelope has settled, later position reports cannot change its pixels.
    if (!_animationClock.isAnimating &&
        (predicted < _visualEnd || _currentPosition() < _visualEnd)) {
      setState(() {});
    }
  }

  void _updateTransportState({bool? playing, bool? loading, double? speed}) {
    if (!mounted) return;
    final position = _audioPosition();
    if (playing != null) _playing = playing;
    if (loading != null) _loading = loading;
    if (speed != null) _speed = speed.isFinite && speed > 0 ? speed : 0;
    _anchorAt(
      widget.seekPreview.value ??
          (_advancing ? position : ref.read(playbackPositionProvider)),
    );
    _syncAnimationClock();
    setState(() {});
  }

  void _syncAnimationClock() {
    if (_shouldAnimate) {
      if (!_animationClock.isAnimating) {
        _animationClock.repeat();
      }
    } else {
      _animationClock.stop();
    }
  }

  void _animationTick() {
    if (_currentPosition() >= _visualEnd) _animationClock.stop();
  }

  void _updateVisualEnd() {
    final decorativeMotion =
        !MediaQuery.disableAnimationsOf(context) &&
        !ref.read(lowEndDeviceProvider);
    final glow = context.isMornye;
    var end = Duration.zero;
    for (final words in [
      widget.line.words,
      widget.line.romanizationWords,
      widget.line.translationWords,
    ]) {
      for (var index = 0; index < words.length; index++) {
        var wordEnd = _segmentEnd(words, index);
        if (decorativeMotion && identical(words, widget.line.words)) {
          // Glow fades for 500ms after a held word; short-word lift may finish
          // later than the color sweep (start + 540ms).
          if (glow) wordEnd += const Duration(milliseconds: 500);
          final liftEnd = words[index].time + const Duration(milliseconds: 540);
          if (liftEnd > wordEnd) wordEnd = liftEnd;
        }
        if (wordEnd > end) end = wordEnd;
      }
    }
    _visualEnd = end;
  }

  Duration _segmentEnd(List<LyricWord> words, int index) {
    final word = words[index];
    final start = word.time;
    if (word.end != null && word.end! >= start) return word.end!;
    if (index + 1 < words.length) {
      final next = words[index + 1].time;
      if (next > start) return next;
    }
    final lineEnd = widget.line.end;
    if (lineEnd != null && lineEnd > start) return lineEnd;
    return start + const Duration(milliseconds: 650);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.seekPreview.removeListener(_previewChanged);
    _positionSubscription?.close();
    _playingSubscription?.close();
    _loadingSubscription?.close();
    _speedSubscription?.close();
    _animationClock.dispose();
    _elapsedClock.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // The line's own direction, which its row is laid out in.
    final lineDirection = Directionality.of(context);
    final style =
        widget.textStyle ??
        _primaryLyricStyle(context, background: widget.line.isBackground);
    final primary = widget.line.hasWordTiming
        ? _buildTimedText(widget.line.text, widget.line.words, style)
        : Text(
            widget.line.text,
            textAlign: widget.textAlign,
            style: style.copyWith(color: widget.colorScheme.onSurface),
            maxLines: widget.maxLines,
            overflow: widget.maxLines == null ? null : TextOverflow.ellipsis,
          );
    // Both scripts share this state's position interpolation and animation
    // clock, including pause, seek and track changes.
    return _withLyricSupplements(
      context,
      widget.line,
      primary,
      widget.colorScheme.onSurface,
      direction: lineDirection,
      timedText: _buildTimedText,
      timedSupplementText: (text, words, style) {
        final direction = strongTextDirection(text) ?? lineDirection;
        return _buildTimedText(
          text,
          words,
          style,
          lift: false,
          textDirection: direction,
          textAlign: _supplementTextAlign(
            widget.textAlign,
            lineDirection,
            direction,
          ),
        );
      },
      visibility: widget.supplementVisibility,
      pronunciationLayout: widget.pronunciationLayout,
      textAlign: widget.textAlign,
    );
  }

  Widget _buildTimedText(
    String text,
    List<LyricWord> words,
    TextStyle style, {
    bool lift = true,
    TextDirection? textDirection,
    TextAlign? textAlign,
  }) {
    final mornye = context.isMornye;
    final isBg = widget.line.isBackground;
    final highlightedColor = mornye ? (isBg ? const Color(0x5CFFFFFF) : Colors.white) : widget.colorScheme.onSurface;
    final pendingColor = mornye
        ? (isBg ? const Color(0x14FFFFFF) : const Color(0x1CFFFFFF))
        : widget.colorScheme.onSurfaceVariant.withValues(alpha: 0.6);
    return _SweepingTimedLyricText(
      segments: [for (final word in words) word.text],
      starts: [for (final word in words) word.time],
      ends: [
        for (var index = 0; index < words.length; index++)
          _segmentEnd(words, index),
      ],
      currentPosition: _currentPosition,
      repaint: _animationClock,
      style: style,
      textDirection: textDirection,
      textAlign: textAlign ?? widget.textAlign,
      pendingColor: pendingColor,
      highlightedColor: highlightedColor,
      semanticsLabel: text,
      // Sung words rise in both styles; the glow behind held words belongs
      // to Mornye's look. Each risen word paints the line again on every
      // frame and the glow filters it, so a low-end device skips the rise,
      // and the glow needs a device that draws filtered lyrics (like the
      // blur of the lines around the current one).
      liftEnabled:
          lift &&
          !MediaQuery.disableAnimationsOf(context) &&
          !ref.watch(lowEndDeviceProvider),
      glowEnabled: mornye,
      maxLines: widget.maxLines,
    );
  }
}

class _SweepingTimedLyricText extends StatefulWidget {
  final List<String> segments;
  final List<Duration> starts;
  final List<Duration> ends;
  final Duration Function() currentPosition;
  final Listenable repaint;
  final TextStyle style;

  /// The text's direction when it differs from its row's: a translation
  /// under a line in another script.
  final TextDirection? textDirection;
  final TextAlign textAlign;
  final Color pendingColor;
  final Color highlightedColor;
  final String semanticsLabel;
  final bool liftEnabled;

  /// Glows behind held words while [liftEnabled].
  final bool glowEnabled;
  final int? maxLines;

  const _SweepingTimedLyricText({
    required this.segments,
    required this.starts,
    required this.ends,
    required this.currentPosition,
    required this.repaint,
    required this.style,
    this.textDirection,
    required this.textAlign,
    required this.pendingColor,
    required this.highlightedColor,
    required this.semanticsLabel,
    required this.liftEnabled,
    required this.glowEnabled,
    this.maxLines,
  });

  @override
  State<_SweepingTimedLyricText> createState() =>
      _SweepingTimedLyricTextState();
}

class _SweepingTimedLyricTextState extends State<_SweepingTimedLyricText> {
  TextPainter? _pendingPainter;
  TextPainter? _highlightedPainter;
  String? _cachedText;
  TextStyle? _cachedStyle;
  TextAlign? _cachedAlignment;
  TextDirection? _cachedDirection;
  TextScaler? _cachedScaler;
  Locale? _cachedLocale;
  Color? _cachedPendingColor;
  Color? _cachedHighlightedColor;
  int? _cachedMaxLines;
  List<String>? _cachedSegments;
  List<List<Rect>>? _cachedSegmentBoxes;
  List<List<TextDirection>>? _cachedSegmentDirections;
  double? _cachedMinWidth;
  double? _cachedMaxWidth;

  void _ensurePainters(
    String text,
    TextDirection textDirection,
    TextScaler textScaler,
    Locale? locale,
  ) {
    if (_cachedText == text &&
        _cachedStyle == widget.style &&
        _cachedAlignment == widget.textAlign &&
        _cachedDirection == textDirection &&
        _cachedScaler == textScaler &&
        _cachedLocale == locale &&
        _cachedMaxLines == widget.maxLines &&
        _cachedPendingColor == widget.pendingColor &&
        _cachedHighlightedColor == widget.highlightedColor) {
      return;
    }

    _pendingPainter?.dispose();
    _highlightedPainter?.dispose();
    _cachedSegmentBoxes = null;
    _cachedSegmentDirections = null;
    _pendingPainter = TextPainter(
      text: TextSpan(
        text: text,
        style: widget.style.copyWith(color: widget.pendingColor),
      ),
      textAlign: widget.textAlign,
      textDirection: textDirection,
      textScaler: textScaler,
      locale: locale,
      maxLines: widget.maxLines,
      ellipsis: widget.maxLines == null ? null : '\u2026',
    );
    _highlightedPainter = TextPainter(
      text: TextSpan(
        text: text,
        style: widget.style.copyWith(color: widget.highlightedColor),
      ),
      textAlign: widget.textAlign,
      textDirection: textDirection,
      textScaler: textScaler,
      locale: locale,
      maxLines: widget.maxLines,
      ellipsis: widget.maxLines == null ? null : '\u2026',
    );
    _cachedText = text;
    _cachedStyle = widget.style;
    _cachedAlignment = widget.textAlign;
    _cachedDirection = textDirection;
    _cachedScaler = textScaler;
    _cachedLocale = locale;
    _cachedMaxLines = widget.maxLines;
    _cachedPendingColor = widget.pendingColor;
    _cachedHighlightedColor = widget.highlightedColor;
  }

  (List<List<Rect>>, List<List<TextDirection>>) _segmentBoxes(
    double minWidth,
    double maxWidth,
  ) {
    if (_cachedSegmentBoxes != null &&
        _cachedSegmentDirections != null &&
        _cachedMinWidth == minWidth &&
        _cachedMaxWidth == maxWidth &&
        listEquals(_cachedSegments, widget.segments)) {
      return (_cachedSegmentBoxes!, _cachedSegmentDirections!);
    }

    final segmentBoxes = <List<Rect>>[];
    final segmentDirections = <List<TextDirection>>[];
    // Each run sweeps in the direction it is laid out in: a Latin word or a
    // number in an Arabic line reads left to right, an Arabic word in a
    // Latin line right to left. A word split into several runs on one row
    // (a font change) takes them in its own reading order, else in the
    // line's.
    final lineRightToLeft = _cachedDirection == TextDirection.rtl;
    var segmentOffset = 0;
    for (final segment in widget.segments) {
      final segmentEnd = segmentOffset + segment.length;
      // Select the whole timed word, keeping paragraph shaping and wrapping
      // intact. All of its text runs share the same vertical movement.
      final textBoxes = _highlightedPainter!
          .getBoxesForSelection(
            TextSelection(baseOffset: segmentOffset, extentOffset: segmentEnd),
            boxHeightStyle: BoxHeightStyle.max,
          )
          .toList();
      final direction = textBoxes.firstOrNull?.direction;
      final rightToLeft = textBoxes.every((box) => box.direction == direction)
          ? direction == TextDirection.rtl
          : lineRightToLeft;
      textBoxes.sort((a, b) {
        final row = a.top.compareTo(b.top);
        if (row != 0) return row;
        return rightToLeft
            ? b.left.compareTo(a.left)
            : a.left.compareTo(b.left);
      });
      segmentBoxes.add([for (final box in textBoxes) box.toRect()]);
      segmentDirections.add([for (final box in textBoxes) box.direction]);
      segmentOffset = segmentEnd;
    }
    // Snapshot contents: callers can rebuild equal lists or mutate boundaries
    // without changing the joined text. Timing is supplied separately below.
    _cachedSegments = List<String>.of(widget.segments);
    _cachedMinWidth = minWidth;
    _cachedMaxWidth = maxWidth;
    _cachedSegmentBoxes = segmentBoxes;
    _cachedSegmentDirections = segmentDirections;
    return (segmentBoxes, segmentDirections);
  }

  @override
  void dispose() {
    _pendingPainter?.dispose();
    _highlightedPainter?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final textDirection = widget.textDirection ?? Directionality.of(context);
    final textScaler = MediaQuery.textScalerOf(context);
    final locale = Localizations.maybeLocaleOf(context);
    final text = widget.segments.join();
    _ensurePainters(text, textDirection, textScaler, locale);

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : double.infinity;
        final minWidth = constraints.hasBoundedWidth ? maxWidth : 0.0;
        final pendingPainter = _pendingPainter!
          ..layout(minWidth: minWidth, maxWidth: maxWidth);
        final highlightedPainter = _highlightedPainter!
          ..layout(minWidth: minWidth, maxWidth: maxWidth);
        final width = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : pendingPainter.width;
        final height = pendingPainter.height;
        final (segmentBoxes, segmentDirections) = _segmentBoxes(
          minWidth,
          maxWidth,
        );

        return Semantics(
          label: widget.semanticsLabel,
          child: CustomPaint(
            size: Size(width, height),
            painter: _TimedLyricSweepPainter(
              segmentBoxes: segmentBoxes,
              segmentDirections: segmentDirections,
              starts: widget.starts,
              ends: widget.ends,
              currentPosition: widget.currentPosition,
              repaint: widget.repaint,
              pendingPainter: pendingPainter,
              highlightedPainter: highlightedPainter,
              highlightLift: widget.liftEnabled ? (widget.pendingColor == const Color(0x14FFFFFF) ? 0.8 : 1.35) : 0.0,
              glowSigma: widget.glowEnabled ? textScaler.scale(widget.style.fontSize ?? 24) * 0.24 : 0.0,
            ),
          ),
        );
      },
    );
  }
}

class _TimedLyricSweepPainter extends CustomPainter {
  final List<List<Rect>> segmentBoxes;
  final List<List<TextDirection>> segmentDirections;
  final List<Duration> starts;
  final List<Duration> ends;
  final Duration Function() currentPosition;
  final TextPainter pendingPainter;
  final TextPainter highlightedPainter;
  final double highlightLift;

  /// Blur radius of the glow behind held words; 0 disables it.
  final double glowSigma;

  _TimedLyricSweepPainter({
    required this.segmentBoxes,
    required this.segmentDirections,
    required this.starts,
    required this.ends,
    required this.currentPosition,
    required Listenable repaint,
    required this.pendingPainter,
    required this.highlightedPainter,
    required this.highlightLift,
    required this.glowSigma,
  }) : super(repaint: repaint);

  void _paintLiftedText(Canvas canvas, TextPainter painter, Path clip, double lift) {
    canvas.save();
    if (lift != 0.0) canvas.translate(0.0, -lift);
    canvas.clipPath(clip, doAntiAlias: false);
    painter.paint(canvas, Offset.zero);
    canvas.restore();
  }

  double _empWave(double x) {
    final t = x.clamp(0.0, 1.0);
    if (t <= 0.0 || t >= 1.0) return 0.0;
    return t < 0.45 ? (1.0 - math.pow(1.0 - (t / 0.45), 2.2)).toDouble() : math.pow(1.0 - ((t - 0.45) / 0.55), 1.85).toDouble();
  }

  void _paintTransformedSlice(Canvas canvas, TextPainter painter, Rect clipRect, double lift, double scale) {
    canvas.save();
    if (lift != 0.0) canvas.translate(0.0, -lift);
    if (scale > 1.001) {
      canvas.translate(clipRect.center.dx, clipRect.center.dy);
      canvas.scale(scale, scale);
      canvas.translate(-clipRect.center.dx, -clipRect.center.dy);
    }
    canvas.clipRect(scale > 1.001 ? clipRect.inflate(3.0) : clipRect);
    painter.paint(canvas, Offset.zero);
    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final pendingPaths = <double, Path>{};
    final completedPaths = <double, Path>{};
    final xyloPending = <(Rect, double, double)>[];
    final xyloCompleted = <(Rect, double, double)>[];
    final partialBoxes = <(Rect, double, double, double, double, bool)>[];
    final glows = <(Path, double, double, double)>[];
    final position = currentPosition();
    final fontSize = highlightedPainter.text?.style?.fontSize ?? 34.0;
    final pendingColor = pendingPainter.text?.style?.color;
    final isMornyeSweep = pendingColor == const Color(0x1CFFFFFF) || pendingColor == const Color(0x14FFFFFF);
    final isBgSweep = pendingColor == const Color(0x14FFFFFF);
    for (var index = 0; index < segmentBoxes.length; index++) {
      final timed = index < starts.length && index < ends.length;
      final value = timed ? syncedLyricSegmentProgress(position: position, start: starts[index], end: ends[index]) : 0.0;
      final boxes = segmentBoxes[index];
      final directions = index < segmentDirections.length ? segmentDirections[index] : const <TextDirection>[];
      final width = boxes.fold<double>(0, (sum, box) => sum + box.width);
      final baseLift = highlightLift > 0 && timed ? highlightLift * syncedLyricSegmentLift(position: position, start: starts[index], end: ends[index]) : 0.0;
      final wordMs = timed ? (ends[index] - starts[index]).inMilliseconds : 0;
      final isHeldShortWord = wordMs >= 620 && width > 4.0 && width < (isBgSweep ? 105.0 : 148.0);
      final isGlowWord = wordMs >= 460 && width > 4.0 && width < (isBgSweep ? 115.0 : 165.0);
      final rawProg = (!timed || wordMs <= 0) ? 0.0 : ((position - starts[index]).inMicroseconds / (ends[index] - starts[index]).inMicroseconds).clamp(0.0, 1.0);
      final holdBoost = !isGlowWord ? 0.0 : (((wordMs - 460) / 520.0).clamp(0.32, 1.15) * (isBgSweep ? 0.55 : 1.05));
      final glow = glowSigma > 0 && isGlowWord && rawProg > 0.0 && rawProg < 1.0 ? (syncedLyricSegmentGlow(position: position, start: starts[index], end: ends[index]) * holdBoost) : 0.0;
      final glowPath = glow > 0.01 ? Path() : null;
      double maxXyloScale = 1.0;
      var consumed = 0.0;
      for (var boxIndex = 0; boxIndex < boxes.length; boxIndex++) {
        final box = boxes[boxIndex];
        if (box.width <= 0) continue;
        final rtl = boxIndex < directions.length && directions[boxIndex] == TextDirection.rtl;
        final feather = ((highlightLift > 0 ? width : box.width) * 0.30).clamp(4.0, 16.0);
        if (isHeldShortWord && rawProg > 0.0 && rawProg < 1.0) {
          final charCount = (box.width / (fontSize * 0.50)).round().clamp(2, 7);
          final sliceW = box.width / charCount;
          final amount = ((wordMs / 1600.0).clamp(0.45, 1.1)) * (isBgSweep ? 0.65 : 1.0);
          for (var ci = 0; ci < charCount; ci++) {
            final idxChar = rtl ? (charCount - 1 - ci) : ci;
            final slLeft = box.left + ci * sliceW;
            final slRect = Rect.fromLTRB(slLeft, box.top - 1.5, slLeft + sliceW, box.bottom + 1.5);
            final charDelay = (idxChar / charCount) * 0.38;
            final charX = ((rawProg - charDelay) / (1.0 - charDelay).clamp(0.35, 1.0)).clamp(0.0, 1.0);
            final wave = _empWave(charX);
            final cLift = baseLift + wave * (isBgSweep ? 1.6 : 3.1) * amount;
            final cScale = 1.0 + wave * (isBgSweep ? 0.05 : 0.085) * amount;
            if (cScale > maxXyloScale) maxXyloScale = cScale;
            xyloPending.add((slRect, cLift, cScale));
            final sRev = width * value - (consumed + idxChar * sliceW);
            if (glowPath != null && sRev > 0) {
              final cr = sRev.clamp(0.0, sliceW);
              glowPath.addRect(rtl ? Rect.fromLTRB(slRect.right - cr, slRect.top, slRect.right, slRect.bottom) : Rect.fromLTRB(slRect.left, slRect.top, slRect.left + cr, slRect.bottom));
            }
            if (value > 0 && sRev >= sliceW) xyloCompleted.add((slRect, cLift, cScale));
            else if (value > 0 && sRev > -feather) partialBoxes.add((slRect, sRev / sliceW, cLift, cScale, feather.clamp(3.0, sliceW * 0.9), rtl));
          }
          consumed += box.width;
          continue;
        }
        if (highlightLift > 0) pendingPaths.putIfAbsent(baseLift, Path.new).addRect(box);
        final revealWidth = width * value - consumed;
        if (glowPath != null && revealWidth > 0) {
          final cr = revealWidth.clamp(0.0, box.width);
          glowPath.addRect(rtl ? Rect.fromLTRB(box.right - cr, box.top, box.right, box.bottom) : Rect.fromLTRB(box.left, box.top, box.left + cr, box.bottom));
        }
        if (value > 0 && revealWidth >= box.width) completedPaths.putIfAbsent(baseLift, Path.new).addRect(box);
        else if (value > 0 && revealWidth > -feather) partialBoxes.add((box, revealWidth / box.width, baseLift, 1.0, feather, rtl));
        consumed += box.width;
      }
      if (glowPath != null) glows.add((glowPath, baseLift, maxXyloScale, glow));
    }
    if (highlightLift > 0) {
      if (isMornyeSweep) canvas.saveLayer((Offset.zero & size).inflate(4), Paint()..blendMode = BlendMode.plus);
      for (final e in pendingPaths.entries) _paintLiftedText(canvas, pendingPainter, e.value, e.key);
      for (final (r, l, sc) in xyloPending) _paintTransformedSlice(canvas, pendingPainter, r, l, sc);
      if (isMornyeSweep) canvas.restore();
    } else {
      if (isMornyeSweep) canvas.saveLayer(Offset.zero & size, Paint()..blendMode = BlendMode.plus);
      pendingPainter.paint(canvas, Offset.zero);
      if (isMornyeSweep) canvas.restore();
    }
    for (final e in completedPaths.entries) _paintLiftedText(canvas, highlightedPainter, e.value, e.key);
    for (final (r, l, sc) in xyloCompleted) _paintTransformedSlice(canvas, highlightedPainter, r, l, sc);
    for (final (box, val, lift, sc, feather, rtl) in partialBoxes) {
      final bnd = rtl ? box.right - box.width * val : box.left + box.width * val;
      final revR = rtl ? Rect.fromLTRB((bnd - feather).clamp(box.left, box.right), box.top, box.right, box.bottom) : Rect.fromLTRB(box.left, box.top, (bnd + feather).clamp(box.left, box.right), box.bottom);
      final shR = rtl ? Rect.fromLTRB(bnd - feather, box.top, bnd, box.bottom) : Rect.fromLTRB(bnd, box.top, bnd + feather, box.bottom);
      canvas.save();
      if (lift != 0.0) canvas.translate(0, -lift);
      if (sc > 1.001) { canvas.translate(box.center.dx, box.center.dy); canvas.scale(sc, sc); canvas.translate(-box.center.dx, -box.center.dy); }
      final clipR = sc > 1.001 ? revR.inflate(3.0) : revR;
      canvas.clipRect(clipR);
      canvas.saveLayer(clipR, Paint());
      highlightedPainter.paint(canvas, Offset.zero);
      canvas.drawRect(clipR, Paint()..blendMode = BlendMode.dstIn..shader = LinearGradient(colors: rtl ? const [Colors.transparent, Colors.white] : const [Colors.white, Colors.transparent]).createShader(shR));
      canvas.restore(); canvas.restore();
    }
    for (final (clip, lift, sc, glow) in glows) {
      final dynSigma = glowSigma * (0.75 + 0.55 * glow.clamp(0.0, 1.25));
      final rawB = clip.getBounds();
      final bnds = rawB.inflate(dynSigma * 3.2 + 6.0);
      canvas.save();
      canvas.translate(0, -lift);
      if (sc > 1.001) { canvas.translate(rawB.center.dx, rawB.center.dy); canvas.scale(sc, sc); canvas.translate(-rawB.center.dx, -rawB.center.dy); }
      canvas.saveLayer(bnds, Paint()..color = Color.fromRGBO(255, 255, 255, (0.42 * glow).clamp(0.0, 0.78))..imageFilter = ImageFilter.blur(sigmaX: dynSigma, sigmaY: dynSigma));
      canvas.saveLayer(bnds, Paint());
      canvas.clipPath(clip, doAntiAlias: true);
      highlightedPainter.paint(canvas, Offset.zero);
      canvas.restore(); canvas.restore(); canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _TimedLyricSweepPainter oldDelegate) {
    return oldDelegate.segmentBoxes != segmentBoxes ||
        oldDelegate.segmentDirections != segmentDirections ||
        oldDelegate.starts != starts ||
        oldDelegate.ends != ends ||
        oldDelegate.currentPosition != currentPosition ||
        oldDelegate.highlightLift != highlightLift ||
        oldDelegate.glowSigma != glowSigma ||
        oldDelegate.pendingPainter != pendingPainter ||
        oldDelegate.highlightedPainter != highlightedPainter;
  }
}
