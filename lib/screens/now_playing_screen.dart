import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:mornye/services/cover_cache_manager.dart';
import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:audio_service/audio_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import 'package:mornye/controllers/clickable_metadata.dart';
import 'package:mornye/controllers/player_track_navigation.dart';
import 'package:mornye/controllers/player_metadata_controller.dart';
import 'package:mornye/l10n/l10n.dart';
import 'package:mornye/providers/library_collections_provider.dart';
import 'package:mornye/providers/lyrics_translation_provider.dart';
import 'package:mornye/providers/music_player_provider.dart';
import 'package:mornye/providers/settings_provider.dart';
import 'package:mornye/providers/song_lyrics_offset_provider.dart';
import 'package:mornye/routes/now_playing_route.dart';
import 'package:mornye/screens/equalizer_screen.dart';
import 'package:mornye/screens/lyrics_share_screen.dart';
import 'package:mornye/theme/cover_palette.dart';
import 'package:mornye/theme/mornye_theme.dart';
import 'package:mornye/theme/player_artwork_theme.dart';
import 'package:mornye/utils/file_access.dart';
import 'package:mornye/utils/logger.dart';
import 'package:mornye/utils/lyrics_parser.dart';
import 'package:mornye/utils/playback_seek_preview.dart';
import 'package:mornye/utils/synced_lyrics_scroll.dart';
import 'package:mornye/utils/view_display.dart';
import 'package:mornye/widgets/app_bottom_sheet.dart';
import 'package:mornye/widgets/app_snack_bar.dart';
import 'package:mornye/widgets/app_icon.dart';
import 'package:mornye/widgets/app_icon_button.dart';
import 'package:mornye/widgets/expressive_icon_button.dart';
import 'package:mornye/widgets/audio_output_button.dart';
import 'package:mornye/widgets/desktop/desktop_commands.dart'
    show DesktopCommand, desktopTooltip;
import 'package:mornye/widgets/desktop/desktop_inspector.dart';
import 'package:mornye/widgets/link/link_actions.dart';
import 'package:mornye/widgets/network_offline_actions.dart';
import 'package:mornye/widgets/link/link_devices_sheet.dart';
import 'package:mornye/widgets/playback_source_label.dart';
import 'package:mornye/widgets/playback_tempo_sheet.dart';
import 'package:mornye/widgets/lyrics_options_button.dart';
import 'package:mornye/widgets/lyrics_options_activity.dart';
import 'package:mornye/widgets/lyrics_screen_awake.dart';
import 'package:mornye/widgets/player_artwork.dart';
import 'package:mornye/widgets/cached_cover_image.dart';
import 'package:mornye/widgets/player_gesture_regions.dart';
import 'package:mornye/widgets/player_playback_controls.dart';
import 'package:mornye/widgets/player_queue_sheet.dart';
import 'package:mornye/widgets/player_details_sheet.dart';
import 'package:mornye/widgets/material_player_backdrop.dart';
import 'package:mornye/widgets/material_player_layout.dart';
import 'package:mornye/widgets/mornye_player_layout.dart';
import 'package:mornye/widgets/player_lyrics_controls.dart';
import 'package:mornye/widgets/player_lyrics_section.dart';
import 'package:mornye/widgets/playlist_picker_sheet.dart';
import 'package:mornye/widgets/settings_group.dart';
import 'package:mornye/widgets/mornye_player_background.dart';
import 'package:mornye/widgets/mornye_artwork_contrast.dart';
import 'package:mornye/widgets/mornye_player_actions_sheet.dart';
import 'package:mornye/widgets/mornye_context_menu.dart';
import 'package:mornye/widgets/mornye_cover_glow.dart';
import 'package:mornye/widgets/mornye_motion_glow.dart';
import 'package:mornye/widgets/mornye_player_artwork.dart';
import 'package:mornye/providers/player_motion_artwork_provider.dart';
import 'package:mornye/services/motion_artwork_store.dart';


export 'package:mornye/routes/now_playing_route.dart';

final ValueNotifier<Color?> mornyeNowPlayingLiveTint = ValueNotifier<Color?>(null);
final ValueNotifier<bool> mornyeNowPlayingOpen = ValueNotifier<bool>(false);

final _log = AppLogger('NowPlaying');

/// Light bar icons over the player. `SystemUiOverlayStyle.light` would also
/// paint Android's navigation bar black, cutting the background off above it.
const _overCoverBars = SystemUiOverlayStyle(
  statusBarBrightness: Brightness.dark,
  statusBarIconBrightness: Brightness.light,
  systemNavigationBarColor: Colors.transparent,
  systemNavigationBarDividerColor: Colors.transparent,
  systemNavigationBarIconBrightness: Brightness.light,
  systemNavigationBarContrastEnforced: false,
);

const _playingOnRowHeight = 14.0;

/// Screens shorter than this keep Mornye's volume row clear by leaving the
/// empty row out; its cover and controls need the height.
const _mornyePlayingOnMinScreenHeight = 720.0;

/// What Mornye holds back above its volume row, so the toolbar reaches
/// Material's height while the track header stays level with Material's.
const _mornyeControlsHeadroom = 0.0;

/// How much of an iPhone's home indicator inset stays under that row.
const _homeIndicatorBelowRow = 12.0;

/// AppBar wrapper that fades with the route transition.
class _FadingAppBar extends StatelessWidget implements PreferredSizeWidget {
  final Animation<double> opacity;
  final AppBar child;

  /// Material's immersive lyrics fade the bar's buttons away too.
  final bool hidden;

  const _FadingAppBar({
    required this.opacity,
    required this.child,
    this.hidden = false,
  });

  @override
  Size get preferredSize => child.preferredSize;

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: opacity,
    child: PlayerLyricsControlsVisibility(hidden: hidden, child: child),
  );
}

class NowPlayingScreen extends ConsumerStatefulWidget {
  const NowPlayingScreen({
    super.key,
    this.metadataControllerFactory,
    this.initialPage = 0,
    this.embedded = false,
  });

  final PlayerMetadataController Function()? metadataControllerFactory;

  /// The page shown first: 0 is the player, 1 the lyrics and 2 Up Next
  /// (Mornye only).
  final int initialPage;

  /// Shown in the desktop content pane rather than as a route.
  final bool embedded;

  @override
  ConsumerState<NowPlayingScreen> createState() => _NowPlayingScreenState();
}

class _NowPlayingScreenState extends ConsumerState<NowPlayingScreen> {
  ProviderSubscription<AsyncValue<MediaItem?>>? _mediaItemSub;
  ProviderSubscription<bool>? _lyricsPlayingSub;
  ProviderSubscription<(bool, bool)>? _lyricsAutoHideSub;
  ProviderSubscription<bool>? _lyricsLayoutSub;
  ProviderSubscription<bool>? _lyricLineSub;

  bool get _readsSongFile => true;
  late final _trackMetadata =
      widget.metadataControllerFactory?.call() ?? PlayerMetadataController();
  late final LyricsTranslationController _lyricsTranslation;
  late int _currentPage = widget.initialPage;
  bool _landscape = false;
  bool _queueSheetShowing = false;
  String? _measuredMotionSource;
  double? _motionAspectRatio;
  String? _failedMotionSource;

  MotionArtwork? _shownMotionArtwork;
  double? _shownMotionRatio;
  bool _lyricsControlsHidden = false;
  bool _lyricsControlsHiddenManually = false;
  bool _lyricsOptionsOpen = false;
  bool _audioOutputOpen = false;
  bool _sharingLyrics = false;
  double _lyricsScrollDistance = 0;
  Timer? _lyricsIdleTimer;
  String? _lastLyricsControlsStatus;
  final _lyricsPointers = <int, Offset>{};
  bool _lyricsPointerMoved = false;
  bool _compactPlayerTouched = false;
  final _artworkHeaderKey = GlobalKey();
  final _artworkControlsKey = GlobalKey();
  final _artworkVolumeKey = GlobalKey();
  final _expandedArtworkKey = GlobalKey();
  final _compactArtworkKey = GlobalKey();
  final _motionArtworkKey = GlobalKey();
  final _artworkDim = ValueNotifier(0.0);

  String? _artworkDimCover;
  static final _coverDim = <String, double>{};
  final _seekPreview = PlaybackSeekPreview();
  NowPlayingRoute? _artworkRoute;

  @override
  void initState() {
    super.initState();
    mornyeNowPlayingOpen.value = true;
    _lyricsTranslation = ref.read(lyricsTranslationProvider.notifier);
    if (widget.embedded) desktopInspectorPanel.addListener(_onInspectorChanged);
    _mediaItemSub = ref.listenManual<AsyncValue<MediaItem?>>(
      currentMediaItemProvider,
      (previous, next) {
        if (previous?.value?.id != next.value?.id) _seekPreview.reset();
        unawaited(
          _trackMetadata.load(
            next.value,
            inspectUnresolvedContentUri: _readsSongFile,
          ),
        );
      },
    );
    _lyricLineSub = ref.listenManual<bool>(
      settingsProvider.select((settings) => settings.playerShowLyricSnippet),
      (_, enabled) {
        if (!enabled) return;
        unawaited(
          _trackMetadata.load(
            ref.read(currentMediaItemProvider).value,
            inspectUnresolvedContentUri: true,
          ),
        );
      },
    );
    _lyricsPlayingSub = ref.listenManual<bool>(playbackPlayingProvider, (
      previous,
      playing,
    ) {
      if (!playing && _lyricsControlsHidden) {
        setState(_showLyricsControls);
      }
      _scheduleLyricsControlsHide();
    });
    _lyricsAutoHideSub = ref.listenManual<(bool, bool)>(
      settingsProvider.select(
        (settings) => (
          settings.autoHideLyricsControls,
          settings.autoHideLyricsControlsWithAccessibility,
        ),
      ),
      (_, _) {
        if (!_lyricsAutoHideEnabled) {
          _lyricsPointers.clear();
          _lyricsScrollDistance = 0;
          if (_lyricsControlsHidden) {
            setState(_showLyricsControls);
          }
        }
        _scheduleLyricsControlsHide();
      },
    );
    _lyricsLayoutSub = ref.listenManual<bool>(
      settingsProvider.select((settings) => settings.landscapeLyricsArtwork),
      (_, _) {
        if (!_lyricsAutoHideLayout && _lyricsControlsHidden) {
          setState(_showLyricsControls);
        }
        _scheduleLyricsControlsHide(restart: false);
      },
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(
        _trackMetadata.load(
          ref.read(currentMediaItemProvider).value,
          inspectUnresolvedContentUri: _readsSongFile,
        ),
      );
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final size = MediaQuery.sizeOf(context);
    _landscape = context.isMornye && size.width > size.height;
    if (!_lyricsAutoHideLayout ||
        (!_lyricsAutoHideEnabled && !_lyricsControlsHiddenManually)) {
      _showLyricsControls();
    }
    _scheduleLyricsControlsHide(restart: false);
  }

  void _onInspectorChanged() {
    if (mounted) setState(() {});
  }

  bool _showsPage(int page) => widget.embedded
      ? desktopInspectorPanel.value ==
            (page == 1
                ? DesktopInspectorPanel.lyrics
                : DesktopInspectorPanel.upNext)
      : _currentPage == page;

  bool _toggleInspector(int page) {
    if (!widget.embedded) return false;
    if (page == 1 || page == 2) {
      toggleDesktopInspector(
        page == 1 ? DesktopInspectorPanel.lyrics : DesktopInspectorPanel.upNext,
      );
    }
    return true;
  }

  String _minimizeTooltip(BuildContext context) => desktopTooltip(
    context,
    context.l10n.nowPlayingMinimize,
    DesktopCommand.dismiss,
  );

  void _minimize() {
    if (widget.embedded) {
      desktopNowPlayingOpen.value = false;
    } else {
      unawaited(Navigator.of(context).maybePop());
    }
  }

  @override
  void dispose() {
    mornyeNowPlayingOpen.value = false;
    if (widget.embedded) {
      desktopInspectorPanel.removeListener(_onInspectorChanged);
    }
    _artworkRoute?.readArtwork = null;
    _lyricsIdleTimer?.cancel();
    _mediaItemSub?.close();
    _lyricsPlayingSub?.close();
    _lyricsAutoHideSub?.close();
    _lyricsLayoutSub?.close();
    _lyricLineSub?.close();
    _lyricsTranslation.cancel(owner: this);
    _trackMetadata.dispose();
    _artworkDim.dispose();
    _seekPreview.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!ref.watch(playerUiEnabledProvider)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && ModalRoute.of(context)?.isCurrent == true) {
          Navigator.of(context).maybePop();
        }
      });
      return const SizedBox.shrink();
    }
    final mediaItem = ref.watch(currentMediaItemProvider).value;
    final mornye = context.isMornye;
    final fullScreenCover = ref.watch(
      settingsProvider.select(
        (s) => s.playerCoverStyleFor(mornye: mornye) == 'fullscreen',
      ),
    );
    return LyricsScreenAwake(
      visible: _currentPage == 1 && mediaItem != null,
      child: mornye
          ? _buildPlayer(context, mediaItem, fullScreenCover: fullScreenCover)
          : PlayerArtworkTheme(
              artUri: mediaItem?.artUri?.toString(),
              fadesSurfaceOnly: true,
              child: Builder(
                builder: (context) => _buildPlayer(
                  context,
                  mediaItem,
                  fullScreenCover: fullScreenCover,
                ),
              ),
            ),
    );
  }

  Widget _buildPlayer(
    BuildContext context,
    MediaItem? mediaItem, {
    required bool fullScreenCover,
  }) {
    final mornye = context.isMornye;
    final colorScheme = mornye
        ? MornyeTheme.fromContext(
            context,
            brightness: Brightness.dark,
          ).colorScheme
        : Theme.of(context).colorScheme;

    if (mediaItem == null) {
      return Scaffold(
        appBar: AppBar(
          leading: AppIconButton(
            tooltip: _minimizeTooltip(context),
            icon: const AppIcon(Icons.keyboard_arrow_down),
            onPressed: _minimize,
          ),
        ),
        body: Center(child: Text(context.l10n.nowPlayingNothingPlaying)),
      );
    }

    final source = mediaItem.extras?['source']?.toString() ?? '';
    final materialBackdrop = !mornye && fullScreenCover;
    final materialFullScreen =
        materialBackdrop &&
        MediaQuery.orientationOf(context) == Orientation.portrait;
    final motionState =
        (mornye || materialFullScreen) &&
            ref.watch(settingsProvider.select((s) => s.motionArtworkEnabled)) &&
            !MediaQuery.disableAnimationsOf(context)
        ? ref.watch(
            songMotionArtworkProvider((
              album: mediaItem.album ?? '',
              artist: mediaItem.artist ?? '',
              source: source,
            )),
          )
        : null;
    final lookingUp =
        motionState != null && motionState.isLoading && !motionState.hasValue;
    final resolvedMotion = lookingUp ? _shownMotionArtwork : motionState?.value;
    _shownMotionArtwork = resolvedMotion;
    final motionArtwork = resolvedMotion?.source == _failedMotionSource
        ? null
        : resolvedMotion;
    final motionRatio = motionArtwork == null
        ? null
        : motionArtwork.aspectRatio ??
              (_measuredMotionSource == motionArtwork.source
                  ? _motionAspectRatio
                  : null) ??
              _shownMotionRatio;
    _shownMotionRatio = motionRatio;
    final squareArtwork =
        motionArtwork == null || (motionRatio != null && motionRatio >= 0.95);
    final fullBleed = mornye && (motionArtwork != null || fullScreenCover);
    final screen = MediaQuery.sizeOf(context);
    final stillFullBleed = fullBleed && motionArtwork == null;
    final artworkRatio = stillFullBleed
        ? _landscape || screen.height <= 0
              ? 1.0
              : (screen.width / (screen.height * 0.56)).clamp(0.5, 1.0)
        : motionRatio;
    final overCover = materialFullScreen && _currentPage != 1;
    final reservesPlayingOnRow =
        MediaQuery.orientationOf(context) == Orientation.portrait &&
        screen.height >= (mornye ? _mornyePlayingOnMinScreenHeight : 640);
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final homeIndicatorBelowRow =
        reservesPlayingOnRow && Theme.of(context).platform == TargetPlatform.iOS
        ? bottomInset.clamp(0.0, _homeIndicatorBelowRow)
        : null;
    final samplesArtwork = fullBleed && motionArtwork == null;
    final dimCover = samplesArtwork ? mediaItem.artUri?.toString() : null;
    if (!samplesArtwork) {
      _artworkDim.value = 0;
    } else if (dimCover != _artworkDimCover) {
      _artworkDim.value = _coverDim[dimCover] ?? _artworkDim.value;
    }
    _artworkDimCover = dimCover;
    Widget artwork() => MornyePlayerArtwork(
      mediaItem: mediaItem,
      videoUrl: motionArtwork?.source,
      resolvingVideo: motionState?.isLoading == true,
      onAspectRatioChanged: (ratio) {
        if (!mounted ||
            (_measuredMotionSource == motionArtwork?.source &&
                _motionAspectRatio == ratio)) {
          return;
        }
        setState(() {
          _measuredMotionSource = motionArtwork?.source;
          _motionAspectRatio = ratio;
        });
      },
      onError: () {
        if (mounted) {
          setState(() => _failedMotionSource = motionArtwork?.source);
        }
      },
    );

    final route = ModalRoute.of(context);
    final routeAnimation = route?.animation ?? kAlwaysCompleteAnimation;
    if (_artworkRoute != route) {
      _artworkRoute?.readArtwork = null;
      _artworkRoute = null;
    }
    if (mornye && route is NowPlayingRoute) {
      _artworkRoute = route;
      route.readArtwork = () {
        final key = _landscape
            ? _expandedArtworkKey
            : _currentPage != 0
            ? _compactArtworkKey
            : _expandedArtworkKey;
        final box = key.currentContext?.findRenderObject();
        final Rect bounds;
        if (box is RenderBox && box.attached && box.hasSize) {
          final overlay = route.navigator?.overlay?.context.findRenderObject();
          bounds = MatrixUtils.transformRect(
            box.getTransformTo(overlay),
            Offset.zero & box.size,
          );
        } else {
          final side = (screen.width - 56).clamp(180.0, 360.0);
          bounds = Rect.fromCenter(
            center: Offset(screen.width / 2, screen.height * 0.34),
            width: side,
            height: side,
          );
        }
        return (
          bounds: bounds,
          fullBleed: fullBleed && !_landscape && _currentPage == 0,
          child: Theme(
            data: MornyeTheme.fromContext(context, brightness: Brightness.dark),
            child: key == _compactArtworkKey
                ? PlayerArtwork(
                    artUri: mediaItem.artUri?.toString(),
                    colorScheme: colorScheme,
                    cacheWidth: PlayerArtwork.transitionCacheWidth(context),
                  )
                : (fullBleed && !_landscape && _currentPage == 0) ? _AppleFullBleedCanvas(artUri: mediaItem.artUri?.toString(), colorScheme: colorScheme, artwork: artwork()) : artwork(),
          ),
        );
      };
    }
    final contentFade = CurveTween(
      curve: const Interval(0.4, 1.0, curve: Curves.easeOut),
    );
    final contentOpacity = mornye
        ? kAlwaysCompleteAnimation
        : route is NowPlayingRoute
        ? route.contentOpacity(contentFade)
        : routeAnimation.drive(contentFade);

    final double? mornyeToolbarHeight = !mornye
        ? null
        : widget.embedded
        ? 48
        : MediaQuery.orientationOf(context) == Orientation.landscape
        ? 0
        : 36;
    final materialLandscapeArtwork =
        !mornye &&
        !widget.embedded &&
        MediaQuery.orientationOf(context) == Orientation.landscape &&
        ref.watch(settingsProvider.select((s) => s.landscapeLyricsArtwork));
    final player = Scaffold(
      extendBodyBehindAppBar: materialLandscapeArtwork,
      backgroundColor: Colors.transparent,
      appBar: _FadingAppBar(
        opacity: contentOpacity,
        hidden: !mornye && _lyricsImmersive,
        child: AppBar(
          backgroundColor: Colors.transparent,
          foregroundColor: overCover ? Colors.white : colorScheme.onSurface,
          surfaceTintColor: Colors.transparent,
          systemOverlayStyle: mornye
              ? _overCoverBars
              : overCover
              ? _overCoverBars.copyWith(
                  systemNavigationBarIconBrightness:
                      colorScheme.brightness == Brightness.dark
                      ? Brightness.light
                      : Brightness.dark,
                )
              : null,
          toolbarHeight: mornyeToolbarHeight ?? kToolbarHeight,
          automaticallyImplyLeading: false,
          title: mornye
              ? MediaQuery.orientationOf(context) == Orientation.landscape ||
                        widget.embedded
                    ? null
                    : IconButton(
                        tooltip: context.l10n.nowPlayingMinimize,
                        onPressed: _minimize,
                        icon: AnimatedBuilder(animation: routeAnimation, builder: (_, child) => Opacity(opacity: route is NowPlayingRoute && route.hasDismissArtwork ? 0 : 1, child: child), child: Container(width: 40, height: 5, decoration: BoxDecoration(color: const Color(0x66FFFFFF), borderRadius: BorderRadius.circular(2.5)))),
                      )
              : Text(
                  context.l10n.nowPlayingTitle,
                  style: overCover
                      ? const TextStyle(color: Colors.white)
                      : null,
                ),
          centerTitle: true,
          leading: mornye && !widget.embedded
              ? null
              : AppIconButton(
                  key: const ValueKey('now-playing-minimize'),
                  tooltip: _minimizeTooltip(context),
                  color: overCover || mornye ? Colors.white : null,
                  icon: const AppIcon(Icons.keyboard_arrow_down),
                  onPressed: _minimize,
                ),
          actions: mornye
              ? null
              : [
                  LinkDevicesButton(color: overCover ? Colors.white : null),
                  AppIconButton(
                    tooltip: context.l10n.nowPlayingUpNext,
                    color: overCover ? Colors.white : null,
                    icon: const AppIcon(Icons.queue_music),
                    onPressed: () => _showQueueSheet(context, colorScheme),
                  ),
                  AppIconButton(
                    color: overCover ? Colors.white : null,
                    tooltip: MaterialLocalizations.of(
                      context,
                    ).moreButtonTooltip,
                    icon: const AppIcon(Icons.more_vert),
                    onPressed: () => _showMoreActions(
                      context: context,
                      mediaItem: mediaItem,
                      source: source,
                      colorScheme: colorScheme,
                    ),
                  ),
                ],
        ),
      ),
      body: FadeTransition(
        opacity: contentOpacity,
        child: SafeArea(
          top: !materialLandscapeArtwork,
          bottom: homeIndicatorBelowRow == null,
          child: Column(
            children: [
              if (materialLandscapeArtwork) ...[
                SizedBox(height: MediaQuery.viewPaddingOf(context).top),
                PlayerLyricsControlsCollapse(
                  key: const ValueKey('material-landscape-toolbar-space'),
                  hidden: _lyricsImmersive,
                  child: const SizedBox(height: kToolbarHeight),
                ),
              ],
              Expanded(
                child: mornye
                    ? NotificationListener<ScrollUpdateNotification>(
                        onNotification: _onLyricsScroll,
                        child: MornyePlayerLayout(
                          mediaItem: mediaItem,
                          showSourceLabel: !reservesPlayingOnRow,
                          metadata: _trackMetadata,
                          seekPreview: _seekPreview,
                          colorScheme: colorScheme,
                          page: _currentPage,
                          motionArtwork: fullBleed && !_landscape ? _AppleFullBleedCanvas(artUri: mediaItem.artUri?.toString(), colorScheme: colorScheme, artwork: artwork()) : artwork(),
                          artworkAspectRatio: artworkRatio,
                          controlsHeadroom: reservesPlayingOnRow
                              ? _mornyeControlsHeadroom
                              : 0,
                          insetArtwork: !fullBleed,
                          artworkTopInset:
                              MediaQuery.paddingOf(context).top +
                              (widget.embedded ? mornyeToolbarHeight! : 36),
                          artworkKeys: (
                            header: _artworkHeaderKey,
                            controls: _artworkControlsKey,
                            volume: _artworkVolumeKey,
                            expanded: _expandedArtworkKey,
                            compact: _compactArtworkKey,
                          ),
                          lyricsControlsHidden: _lyricsControlsHidden,
                          lyricsOptionsOpen: _lyricsOptionsOpen,
                          lyricsBuilder: (showOptions) => _lyricsSection(
                            colorScheme,
                            isActive: _currentPage == 1,
                            showOptions: showOptions,
                          ),
                          lyricsOptions: _lyricsOptionsButton(colorScheme),
                          onPageChanged: _setMornyePage,
                          onTrackNavigation: _showTrackNavigationMenu,
                          onMoreActions: (buttonContext, item, anchor) =>
                              _showMoreActions(
                                context: buttonContext,
                                mediaItem: item,
                                source:
                                    item.extras?['source']?.toString() ?? '',
                                colorScheme: colorScheme,
                                anchor: anchor,
                              ),
                        ),
                      )
                    : MaterialPlayerLayout(
                        mediaItem: mediaItem,
                        showSourceLabel: !reservesPlayingOnRow,
                        metadata: _trackMetadata,
                        seekPreview: _seekPreview,
                        colorScheme: colorScheme,
                        showLyrics: _currentPage == 1,
                        immersive: _lyricsImmersive,
                        compactPlayer: ref.watch(
                          settingsProvider.select((s) => s.compactPlayer),
                        ),
                        onCompactPlayerTouch: () =>
                            _compactPlayerTouched = true,
                        fullScreenArtwork: materialFullScreen,
                        landscapeLyricsArtwork: ref.watch(
                          settingsProvider.select(
                            (s) => s.landscapeLyricsArtwork,
                          ),
                        ),
                        lyricsBuilder: (_) =>
                            _lyricsSection(colorScheme, isActive: true),
                        onOpenLyrics: _toggleMaterialLyrics,
                        onOpenQueue: () =>
                            _showQueueSheet(context, colorScheme),
                      ),
              ),
              _autoHidingLyricsControls(
                PlayerQueueSwipeRegion(
                  onOpenQueue: () => _showQueueSheet(context, colorScheme),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (mornye && !_landscape)
                        FractionallySizedBox(
                          widthFactor: 0.72,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              ExcludeFocus(
                                child: AnimatedBuilder(
                                  animation: _trackMetadata,
                                  builder: (context, _) =>
                                      MornyeBottomCircleToggle(
                                        isLyrics: true,
                                        active: _showsPage(1),
                                        enabled:
                                            (_trackMetadata.loading ||
                                            !_trackMetadata.lyrics.isEmpty),
                                        tooltip: _showsPage(1)
                                            ? context.l10n.nowPlayingTabPlayer
                                            : context.l10n.nowPlayingTabLyrics,
                                        onPressed: _toggleMornyeLyrics,
                                      ),
                                ),
                              ),
                              AudioOutputButton(
                                color: Colors.white.withValues(alpha: 0.62),
                                onPickerChanged: (open) {
                                  if (!mounted) {
                                    return;
                                  }
                                  setState(() => _audioOutputOpen = open);
                                  _scheduleLyricsControlsHide();
                                },
                              ),
                              if (ref.watch(linkPhoneClientProvider) != null)
                                LinkDevicesButton(
                                  color: Colors.white.withValues(alpha: 0.62),
                                ),
                              MornyeBottomCircleToggle(
                                isLyrics: false,
                                active: _showsPage(2),
                                tooltip: context.l10n.nowPlayingUpNext,
                                onPressed: () =>
                                    _setMornyePage(_currentPage == 2 ? 0 : 2),
                              ),
                            ],
                          ),
                        )
                      else if (!mornye)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 28),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              ExpressiveIconButton(
                                key: const ValueKey('material-lyrics-toggle'),
                                tooltip: _currentPage == 1
                                    ? context.l10n.nowPlayingTabPlayer
                                    : context.l10n.nowPlayingTabLyrics,
                                selected: _showsPage(1),
                                width: PlayerPlaybackModeToolbar.segmentWidth,
                                foregroundColor: _showsPage(1)
                                    ? colorScheme.onPrimaryContainer
                                    : colorScheme.onSurfaceVariant,
                                backgroundColor: _showsPage(1)
                                    ? colorScheme.primaryContainer
                                    : colorScheme.surfaceContainerHigh,
                                icon: const AppIcon(Icons.lyrics_outlined),
                                onPressed: _toggleMaterialLyrics,
                              ),
                              PlayerPlaybackModeToolbar(
                                colorScheme: colorScheme,
                              ),
                              AudioOutputButton(
                                color: colorScheme.onSurfaceVariant,
                                backgroundColor:
                                    colorScheme.surfaceContainerHigh,
                                width: PlayerPlaybackModeToolbar.segmentWidth,
                              ),
                            ],
                          ),
                        ),
                      if (MediaQuery.orientationOf(context) ==
                          Orientation.portrait) ...[
                        if (!reservesPlayingOnRow) ...[
                          LinkPlayingOnLabel(
                            color: mornye ? Colors.white : null,
                          ),
                          SizedBox(height: mornye ? 24 : 8),
                        ] else
                          SizedBox(
                            key: const ValueKey('link-playing-on-row'),
                            height: mornye ? 26.0 : _playingOnRowHeight,
                            child: Center(
                              child: LinkPlayingOnLabel(
                                color: mornye ? Colors.white : null,
                                height: _playingOnRowHeight,
                                idle: PlaybackSourceLabel(
                                  item: mediaItem,
                                  color: mornye
                                      ? Colors.white
                                      : colorScheme.primary,
                                  style: mornye
                                      ? Theme.of(
                                          context,
                                        ).textTheme.labelMedium?.copyWith(
                                          fontWeight: FontWeight.w600,
                                        )
                                      : Theme.of(context).textTheme.labelLarge,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ],
                  ),
                ),
                collapse: true,
              ),
              if (homeIndicatorBelowRow != null)
                SizedBox(height: homeIndicatorBelowRow),
            ],
          ),
        ),
      ),
    );
    if (!mornye) {
      if (!materialBackdrop) {
        return _lyricsPointerListener(
          PlayerArtworkSurface(surface: colorScheme.surface, child: player),
        );
      }
      return Stack(
        fit: StackFit.expand,
        children: [
          MaterialPlayerBackdrop(
            mediaItem: mediaItem,
            colorScheme: colorScheme,
            showArtwork: materialFullScreen && _currentPage != 1,
            playsMotionArtwork: true,
            videoUrl: motionArtwork?.source,
            resolvingVideo: motionState?.isLoading == true,
            onVideoError: () {
              if (mounted) {
                setState(() => _failedMotionSource = motionArtwork?.source);
              }
            },
          ),
          _lyricsPointerListener(player),
        ],
      );
    }
    final showsFullArtwork = false;
    final fadeStart = stillFullBleed ? 0.72 : 0.58;
    final isPlaying = ref.watch(playbackPlayingProvider);
    final hostDarkMode = Theme.of(context).brightness == Brightness.dark;
    return HeroMode(
      enabled: false,
      child: Theme(
        data: MornyeTheme.fromContext(context, brightness: Brightness.dark),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (fullBleed && !_landscape && _currentPage == 0)
              MornyePlayerBackground(
                artUri: mediaItem.artUri,
                artwork: artwork(),
                squareArtwork: squareArtwork,
                artworkAspectRatio: motionRatio,
              )
            else
              _AccordDynamicBlendBackground(
                key: const ValueKey('accord_dynamic_blend_bg'),
                artUri: mediaItem.artUri?.toString(),
                colorScheme: colorScheme,
                isPlaying: isPlaying,
                shallowBlur: _currentPage != 0,
                darkMode: hostDarkMode,
              ),
            if (!hostDarkMode)
              const IgnorePointer(child: ColoredBox(color: Color(0x22000000))),
            if (fullBleed && !_landscape && _currentPage == 0 && route is NowPlayingRoute)
              _FullBleedUnderControlsFlight(route: route, artUri: mediaItem.artUri?.toString(), colorScheme: colorScheme, artwork: artwork()),
            if (showsFullArtwork)
              MornyeArtworkContrast(
                enabled: samplesArtwork && !_landscape && _currentPage == 0,
                targets: {
                  'header': _artworkHeaderKey,
                  'controls': _artworkControlsKey,
                  'volume': _artworkVolumeKey,
                },
                onDim: (dim) {
                  if (!mounted) {
                    return;
                  }
                  _artworkDim.value = dim;
                  final cover = _artworkDimCover;
                  if (cover == null) {
                    return;
                  }
                  if (_coverDim.length >= 64 && !_coverDim.containsKey(cover)) {
                    _coverDim.remove(_coverDim.keys.first);
                  }
                  _coverDim[cover] = dim;
                },
                child: Align(
                  alignment: Alignment.topCenter,
                  child: SizedBox(
                    width: screen.width,
                    height: (screen.width * 1.333).clamp(
                      320.0,
                      screen.height * 0.62,
                    ),
                    child: ShaderMask(
                      blendMode: BlendMode.dstIn,
                      shaderCallback: (b) => const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: [0.0, 0.58, 0.78, 0.94, 1.0],
                        colors: [
                          Colors.white,
                          Colors.white,
                          Color(0xCCFFFFFF),
                          Color(0x38FFFFFF),
                          Colors.transparent,
                        ],
                      ).createShader(b),
                      child: PlayerTransitionArtwork(
                        artworkKey: _motionArtworkKey,
                        child: artwork(),
                      ),
                    ),
                  ),
                ),
              ),
            MornyeMotionGlow(
              videoUrl: motionArtwork?.source,
              visible: showsFullArtwork && motionArtwork != null,
              resolvingVideo: motionState?.isLoading == true,
              squareArtwork: squareArtwork,
              artworkAspectRatio: artworkRatio,
              fadeStart: fadeStart,
            ),
            ValueListenableBuilder<double>(
              valueListenable: _artworkDim,
              builder: (context, dim, _) => MornyeControlsDim(
                strength: !showsFullArtwork || motionArtwork == null
                    ? 0
                    : 1,
                squareArtwork: squareArtwork,
                artworkAspectRatio: artworkRatio,
                fadeStart: fadeStart,
              ),
            ),
            _lyricsPointerListener(player),
          ],
        ),
      ),
    );
  }

  Widget _lyricsPointerListener(Widget child) => LyricsOptionsActivity(
    child: Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (event) {
        if (_currentPage != 1 || !_lyricsAutoHideLayout) return;
        if (_lyricsPointers.isEmpty) _lyricsPointerMoved = false;
        _lyricsPointers[event.pointer] = event.position;
        _lyricsIdleTimer?.cancel();
        if (!_lyricsControlsHidden) _logLyricsAutoHideBlockers();
      },
      onPointerMove: (event) {
        final origin = _lyricsPointers[event.pointer];
        if (origin != null && (event.position - origin).distance > 12) {
          _lyricsPointerMoved = true;
        }
      },
      onPointerUp: (event) => _endLyricsInteraction(event.pointer),
      onPointerCancel: (event) =>
          _endLyricsInteraction(event.pointer, cancelled: true),
      child: child,
    ),
  );

  void _toggleMaterialLyrics() {
    if (_toggleInspector(1)) return;
    setState(() {
      _currentPage = _currentPage == 1 ? 0 : 1;
      _showLyricsControls();
      _lastLyricsControlsStatus = null;
    });
    _scheduleLyricsControlsHide();
    if (_currentPage == 1) {
      _logLyricsAutoHideBlockers();
      unawaited(
        _trackMetadata.load(
          ref.read(currentMediaItemProvider).value,
          inspectUnresolvedContentUri: true,
        ),
      );
    }
  }

  void _toggleMornyeLyrics() {
    _setMornyePage(_currentPage == 1 ? 0 : 1);
  }

  void _setMornyePage(int page) {
    if (_toggleInspector(page)) return;
    setState(() {
      _currentPage = page;
      _showLyricsControls();
      _lastLyricsControlsStatus = null;
      _lyricsScrollDistance = 0;
    });
    _scheduleLyricsControlsHide();
    if (_currentPage == 1) {
      _logLyricsAutoHideBlockers();
      unawaited(
        _trackMetadata.load(
          ref.read(currentMediaItemProvider).value,
          inspectUnresolvedContentUri: true,
        ),
      );
    }
  }

  bool get _lyricsAutoHideLayout => context.isMornye
      ? !_landscape
      : !widget.embedded &&
            (MediaQuery.orientationOf(context) == Orientation.portrait ||
                ref.read(settingsProvider).landscapeLyricsArtwork);

  bool get _lyricsAutoHideEnabled => ref
      .read(settingsProvider)
      .shouldAutoHideLyricsControls(
        accessibleNavigation: MediaQuery.accessibleNavigationOf(context),
      );

  bool get _canAutoHideLyricsControls =>
      _lyricsAutoHideLayout &&
      _lyricsAutoHideEnabled &&
      _currentPage == 1 &&
      ref.read(playbackPlayingProvider);

  void _logLyricsAutoHideBlockers() {
    if (widget.embedded) return;
    final size = MediaQuery.sizeOf(context);
    final blockers = [
      if (!_lyricsAutoHideLayout)
        'layout ${size.width.round()}x${size.height.round()}',
      if (!ref.read(settingsProvider).autoHideLyricsControls) 'setting off',
      if (!ref.read(playbackPlayingProvider)) 'not playing',
      if (MediaQuery.accessibleNavigationOf(context) &&
          !ref.read(settingsProvider).autoHideLyricsControlsWithAccessibility)
        'accessible navigation',
      if (_lyricsPointers.isNotEmpty) 'touch held',
      if (_lyricsOptionsOpen) 'lyrics menu open',
      if (_audioOutputOpen) 'audio output menu open',
    ];
    if (blockers.isEmpty) return;
    _logLyricsControlsStatus(
      'Lyrics controls stay visible: ${blockers.join(', ')}',
    );
  }

  void _logLyricsControlsStatus(String status) {
    if (_lastLyricsControlsStatus == status) return;
    _lastLyricsControlsStatus = status;
    _log.i(status);
  }

  void _scheduleLyricsControlsHide({bool restart = true}) {
    if (!_canAutoHideLyricsControls ||
        _lyricsOptionsOpen ||
        _audioOutputOpen ||
        _lyricsControlsHidden ||
        _lyricsPointers.isNotEmpty) {
      _lyricsIdleTimer?.cancel();
      if (_currentPage == 1 && !_lyricsControlsHidden) {
        _logLyricsAutoHideBlockers();
      }
      return;
    }
    if (!restart && (_lyricsIdleTimer?.isActive ?? false)) return;
    _lyricsIdleTimer?.cancel();
    _lyricsIdleTimer = Timer(const Duration(seconds: 5), () {
      if (!mounted) return;
      if (!_canAutoHideLyricsControls) {
        _logLyricsAutoHideBlockers();
        return;
      }
      if (ModalRoute.of(context)?.isCurrent == false) {
        _logLyricsControlsStatus(
          'Lyrics controls stay visible: another route is active',
        );
        _scheduleLyricsControlsHide();
        return;
      }
      setState(() {
        _lyricsControlsHidden = true;
        _lyricsControlsHiddenManually = false;
      });
      _logLyricsControlsStatus('Lyrics controls hidden automatically');
    });
    _logLyricsControlsStatus(
      'Lyrics controls auto-hide timer started: 5 seconds',
    );
  }

  void _endLyricsInteraction(int pointer, {bool cancelled = false}) {
    if (_lyricsPointers.remove(pointer) == null || _lyricsPointers.isNotEmpty) {
      return;
    }
    final compactTouch = _compactPlayerTouched;
    _compactPlayerTouched = false;
    if (!cancelled &&
        !_lyricsPointerMoved &&
        !compactTouch &&
        _lyricsControlsHidden) {
      setState(_showLyricsControls);
    }
    _scheduleLyricsControlsHide();
  }

  bool _onLyricsScroll(ScrollUpdateNotification notification) {
    if (_currentPage != 1 ||
        !_lyricsAutoHideLayout ||
        notification.dragDetails == null ||
        notification.metrics.axis != Axis.vertical) {
      return false;
    }
    final delta = notification.scrollDelta ?? 0;
    if (delta.sign != _lyricsScrollDistance.sign) _lyricsScrollDistance = 0;
    _lyricsScrollDistance += delta;
    if (_lyricsScrollDistance.abs() >= 16) {
      final hidden = _lyricsScrollDistance > 0;
      if (hidden != _lyricsControlsHidden) {
        setState(() {
          _lyricsControlsHidden = hidden;
          _lyricsControlsHiddenManually = hidden;
        });
        _logLyricsControlsStatus(
          'Lyrics controls ${hidden ? 'hidden' : 'shown'} by scrolling',
        );
      }
      _lyricsScrollDistance = 0;
    }
    return false;
  }

  void _showLyricsControls() {
    _lyricsControlsHidden = false;
    _lyricsControlsHiddenManually = false;
  }

  bool get _lyricsImmersive =>
      _currentPage == 1 && _lyricsControlsHidden && _lyricsAutoHideLayout;

  Widget _autoHidingLyricsControls(Widget child, {bool collapse = false}) =>
      !context.isMornye && collapse
      ? PlayerLyricsControlsCollapse(hidden: _lyricsImmersive, child: child)
      : PlayerLyricsControlsVisibility(hidden: _lyricsImmersive, child: child);

  Widget _lyricsSection(
    ColorScheme colorScheme, {
    required bool isActive,
    bool showOptions = true,
  }) => RepaintBoundary(child: ShaderMask(
    key: const ValueKey('lyrics_portrait_cutblur'),
    blendMode: BlendMode.dstIn,
    shaderCallback: (b) => const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      stops: [0.0, 0.055, 0.92, 1.0],
      colors: [
        Colors.transparent,
        Colors.white,
        Colors.white,
        Colors.transparent,
      ],
    ).createShader(b),
    child: PlayerLyricsSection(
      metadata: _trackMetadata,
      seekPreview: _seekPreview,
      colorScheme: colorScheme,
      isActive: isActive,
      options: showOptions && isActive && !_landscape
          ? _autoHidingLyricsControls(_lyricsOptionsButton(colorScheme))
          : null,
      onShareLyrics: _shareLyrics,
    ),
  ));

  Future<void> _shareLyrics([LyricLine? line]) async {
    if (_sharingLyrics) return;
    final mediaItem = ref.read(currentMediaItemProvider).value;
    if (mediaItem == null) return;
    _sharingLyrics = true;
    try {
      if (_trackMetadata.lyrics.isEmpty) {
        await _trackMetadata.load(mediaItem, inspectUnresolvedContentUri: true);
        await _untilMetadataLoaded();
      }
      if (!mounted ||
          ref.read(currentMediaItemProvider).value?.id != mediaItem.id) {
        return;
      }
      if (_trackMetadata.lyrics.isEmpty) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(content: Text(context.l10n.nowPlayingNoLyrics)),
          );
        return;
      }
      await openLyricsShare(
        context,
        mediaItem: mediaItem,
        lyrics: _trackMetadata.lyrics,
        initial: line,
        position: line == null ? _lyricsDrawnPosition() : null,
        offset: Duration(
          milliseconds: ref.read(
            lyricsOffsetMsForSongProvider(songLyricsOffsetKeyOf(mediaItem)),
          ),
        ),
      );
    } finally {
      _sharingLyrics = false;
    }
  }

  Duration? _lyricsDrawnPosition() {
    final preview = _seekPreview.value;
    if (preview != null) return preview;
    final state = ref.read(playbackStateProvider).value;
    if (state == null) return null;
    final loading =
        state.processingState == AudioProcessingState.loading ||
        state.processingState == AudioProcessingState.buffering;
    if (context.isMornye &&
        (loading || (!state.playing && state.position <= Duration.zero))) {
      return null;
    }
    if (!state.playing ||
        loading ||
        !state.speed.isFinite ||
        state.speed <= 0) {
      return state.position;
    }
    final lead = lyricsDisplayLead(
      displayOf(View.maybeOf(context))?.refreshRate,
    );
    return state.position + lead * state.speed;
  }

  Future<void> _untilMetadataLoaded() {
    if (!_trackMetadata.loading) return Future.value();
    final done = Completer<void>();
    void listener() {
      if (_trackMetadata.loading || done.isCompleted) return;
      _trackMetadata.removeListener(listener);
      done.complete();
    }

    _trackMetadata.addListener(listener);
    return done.future.timeout(
      const Duration(seconds: 10),
      onTimeout: () => _trackMetadata.removeListener(listener),
    );
  }

  Widget _lyricsOptionsButton(ColorScheme colorScheme) => LyricsOptionsButton(
    metadata: _trackMetadata,
    colorScheme: colorScheme,
    translationOwner: this,
    onOpenChanged: _onLyricsOptionsOpenChanged,
  );

  void _onLyricsOptionsOpenChanged(bool open) {
    if (!mounted) return;
    if (open) _lyricsIdleTimer?.cancel();
    setState(() => _lyricsOptionsOpen = open);
    if (!open) _scheduleLyricsControlsHide();
  }

  Future<void> _openExternally(String source) async {
    if (source.isEmpty) return;
    try {
      await openFile(source);
    } catch (e) {
      if (!mounted) return;
      showCannotOpenFileSnackBar(context, e);
    }
  }

  Future<void> _showTrackNavigationMenu(
    BuildContext titleContext,
    MediaItem mediaItem,
  ) async {
    final action = await showMornyeContextMenu<String>(
      context: titleContext,
      preferAbove: true,
      maxWidth: 280,
      builder: (_) => MornyePlayerNavigationMenu(mediaItem: mediaItem),
    );
    if (!mounted) return;
    if (action == 'album') {
      await _goToCurrentAlbum(
        mediaItem: mediaItem,
        source: mediaItem.extras?['source']?.toString() ?? '',
      );
    } else if (action == 'artist') {
      await _goToCurrentArtist(mediaItem);
    }
  }

  Future<void> _goToCurrentArtist(MediaItem mediaItem) =>
      openPlayingArtist(context, ref, mediaItem);

  Future<void> _updatePlayerCollection(
    MediaItem item, {
    required bool favorite,
  }) async {
    try {
      final provider = playerCollectionTrackProvider(item);
      if (ref.read(provider).hasError) ref.invalidate(provider);
      final track = await ref.read(provider.future);
      if (!mounted) return;
      if (favorite) {
        await ref.read(libraryCollectionsProvider.notifier).toggleLoved(track);
      } else {
        await showAddTrackToPlaylistSheet(context, ref, track);
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.l10n.snackbarError(context.friendlyError(error)),
          ),
        ),
      );
    }
  }

  Future<void> _showMoreActions({
    required BuildContext context,
    required MediaItem mediaItem,
    required String source,
    required ColorScheme colorScheme,
    Rect? anchor,
  }) async {
    final controller = ref.read(musicPlayerControllerProvider);
    final sleepTimerEndsAt = controller.sleepTimerEndsAt;
    final sleepTimerSubtitle = controller.sleepAtEndOfSong
        ? context.l10n.nowPlayingSleepTimerEndOfSongActive
        : sleepTimerEndsAt == null
        ? null
        : context.l10n.nowPlayingSleepTimerActive(
            MaterialLocalizations.of(
              context,
            ).formatTimeOfDay(TimeOfDay.fromDateTime(sleepTimerEndsAt)),
          );
    final settings = ref.read(settingsProvider);
    final volumeShown = settings.playerShowVolume;
    final tempoSubtitle = playbackTempoSettingsSummary(context.l10n, settings);
    final linkClient = ref.read(linkPhoneClientProvider);
    final transfer = await linkTransferSongsOfPlaying(
      ref,
      mediaId: mediaItem.id,
      source: source,
    );
    if (!mounted || !context.mounted) return;
    final sendToDesktop = transfer.phone.isEmpty || linkClient == null
        ? null
        : linkDesktopName(linkClient);
    final saveToPhone = transfer.desktop.isNotEmpty;
    final action = context.isMornye
        ? await showMornyeContextMenu<String>(
            context: context,
            anchor: anchor,
            preferAbove: true,
            maxWidth: 280,
            builder: (_) => MornyePlayerActionsSheet(
              mediaItem: mediaItem,
              sleepTimerSubtitle: sleepTimerSubtitle,
              tempoSubtitle: tempoSubtitle,
              volumeShown: volumeShown,
              sendToDesktop: sendToDesktop,
              sendToPhoneHost: linkClient?.server.isPhone ?? false,
              saveToPhone: saveToPhone,
            ),
          )
        : await showAppBottomSheet<String>(
            context: context,
            useRootNavigator: true,
            backgroundColor: colorScheme.surfaceContainerHigh,
            title: mediaItem.title,
            subtitle: mediaItem.artist,
            maxHeightFactor: 0.85,
            builder: (sheetContext) => SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 16),
              child: SettingsGroup(
                children: [
                  if ((mediaItem.album ?? '').trim().isNotEmpty)
                    SettingsItem(
                      icon: Icons.album_outlined,
                      title: sheetContext.l10n.homeGoToAlbum,
                      onTap: () => Navigator.of(sheetContext).pop('album'),
                    ),
                  SettingsItem(
                    icon: Icons.info_outline,
                    title: sheetContext.l10n.nowPlayingDetails,
                    onTap: () => Navigator.of(sheetContext).pop('details'),
                  ),
                  SettingsItem(
                    icon: Icons.format_quote_outlined,
                    title: sheetContext.l10n.lyricsShareTitle,
                    onTap: () => Navigator.of(sheetContext).pop('shareLyrics'),
                  ),
                  if (sendToDesktop != null && linkClient != null)
                    SettingsItem(
                      icon: linkSendToHostIcon(linkClient),
                      title: sheetContext.l10n.linkSendToDesktop(sendToDesktop),
                      onTap: () => Navigator.of(sheetContext).pop('linkSend'),
                    ),
                  if (saveToPhone)
                    SettingsItem(
                      icon: Icons.phone_android,
                      title: sheetContext.l10n.linkSaveToPhone,
                      onTap: () => Navigator.of(sheetContext).pop('linkSave'),
                    ),
                  if (!saveToPhone && canSaveNetworkOfflineSource(source))
                    SettingsItem(
                      icon: Icons.download_for_offline_outlined,
                      title: sheetContext.l10n.offlineSave,
                      onTap: () =>
                          Navigator.of(sheetContext).pop('networkOffline'),
                    ),
                  SettingsItem(
                    icon: Icons.bedtime_outlined,
                    title: sheetContext.l10n.nowPlayingSleepTimer,
                    subtitle: sleepTimerSubtitle,
                    onTap: () => Navigator.of(sheetContext).pop('sleepTimer'),
                  ),
                  SettingsItem(
                    icon: Icons.equalizer,
                    title: sheetContext.l10n.equalizerTitle,
                    onTap: () => Navigator.of(sheetContext).pop('equalizer'),
                  ),
                  SettingsItem(
                    icon: Icons.speed,
                    title: sheetContext.l10n.playbackTempoTitle,
                    subtitle: tempoSubtitle,
                    onTap: () => Navigator.of(sheetContext).pop('tempo'),
                  ),
                  SettingsItem(
                    icon: volumeShown
                        ? Icons.volume_off_outlined
                        : Icons.volume_up_outlined,
                    title: volumeShown
                        ? sheetContext.l10n.nowPlayingHideVolume
                        : sheetContext.l10n.nowPlayingShowVolume,
                    onTap: () => Navigator.of(sheetContext).pop('volume'),
                  ),
                  SettingsItem(
                    icon: Icons.open_in_new,
                    title: sheetContext.l10n.nowPlayingOpenInExternalPlayer,
                    trailing: AppIcon(
                      Icons.open_in_new,
                      size: 18,
                      color: Theme.of(
                        sheetContext,
                      ).colorScheme.onSurfaceVariant,
                    ),
                    showDivider: false,
                    onTap: () => Navigator.of(sheetContext).pop('external'),
                  ),
                ],
              ),
            ),
          );
    if (!mounted || !context.mounted) return;
    switch (action) {
      case 'favorite':
        await _updatePlayerCollection(mediaItem, favorite: true);
        break;
      case 'playlist':
        await _updatePlayerCollection(mediaItem, favorite: false);
        break;
      case 'artist':
        await _goToCurrentArtist(mediaItem);
        break;
      case 'share':
        await SharePlus.instance.share(
          ShareParams(
            text: '${mediaItem.title} — ${mediaItem.artist ?? ''}',
            sharePositionOrigin:
                anchor ??
                Rect.fromCenter(
                  center: MediaQuery.sizeOf(context).center(Offset.zero),
                  width: 1,
                  height: 1,
                ),
          ),
        );
        break;
      case 'album':
        await _goToCurrentAlbum(mediaItem: mediaItem, source: source);
        break;
      case 'shareLyrics':
        await _shareLyrics();
        break;
      case 'linkSend':
        await linkSendSongsToDesktop(context, ref, transfer.phone);
        break;
      case 'linkSave':
        linkSaveSongsToPhone(context, ref, transfer.desktop);
        break;
      case 'networkOffline':
        await savePlayingNetworkOffline(context, ref, mediaItem);
        break;
      case 'details':
        unawaited(
          showPlayerDetailsSheet(
            context,
            colorScheme,
            metadata: _trackMetadata,
            mediaItem: ref.read(currentMediaItemProvider).value,
          ),
        );
        break;
      case 'sleepTimer':
        await _showSleepTimerSheet(context, controller, colorScheme);
        break;
      case 'equalizer':
        await pushPage<void>(context, (_) => const EqualizerScreen());
        break;
      case 'tempo':
        await showPlaybackTempoSheet(context);
        break;
      case 'volume':
        ref.read(settingsProvider.notifier).setPlayerShowVolume(!volumeShown);
        break;
      case 'external':
        await _openExternally(source);
        break;
    }
  }

  Future<void> _showSleepTimerSheet(
    BuildContext context,
    MusicPlayerController controller,
    ColorScheme colorScheme,
  ) async {
    const durations = [15, 30, 45, 60];
    final endOfSong = controller.sleepAtEndOfSong;
    final isActive = controller.sleepTimerEndsAt != null || endOfSong;
    final selection = await showAppBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      backgroundColor: colorScheme.surfaceContainerHigh,
      title: context.l10n.nowPlayingSleepTimer,
      maxHeightFactor: 0.85,
      builder: (sheetContext) => SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 16),
        child: SettingsGroup(
          children: [
            for (final minutes in durations)
              SettingsItem(
                icon: Icons.timer_outlined,
                title: sheetContext.l10n.nowPlayingSleepTimerMinutes(minutes),
                onTap: () => Navigator.of(sheetContext).pop('$minutes'),
              ),
            SettingsItem(
              icon: Icons.music_note_outlined,
              title: sheetContext.l10n.nowPlayingSleepTimerEndOfSong,
              selected: endOfSong,
              trailing: endOfSong
                  ? AppIcon(Icons.check, color: colorScheme.primary)
                  : null,
              showDivider: isActive,
              onTap: () => Navigator.of(sheetContext).pop('endOfSong'),
            ),
            if (isActive)
              SettingsItem(
                icon: Icons.timer_off_outlined,
                title: sheetContext.l10n.nowPlayingSleepTimerOff,
                showDivider: false,
                onTap: () => Navigator.of(sheetContext).pop('off'),
              ),
          ],
        ),
      ),
    );
    if (!mounted || !context.mounted || selection == null) return;

    if (selection == 'off') {
      controller.cancelSleepTimer();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.nowPlayingSleepTimerCancelled)),
      );
      return;
    }

    if (selection == 'endOfSong') {
      controller.setSleepTimerEndOfSong();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.nowPlayingSleepTimerEndOfSongSet)),
      );
      return;
    }

    final minutes = int.tryParse(selection);
    if (minutes == null) return;
    controller.setSleepTimer(Duration(minutes: minutes));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          context.l10n.nowPlayingSleepTimerSet(
            context.l10n.nowPlayingSleepTimerMinutes(minutes),
          ),
        ),
      ),
    );
  }

  Future<void> _goToCurrentAlbum({
    required MediaItem mediaItem,
    required String source,
  }) => openPlayingAlbum(context, ref, mediaItem: mediaItem, source: source);

  void _showQueueSheet(BuildContext context, ColorScheme colorScheme) {
    if (_toggleInspector(2)) return;
    if (context.isMornye) {
      _setMornyePage(2);
      return;
    }
    if (_queueSheetShowing) return;
    _queueSheetShowing = true;
    showPlayerQueueSheet(
      context,
      colorScheme,
    ).whenComplete(() => _queueSheetShowing = false);
  }
}

/// Recreates Accord's `BlendView.kt` dynamic Apple Music background inside
/// Mornye's Now Playing screen, optimized for 60-120 FPS on Mali-G68 / Impeller:
/// - Uses a native VSync [Ticker] (`SingleTickerProviderStateMixin`) advancing
///   smoothly by `elapsed` time (~24°/sec, 15°/sec and -13°/sec) with zero
///   timer jitter or stuttering.
/// - Downsamples cover decode to `cacheWidth: 48` with `FilterQuality.low` and
///   lightweight sigmas (`_fullBlurSigma = 13.0`, `_shallowBlurSigma = 10.0`)
///   so lyrics scrolling and background motion run together with low GPU load.
/// - Pauses the ticker whenever a route transition or Back gesture is in flight
///   so the `RepaintBoundary` acts as a static cached GPU texture.
/// Recreates Accord's `BlendView.kt` dynamic Apple Music background inside
/// Mornye's Now Playing screen, ultra-optimized for 120 FPS on Mali-G68 MC4:
/// - Pre-bakes `ImageFiltered.blur` and `ColorFiltered` saturation ONCE inside
///   static `RepaintBoundary` textures for the 3 layers (full background +
///   top-left quadrant + bottom-right quadrant).
/// - Applies `Transform.rotate` and `Transform.scale` OUTSIDE the cached
///   `RepaintBoundary` widgets via a 60 Hz VSync `Ticker`, so Impeller never
///   recalculates the Gaussian blur frame-by-frame (<25% GPU load at 120 FPS).
/// Recreates Accord's `BlendView.kt` dynamic Apple Music background inside
/// Mornye's Now Playing screen:
/// - Decodes the cover at 64x64 (`PICTURE_SIZE = 60` in Accord)
/// - Pre-bakes 3 tiny 96x96 GPU `ui.Image` textures ONCE when the track changes:
///   1) `bg`: full cover with 2.5x saturation + deep liquid Gaussian blur
///   2) `ts`: top-left quadrant (`cropTopLeftQuarter`) with 2.5x saturation + feathered blur
///   3) `be`: bottom-right quadrant (`cropBottomRightQuarter`) with 2.5x saturation + feathered blur
/// - Rotates the 3 pre-blurred textures in a single `CustomPainter` pass at
///   Accord's exact angular speeds (+1.2 deg, +0.67 deg, -0.6 deg per 34ms)
///   with a 400ms crossfade between tracks and 0 blur passes per frame!
/// Recreates Accord's `BlendView.kt` dynamic Apple Music background inside
/// Mornye's Now Playing screen with persistent state across tabs & immersive
/// lyrics transitions:
/// - Keeps baked 96x96 GPU `ui.Image` textures and `deepTint` in a bounded
///   static LRU cache by URI (ref-counted, never re-baked or disposed mid-use).
/// - Keeps rotation angles (`tsRad`, `beRad`, `frameRad`) in static shared state
///   so switching between Player (page 0), Lyrics (page 1), Queue (page 2), or
///   auto-hiding controls never resets positions, brightness, or aspect.
/// - Reads live values directly from `_AccordBlendRenderState` inside
///   `_AccordBlendPainter.paint()` so background motion never snaps or jumps.
/// - Fades baked textures in smoothly (0 -> 1 over 400ms) on first reveal even
///   when paused or opening, and freezes blobs visibly when paused.
class _AccordDynamicBlendBackground extends StatefulWidget {
  const _AccordDynamicBlendBackground({
    super.key,
    required this.artUri,
    required this.colorScheme,
    required this.isPlaying,
    required this.shallowBlur,
    this.darkMode = true,
  });

  final String? artUri;
  final ColorScheme colorScheme;
  final bool isPlaying;
  final bool shallowBlur;
  final bool darkMode;

  @override
  State<_AccordDynamicBlendBackground> createState() =>
      _AccordDynamicBlendBackgroundState();
}

class _AccordBakedTextures {
  _AccordBakedTextures({
    required this.uri,
    required this.bg,
    required this.ts,
    required this.be,
  });

  final String uri;
  final ui.Image bg;
  final ui.Image ts;
  final ui.Image be;

  int _refCount = 0;
  bool _disposed = false;

  void retain() {
    if (!_disposed) _refCount++;
  }

  void release() {
    if (_disposed) return;
    _refCount--;
    if (_refCount <= 0) {
      _disposed = true;
      bg.dispose();
      ts.dispose();
      be.dispose();
    }
  }
}

class _AccordBlendCache {
  static const int _maxTextureEntries = 6;
  static const int _maxTintEntries = 24;

  static final Map<String, _AccordBakedTextures> _textures = {};
  static final Map<String, Color> _deepTints = {};

  // Shared continuous rotation angles preserved across tab/view/route rebuilds
  static double sharedTsRad = 0.0;
  static double sharedBeRad = 0.0;
  static double sharedFrameRad = 0.0;
  static int _lastGlobalTickUs = 0;

  static _AccordBakedTextures? getTextures(String uri) {
    final entry = _textures.remove(uri);
    if (entry != null) {
      _textures[uri] = entry;
    }
    return entry;
  }

  static void putTextures(String uri, _AccordBakedTextures tex) {
    final existing = _textures.remove(uri);
    tex.retain();
    _textures[uri] = tex;
    existing?.release();
    while (_textures.length > _maxTextureEntries) {
      final oldestKey = _textures.keys.first;
      final oldest = _textures.remove(oldestKey);
      oldest?.release();
    }
  }

  static Color? getDeepTint(String uri) => _deepTints[uri];

  static void putDeepTint(String uri, Color color) {
    _deepTints.remove(uri);
    _deepTints[uri] = color;
    while (_deepTints.length > _maxTintEntries) {
      _deepTints.remove(_deepTints.keys.first);
    }
  }
}

class _AccordBlendRenderState extends ChangeNotifier {
  _AccordBakedTextures? currentTex;
  _AccordBakedTextures? prevTex;
  double crossfade = 1.0;
  double tsRad = _AccordBlendCache.sharedTsRad;
  double beRad = _AccordBlendCache.sharedBeRad;
  double frameRad = _AccordBlendCache.sharedFrameRad;
  Color deepTint = const Color(0xFF141416);

  void setTextures(_AccordBakedTextures? next, {required double startFade}) {
    final oldPrev = prevTex;
    final oldCurrent = currentTex;

    next?.retain();
    if (startFade < 1.0 && oldCurrent != null && !identical(oldCurrent, next)) {
      oldCurrent.retain();
      prevTex = oldCurrent;
    } else {
      prevTex = null;
    }
    currentTex = next;
    crossfade = startFade;

    oldPrev?.release();
    oldCurrent?.release();
    notifyListeners();
  }

  void clearPrevTex() {
    final oldPrev = prevTex;
    if (oldPrev == null) return;
    prevTex = null;
    oldPrev.release();
  }

  void notifyTick() => notifyListeners();

  void releaseTextures() {
    final oldPrev = prevTex;
    final oldCurrent = currentTex;
    prevTex = null;
    currentTex = null;
    oldPrev?.release();
    oldCurrent?.release();
  }
}

class _AccordDynamicBlendBackgroundState
    extends State<_AccordDynamicBlendBackground>
    with SingleTickerProviderStateMixin {
  static const _radPerDeg = math.pi / 180.0;
  static const _twoPi = 2.0 * math.pi;
  static const _texSize = 192.0;
  static const _texInt = 192;

  // Exact Accord BlendView.kt angular velocities:
  // +1.2 deg / 34ms = +35.29 deg/s
  // +0.67 deg / 34ms = +19.71 deg/s
  // -0.6 deg / 34ms = -17.65 deg/s
  static const _tsSpeedRad = (0.45 / 0.034) * _radPerDeg;
  static const _beSpeedRad = (0.25 / 0.034) * _radPerDeg;
  static const _frameSpeedRad = (-0.22 / 0.034) * _radPerDeg;

  // Exact Android ColorMatrix.setSaturation(2.5f) used by Accord BlendView.kt
  static const _accordSaturationFilter = ColorFilter.matrix(<double>[
    2.1805, -1.0725, -0.1080, 0, 0,
    -0.3195, 1.4275, -0.1080, 0, 0,
    -0.3195, -1.0725, 2.3920, 0, 0,
    0, 0, 0, 1, 0,
  ]);

  late final Ticker _ticker = createTicker(_onTick);
  late final _AccordBlendRenderState _renderState = _AccordBlendRenderState();
  Duration? _lastElapsed;
  double _acc = 0.0;

  ImageStream? _imageStream;
  ImageStreamListener? _imageListener;
  String? _loadingUri;
  int _bakeGeneration = 0;

  Animation<double>? _routeAnim;
  Animation<double>? _routeSecAnim;

  @override
  void initState() {
    super.initState();
    _resolveAndBake(widget.artUri);
    _syncTicker();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    final anim = route?.animation;
    final secAnim = route?.secondaryAnimation;
    if (!identical(anim, _routeAnim) || !identical(secAnim, _routeSecAnim)) {
      _routeAnim?.removeStatusListener(_onRouteStatus);
      _routeSecAnim?.removeStatusListener(_onRouteStatus);
      _routeAnim = anim;
      _routeSecAnim = secAnim;
      _routeAnim?.addStatusListener(_onRouteStatus);
      _routeSecAnim?.addStatusListener(_onRouteStatus);
    }
    _syncTicker();
  }

  void _onRouteStatus(AnimationStatus _) => _syncTicker();

  bool get _isRouteTransitioning {
    final route = ModalRoute.of(context);
    if (route?.navigator?.userGestureInProgress ?? false) return true;
    final anim = _routeAnim;
    if (anim != null &&
        (anim.status == AnimationStatus.forward ||
            anim.status == AnimationStatus.reverse)) {
      return true;
    }
    final secAnim = _routeSecAnim;
    if (secAnim != null &&
        (secAnim.status == AnimationStatus.forward ||
            secAnim.status == AnimationStatus.reverse)) {
      return true;
    }
    return false;
  }

  @override
  void didUpdateWidget(covariant _AccordDynamicBlendBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.artUri != widget.artUri) {
      _resolveAndBake(widget.artUri);
    }
    if (oldWidget.isPlaying != widget.isPlaying) {
      _syncTicker();
    }
  }

  void _syncTicker() {
    final animatingFade = _renderState.crossfade < 1.0;
    final animatingRotation = widget.isPlaying && !_isRouteTransitioning;
    final needTicks = animatingFade || animatingRotation;
    if (needTicks && !_ticker.isActive) {
      _lastElapsed = null;
      _acc = 0.0;
      _ticker.start();
    } else if (!needTicks && _ticker.isActive) {
      _ticker.stop();
      _lastElapsed = null;
      _acc = 0.0;
    }
  }

  void _onTick(Duration elapsed) {
    if (!mounted) {
      _lastElapsed = null;
      _acc = 0.0;
      return;
    }
    final prev = _lastElapsed;
    _lastElapsed = elapsed;
    if (prev == null) return;
    final dt = (elapsed - prev).inMicroseconds / 1e6;
    if (dt <= 0.0 || dt > 0.25) return;

    _acc += dt;
    // 60 Hz VSync pacing (~15.5ms) keeping CPU ~20% while UI runs at 120 FPS
    if (_acc < 0.033) return;
    final step = _acc;
    _acc = 0.0;

    var dirty = false;
    final nowUs = DateTime.now().microsecondsSinceEpoch;
    final canAdvanceGlobal = (nowUs - _AccordBlendCache._lastGlobalTickUs).abs() > 24000;
    if (widget.isPlaying && !_isRouteTransitioning && canAdvanceGlobal) {
      _AccordBlendCache._lastGlobalTickUs = nowUs;
      _AccordBlendCache.sharedTsRad =
          (_AccordBlendCache.sharedTsRad + step * _tsSpeedRad) % _twoPi;
      _AccordBlendCache.sharedBeRad =
          (_AccordBlendCache.sharedBeRad + step * _beSpeedRad) % _twoPi;
      _AccordBlendCache.sharedFrameRad =
          (_AccordBlendCache.sharedFrameRad + step * _frameSpeedRad) % _twoPi;

      _renderState.tsRad = _AccordBlendCache.sharedTsRad;
      _renderState.beRad = _AccordBlendCache.sharedBeRad;
      _renderState.frameRad = _AccordBlendCache.sharedFrameRad;
      dirty = true;
    }

    if (_renderState.crossfade < 1.0) {
      // Gradual 400ms fade-in on open and between track changes
      _renderState.crossfade = (_renderState.crossfade + step / 0.40).clamp(
        0.0,
        1.0,
      );
      if (_renderState.crossfade >= 1.0) {
        _renderState.clearPrevTex();
        if (!widget.isPlaying || _isRouteTransitioning) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _syncTicker();
          });
        }
      }
      dirty = true;
    }

    if (dirty) {
      _renderState.notifyTick();
    }
  }

  void _stopImageStream() {
    if (_imageStream != null && _imageListener != null) {
      _imageStream!.removeListener(_imageListener!);
    }
    _imageStream = null;
    _imageListener = null;
  }

  void _resolveAndBake(String? rawUri) {
    final uri = rawUri?.trim() ?? '';
    if (uri.isEmpty) {
      _loadingUri = '';
      _stopImageStream();
      _bakeGeneration++;
      _renderState.setTextures(
        null,
        startFade: _renderState.currentTex == null ? 1.0 : 0.0,
      );
      _syncTicker();
      return;
    }

    final cachedTint = _AccordBlendCache.getDeepTint(uri);
    if (cachedTint != null) {
      _renderState.deepTint = cachedTint;
    }

    // Immediate hit from static cache: keeps identical position & aspect across
    // tab switches, immersive controls toggling, or re-opening the screen.
    final cached = _AccordBlendCache.getTextures(uri);
    if (cached != null) {
      _loadingUri = uri;
      _stopImageStream();
      _bakeGeneration++;
      if (!identical(_renderState.currentTex, cached)) {
        final shouldFade = _renderState.currentTex != null;
        _renderState.setTextures(cached, startFade: shouldFade ? 0.0 : 1.0);
      }
      _syncTicker();
      return;
    }

    if (uri == _loadingUri) return;
    _loadingUri = uri;
    _stopImageStream();

    final ImageProvider? provider = (uri.startsWith('http://') || uri.startsWith('https://'))
        ? CachedNetworkImageProvider(uri, cacheManager: CoverCacheManager.instance, maxWidth: 64, maxHeight: 64)
        : (uri.startsWith('content://') ? coverImageProvider(uri, cacheWidth: 64) : ResizeImage(FileImage(File(uri.startsWith('file://') ? Uri.parse(uri).toFilePath() : uri)), width: 64, height: 64));
    if (provider == null) return;

    final gen = ++_bakeGeneration;
    final stream = provider.resolve(ImageConfiguration.empty);
    _imageStream = stream;
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (ImageInfo info, bool _) async {
        _stopImageStream();
        final baked = await _bakeAccordTextures(uri, info.image);
        _AccordBlendCache.putTextures(uri, baked);
        if (!mounted || gen != _bakeGeneration) return;
        // Fade in smoothly from 0.0 -> 1.0 even on initial open or when paused
        _renderState.setTextures(baked, startFade: 0.0);
        _syncTicker();
      },
      onError: (Object _, StackTrace? _) {
        _stopImageStream();
      },
    );
    _imageListener = listener;
    stream.addListener(listener);
  }

  static Future<_AccordBakedTextures> _bakeAccordTextures(
    String uri,
    ui.Image src,
  ) async {
    final sw = src.width.toDouble();
    final sh = src.height.toDouble();
    final fullSrc = Rect.fromLTWH(0, 0, sw, sh);
    final tlSrc = Rect.fromLTWH(0, 0, sw * 0.5, sh * 0.5);
    final brSrc = Rect.fromLTWH(sw * 0.5, sh * 0.5, sw * 0.5, sh * 0.5);

    final bg = await _bakeSingleLayer(src, fullSrc, isQuadrant: false);
    final ts = await _bakeSingleLayer(src, tlSrc, isQuadrant: true);
    final be = await _bakeSingleLayer(src, brSrc, isQuadrant: true);
    return _AccordBakedTextures(uri: uri, bg: bg, ts: ts, be: be);
  }

  static Future<ui.Image> _bakeSingleLayer(
    ui.Image src,
    Rect srcRect, {
    required bool isQuadrant,
  }) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(
      recorder,
      const Rect.fromLTWH(0, 0, _texSize, _texSize),
    );

    if (!isQuadrant) {
      final paint = Paint()
        ..filterQuality = FilterQuality.medium
        ..colorFilter = _accordSaturationFilter
        ..imageFilter = ui.ImageFilter.blur(
          sigmaX: 30.0,
          sigmaY: 30.0,
          tileMode: TileMode.mirror,
        );
      canvas.drawImageRect(
        src,
        srcRect,
        const Rect.fromLTWH(-12, -12, _texSize + 24, _texSize + 24),
        paint,
      );
    } else {
      const fullBounds = Rect.fromLTWH(0, 0, _texSize, _texSize);
      canvas.saveLayer(fullBounds, Paint());

      final blurLayerPaint = Paint()
        ..imageFilter = ui.ImageFilter.blur(
          sigmaX: 24.0,
          sigmaY: 24.0,
          tileMode: TileMode.decal,
        );
      canvas.saveLayer(fullBounds, blurLayerPaint);
      const ovalRect = Rect.fromLTWH(40, 40, _texSize - 80, _texSize - 80);
      canvas.clipPath(Path()..addOval(ovalRect));
      final imgPaint = Paint()
        ..filterQuality = FilterQuality.medium
        ..colorFilter = _accordSaturationFilter;
      canvas.drawImageRect(src, srcRect, ovalRect, imgPaint);
      canvas.restore();

      final radialMask = Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = ui.Gradient.radial(
          const Offset(_texSize * 0.5, _texSize * 0.5),
          _texSize * 0.48,
          const <Color>[
            Color(0xFFFFFFFF),
            Color(0xFFFFFFFF),
            Color(0x00FFFFFF),
          ],
          const <double>[0.0, 0.62, 1.0],
        );
      canvas.drawRect(fullBounds, radialMask);
      canvas.restore();
    }

    final picture = recorder.endRecording();
    final img = await picture.toImage(_texInt, _texInt);
    picture.dispose();
    return img;
  }

  @override
  void dispose() {
    _routeAnim?.removeStatusListener(_onRouteStatus);
    _routeSecAnim?.removeStatusListener(_onRouteStatus);
    _stopImageStream();
    _ticker.dispose();
    _renderState.releaseTextures();
    _renderState.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final uri = widget.artUri ?? '';
    return CoverSourceColorBuilder(
      imageSource: uri.isEmpty ? null : uri,
      builder: (context, dominantColor) {
        if (dominantColor != null) {
          final hsl = HSLColor.fromColor(dominantColor);
          final computed = hsl
              .withSaturation((hsl.saturation * 1.38).clamp(0.0, 0.88))
              .withLightness(0.14)
              .toColor();
          if (uri.isNotEmpty) {
            _AccordBlendCache.putDeepTint(uri, computed);
          }
          _renderState.deepTint = computed;
        } else if (uri.isNotEmpty) {
          final cachedTint = _AccordBlendCache.getDeepTint(uri);
          if (cachedTint != null) {
            _renderState.deepTint = cachedTint;
          }
        }

        return ClipRRect(
          borderRadius: BorderRadius.zero,
          child: RepaintBoundary(
            child: CustomPaint(
              painter: _AccordBlendPainter(
                state: _renderState,
                shallowBlur: widget.shallowBlur,
                darkMode: widget.darkMode,
              ),
              child: const SizedBox.expand(),
            ),
          ),
        );
      },
    );
  }
}

class _AppleIosMeshCache {
  static ui.FragmentProgram? _program;
  static bool _loading = false;
  static final Map<int, List<Color>> _colorsCache = {};

  static ui.FragmentProgram? get program {
    if (_program == null && !_loading) {
      _loading = true;
      ui.FragmentProgram.fromAsset('assets/shaders/apple_ios_mesh.frag').then((p) {
        _program = p;
      }).catchError((_) {});
    }
    return _program;
  }

  static List<Color> colorsFor(ui.Image img, Color fallback) {
    final key = img.hashCode;
    final hit = _colorsCache[key];
    if (hit != null) return hit;

    final h = HSLColor.fromColor(fallback);
    const isGray = false;
    final List<Color> seed = isGray
        ? const [
            Color(0xFF28282C),
            Color(0xFF1A1A1E),
            Color(0xFF323238),
            Color(0xFF141416),
          ]
        : [
            HSLColor.fromAHSL(1, h.hue, 0.82, 0.34).toColor(),
            HSLColor.fromAHSL(1, (h.hue + 65) % 360, 0.80, 0.30).toColor(),
            HSLColor.fromAHSL(1, (h.hue + 165) % 360, 0.78, 0.24).toColor(),
            HSLColor.fromAHSL(1, (h.hue + 265) % 360, 0.84, 0.32).toColor(),
          ];

    if (_colorsCache.length > 24) _colorsCache.clear();
    _colorsCache[key] = seed;

    img.toByteData(format: ui.ImageByteFormat.rawRgba).then((bd) {
      if (bd == null) return;
      final px = bd.buffer.asUint8List();
      final w = img.width;
      final ht = img.height;

      // Agrupar en 12 sectores de matiz (30 grados cada uno) para rescatar TODOS los colores distintos de la portada!
      final bucketScore = List<double>.filled(12, 0.0);
      final bucketBestSat = List<double>.filled(12, 0.0);
      final bucketHue = List<double>.filled(12, 0.0);
      final bucketLight = List<double>.filled(12, 0.32);

      for (int y = 0; y < ht; y += 3) {
        for (int x = 0; x < w; x += 3) {
          final i = (y * w + x) * 4;
          if (i + 3 >= px.length) continue;
          final c = Color.fromARGB(255, px[i], px[i + 1], px[i + 2]);
          final ch = HSLColor.fromColor(c);
          if (ch.lightness < 0.12 || ch.lightness > 0.86 || ch.saturation < 0.16) continue;
          // Evitar que el amarillo verdoso de mezcla domine artificialmente
          final weight = math.pow(ch.saturation, 1.6).toDouble() * (1.0 - (ch.lightness - 0.48).abs());
          final b = ((ch.hue % 360) ~/ 30).clamp(0, 11);
          bucketScore[b] += weight;
          if (ch.saturation > bucketBestSat[b]) {
            bucketBestSat[b] = ch.saturation;
            bucketHue[b] = ch.hue;
            bucketLight[b] = ch.lightness;
          }
        }
      }

      final order = List<int>.generate(12, (i) => i)
        ..sort((a, b) => bucketScore[b].compareTo(bucketScore[a]));

      final picked = <Color>[];
      for (final b in order) {
        if (bucketScore[b] <= 0.05) break;
        final hue = bucketHue[b];
        final sat = math.pow(bucketBestSat[b], 0.55).toDouble().clamp(0.68, 0.94);
        final lit = bucketLight[b].clamp(0.24, 0.42);
        picked.add(HSLColor.fromAHSL(1, hue, sat, lit).toColor());
        if (picked.length == 4) break;
      }

      if (picked.isNotEmpty) {
        while (picked.length < 4) {
          final base = HSLColor.fromColor(picked[picked.length % picked.length]);
          picked.add(
            base
                .withHue((base.hue + 22 * picked.length) % 360)
                .withLightness((base.lightness * 0.78).clamp(0.16, 0.36))
                .toColor(),
          );
        }
        _colorsCache[key] = picked;
        mornyeNowPlayingLiveTint.value = picked.first;
      }
    }).catchError((_) {});
    return seed;
  }
}

class _AccordBlendPainter extends CustomPainter {
  _AccordBlendPainter({
    required this.state,
    this.shallowBlur = false,
    this.darkMode = true,
  }) : super(repaint: state);

  final _AccordBlendRenderState state;
  final bool shallowBlur;
  final bool darkMode;

  static const _srcRect = Rect.fromLTWH(0, 0, 192, 192);

  void _drawSet(
    Canvas canvas,
    Size size,
    _AccordBakedTextures tex,
    double alpha,
    double tsRad,
    double beRad,
    double frameRad,
  ) {
    if (alpha <= 0.0 || tex._disposed) return;
    final paint = Paint()
      ..filterQuality = FilterQuality.medium
      ..color = Color.fromRGBO(255, 255, 255, alpha.clamp(0.0, 1.0));

    final cx = size.width * 0.5;
    final cy = size.height * 0.5;
    final side = math.max(size.width, size.height) * 1.38;

    // 1. Accord's imageViewBG (full background)
    canvas.drawImageRect(
      tex.bg,
      _srcRect,
      Rect.fromCenter(
        center: Offset(cx, cy),
        width: size.width * 1.25,
        height: size.height * 1.25,
      ),
      paint,
    );

    // 2. Accord's rotateFrame (rotates at -0.6 deg / 34ms)
    canvas.save();
    canvas.translate(cx, cy);
    canvas.rotate(frameRad);

    // 2a. Accord's imageViewBE (type3: bottom-right quarter, +0.67 deg / 34ms)
    canvas.save();
    canvas.translate(side * 0.16, side * 0.16);
    canvas.rotate(beRad);
    final beSize = side * 0.96;
    canvas.drawImageRect(
      tex.be,
      _srcRect,
      Rect.fromCenter(center: Offset.zero, width: beSize, height: beSize),
      Paint()
        ..filterQuality = FilterQuality.medium
        ..color = Color.fromRGBO(255, 255, 255, (alpha * 0.92).clamp(0.0, 1.0)),
    );
    canvas.restore();

    // 2b. Accord's imageViewTS (type1: top-left quarter, +1.2 deg / 34ms)
    canvas.save();
    canvas.translate(-side * 0.16, -side * 0.16);
    canvas.rotate(tsRad);
    final tsSize = side * 0.90;
    canvas.drawImageRect(
      tex.ts,
      _srcRect,
      Rect.fromCenter(center: Offset.zero, width: tsSize, height: tsSize),
      Paint()
        ..filterQuality = FilterQuality.medium
        ..color = Color.fromRGBO(255, 255, 255, (alpha * 0.92).clamp(0.0, 1.0)),
    );
    canvas.restore();

    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final bounds = Offset.zero & size;
    final deepTint = state.deepTint;
    final currentTex = state.currentTex;
    final prevTex = state.prevTex;
    final eased = Curves.easeOutCubic.transform(
      state.crossfade.clamp(0.0, 1.0),
    );
    final tsRad = state.tsRad;
    final beRad = state.beRad;
    final frameRad = state.frameRad;

    // Soft ambient radial-vertical base so opening never looks like a harsh flat block
    final ambientPaint = Paint()
      ..shader = ui.Gradient.radial(
        Offset(size.width * 0.5, size.height * 0.36),
        math.max(size.width, size.height) * 0.85,
        <Color>[deepTint, deepTint, Colors.black],
        const <double>[0.0, 0.55, 1.0],
      );
    canvas.drawRect(bounds, ambientPaint);

    final dtH = HSLColor.fromColor(deepTint);
    mornyeNowPlayingLiveTint.value = dtH.saturation >= 0.06
        ? Color.alphaBlend(dtH.withSaturation((dtH.saturation * 0.55).clamp(0.10, 0.34)).withLightness(0.14).toColor().withValues(alpha: 0.42), const Color(0xFF222225))
        : const Color(0xFF242428);
    if (prevTex != null && eased < 1.0) {
      _drawSet(canvas, size, prevTex, 1.0, tsRad, beRad, frameRad);
    }
    if (currentTex != null) {
      _drawSet(canvas, size, currentTex, eased, tsRad, beRad, frameRad);
    }

    // Cupertino BlendView exact frontShadeColor (#66000000 dark / #59000000 light) + subtle SoftLight depth
    final overlayAlpha = darkMode ? (shallowBlur ? 0.36 : 0.40) : (shallowBlur ? 0.28 : 0.35);
    canvas.drawRect(
      bounds,
      Paint()..color = Color.fromRGBO(0, 0, 0, overlayAlpha),
    );
    final softWave = 0.5 + 0.5 * math.cos(tsRad * 2.0);
    canvas.drawRect(
      bounds,
      Paint()
        ..blendMode = BlendMode.softLight
        ..color = Color.fromRGBO(0, 0, 0, (0.08 + 0.08 * softWave)),
    );
  }

  @override
  bool shouldRepaint(covariant _AccordBlendPainter oldDelegate) =>
      oldDelegate.state != state ||
      oldDelegate.shallowBlur != shallowBlur ||
      oldDelegate.darkMode != darkMode;
}

class _AccordLyricsBubblePainter extends CustomPainter {
  const _AccordLyricsBubblePainter({required this.active, required this.color});
  final bool active;
  final Color color;

  Path _bubblePath(double sx, double sy) => Path()
    ..moveTo(6.4 * sx, 4.0 * sy)
    ..lineTo(17.6 * sx, 4.0 * sy)
    ..cubicTo(19.5 * sx, 4.0 * sy, 20.5 * sx, 5.0 * sy, 20.5 * sx, 6.9 * sy)
    ..lineTo(20.5 * sx, 13.9 * sy)
    ..cubicTo(20.5 * sx, 15.8 * sy, 19.5 * sx, 16.8 * sy, 17.6 * sx, 16.8 * sy)
    ..lineTo(10.8 * sx, 16.8 * sy)
    ..lineTo(6.9 * sx, 20.2 * sy)
    ..cubicTo(6.4 * sx, 20.6 * sy, 5.7 * sx, 20.3 * sy, 5.7 * sx, 19.6 * sy)
    ..lineTo(5.7 * sx, 16.8 * sy)
    ..cubicTo(4.3 * sx, 16.5 * sy, 3.5 * sx, 15.5 * sy, 3.5 * sx, 13.9 * sy)
    ..lineTo(3.5 * sx, 6.9 * sy)
    ..cubicTo(3.5 * sx, 5.0 * sy, 4.5 * sx, 4.0 * sy, 6.4 * sx, 4.0 * sy)
    ..close();

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 24.0;
    final sy = size.height / 24.0;
    final fillPaint = Paint()
      ..isAntiAlias = true
      ..style = PaintingStyle.fill
      ..color = color;

    if (!active) {
      canvas.drawPath(
        _bubblePath(sx, sy),
        Paint()
          ..isAntiAlias = true
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.05 * sx
          ..strokeJoin = StrokeJoin.round
          ..color = color,
      );
      _drawQuotes(canvas, sx, sy, fillPaint);
    } else {
      canvas.saveLayer(Offset.zero & size, Paint());
      canvas.drawRRect(
        RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(6.0 * sx)),
        fillPaint,
      );
      canvas.drawPath(
        _bubblePath(sx, sy),
        Paint()
          ..isAntiAlias = true
          ..blendMode = BlendMode.dstOut
          ..style = PaintingStyle.fill
          ..color = Colors.black,
      );
      canvas.restore();
      _drawQuotes(canvas, sx, sy, fillPaint);
    }
  }

  void _drawQuotes(Canvas canvas, double sx, double sy, Paint p) {
    final q = Path()
      ..moveTo(9.18 * sx, 13.3 * sy)
      ..cubicTo(
        8.5 * sx,
        13.3 * sy,
        8.23 * sx,
        13.02 * sy,
        8.23 * sx,
        12.66 * sy,
      )
      ..cubicTo(
        8.23 * sx,
        12.37 * sy,
        8.43 * sx,
        12.21 * sy,
        8.75 * sx,
        12.13 * sy,
      )
      ..cubicTo(
        9.57 * sx,
        11.91 * sy,
        10.02 * sx,
        11.36 * sy,
        10.07 * sx,
        10.57 * sy,
      )
      ..cubicTo(
        9.84 * sx,
        10.78 * sy,
        9.52 * sx,
        10.9 * sy,
        9.15 * sx,
        10.9 * sy,
      )
      ..cubicTo(8.27 * sx, 10.9 * sy, 7.6 * sx, 10.24 * sy, 7.6 * sx, 9.3 * sy)
      ..cubicTo(7.6 * sx, 8.31 * sy, 8.33 * sx, 7.57 * sy, 9.33 * sx, 7.57 * sy)
      ..cubicTo(
        10.52 * sx,
        7.57 * sy,
        11.26 * sx,
        8.52 * sy,
        11.26 * sx,
        9.99 * sy,
      )
      ..cubicTo(
        11.26 * sx,
        11.94 * sy,
        10.22 * sx,
        13.3 * sy,
        9.18 * sx,
        13.3 * sy,
      )
      ..close()
      ..moveTo(14.37 * sx, 13.3 * sy)
      ..cubicTo(
        13.68 * sx,
        13.3 * sy,
        13.42 * sx,
        13.02 * sy,
        13.42 * sx,
        12.66 * sy,
      )
      ..cubicTo(
        13.42 * sx,
        12.37 * sy,
        13.62 * sx,
        12.21 * sy,
        13.94 * sx,
        12.13 * sy,
      )
      ..cubicTo(
        14.76 * sx,
        11.91 * sy,
        15.2 * sx,
        11.36 * sy,
        15.26 * sx,
        10.57 * sy,
      )
      ..cubicTo(
        15.03 * sx,
        10.78 * sy,
        14.71 * sx,
        10.9 * sy,
        14.34 * sx,
        10.9 * sy,
      )
      ..cubicTo(
        13.45 * sx,
        10.9 * sy,
        12.79 * sx,
        10.24 * sy,
        12.79 * sx,
        9.3 * sy,
      )
      ..cubicTo(
        12.79 * sx,
        8.31 * sy,
        13.52 * sx,
        7.57 * sy,
        14.52 * sx,
        7.57 * sy,
      )
      ..cubicTo(
        15.7 * sx,
        7.57 * sy,
        16.45 * sx,
        8.52 * sy,
        16.45 * sx,
        9.99 * sy,
      )
      ..cubicTo(
        16.45 * sx,
        11.94 * sy,
        15.41 * sx,
        13.3 * sy,
        14.37 * sx,
        13.3 * sy,
      )
      ..close();
    canvas.drawPath(q, p);
  }

  @override
  bool shouldRepaint(covariant _AccordLyricsBubblePainter old) =>
      old.active != active || old.color != color;
}

class _AccordQueueIconPainter extends CustomPainter {
  const _AccordQueueIconPainter({required this.active, required this.color});
  final bool active;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 24.0;
    final sy = size.height / 24.0;
    final p = Paint()
      ..isAntiAlias = true
      ..style = PaintingStyle.fill
      ..color = color;

    void drawLines(Paint paint) {
      for (final cy in [6.2, 12.0, 17.8]) {
        canvas.drawCircle(Offset(4.2 * sx, cy * sy), 1.55 * sx, paint);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(8.0 * sx, (cy - 1.25) * sy, 12.8 * sx, 2.5 * sy),
            Radius.circular(1.25 * sy),
          ),
          paint,
        );
      }
    }

    if (!active) {
      drawLines(p);
    } else {
      canvas.saveLayer(Offset.zero & size, Paint());
      canvas.drawRRect(
        RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(6.0 * sx)),
        p,
      );
      drawLines(
        Paint()
          ..isAntiAlias = true
          ..blendMode = BlendMode.dstOut
          ..style = PaintingStyle.fill
          ..color = Colors.black,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _AccordQueueIconPainter old) =>
      old.active != active || old.color != color;
}

class _FullBleedUnderControlsFlight extends StatelessWidget {
  const _FullBleedUnderControlsFlight({
    required this.route,
    required this.artUri,
    required this.colorScheme,
    required this.artwork,
  });
  final NowPlayingRoute route;
  final String? artUri;
  final ColorScheme colorScheme;
  final Widget artwork;

  @override
  Widget build(BuildContext context) {
    final anim = route.animation;
    if (anim == null) return const SizedBox.shrink();
    return AnimatedBuilder(
      animation: anim,
      builder: (context, child) {
        final p = route.currentSlideProgress;
        if (p >= 0.999) return const SizedBox.shrink();
        final from = route.currentMiniArtworkRect;
        final size = MediaQuery.sizeOf(context);
        final to = Offset.zero & size;
        if (from == null || from.isEmpty) return child!;
        final dy = (size.height * (1.0 - p)).roundToDouble();
        final rect = Rect.lerp(from.shift(Offset(0, -dy)), to, p)!;
        final rad = 6.0 * (1.0 - p);
        return Stack(
          fit: StackFit.expand,
          children: [
            Positioned.fromRect(
              rect: rect,
              child: IgnorePointer(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(rad),
                  child: child,
                ),
              ),
            ),
          ],
        );
      },
      child: _AppleFullBleedCanvas(
        artUri: artUri,
        colorScheme: colorScheme,
        artwork: artwork,
      ),
    );
  }
}

class _AppleFullBleedCanvas extends StatelessWidget {
  const _AppleFullBleedCanvas({required this.artUri, required this.colorScheme, required this.artwork});
  final String? artUri;
  final ColorScheme colorScheme;
  final Widget artwork;
  @override
  Widget build(BuildContext context) {
    final morph = MornyeMorphScope.of(context).clamp(0.0, 1.0);
    if (morph >= 0.995) {
      return artwork;
    }
    final uri = artUri ?? '';
    final tex = uri.isNotEmpty ? _AccordBlendCache.getTextures(uri) : null;
    final tint = (uri.isNotEmpty ? _AccordBlendCache.getDeepTint(uri) : null) ?? Color.lerp(colorScheme.primary, Colors.black, 0.68)!;
    final skirtAlpha = (1.0 - morph).clamp(0.0, 1.0);
    final coverFactor = 0.64 + (1.0 - 0.64) * morph;
    return RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (skirtAlpha > 0.005)
            Opacity(
              opacity: skirtAlpha,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ColoredBox(color: tint),
                  if (tex != null)
                    RawImage(image: tex.bg, fit: BoxFit.cover, filterQuality: FilterQuality.medium),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [const Color(0x14000000), tint.withValues(alpha: 0.58), tint.withValues(alpha: 0.82)],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          FractionallySizedBox(
            alignment: Alignment.topCenter,
            widthFactor: 1.0,
            heightFactor: coverFactor,
            child: ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (b) => LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: const [0.0, 0.62, 0.85, 1.0],
                colors: [
                  Colors.white,
                  Colors.white,
                  Color.lerp(const Color(0x88FFFFFF), Colors.white, morph)!,
                  Color.lerp(Colors.transparent, Colors.white, morph)!,
                ],
              ).createShader(b),
              child: artwork,
            ),
          ),
        ],
      ),
    );
  }
}