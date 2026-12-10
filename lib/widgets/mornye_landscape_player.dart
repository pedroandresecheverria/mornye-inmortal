import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mornye/l10n/l10n.dart';
import 'package:mornye/theme/app_motion.dart';
import 'package:mornye/widgets/audio_output_button.dart';
import 'package:mornye/widgets/player_lyrics.dart';
import 'package:mornye/utils/android_tv.dart';

/// Landscape opens on the player. Lyrics can hide their bottom actions until
/// the user touches the player, while the cover and header stay in place.
class MornyeLandscapePlayer extends StatefulWidget {
  const MornyeLandscapePlayer({
    super.key,
    required this.artwork,
    required this.header,
    required this.lyrics,
    required this.queue,
    required this.controls,
    this.volume,
    required this.page,
    required this.isPlaying,
    this.hasLyrics = true,
    required this.onPageChanged,
    this.lyricsOptions,
    this.controlsHeldOpen = false,
    this.autoHideLyricsControls = true,
    this.autoHideLyricsControlsWithAccessibility = false,
  });

  final Widget artwork;
  final Widget header;
  final Widget lyrics;
  final Widget queue;
  final Widget controls;

  /// Null when the person hid the volume from the player menu.
  final Widget? volume;
  final int page;
  final bool isPlaying;
  final bool hasLyrics;
  final bool controlsHeldOpen;
  final bool autoHideLyricsControls;
  final bool autoHideLyricsControlsWithAccessibility;
  final ValueChanged<int> onPageChanged;
  final Widget? lyricsOptions;

  @override
  State<MornyeLandscapePlayer> createState() => _MornyeLandscapePlayerState();
}

class _MornyeLandscapePlayerState extends State<MornyeLandscapePlayer> {
  Timer? _hideTimer;
  bool _actionsVisible = true;
  bool _audioOutputOpen = false;

  bool get _accessibilityBlocksAutoHide =>
      MediaQuery.accessibleNavigationOf(context) &&
      !widget.autoHideLyricsControlsWithAccessibility;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!widget.autoHideLyricsControls ||
        isAndroidTv ||
        _accessibilityBlocksAutoHide) {
      _actionsVisible = true;
      _hideTimer?.cancel();
    } else {
      _scheduleHide();
    }
  }

  @override
  void didUpdateWidget(MornyeLandscapePlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.page != widget.page ||
        oldWidget.isPlaying != widget.isPlaying ||
        oldWidget.autoHideLyricsControls != widget.autoHideLyricsControls ||
        oldWidget.autoHideLyricsControlsWithAccessibility !=
            widget.autoHideLyricsControlsWithAccessibility) {
      _actionsVisible = true;
      _scheduleHide();
    } else if (oldWidget.controlsHeldOpen != widget.controlsHeldOpen) {
      _scheduleHide();
    }
  }

  void _scheduleHide() {
    _hideTimer?.cancel();
    if (widget.page != 1 ||
        !widget.autoHideLyricsControls ||
        isAndroidTv ||
        !widget.isPlaying ||
        widget.controlsHeldOpen ||
        !_actionsVisible ||
        _audioOutputOpen ||
        _accessibilityBlocksAutoHide) {
      return;
    }
    _hideTimer = Timer(const Duration(seconds: 5), () {
      if (!mounted) return;
      if (ModalRoute.of(context)?.isCurrent == false) {
        _scheduleHide();
        return;
      }
      setState(() => _actionsVisible = false);
    });
  }

  void _reveal() {
    if (!_actionsVisible) setState(() => _actionsVisible = true);
    _scheduleHide();
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    super.dispose();
  }

  // Pages dissolve on Mornye's effects spring and the actions on its fast
  // one; reduced motion cuts.
  static const _still = AppMotionSpec(Duration.zero, Curves.linear);
  AppMotionSpec get _pageFade =>
      MediaQuery.disableAnimationsOf(context) ? _still : MornyeMotion.effects;
  AppMotionSpec get _actionsFade => MediaQuery.disableAnimationsOf(context)
      ? _still
      : MornyeMotion.effectsFast;

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => _hideTimer?.cancel(),
    onPointerUp: (_) => _scheduleHide(),
    onPointerCancel: (_) => _scheduleHide(),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap:
                  widget.page == 1 &&
                      !isAndroidTv &&
                      !_accessibilityBlocksAutoHide
                  ? () {
                      setState(() => _actionsVisible = !_actionsVisible);
                      _scheduleHide();
                    }
                  : null,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 20),
                child: widget.artwork,
              ),
            ),
          ),
          Expanded(
            child: Listener(
              behavior: HitTestBehavior.translucent,
              onPointerDown: (_) {
                if (!_actionsVisible) {
                  setState(() => _actionsVisible = true);
                }
              },
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                    child: widget.header,
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) => Stack(
                        fit: StackFit.expand,
                        children: [
                          AnimatedSwitcher(
                            duration: _pageFade.duration,
                            switchInCurve: _pageFade.curve,
                            switchOutCurve: _pageFade.leaving,
                            layoutBuilder: (current, previous) => Stack(
                              fit: StackFit.expand,
                              children: [
                                for (final child in [...previous, ?current])
                                  IgnorePointer(
                                    key: child.key,
                                    ignoring: child != current,
                                    child: ExcludeSemantics(
                                      excluding: child != current,
                                      child: child,
                                    ),
                                  ),
                              ],
                            ),
                            child: widget.page == 0
                                ? SingleChildScrollView(
                                    key: const ValueKey('landscape-controls'),
                                    child: ConstrainedBox(
                                      constraints: BoxConstraints(
                                        minHeight: constraints.maxHeight,
                                      ),
                                      child: Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceEvenly,
                                        children: [
                                          widget.controls,
                                          ?widget.volume,
                                          const SizedBox(height: 48),
                                        ],
                                      ),
                                    ),
                                  )
                                : Padding(
                                    key: ValueKey(widget.page),
                                    padding: EdgeInsets.only(
                                      bottom: widget.page == 2 ? 48 : 0,
                                    ),
                                    child: widget.page == 2
                                        ? widget.queue
                                        : Stack(
                                            fit: StackFit.expand,
                                            children: [
                                              _LandscapeLyricsViewport(
                                                controlsVisible:
                                                    _actionsVisible,
                                                child: widget.lyrics,
                                              ),
                                              if (widget.lyricsOptions != null)
                                                PositionedDirectional(
                                                  end: 20,
                                                  bottom: 52,
                                                  child: IgnorePointer(
                                                    ignoring: !_actionsVisible,
                                                    child: AnimatedOpacity(
                                                      opacity: _actionsVisible
                                                          ? 1
                                                          : 0,
                                                      duration:
                                                          _actionsFade.duration,
                                                      curve: _actionsFade.curve,
                                                      child:
                                                          widget.lyricsOptions!,
                                                    ),
                                                  ),
                                                ),
                                            ],
                                          ),
                                  ),
                          ),
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: 14,
                            height: 48,
                            child: GestureDetector(
                              key: const ValueKey('landscape-actions-reveal'),
                              behavior: HitTestBehavior.opaque,
                              onTap: _reveal,
                              child: IgnorePointer(
                                ignoring: !_actionsVisible,
                                child: ExcludeSemantics(
                                  excluding: !_actionsVisible,
                                  child: TweenAnimationBuilder<double>(
                                    tween: Tween(end: _actionsVisible ? 1.0 : 0.0),
                                    duration: _actionsFade.duration,
                                    curve: _actionsFade.curve,
                                    builder: (context, fa, _) => Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 20),
                                      child: Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          MornyeBottomCircleToggle(
                                            isLyrics: true,
                                            enabled: widget.hasLyrics,
                                            fadeAlpha: fa,
                                            active: widget.page == 1,
                                            tooltip: widget.page == 1
                                                ? context.l10n.nowPlayingTabPlayer
                                                : context.l10n.nowPlayingTabLyrics,
                                            onPressed: () => widget.onPageChanged(widget.page == 1 ? 0 : 1),
                                          ),
                                          AudioOutputButton(
                                            color: Colors.white,
                                            fadeAlpha: fa,
                                            onPickerChanged: (open) {
                                              if (!mounted) return;
                                              setState(() => _audioOutputOpen = open);
                                              _scheduleHide();
                                            },
                                          ),
                                          MornyeBottomCircleToggle(
                                            isLyrics: false,
                                            fadeAlpha: fa,
                                            active: widget.page == 2,
                                            tooltip: context.l10n.nowPlayingUpNext,
                                            onPressed: () => widget.onPageChanged(widget.page == 2 ? 0 : 2),
                                          ),
                                        ],
                                      ),
                                    ),                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Let lyrics pass behind the footer without leaving readable text underneath
/// its controls. A single opacity mask recedes when those controls hide.
class _LandscapeLyricsViewport extends ConsumerWidget {
  const _LandscapeLyricsViewport({
    required this.controlsVisible,
    required this.child,
  });

  final bool controlsVisible;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ClipRect(
      key: const ValueKey('landscape-lyrics-viewport'),
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: controlsVisible ? 1 : 0),
        // Follows the actions it makes room for.
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : MornyeMotion.effectsFast.duration,
        curve: MornyeMotion.effectsFast.curve,
        child: child,
        builder: (context, progress, child) => Stack(
          fit: StackFit.expand,
          children: [
            MornyeLyricsFadeMask(
              opaque: false,
              shaderCallback: (bounds) => LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.white,
                  Colors.white,
                  Colors.white.withValues(alpha: 1 - progress),
                  Colors.white.withValues(alpha: 1 - progress),
                ],
                stops: [
                  0,
                  (1 - 120 / bounds.height).clamp(0, 1),
                  (1 - 58 / bounds.height).clamp(0, 1),
                  1,
                ],
              ).createShader(bounds),
              child: LyricsMaskEdgeClip(child: child!),
            ),
          ],
        ),
      ),
    );
  }
}

/// A lyrics fade that paints its child directly while [opaque] says the
/// whole gradient is opaque, which [BlendMode.dstIn] leaves unchanged. It
/// stays in the tree in both states, so the lyric list never remounts.
class MornyeLyricsFadeMask extends SingleChildRenderObjectWidget {
  const MornyeLyricsFadeMask({
    super.key,
    required this.opaque,
    required this.shaderCallback,
    super.child,
  });

  final bool opaque;
  final ShaderCallback shaderCallback;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderLyricsFadeMask(opaque: opaque, shaderCallback: shaderCallback);

  @override
  void updateRenderObject(BuildContext context, covariant _RenderLyricsFadeMask renderObject) {
    renderObject
      ..opaque = opaque
      ..shaderCallback = shaderCallback;
  }
}

class _RenderLyricsFadeMask extends RenderProxyBox {
  _RenderLyricsFadeMask({
    required bool opaque,
    required ShaderCallback shaderCallback,
  })  : _opaque = opaque,
        _shaderCallback = shaderCallback;

  bool _opaque;
  set opaque(bool value) {
    if (_opaque == value) return;
    _opaque = value;
    markNeedsPaint();
  }

  ShaderCallback _shaderCallback;
  set shaderCallback(ShaderCallback value) {
    if (_shaderCallback == value) return;
    _shaderCallback = value;
    markNeedsPaint();
  }

  void _paintMaskedPass(
    PaintingContext context,
    Offset offset,
    Rect bounds,
    Shader shader,
    Paint outerPaint,
  ) {
    final canvas = context.canvas;
    canvas.saveLayer(bounds, outerPaint);
    super.paint(context, offset);
    canvas.drawRect(
      bounds,
      Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = shader,
    );
    canvas.restore();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    if (child == null) return;
    if (_opaque) {
      super.paint(context, offset);
      return;
    }

    final bounds = offset & size;
    if (bounds.isEmpty) return;
    final shader = _shaderCallback(Offset.zero & size);

    // 1. Pase exterior BlendMode.overlay con fuerza 1.00 (amplifica el 0x16FFFFFF a 1.00 real como en el simulador)
    final overlayPaint = Paint()
      ..blendMode = BlendMode.overlay
      ..colorFilter = const ColorFilter.matrix(<double>[
        1, 0, 0, 0, 0,
        0, 1, 0, 0, 0,
        0, 0, 1, 0, 0,
        0, 0, 0, 11.5, 0,
      ]);
    _paintMaskedPass(context, offset, bounds, shader, overlayPaint);

    // 2. Pase exterior BlendMode.srcOver con velo shadeAlpha = 0.45 (para legibilidad en fondos negros)
    final shadePaint = Paint()
      ..blendMode = BlendMode.srcOver
      ..color = const Color.fromRGBO(255, 255, 255, 0.45);
    _paintMaskedPass(context, offset, bounds, shader, shadePaint);
  }
}

class _RenderLyricsFadeMask extends RenderShaderMask {
  _RenderLyricsFadeMask({required bool opaque, required super.shaderCallback})
    : _opaque = opaque,
      super(blendMode: BlendMode.dstIn);

  bool _opaque;

  set opaque(bool value) {
    if (_opaque == value) return;
    _opaque = value;
    markNeedsPaint();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final lyrics = child;
    if (_opaque && lyrics != null) {
      // Drop the layer retained from a frame that faded the lyrics.
      layer = null;
      context.paintChild(lyrics, offset);
    } else {
      super.paint(context, offset);
    }
  }
}
