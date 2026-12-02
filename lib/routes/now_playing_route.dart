import 'package:material_ui/material_ui.dart';
import 'package:flutter/physics.dart' show SpringSimulation, Tolerance;
import 'package:flutter/services.dart' show PredictiveBackEvent;
import 'package:material_3_expressive/material_3_expressive.dart'
    show M3EMotion;
import 'package:mornye/services/app_orientation.dart';
import 'package:mornye/theme/app_motion.dart';
import 'package:mornye/theme/mornye_theme.dart';
import 'package:mornye/widgets/mornye_liquid_backdrop.dart';

const kNowPlayingArtworkHeroTag = 'now-playing-artwork';

class NowPlayingRoute extends PageRoute<void> {
  NowPlayingRoute({
    required this.child,
    this.miniPlayerGeometry,
    this.morph,
    this.interactiveOpen = false,
  }) : super(
         fullscreenDialog: true,
         settings: const RouteSettings(name: fullPlayerRouteName),
       );

  static final ValueNotifier<bool> artworkInFlight = ValueNotifier<bool>(false);
  static final ValueNotifier<double> transitionProgress = ValueNotifier<double>(
    0.0,
  );

  final Widget child;
  final ({Rect surface, Rect artwork})? Function()? miniPlayerGeometry;
  final AppMotionSpec? morph;
  final bool interactiveOpen;

  static const _backGesturePreview = 0.28;
  static final _exitSpring = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: M3EMotion.expressiveSpatialSlow.stiffness,
    ratio: 1,
  );
  static const _exitTolerance = Tolerance(distance: 0.002, velocity: 0.02);

  ({Rect surface, Rect artwork})? _anchor;
  ({Rect bounds, Widget child, bool fullBleed})? _cachedArt;
  ({Rect bounds, Widget child, bool fullBleed})? Function()? readArtwork;
  Size? _coveredOverlaySize;
  _PlayerBackGesture? _backGesture;
  bool _backGestureActive = false;
  bool _interactiveTransition = false;
  double? _manualOpenVal;
  bool _openFinishedEarly = false;
  bool _wasMidFlight = false;
  int _dragGeneration = 0;
  double _releaseVelocity = 0;
  double? _poppedAt;

  bool get hasDismissArtwork =>
      miniPlayerGeometry != null &&
      (controller?.value ?? 1.0) > 0.001 &&
      (controller?.value ?? 1.0) < 0.999;

  Size? get _overlaySize {
    final box = navigator?.overlay?.context.findRenderObject();
    return box is RenderBox && box.hasSize ? box.size : null;
  }

  bool get _reduceMotion {
    final ctx = navigator?.context;
    return ctx != null && (MediaQuery.maybeDisableAnimationsOf(ctx) ?? false);
  }

  @override
  bool get opaque => true;
  @override
  Color? get barrierColor => null;
  @override
  String? get barrierLabel => null;
  @override
  bool get maintainState => true;
  @override
  Duration get transitionDuration =>
      morph?.duration ?? MotionPace.duration(const Duration(milliseconds: 420));
  @override
  Duration get reverseTransitionDuration => morph?.duration == Duration.zero
      ? Duration.zero
      : MotionPace.duration(const Duration(milliseconds: 340));

  double _takeReleaseVelocity() {
    final v = _releaseVelocity;
    _releaseVelocity = 0;
    return v;
  }

  bool _mornyeSprings(BuildContext? ctx) =>
      morph == null && ctx != null && ctx.isMornye;
  double _slideAt(double value) =>
      _interactiveTransition || _mornyeSprings(navigator?.context)
      ? value
      : Easing.emphasizedDecelerate.transform(value);

  SpringSimulation _spring(SpringDescription s, double end, double vel) =>
      SpringSimulation(
        s,
        controller!.value,
        end,
        vel,
        tolerance: _exitTolerance,
        snapToEnd: true,
      );

  void _onTick() {
    final v = (controller?.value ?? 0.0).clamp(0.0, 1.0);
    transitionProgress.value = v;
    MornyeRouteMotion.updateAnimation(controller, primary: true);
    final mid = v > 0.003 && v < 0.997;
    artworkInFlight.value = mid;
    if (mid != _wasMidFlight) {
      _wasMidFlight = mid;
      changedInternalState();
    }
  }

  @override
  void install() {
    final focus = FocusManager.instance.primaryFocus;
    if (focus?.context?.findAncestorStateOfType<EditableTextState>() != null) {
      focus?.unfocus();
    }
    super.install();
    controller!.addListener(_onTick);
    animation!.addStatusListener((st) {
      _coveredOverlaySize = st.isCompleted ? _overlaySize : null;
    });
    controller!.addStatusListener((st) {
      if (st.isCompleted) {
        _wasMidFlight = false;
        transitionProgress.value = 1.0;
        artworkInFlight.value = false;
        changedInternalState();
      } else if (st.isDismissed) {
        _wasMidFlight = false;
        _cachedArt = null;
        transitionProgress.value = 0.0;
        artworkInFlight.value = false;
      }
    });
    WidgetsBinding.instance.addObserver(
      _backGesture = _PlayerBackGesture(this),
    );
  }

  @override
  TickerFuture didPush() {
    if (_reduceMotion) {
      controller!.duration = Duration.zero;
    }
    _anchor = miniPlayerGeometry?.call();
    artworkInFlight.value = true;
    if (interactiveOpen && !_reduceMotion) {
      final fut = super.didPush();
      if (!_openFinishedEarly) {
        _interactiveTransition = true;
        _wasMidFlight = true;
        final initV = (_manualOpenVal ?? 0.02).clamp(0.01, 1.0);
        controller!.stop();
        controller!.value = initV;
        transitionProgress.value = initV;
        navigator?.didStartUserGesture();
      }
      return fut;
    }
    return super.didPush();
  }

  void updateInteractiveOpen(double progress) {
    _manualOpenVal = progress.clamp(0.01, 1.0);
    if (!isActive || controller == null) {
      return;
    }
    controller!.value = progress.clamp(0.01, 1.0);
  }

  void finishInteractiveOpen(double velocityUnitsPerSec) {
    _openFinishedEarly = true;
    _manualOpenVal = null;
    if (_interactiveTransition) {
      _interactiveTransition = false;
      navigator?.didStopUserGesture();
    }
    if (!isActive || controller == null) {
      return;
    }
    final v = controller!.value;
    _releaseVelocity = velocityUnitsPerSec;
    if (velocityUnitsPerSec > 0.45 ||
        (velocityUnitsPerSec >= -0.30 && v > 0.16)) {
      _settleOpen();
    } else if (isCurrent) {
      navigator?.pop();
    }
  }

  @override
  void dispose() {
    controller?.removeListener(_onTick);
    MornyeRouteMotion.unregisterAnimation(controller);
    transitionProgress.value = 0.0;
    artworkInFlight.value = false;
    if (_backGesture case final obs?) {
      WidgetsBinding.instance.removeObserver(obs);
    }
    super.dispose();
  }

  @override
  Simulation? createSimulation({required bool forward}) {
    final vel = _takeReleaseVelocity();
    if (_reduceMotion) {
      return null;
    }
    if (_mornyeSprings(navigator?.context)) {
      return _spring(MornyeMotion.slowSpring, forward ? 1 : 0, vel);
    }
    if (!forward && _interactiveTransition) {
      return _spring(MotionPace.spring(_exitSpring), 0, vel);
    }
    return null;
  }

  void startDrag() {
    if (!isActive || controller == null) {
      return;
    }
    _dragGeneration++;
    _releaseVelocity = 0;
    _anchor = miniPlayerGeometry?.call() ?? _anchor;
    _cachedArt = readArtwork?.call() ?? _cachedArt;
    artworkInFlight.value = true;
    controller!.stop();
    controller!.value = _slideAt(controller!.value);
    _interactiveTransition = true;
    _wasMidFlight = true;
    changedInternalState();
  }

  void updateDrag(DragUpdateDetails d, double h) {
    if (!isActive || controller == null) {
      return;
    }
    controller!.value = (controller!.value - (d.primaryDelta ?? 0) / h).clamp(
      0.0,
      1.0,
    );
  }

  void endDrag(DragEndDetails d, double h) {
    if (!isActive) {
      return;
    }
    final vel = (d.primaryVelocity ?? 0) / h;
    final val = controller?.value ?? 1.0;
    _releaseVelocity = -vel;
    if (isCurrent && (vel > 0.9 || (vel >= 0 && val < 0.72))) {
      navigator?.pop();
    } else {
      _settleOpen();
    }
  }

  void cancelDrag() {
    if (!isActive) {
      return;
    }
    _releaseVelocity = 0;
    _settleOpen();
  }

  void _settleOpen() {
    final gen = _dragGeneration;
    final vel = _takeReleaseVelocity();
    final ctrl = controller;
    if (ctrl == null) {
      return;
    }
    void done() {
      if (gen != _dragGeneration || !isCurrent) {
        return;
      }
      _interactiveTransition = false;
      changedInternalState();
    }

    if (_reduceMotion) {
      ctrl.value = 1;
      done();
      return;
    }
    final sp = (navigator?.context.isMornye ?? false)
        ? MornyeMotion.standardSpring
        : MotionPace.spring(M3EMotion.spatialDefault.toDescription());
    ctrl.animateWith(_spring(sp, 1, vel)).whenCompleteOrCancel(done);
  }

  @override
  bool didPop(void result) {
    _anchor =
        (_coveredOverlaySize == null || _coveredOverlaySize == _overlaySize)
        ? (miniPlayerGeometry?.call() ?? _anchor)
        : null;
    _cachedArt = readArtwork?.call() ?? _cachedArt;
    artworkInFlight.value = true;
    _wasMidFlight = true;
    if (_reduceMotion) {
      controller!.reverseDuration = Duration.zero;
    }
    _poppedAt = controller!.value;
    return super.didPop(result);
  }

  Animation<double> contentOpacity(Animatable<double> fade) =>
      animation!.drive(_HeldAfterPop(this, fade));

  bool _startBackGesture(PredictiveBackEvent e) {
    if (e.isButtonEvent ||
        !isCurrent ||
        popDisposition != RoutePopDisposition.pop ||
        !(controller?.isCompleted ?? false)) {
      return false;
    }
    _anchor = miniPlayerGeometry?.call() ?? _anchor;
    _cachedArt = readArtwork?.call();
    _dragGeneration++;
    _backGestureActive = true;
    _interactiveTransition = true;
    _wasMidFlight = true;
    artworkInFlight.value = true;
    navigator?.didStartUserGesture();
    _updateBackGesture(e);
    changedInternalState();
    return true;
  }

  void _updateBackGesture(PredictiveBackEvent e) {
    if (_backGestureActive && isCurrent) {
      controller?.value = 1 - _backGesturePreview * e.progress;
    }
  }

  void _commitBackGesture() {
    if (!_backGestureActive) {
      return;
    }
    _backGestureActive = false;
    if (isCurrent) {
      navigator?.pop();
    }
    navigator?.didStopUserGesture();
  }

  void _cancelBackGesture() {
    if (!_backGestureActive) {
      return;
    }
    _backGestureActive = false;
    navigator?.didStopUserGesture();
    _settleOpen();
  }

  @override
  Rect? get currentMiniArtworkRect => (miniPlayerGeometry?.call() ?? _anchor)?.artwork;
  double get currentSlideProgress => _slideAt(controller?.value ?? 1.0).clamp(0.0, 1.0);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) => _RouteDragRegion(route: this, child: child);
  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final p = _slideAt(animation.value).clamp(0.0, 1.0);
    if (!context.isMornye || p >= 0.999) {
      return child;
    }
    final anchor = miniPlayerGeometry?.call() ?? _anchor;
    if (anchor == null || anchor.artwork.isEmpty) {
      return FractionalTranslation(
        translation: Offset(0, 1 - p),
        child: Opacity(opacity: p, child: child),
      );
    }
    final size = MediaQuery.sizeOf(context);
    final dy = size.height * (1.0 - p);
    final sheetOpacity = Curves.easeOutCubic.transform(
      ((p - 0.04) / 0.68).clamp(0.0, 1.0),
    );
    final topRadius = 28.0 * (1.0 - ((p - 0.80) / 0.20).clamp(0.0, 1.0));
    final isFull =
        (readArtwork?.call()?.fullBleed ?? _cachedArt?.fullBleed) ?? false;
    final flying = _ReversibleFlyingCover(
      route: this,
      fromArtwork: anchor.artwork,
      sheetDy: dy,
      progress: p,
      cached: _cachedArt,
    );
    Widget sheetBody = child;
    if (topRadius > 0.25) {
      sheetBody = ClipRRect(
        borderRadius: BorderRadius.vertical(top: Radius.circular(topRadius)),
        child: sheetBody,
      );
    }
    if (sheetOpacity < 0.995) {
      sheetBody = Opacity(opacity: sheetOpacity, child: sheetBody);
    }
    final sheet = Transform.translate(
      offset: Offset(0, dy.roundToDouble()),
      child: sheetBody,
    );
    final topPad = MediaQuery.paddingOf(context).top;
    final grabber = IgnorePointer(
      child: Opacity(
        opacity: sheetOpacity,
        child: Transform.translate(
          offset: Offset(0, dy.roundToDouble()),
          child: Align(
            alignment: Alignment.topCenter,
            child: Padding(
              padding: EdgeInsets.only(top: topPad + 15.5),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: const Color(0x66FFFFFF),
                  borderRadius: BorderRadius.circular(2.5),
                ),
                child: const SizedBox(width: 40, height: 5),
              ),
            ),
          ),
        ),
      ),
    );
    return Stack(
      fit: StackFit.expand,
      children: isFull ? [sheet, grabber] : [sheet, flying, grabber],
    );
  }
}

class _ReversibleFlyingCover extends StatelessWidget {
  const _ReversibleFlyingCover({
    required this.route,
    required this.fromArtwork,
    required this.sheetDy,
    required this.progress,
    this.cached,
  });
  final NowPlayingRoute route;
  final Rect fromArtwork;
  final double sheetDy, progress;
  final ({Rect bounds, Widget child, bool fullBleed})? cached;
  @override
  Widget build(BuildContext context) {
    final live = route.readArtwork?.call();
    final info = live ?? cached;
    if (info == null) {
      return const SizedBox.shrink();
    }
    final restingBounds = live != null
        ? live.bounds.shift(Offset(0, -sheetDy))
        : info.bounds;
    final radius = 6.0 + ((info.fullBleed ? 0.0 : 12.0) - 6.0) * progress;
    Widget art = ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: info.child,
    );
    // Solid pre-baked canvas
    return CustomSingleChildLayout(
      delegate: _FlyingRectDelegate(
        from: fromArtwork,
        to: restingBounds,
        t: progress,
      ),
      child: IgnorePointer(child: art),
    );
  }
}

class _FlyingRectDelegate extends SingleChildLayoutDelegate {
  _FlyingRectDelegate({required this.from, required this.to, required this.t});
  final Rect from, to;
  final double t;
  Rect get _r => Rect.lerp(from, to, t)!;
  @override
  BoxConstraints getConstraintsForChild(BoxConstraints c) =>
      BoxConstraints.tightFor(
        width: _r.width.clamp(0.0, c.maxWidth),
        height: _r.height.clamp(0.0, c.maxHeight),
      );
  @override
  Offset getPositionForChild(Size size, Size childSize) => _r.topLeft;
  @override
  bool shouldRelayout(covariant _FlyingRectDelegate o) =>
      o.t != t || o.from != from || o.to != to;
}

class _HeldAfterPop extends Animatable<double> {
  _HeldAfterPop(this.route, this.fade);
  final NowPlayingRoute route;
  final Animatable<double> fade;
  @override
  double transform(double t) => fade.transform(route._poppedAt ?? t);
}

class _PlayerBackGesture with WidgetsBindingObserver {
  _PlayerBackGesture(this.route);
  final NowPlayingRoute route;
  @override
  bool handleStartBackGesture(PredictiveBackEvent e) =>
      route._startBackGesture(e);
  @override
  void handleUpdateBackGestureProgress(PredictiveBackEvent e) =>
      route._updateBackGesture(e);
  @override
  void handleCommitBackGesture() => route._commitBackGesture();
  @override
  void handleCancelBackGesture() => route._cancelBackGesture();
}

class _RouteDragRegion extends StatelessWidget {
  const _RouteDragRegion({required this.route, required this.child});
  final NowPlayingRoute route;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.sizeOf(context).height;
    return GestureDetector(
      onVerticalDragStart: (_) => route.startDrag(),
      onVerticalDragUpdate: (d) => route.updateDrag(d, h),
      onVerticalDragEnd: (d) => route.endDrag(d, h),
      onVerticalDragCancel: route.cancelDrag,
      child: child,
    );
  }
}
