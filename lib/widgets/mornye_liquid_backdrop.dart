import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';
import 'package:liquid_glass_easy/liquid_glass_easy.dart';
import 'package:mornye/theme/mornye_theme.dart';
import 'package:mornye/utils/adaptive_layout.dart';
import 'package:mornye/widgets/legacy_theme_brightness.dart';

/// Tracks active route animations and interactive Back gestures across both the
/// root Navigator and nested tab Navigators so all glass surfaces (including
/// the persistent bottom bar and mini-player) pause their refractive shaders
/// and offscreen blur passes the instant a Back swipe begins.
class MornyeRouteMotion {
  MornyeRouteMotion._();

  static Color balanceVibrantTint(Color color) {
    final hsl = HSLColor.fromColor(color);
    return hsl
        .withSaturation(hsl.saturation.clamp(0.72, 0.85))
        .withLightness(hsl.lightness.clamp(0.22, 0.34))
        .toColor();
  }

  static const double topScrimAlpha = 0.14;

  static final Set<Animation<double>> _movingAnimations = <Animation<double>>{};
  static final ValueNotifier<bool> isTransitioning = ValueNotifier<bool>(false);

  static bool isAnimationMoving(
    Animation<double>? anim, {
    required bool primary,
  }) {
    if (anim == null) return false;
    final val = anim.value;
    if (val > 0.001 && val < 0.999) return true;
    return primary
        ? anim.status != AnimationStatus.completed &&
              anim.status != AnimationStatus.dismissed
        : anim.status == AnimationStatus.forward ||
              anim.status == AnimationStatus.reverse;
  }

  static void updateAnimation(
    Animation<double>? anim, {
    required bool primary,
  }) {
    if (anim == null) return;
    final moving = isAnimationMoving(anim, primary: primary);
    var changed = false;
    if (moving) {
      changed = _movingAnimations.add(anim);
    } else {
      changed = _movingAnimations.remove(anim);
    }
    if (changed) {
      _pruneAndNotify();
    }
  }

  static void unregisterAnimation(Animation<double>? anim) {
    if (anim != null && _movingAnimations.remove(anim)) {
      _pruneAndNotify();
    }
  }

  static void _pruneAndNotify() {
    _movingAnimations.removeWhere(
      (a) =>
          (a.value <= 0.001 || a.value >= 0.999) &&
          (a.status == AnimationStatus.completed ||
              a.status == AnimationStatus.dismissed),
    );
    isTransitioning.value = _movingAnimations.isNotEmpty;
  }
}

/// A bounded package lens without a captured-screen view or a touch ticker.
///
/// Optimized for 120 FPS on Mali-G68 MC4: monitors both `animation.value` and
/// `secondaryAnimation.value` (catching interactive Cupertino Back drags from
/// the very first pixel) as well as [MornyeRouteMotion.isTransitioning].
class MornyeLiquidBackdrop extends StatefulWidget {
  const MornyeLiquidBackdrop({
    super.key,
    required this.borderRadius,
    required this.clarity,
    required this.blurSigma,
    required this.child,
    this.interaction = false,
    this.progress = 1,
    this.refractionDepth = 0.30,
    this.refractionWidth = 9,
    this.smoothCorners = false,
    this.highlightIntensity = 1,
  });

  final BorderRadius borderRadius;
  final double clarity;
  final double blurSigma;
  final Widget child;
  final bool interaction;
  final double progress;
  final double refractionDepth;
  final double refractionWidth;
  final bool smoothCorners;
  final double highlightIntensity;

  @override
  State<MornyeLiquidBackdrop> createState() => _MornyeLiquidBackdropState();
}

class _MornyeLiquidBackdropState extends State<MornyeLiquidBackdrop> {
  Animation<double>? _routeAnim;
  Animation<double>? _routeSecAnim;
  bool _settled = true;

  @override
  void initState() {
    super.initState();
    MornyeRouteMotion.isTransitioning.addListener(_onGlobalMotionChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    final anim = route?.animation;
    final secAnim = route?.secondaryAnimation;
    if (!identical(anim, _routeAnim) || !identical(secAnim, _routeSecAnim)) {
      _detachRouteListeners();
      _routeAnim = anim;
      _routeSecAnim = secAnim;
      _routeAnim?.addListener(_onRouteTick);
      _routeSecAnim?.addListener(_onRouteTick);
      MornyeRouteMotion.updateAnimation(_routeAnim, primary: true);
      MornyeRouteMotion.updateAnimation(_routeSecAnim, primary: false);
    }
    _settled = _computeSettled(route);
  }

  void _detachRouteListeners() {
    _routeAnim?.removeListener(_onRouteTick);
    _routeSecAnim?.removeListener(_onRouteTick);
    MornyeRouteMotion.unregisterAnimation(_routeAnim);
    MornyeRouteMotion.unregisterAnimation(_routeSecAnim);
  }

  bool _computeSettled(ModalRoute<dynamic>? route) {
    if (MornyeRouteMotion.isTransitioning.value) return false;
    if (route == null) return true;
    if (!route.isCurrent) return false;
    if (MornyeRouteMotion.isAnimationMoving(_routeAnim, primary: true)) {
      return false;
    }
    if (MornyeRouteMotion.isAnimationMoving(_routeSecAnim, primary: false)) {
      return false;
    }
    if (route.navigator?.userGestureInProgress ?? false) {
      return false;
    }
    return true;
  }

  void _onRouteTick() {
    MornyeRouteMotion.updateAnimation(_routeAnim, primary: true);
    MornyeRouteMotion.updateAnimation(_routeSecAnim, primary: false);
    if (!mounted) return;
    final nextSettled = _computeSettled(ModalRoute.of(context));
    if (nextSettled != _settled) {
      setState(() => _settled = nextSettled);
    }
  }

  void _onGlobalMotionChanged() {
    if (!mounted) return;
    final nextSettled = _computeSettled(ModalRoute.of(context));
    if (nextSettled != _settled) {
      setState(() => _settled = nextSettled);
    }
  }

  @override
  void dispose() {
    MornyeRouteMotion.isTransitioning.removeListener(_onGlobalMotionChanged);
    _detachRouteListeners();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.interaction && widget.progress <= 0) return widget.child;
    final route = ModalRoute.of(context);
    final isSettled =
        _settled &&
        !MornyeRouteMotion.isTransitioning.value &&
        (route?.isCurrent ?? true);

    // During any Back gesture, route transition, or when covered by another
    // route/popover, render the pre-tinted surface directly with 0 shader/blur
    // passes so transitions run at a locked 120 FPS.
    if (!isSettled) {
      return widget.child;
    }

    if (!widget.interaction) {
      return BackdropFilter.grouped(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: widget.child,
      );
    }
    if (false) {
      return BackdropFilter(
        filter: ImageFilter.blur(
          sigmaX: widget.blurSigma,
          sigmaY: widget.blurSigma,
        ),
        child: widget.child,
      );
    }

    final effect = widget.interaction ? widget.progress : 1.0;
    final outlines = MornyeTheme.glassOutlinesOf(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final edgeBend =
        math.sqrt(1 - 1 / (1.7 * 1.7)) *
        widget.refractionWidth *
        widget.refractionDepth *
        effect *
        5 /
        70;
    final index = 1 / math.sqrt(1 - math.pow(edgeBend.clamp(0, 0.95), 2));
    final uiScale = AdaptiveUiScale.of(context);
    final lens = LegacyThemeBrightness(
      child: LiquidGlassLens(
        style: LiquidGlassStyle(
          shape: LiquidGlassShape(
            cornerStyle: widget.smoothCorners
                ? LiquidGlassCornerStyle.squircle
                : LiquidGlassCornerStyle.roundedRectangle,
            clipQuality: widget.smoothCorners
                ? LiquidGlassClipQuality.exact
                : LiquidGlassClipQuality.roundedRectangle,
            cornerRadius: widget.borderRadius.topLeft.x,
          ),
          specular: LiquidGlassLight.specular(
            thickness: outlines ? 0.75 * 5.4 : 0,
            angle: 0,
            spread: 0.2,
            intensity: outlines
                ? (dark ? 0.25 : 0.12) * effect * widget.highlightIntensity
                : 0,
            color: dark ? Colors.white : const Color(0x88ffffff),
          ),
          glow: LiquidGlassLight.glow(
            thickness: outlines ? 0.75 * 29.4 : 0,
            intensity: 0,
          ),
          blur: widget.blurSigma,
          refractionIndex: index,
          refractionWidth: widget.refractionWidth,
          dispersion: 0.14 * widget.clarity * effect,
        ),
        child: uiScale == 1 ? widget.child : _AppViewport(child: widget.child),
      ),
    );
    if (uiScale == 1) return lens;
    return _WindowViewport(scale: uiScale, child: lens);
  }
}

/// Gives the lens the window's size and pixel ratio.
class _WindowViewport extends StatelessWidget {
  const _WindowViewport({required this.scale, required this.child});

  final double scale;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final viewport = MediaQuery.of(context);
    return _InheritedAppViewport(
      data: viewport,
      child: MediaQuery(
        data: viewport.copyWith(
          size: viewport.size * scale,
          devicePixelRatio: viewport.devicePixelRatio / scale,
        ),
        child: child,
      ),
    );
  }
}

class _InheritedAppViewport extends InheritedWidget {
  const _InheritedAppViewport({required this.data, required super.child});

  final MediaQueryData data;

  @override
  bool updateShouldNotify(_InheritedAppViewport oldWidget) =>
      data != oldWidget.data;
}

/// Restores the app's scaled viewport for what sits on the glass.
class _AppViewport extends StatelessWidget {
  const _AppViewport({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => MediaQuery(
    data: context
        .dependOnInheritedWidgetOfExactType<_InheritedAppViewport>()!
        .data,
    child: child,
  );
}
