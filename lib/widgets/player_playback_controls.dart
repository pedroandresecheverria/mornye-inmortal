import 'dart:math' as math;
import 'dart:ui' show FontFeature;
import 'package:audio_service/audio_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_3_expressive/material_3_expressive.dart' show M3ETheme;
import 'package:mornye/controllers/player_metadata_controller.dart';
import 'package:mornye/l10n/l10n.dart';
import 'package:mornye/providers/music_player_provider.dart';
import 'package:mornye/providers/settings_provider.dart';
import 'package:mornye/services/link/link_source_names.dart';
import 'package:mornye/theme/app_motion.dart';
import 'package:mornye/theme/app_tokens.dart';
import 'package:mornye/theme/material_expressive.dart';
import 'package:mornye/theme/mornye_theme.dart';
import 'package:mornye/utils/playback_seek_preview.dart';
import 'package:mornye/utils/string_utils.dart';
import 'package:mornye/widgets/app_icon.dart';
import 'package:mornye/widgets/app_icon_button.dart';
import 'package:mornye/widgets/app_loading_indicator.dart';
import 'package:mornye/widgets/audio_info_sheet.dart';
import 'package:mornye/widgets/automix_status_badge.dart';
import 'package:mornye/widgets/expressive_button_group.dart';
import 'package:mornye/widgets/expressive_icon_button.dart';
import 'package:mornye/widgets/expressive_playback_transport.dart';
import 'package:mornye/widgets/mornye_playback_button.dart';
import 'package:mornye/widgets/mornye_playback_time.dart';
import 'package:mornye/widgets/mornye_player_slider.dart';
import 'package:mornye/widgets/playback_seek_slider.dart';
import 'package:mornye/widgets/playback_tempo_sheet.dart';
import 'package:mornye/widgets/playback_time_builder.dart';

const _mornyeTimelinePadding = 28.0;

class PlayerPlaybackControls extends ConsumerWidget {
  final String mediaId;
  final Duration duration;
  final PlaybackSeekPreview seekPreview;
  final ColorScheme colorScheme;
  final PlayerMetadataController metadata;
  final bool compact;
  final double transportTopPadding;

  /// The timeline, its times and the transport span the full width with no
  /// side insets, lining up with the artwork above.
  final bool edgeAligned;

  /// Material puts shuffle and repeat beside the transport unless the layout
  /// shows them elsewhere, as the phone player's [PlayerPlaybackModeToolbar].
  final bool showPlaybackModes;

  const PlayerPlaybackControls({
    super.key,
    required this.mediaId,
    required this.duration,
    required this.seekPreview,
    required this.colorScheme,
    required this.metadata,
    this.compact = false,
    this.transportTopPadding = 16,
    this.edgeAligned = false,
    this.showPlaybackModes = true,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(musicPlayerControllerProvider);
    final mornye = context.isMornye;
    final isPlaying = ref.watch(playbackPlayingProvider);
    final isLoading = ref.watch(playbackLoadingProvider);
    // Mornye's desktop player keeps a compact transport, with shuffle
    // and repeat at the timeline's ends; its phone player has them in the queue.
    final desktopMornye = mornye && edgeAligned;
    final showModes = showPlaybackModes && (!mornye || edgeAligned);
    final skipSize = desktopMornye ? 30.0 : 40.0;
    final playPauseSize = desktopMornye
        ? (isPlaying ? 34.0 : 32.0)
        : compact
        ? (isPlaying ? 44.0 : 40.0)
        : (isPlaying ? 60.0 : 54.0);
    final timeStyle = Theme.of(context).textTheme.bodySmall?.copyWith(
      color: mornye
          ? Colors.white.withValues(alpha: 0.50)
          : colorScheme.onSurfaceVariant,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    // Time runs left to right in every language: the timeline and the
    // transport keep their order in right-to-left layouts, as Material and
    // Apple's guidelines ask for media controls.
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Column(
        children: [
          // Position ticks repaint only the timeline.
          RepaintBoundary(
            child: ValueListenableBuilder<Duration?>(
              valueListenable: seekPreview,
              builder: (context, preview, _) => Consumer(
                builder: (context, ref, quality) {
                  final position = ref.watch(playbackPositionProvider);
                  final playback = ref.watch(playbackStateProvider).value;
                  return Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: edgeAligned
                          ? 0
                          : mornye
                          ? _mornyeTimelinePadding
                          : 16,
                    ),
                    child: Column(
                      children: [
                        SliderTheme(
                          data: SliderThemeData(
                            trackHeight: 4,
                            activeTrackColor: mornye
                                ? Colors.white.withValues(alpha: 0.74)
                                : colorScheme.primary,
                            // Material matches the volume slider's M3 inactive
                            // track below it.
                            inactiveTrackColor: mornye
                                ? Colors.white.withValues(alpha: 0.18)
                                : colorScheme.secondaryContainer,
                            thumbColor: mornye
                                ? Colors.white.withValues(alpha: 0.74)
                                : colorScheme.primary,
                            // A 7dp thumb was hard to grab; 10dp with a 24dp overlay
                            // gives the drag gesture a full-size target.
                            thumbShape: mornye
                                ? SliderComponentShape.noThumb
                                : const RoundSliderThumbShape(
                                    enabledThumbRadius: 10,
                                  ),
                            overlayShape: const RoundSliderOverlayShape(
                              overlayRadius: 24,
                            ),
                          ),
                          child: PlaybackSeekSlider(
                            key: ValueKey(mediaId),
                            position: position,
                            duration: duration,
                            onSeek: controller.seek,
                            preview: seekPreview,
                            playing: isPlaying && !isLoading,
                            edgeAligned: edgeAligned,
                          ),
                        ),
                        SizedBox(height: mornye ? 0 : 8),
                        Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: (edgeAligned || mornye) ? 0 : 12,
                          ),
                          child: PlaybackTimeBuilder(
                            key: ValueKey(mediaId),
                            position: position,
                            duration: duration,
                            playback: playback,
                            preview: preview,
                            builder: (context, elapsedSeconds) => Row(
                              children: [
                                if (mornye)
                                  MornyePlaybackTime(
                                    key: ValueKey('elapsed:$mediaId'),
                                    seconds: elapsedSeconds,
                                    style: timeStyle,
                                  )
                                else
                                  Text(
                                    formatClock(elapsedSeconds),
                                    style: timeStyle,
                                  ),
                                Expanded(child: Center(child: quality)),
                                if (mornye)
                                  MornyePlaybackTime(
                                    key: ValueKey('remaining:$mediaId'),
                                    // Subtract whole seconds so both labels roll together,
                                    // even when the track duration includes milliseconds.
                                    seconds:
                                        (duration.inSeconds - elapsedSeconds)
                                            .clamp(0, duration.inSeconds),
                                    remaining: true,
                                    style: timeStyle,
                                  )
                                else
                                  Text(
                                    formatClock(duration.inSeconds),
                                    style: timeStyle,
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: SizedBox(
                            height: 24,
                            child: Center(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: _QualityBadge(
                                  metadata: metadata,
                                  colorScheme: colorScheme,
                                ),
                              ),
                            ),
                          ),
                        ),
                        PlaybackTempoBadge(colorScheme: colorScheme),
                      ],
                    ),
                    const AutoMixStatusBadge(),
                  ],
                ),
              ),
            ),
          ),
          SizedBox(
            height: compact ? 8 : transportTopPadding + (mornye ? 0 : 8),
          ),
          if (!mornye && materialExpressiveEnabled(context))
            Padding(
              padding: EdgeInsets.symmetric(horizontal: edgeAligned ? 0 : 16),
              child: ExpressivePlaybackTransport(
                colorScheme: colorScheme,
                playing: isPlaying,
                loading: isLoading,
                compact: compact,
                // Shuffle and repeat line up with the timeline's ends. Without
                // them, the full-size transport spans the timeline alone.
                fill: edgeAligned || (!showPlaybackModes && !compact),
                playTooltip: isPlaying
                    ? context.l10n.actionPause
                    : context.l10n.tooltipPlay,
                previousTooltip: context.l10n.nowPlayingPreviousTrack,
                nextTooltip: context.l10n.nowPlayingNextTrack,
                onPlayPause: () => controller.togglePlayPause(isPlaying),
                onPrevious: controller.previous,
                onNext: controller.next,
                leading: showPlaybackModes
                    ? PlayerPlaybackModeButton(
                        mode: PlayerPlaybackMode.shuffle,
                        colorScheme: colorScheme,
                      )
                    : null,
                trailing: showPlaybackModes
                    ? PlayerPlaybackModeButton(
                        mode: PlayerPlaybackMode.repeat,
                        colorScheme: colorScheme,
                      )
                    : null,
              ),
            )
          else
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: mornye && !edgeAligned ? (compact ? 12 : 10) : 0,
              ),
              child: Row(
                // Edge to edge, the shuffle and repeat buttons line up with
                // the timeline's ends.
                mainAxisAlignment: edgeAligned
                    ? MainAxisAlignment.spaceBetween
                    : MainAxisAlignment.spaceEvenly,
                children: [
                  if (showModes)
                    PlayerPlaybackModeButton(
                      mode: PlayerPlaybackMode.shuffle,
                      colorScheme: colorScheme,
                    ),
                  if (mornye)
                    _AppleSkipReelButton(
                      forward: false,
                      color: colorScheme.onSurface,
                      tooltip: context.l10n.nowPlayingPreviousTrack,
                      onPressed: controller.previous,
                    )
                  else
                    ExpressiveIconButton(
                      iconSize: 44,
                      foregroundColor: colorScheme.onSurface,
                      tooltip: context.l10n.nowPlayingPreviousTrack,
                      icon: const Icon(Icons.skip_previous),
                      onPressed: controller.previous,
                    ),
                  if (mornye)
                    _ApplePlayPauseMorphButton(
                      isPlaying: isPlaying,
                      color: colorScheme.onSurface,
                      tooltip: isPlaying
                          ? context.l10n.actionPause
                          : context.l10n.tooltipPlay,
                      onPressed: isLoading
                          ? null
                          : () => controller.togglePlayPause(isPlaying),
                    )
                  else
                    ExpressiveIconButton(
                      size: 68,
                      iconSize: 44,
                      selected: isPlaying,
                      backgroundColor: colorScheme.primary,
                      foregroundColor: colorScheme.onPrimary,
                      tooltip: isPlaying
                          ? context.l10n.actionPause
                          : context.l10n.tooltipPlay,
                      icon: isLoading
                          ? AppLoadingIndicator(
                              color: colorScheme.onSurfaceVariant,
                            )
                          : Icon(isPlaying ? Icons.pause : Icons.play_arrow),
                      onPressed: isLoading
                          ? null
                          : () => controller.togglePlayPause(isPlaying),
                    ),
                  if (mornye)
                    _AppleSkipReelButton(
                      forward: true,
                      color: colorScheme.onSurface,
                      tooltip: context.l10n.nowPlayingNextTrack,
                      onPressed: controller.next,
                    )
                  else
                    ExpressiveIconButton(
                      iconSize: 44,
                      foregroundColor: colorScheme.onSurface,
                      tooltip: context.l10n.nowPlayingNextTrack,
                      icon: const Icon(Icons.skip_next),
                      onPressed: controller.next,
                    ),
                  if (showModes)
                    PlayerPlaybackModeButton(
                      mode: PlayerPlaybackMode.repeat,
                      colorScheme: colorScheme,
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

enum PlayerPlaybackMode { autoplay, repeat, shuffle }

/// The state and action of [mode], watched by the button that shows it.
({bool selected, IconData icon, String tooltip, VoidCallback onPressed})
_watchPlaybackMode(
  BuildContext context,
  WidgetRef ref,
  PlayerPlaybackMode mode,
) {
  final controller = ref.read(musicPlayerControllerProvider);
  late final bool selected;
  late final IconData icon;
  late final String tooltip;
  late final VoidCallback onPressed;
  switch (mode) {
    case PlayerPlaybackMode.autoplay:
      selected = ref.watch(
        settingsProvider.select((settings) => settings.autoplay),
      );
      icon = Icons.all_inclusive;
      tooltip = selected ? context.l10n.autoplayOn : context.l10n.autoplayOff;
      onPressed = () =>
          ref.read(settingsProvider.notifier).setAutoplay(!selected);
    case PlayerPlaybackMode.shuffle:
      selected = ref.watch(
        playbackStateProvider.select(
          (state) => state.value?.shuffleMode == AudioServiceShuffleMode.all,
        ),
      );
      icon = Icons.shuffle;
      tooltip = selected
          ? context.l10n.nowPlayingShuffleOn
          : context.l10n.nowPlayingPlayInOrder;
      onPressed = () => controller.setShuffle(!selected);
    case PlayerPlaybackMode.repeat:
      final repeatMode = ref.watch(
        playbackStateProvider.select(
          (state) => state.value?.repeatMode ?? AudioServiceRepeatMode.none,
        ),
      );
      selected = repeatMode != AudioServiceRepeatMode.none;
      icon = repeatMode == AudioServiceRepeatMode.one
          ? Icons.repeat_one
          : Icons.repeat;
      tooltip = switch (repeatMode) {
        AudioServiceRepeatMode.one => context.l10n.nowPlayingRepeatOne,
        AudioServiceRepeatMode.none => context.l10n.nowPlayingRepeatOff,
        _ => context.l10n.nowPlayingRepeatAll,
      };
      onPressed = () => controller.setRepeatMode(switch (repeatMode) {
        AudioServiceRepeatMode.none => AudioServiceRepeatMode.all,
        AudioServiceRepeatMode.all => AudioServiceRepeatMode.one,
        _ => AudioServiceRepeatMode.none,
      });
  }
  return (
    selected: selected,
    icon: icon,
    tooltip: tooltip,
    onPressed: onPressed,
  );
}

/// Queue and transport buttons share behavior while keeping independent watches.
class PlayerPlaybackModeButton extends ConsumerWidget {
  const PlayerPlaybackModeButton({
    super.key,
    required this.mode,
    required this.colorScheme,
    this.secondary = false,
  });

  final PlayerPlaybackMode mode;
  final ColorScheme colorScheme;
  final bool secondary;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (:selected, :icon, :tooltip, :onPressed) = _watchPlaybackMode(
      context,
      ref,
      mode,
    );
    if (context.isMornye) {
      // Plain over the player's backdrop; a fill marks the active mode, as
      // on the capsule.
      return Semantics(
        toggled: selected,
        child: AppIconButton(
          tooltip: tooltip,
          iconSize: 20,
          isSelected: selected,
          color: colorScheme.onSurface,
          style: selected
              ? IconButton.styleFrom(
                  backgroundColor: colorScheme.onSurface.withValues(
                    alpha: 0.18,
                  ),
                )
              : null,
          icon: AppIcon(icon),
          onPressed: onPressed,
        ),
      );
    }
    return ExpressiveIconButton(
      iconSize: 24,
      selected: selected,
      tooltip: tooltip,
      icon: Icon(icon),
      // Each fill takes its own content role: primary on primaryContainer
      // turns white on light gray with a neutral cover scheme.
      foregroundColor: selected
          ? (secondary
                ? colorScheme.onSecondaryContainer
                : colorScheme.onPrimaryContainer)
          : colorScheme.onSurfaceVariant,
      backgroundColor: selected
          ? (secondary
                ? colorScheme.secondaryContainer
                : colorScheme.primaryContainer)
          : null,
      onPressed: onPressed,
    );
  }
}

/// Shuffle and repeat as one connected button group in the Material phone
/// player's footer: round outer ends, small inner corners and a hairline
/// gap, like the Library toolbar. A selected segment fills its own shape
/// instead of morphing, and a pressed one widens while the other yields.
class PlayerPlaybackModeToolbar extends StatefulWidget {
  const PlayerPlaybackModeToolbar({super.key, required this.colorScheme});

  /// Width of each segment at rest; the footer's lone buttons match it.
  static const segmentWidth = 56.0;

  final ColorScheme colorScheme;

  @override
  State<PlayerPlaybackModeToolbar> createState() =>
      _PlayerPlaybackModeToolbarState();
}

class _PlayerPlaybackModeToolbarState extends State<PlayerPlaybackModeToolbar>
    with ExpressivePressSquish {
  static const _segmentWidth = PlayerPlaybackModeToolbar.segmentWidth;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final height = tokens.minTouchTarget;
    final outer = Radius.circular(height / 2);
    final inner = Radius.circular(tokens.radiusThumb);
    final expressive = materialExpressiveEnabled(context);
    Widget slot(int index, PlayerPlaybackMode mode, BorderRadiusGeometry ends) {
      final pressed = pressedIndex;
      final width = !expressive || pressed == null
          ? _segmentWidth
          : _segmentWidth *
                (pressed == index ? 1 + squishRatio : 1 - squishRatio);
      return pressSlot(
        index,
        TweenAnimationBuilder<double>(
          tween: Tween(end: width),
          duration: pressSpring.duration,
          curve: pressSpring,
          builder: (context, width, segment) =>
              SizedBox(width: width, height: height, child: segment),
          child: _PlaybackModeSegment(
            mode: mode,
            colorScheme: widget.colorScheme,
            borderRadius: ends,
          ),
        ),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        slot(
          0,
          PlayerPlaybackMode.shuffle,
          BorderRadiusDirectional.horizontal(start: outer, end: inner),
        ),
        SizedBox(width: M3ETheme.of(context).buttonGroupTheme.connectedGap),
        slot(
          1,
          PlayerPlaybackMode.repeat,
          BorderRadiusDirectional.horizontal(start: inner, end: outer),
        ),
      ],
    );
  }
}

class _PlaybackModeSegment extends ConsumerWidget {
  const _PlaybackModeSegment({
    required this.mode,
    required this.colorScheme,
    required this.borderRadius,
  });

  final PlayerPlaybackMode mode;
  final ColorScheme colorScheme;
  final BorderRadiusGeometry borderRadius;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (:selected, :icon, :tooltip, :onPressed) = _watchPlaybackMode(
      context,
      ref,
      mode,
    );
    final shape = RoundedRectangleBorder(borderRadius: borderRadius);
    final motion = AppMotion.effectsFast(
      context,
      AppMotionSpec(
        MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 150),
        Curves.easeOut,
      ),
    );
    return Semantics(
      button: true,
      selected: selected,
      label: tooltip,
      excludeSemantics: true,
      child: Tooltip(
        message: tooltip,
        excludeFromSemantics: true,
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: selected ? 1 : 0),
          duration: motion.duration,
          curve: motion.curve,
          builder: (context, fill, _) => Material(
            color: Color.lerp(
              colorScheme.surfaceContainerHigh,
              colorScheme.primaryContainer,
              fill,
            ),
            shape: shape,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              customBorder: shape,
              onTap: onPressed,
              child: Center(
                child: AppIcon(
                  icon,
                  size: 24,
                  color: Color.lerp(
                    colorScheme.onSurfaceVariant,
                    colorScheme.onPrimaryContainer,
                    fill,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

enum _MornyeAudioTier { none, dolbyAtmos, hiResLossless, lossless, lossy }

class _QualityBadge extends ConsumerWidget {
  final PlayerMetadataController metadata;
  final ColorScheme colorScheme;

  const _QualityBadge({required this.metadata, required this.colorScheme});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mediaItem = ref.watch(currentMediaItemProvider).value;
    if (context.isMornye &&
        mediaItem != null &&
        metadata.filePath == null &&
        !metadata.loading) {
      Future.microtask(metadata.ensureFileMetadata);
    }
    return ListenableBuilder(
      listenable: metadata,
      builder: (context, _) => _buildBadge(context, mediaItem),
    );
  }

  ({_MornyeAudioTier tier, String displayLabel}) _resolveMornyeTier(
    MediaItem? mediaItem,
    String? rawLabel,
  ) {
    final meta = metadata.metadata;
    final codecStr =
        ((meta?['audio_codec'] ?? meta?['codec']) ?? meta?['format'] ?? '')
            .toString()
            .toLowerCase();
    final metaPath = (meta?['filePath'] ?? meta?['path'] ?? '')
        .toString()
        .toLowerCase();
    final extrasStr = mediaItem?.extras?.toString().toLowerCase() ?? '';
    final pathStr =
        (metaPath.isNotEmpty
                ? metaPath
                : (mediaItem?.extras?['source']?.toString() ??
                      mediaItem?.id ??
                      ''))
            .toLowerCase();
    final labelStr = (rawLabel ?? '').toLowerCase();
    final snapshot = metadata.detailsSnapshot(mediaItem);
    final allMeta = (metadata.metadata ?? snapshot).values
        .map((v) => v?.toString() ?? '')
        .join(' ')
        .toLowerCase();
    final combined = '$codecStr $labelStr $extrasStr $pathStr $allMeta';

    final rawCh =
        meta?['channels'] ??
        snapshot['channels'] ??
        meta?['channel_count'] ??
        mediaItem?.extras?['channels'];
    final ch = rawCh is num
        ? rawCh.toInt()
        : int.tryParse(rawCh?.toString() ?? '') ?? 0;
    final isAtmos =
        ch > 2 ||
        combined.contains('e-ac-3') ||
        combined.contains('ec-3') ||
        combined.contains('joc') ||
        combined.contains('atmos') ||
        combined.contains('eac3') ||
        combined.contains('ec-3') ||
        combined.contains('ac-4') ||
        combined.contains('ac4');
    if (isAtmos) {
      return (tier: _MornyeAudioTier.dolbyAtmos, displayLabel: 'Dolby Atmos');
    }

    final isLossy =
        combined.contains('aac') ||
        combined.contains('mp3') ||
        combined.contains('ogg') ||
        combined.contains('vorbis') ||
        combined.contains('opus') ||
        pathStr.endsWith('.mp3') ||
        pathStr.endsWith('.ogg') ||
        pathStr.endsWith('.opus');

    final isExplicitLossless =
        combined.contains('flac') ||
        combined.contains('alac') ||
        combined.contains('wav') ||
        combined.contains('aiff') ||
        combined.contains('ape') ||
        combined.contains('wv') ||
        combined.contains('dsd') ||
        combined.contains('dsf') ||
        combined.contains('dff') ||
        combined.contains('lossless') ||
        pathStr.endsWith('.flac') ||
        pathStr.endsWith('.wav') ||
        pathStr.endsWith('.aiff') ||
        pathStr.endsWith('.dsf');

    if (isExplicitLossless && !isLossy) {
      final rawSr =
          meta?['sample_rate'] ??
          meta?['sampleRate'] ??
          snapshot['sample_rate'];
      final sr = rawSr is num
          ? rawSr.toInt()
          : int.tryParse(rawSr?.toString() ?? '') ?? 0;
      final isDsd =
          combined.contains('dsd') ||
          combined.contains('dsf') ||
          combined.contains('dff');
      final isHiRes =
          sr > 48000 ||
          isDsd ||
          labelStr.contains('hi-res') ||
          labelStr.contains('88.2') ||
          labelStr.contains('96') ||
          labelStr.contains('176.4') ||
          labelStr.contains('192') ||
          labelStr.contains('352.8') ||
          labelStr.contains('384');
      return (
        tier: isHiRes
            ? _MornyeAudioTier.hiResLossless
            : _MornyeAudioTier.lossless,
        displayLabel: isHiRes ? 'Hi-Res Lossless' : 'Lossless',
      );
    }

    if (isLossy || (rawLabel != null && rawLabel.trim().isNotEmpty)) {
      var clean = 'AAC';
      if (combined.contains('mp3')) {
        clean = 'MP3';
      } else if (combined.contains('opus')) {
        clean = 'OPUS';
      } else if (combined.contains('ogg') || combined.contains('vorbis')) {
        clean = 'OGG';
      } else if (combined.contains('aac') || pathStr.endsWith('.m4a')) {
        clean = 'AAC';
      } else if (rawLabel != null && rawLabel.trim().isNotEmpty) {
        clean = rawLabel.trim().split(' ').first.toUpperCase();
      }
      return (tier: _MornyeAudioTier.lossy, displayLabel: clean);
    }

    return (tier: _MornyeAudioTier.none, displayLabel: '');
  }

  Widget _buildBadge(BuildContext context, MediaItem? mediaItem) {
    final text = metadata.qualityLabel;
    final mornye = context.isMornye;

    if (!mornye) {
      if (text == null || text.isEmpty) return const SizedBox.shrink();
      final radius = BorderRadius.circular(5.0);
      final badge = Container(
        padding: const EdgeInsets.symmetric(horizontal: 8.5, vertical: 3.8),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
          borderRadius: radius,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppIcon(
              Icons.graphic_eq,
              size: 14,
              color: colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  fontSize: 12,
                  color: colorScheme.onSurfaceVariant,
                  letterSpacing: 0.2,
                ),
              ),
            ),
          ],
        ),
      );
      return _wrapAudioInfoTap(context, badge, radius);
    }

    final (:tier, :displayLabel) = _resolveMornyeTier(mediaItem, text);
    if (tier == _MornyeAudioTier.none) return const SizedBox.shrink();

    final fgColor = const Color(0x88FFFFFF);
    late final Widget mornyeBadge;

    switch (tier) {
      case _MornyeAudioTier.dolbyAtmos:
        mornyeBadge = Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              CustomPaint(
                size: const Size(14.6, 9.6),
                painter: _DolbyDoubleDPainter(color: fgColor),
              ),
              const SizedBox(width: 3.6),
              RichText(
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                text: TextSpan(
                  style: TextStyle(
                    fontFamily: 'SF Pro Display',
                    fontFamilyFallback: const ['SF Pro Display', 'SF Pro Text'],
                    fontSize: 13.5,
                    letterSpacing: 0.05,
                    height: 1.1,
                    foreground: Paint()
                      ..color = const Color(0x80FFFFFF)
                      ..blendMode = BlendMode.plus,
                  ),
                  children: const [
                    TextSpan(
                      text: 'Dolby ',
                      style: TextStyle(
                        fontFamily: 'SF Pro Display',
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    TextSpan(
                      text: 'Atmos',
                      style: TextStyle(
                        fontFamily: 'SF Pro Display',
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      case _MornyeAudioTier.hiResLossless:
      case _MornyeAudioTier.lossless:
        mornyeBadge = Container(
          padding: const EdgeInsets.symmetric(horizontal: 7.4, vertical: 3.9),
          decoration: const _PlusPillDecoration(),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              CustomPaint(
                size: const Size(15.4, 9.3),
                painter: AppleLosslessTripleWavePainter(color: fgColor),
              ),
              const SizedBox(width: 4.4),
              Flexible(
                child: Text(
                  displayLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  strutStyle: const StrutStyle(
                    fontSize: 11.9,
                    height: 1.0,
                    forceStrutHeight: true,
                  ),
                  textHeightBehavior: const TextHeightBehavior(
                    applyHeightToFirstAscent: false,
                    applyHeightToLastDescent: false,
                  ),
                  style: TextStyle(
                    fontSize: 11.9,
                    fontWeight: FontWeight.w500,
                    foreground: Paint()
                      ..blendMode = BlendMode.plus
                      ..color = fgColor,
                    letterSpacing: 0.05,
                    height: 1.0,
                  ),
                ),
              ),
            ],
          ),
        );
      case _MornyeAudioTier.lossy:
        mornyeBadge = const SizedBox(width: 56, height: 18);
      case _MornyeAudioTier.none:
        return const SizedBox.shrink();
    }

    return _wrapAudioInfoTap(context, mornyeBadge, BorderRadius.circular(6));
  }

  Widget _wrapAudioInfoTap(
    BuildContext context,
    Widget child,
    BorderRadius radius,
  ) {
    final label = context.l10n.audioInfoTitle;
    return Semantics(
      button: true,
      label: label,
      child: Tooltip(
        message: label,
        excludeFromSemantics: true,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: radius,
            onTap: () => showAudioInfoSheet(
              context,
              metadata: metadata,
              linkSources: ProviderScope.containerOf(
                context,
                listen: false,
              ).read(linkSourceNamesProvider),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _DolbyDoubleDPainter extends CustomPainter {
  const _DolbyDoubleDPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..isAntiAlias = true
      ..style = PaintingStyle.fill
      ..blendMode = BlendMode.plus
      ..color = color;

    final w = size.width;
    final h = size.height;
    final gap = w * 0.08;
    final halfW = (w - gap) * 0.5;
    final radius = Radius.circular(h * 0.5);

    final leftPath = Path()
      ..addRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTWH(0, 0, halfW, h),
          topRight: radius,
          bottomRight: radius,
        ),
      );
    canvas.drawPath(leftPath, paint);

    final rightPath = Path()
      ..addRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTWH(halfW + gap, 0, halfW, h),
          topLeft: radius,
          bottomLeft: radius,
        ),
      );
    canvas.drawPath(rightPath, paint);
  }

  @override
  bool shouldRepaint(covariant _DolbyDoubleDPainter oldDelegate) =>
      oldDelegate.color != color;
}

class AppleLosslessTripleWavePainter extends CustomPainter {
  const AppleLosslessTripleWavePainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 15.0;
    final sy = size.height / 9.0;
    final paint = Paint()
      ..isAntiAlias = true
      ..style = PaintingStyle.fill
      ..blendMode = color.computeLuminance() > 0.5
          ? BlendMode.plus
          : BlendMode.srcOver
      ..color = color;

    final p1 = Path()
      ..moveTo(8.184 * sx, 0.35 * sy)
      ..cubicTo(
        9.944 * sx,
        0.35 * sy,
        10.703 * sx,
        3.296 * sy,
        11.338 * sx,
        5.238 * sy,
      )
      ..cubicTo(
        11.673 * sx,
        3.842 * sy,
        11.497 * sx,
        3.542 * sy,
        11.857 * sx,
        3.542 * sy,
      )
      ..cubicTo(
        11.99 * sx,
        3.542 * sy,
        12.126 * sx,
        3.633 * sy,
        12.126 * sx,
        3.798 * sy,
      )
      ..cubicTo(
        12.126 * sx,
        3.809 * sy,
        12.123 * sx,
        3.839 * sy,
        12.117 * sx,
        3.883 * sy,
      )
      ..lineTo(12.091 * sx, 4.058 * sy)
      ..cubicTo(
        12.02 * sx,
        4.522 * sy,
        11.845 * sx,
        5.494 * sy,
        11.654 * sx,
        6.144 * sy,
      )
      ..cubicTo(
        13.198 * sx,
        10.191 * sy,
        14.345 * sx,
        4.861 * sy,
        14.474 * sx,
        3.772 * sy,
      )
      ..cubicTo(
        14.493 * sx,
        3.615 * sy,
        14.612 * sx,
        3.542 * sy,
        14.731 * sx,
        3.542 * sy,
      )
      ..cubicTo(
        14.891 * sx,
        3.542 * sy,
        15.022 * sx,
        3.662 * sy,
        14.997 * sx,
        3.843 * sy,
      )
      ..cubicTo(
        14.72 * sx,
        5.605 * sy,
        14.295 * sx,
        8.35 * sy,
        12.547 * sx,
        8.35 * sy,
      )
      ..cubicTo(
        11.582 * sx,
        8.35 * sy,
        11.04 * sx,
        7.595 * sy,
        10.611 * sx,
        6.73 * sy,
      )
      ..cubicTo(
        9.54 * sx,
        4.626 * sy,
        9.047 * sx,
        1.093 * sy,
        7.997 * sx,
        1.093 * sy,
      )
      ..cubicTo(
        7.66 * sx,
        1.093 * sy,
        7.411 * sx,
        1.444 * sy,
        7.394 * sx,
        1.444 * sy,
      )
      ..cubicTo(
        7.362 * sx,
        1.444 * sy,
        7.337 * sx,
        1.301 * sy,
        7.023 * sx,
        0.909 * sy,
      )
      ..cubicTo(
        7.322 * sx,
        0.567 * sy,
        7.734 * sx,
        0.35 * sy,
        8.184 * sx,
        0.35 * sy,
      )
      ..close();

    final p2 = Path()
      ..moveTo(2.458 * sx, 0.354 * sy)
      ..cubicTo(
        5.211 * sx,
        0.354 * sy,
        5.456 * sx,
        7.618 * sy,
        7.014 * sx,
        7.618 * sy,
      )
      ..cubicTo(
        7.197 * sx,
        7.618 * sy,
        7.394 * sx,
        7.507 * sy,
        7.61 * sx,
        7.256 * sy,
      )
      ..cubicTo(
        7.729 * sx,
        7.458 * sy,
        7.851 * sx,
        7.638 * sy,
        7.978 * sx,
        7.796 * sy,
      )
      ..cubicTo(
        7.667 * sx,
        8.151 * sy,
        7.28 * sx,
        8.35 * sy,
        6.795 * sx,
        8.35 * sy,
      )
      ..cubicTo(
        5.054 * sx,
        8.349 * sy,
        4.306 * sx,
        5.434 * sy,
        3.663 * sx,
        3.466 * sy,
      )
      ..cubicTo(
        3.511 * sx,
        4.097 * sy,
        3.432 * sx,
        4.669 * sy,
        3.402 * sx,
        4.925 * sy,
      )
      ..cubicTo(
        3.382 * sx,
        5.088 * sy,
        3.263 * sx,
        5.163 * sy,
        3.143 * sx,
        5.163 * sy,
      )
      ..cubicTo(
        3.009 * sx,
        5.163 * sy,
        2.874 * sx,
        5.071 * sy,
        2.874 * sx,
        4.908 * sy,
      )
      ..lineTo(2.877 * sx, 4.87 * sy)
      ..cubicTo(
        2.966 * sx,
        4.223 * sy,
        3.146 * sx,
        3.243 * sy,
        3.347 * sx,
        2.56 * sy,
      )
      ..cubicTo(
        3.079 * sx,
        1.858 * sy,
        2.745 * sx,
        1.091 * sy,
        2.252 * sx,
        1.091 * sy,
      )
      ..cubicTo(
        1.257 * sx,
        1.091 * sy,
        0.687 * sx,
        3.591 * sy,
        0.527 * sx,
        4.925 * sy,
      )
      ..cubicTo(
        0.508 * sx,
        5.088 * sy,
        0.388 * sx,
        5.163 * sy,
        0.268 * sx,
        5.163 * sy,
      )
      ..cubicTo(0.135 * sx, 5.163 * sy, 0.0, 5.071 * sy, 0.0, 4.908 * sy)
      ..cubicTo(0.0, 4.896 * sy, 0.001 * sx, 4.883 * sy, 0.002 * sx, 4.87 * sy)
      ..cubicTo(
        0.283 * sx,
        2.836 * sy,
        0.808 * sx,
        0.354 * sy,
        2.458 * sx,
        0.354 * sy,
      )
      ..close();

    final p3 = Path()
      ..moveTo(5.315 * sx, 0.35 * sy)
      ..cubicTo(
        5.809 * sx,
        0.35 * sy,
        6.339 * sx,
        0.608 * sy,
        6.797 * sx,
        1.211 * sy,
      )
      ..cubicTo(
        6.822 * sx,
        1.241 * sy,
        7.078 * sx,
        1.639 * sy,
        7.159 * sx,
        1.777 * sy,
      )
      ..cubicTo(
        8.277 * sx,
        3.802 * sy,
        8.818 * sx,
        7.627 * sy,
        9.881 * sx,
        7.627 * sy,
      )
      ..cubicTo(
        10.065 * sx,
        7.627 * sy,
        10.264 * sx,
        7.513 * sy,
        10.484 * sx,
        7.256 * sy,
      )
      ..cubicTo(
        10.604 * sx,
        7.458 * sy,
        10.726 * sx,
        7.638 * sy,
        10.852 * sx,
        7.796 * sy,
      )
      ..cubicTo(
        10.542 * sx,
        8.15 * sy,
        10.155 * sx,
        8.35 * sy,
        9.67 * sx,
        8.35 * sy,
      )
      ..cubicTo(
        6.933 * sx,
        8.349 * sy,
        6.636 * sx,
        1.09 * sy,
        5.128 * sx,
        1.09 * sy,
      )
      ..cubicTo(
        4.788 * sx,
        1.09 * sy,
        4.536 * sx,
        1.444 * sy,
        4.519 * sx,
        1.444 * sy,
      )
      ..cubicTo(
        4.487 * sx,
        1.444 * sy,
        4.462 * sx,
        1.301 * sy,
        4.148 * sx,
        0.909 * sy,
      )
      ..cubicTo(
        4.455 * sx,
        0.558 * sy,
        4.87 * sx,
        0.35 * sy,
        5.315 * sx,
        0.35 * sy,
      )
      ..close();

    canvas.drawPath(p1, paint);
    canvas.drawPath(p2, paint);
    canvas.drawPath(p3, paint);
  }

  @override
  bool shouldRepaint(covariant AppleLosslessTripleWavePainter oldDelegate) =>
      oldDelegate.color != color;
}

class _AppleTransportIconPainter extends CustomPainter {
  const _AppleTransportIconPainter({required this.kind, required this.color});
  // 0=prev, 1=next, 2=play, 3=pause
  final int kind;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 24.0;
    final sy = size.height / 24.0;
    final p = Paint()
      ..isAntiAlias = true
      ..style = PaintingStyle.fill
      ..color = color;

    if (kind == 3) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(5.65 * sx, 4.3 * sy, 5.25 * sx, 15.4 * sy),
          Radius.circular(1.45 * sx),
        ),
        p,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(13.10 * sx, 4.3 * sy, 5.25 * sx, 15.4 * sy),
          Radius.circular(1.45 * sx),
        ),
        p,
      );
    } else if (kind == 2) {
      final path = Path()
        ..moveTo(5.6 * sx, 6.2 * sy)
        ..cubicTo(
          5.6 * sx,
          5.05 * sy,
          6.85 * sx,
          4.35 * sy,
          7.88 * sx,
          4.95 * sy,
        )
        ..lineTo(19.75 * sx, 10.92 * sy)
        ..cubicTo(
          20.78 * sx,
          11.44 * sy,
          20.78 * sx,
          12.56 * sy,
          19.75 * sx,
          13.08 * sy,
        )
        ..lineTo(7.88 * sx, 19.05 * sy)
        ..cubicTo(
          6.85 * sx,
          19.65 * sy,
          5.6 * sx,
          18.95 * sy,
          5.6 * sx,
          17.8 * sy,
        )
        ..close();
      canvas.drawPath(path, p);
    } else if (kind == 1) {
      // Exact ic_apple_next.xml
      final path = Path()
        ..moveTo(2.2 * sx, 5.0 * sy)
        ..cubicTo(
          2.5 * sx,
          5.95 * sy,
          3.33 * sx,
          5.48 * sy,
          3.98 * sx,
          5.88 * sy,
        )
        ..lineTo(12.2 * sx, 11.18 * sy)
        ..lineTo(12.2 * sx, 5.0 * sy)
        ..cubicTo(
          12.2 * sx,
          5.95 * sy,
          13.03 * sx,
          5.48 * sy,
          13.68 * sx,
          5.88 * sy,
        )
        ..lineTo(21.6 * sx, 11.18 * sy)
        ..cubicTo(
          22.2 * sx,
          11.57 * sy,
          22.2 * sx,
          12.43 * sy,
          21.6 * sx,
          12.82 * sy,
        )
        ..lineTo(13.68 * sx, 18.12 * sy)
        ..cubicTo(
          13.03 * sx,
          18.52 * sy,
          12.2 * sx,
          18.05 * sy,
          12.2 * sx,
          17.3 * sy,
        )
        ..lineTo(12.2 * sx, 12.82 * sy)
        ..lineTo(3.98 * sx, 18.12 * sy)
        ..cubicTo(
          3.33 * sx,
          18.52 * sy,
          2.5 * sx,
          18.05 * sy,
          2.5 * sx,
          17.3 * sy,
        )
        ..close();
      canvas.drawPath(path, p);
    } else {
      // Exact ic_apple_previous.xml (mirrored)
      canvas.save();
      canvas.translate(size.width, 0);
      canvas.scale(-1, 1);
      final path = Path()
        ..moveTo(2.2 * sx, 5.0 * sy)
        ..cubicTo(
          2.5 * sx,
          5.95 * sy,
          3.33 * sx,
          5.48 * sy,
          3.98 * sx,
          5.88 * sy,
        )
        ..lineTo(12.2 * sx, 11.18 * sy)
        ..lineTo(12.2 * sx, 5.0 * sy)
        ..cubicTo(
          12.2 * sx,
          5.95 * sy,
          13.03 * sx,
          5.48 * sy,
          13.68 * sx,
          5.88 * sy,
        )
        ..lineTo(21.6 * sx, 11.18 * sy)
        ..cubicTo(
          22.2 * sx,
          11.57 * sy,
          22.2 * sx,
          12.43 * sy,
          21.6 * sx,
          12.82 * sy,
        )
        ..lineTo(13.68 * sx, 18.12 * sy)
        ..cubicTo(
          13.03 * sx,
          18.52 * sy,
          12.2 * sx,
          18.05 * sy,
          12.2 * sx,
          17.3 * sy,
        )
        ..lineTo(12.2 * sx, 12.82 * sy)
        ..lineTo(3.98 * sx, 18.12 * sy)
        ..cubicTo(
          3.33 * sx,
          18.52 * sy,
          2.5 * sx,
          18.05 * sy,
          2.5 * sx,
          17.3 * sy,
        )
        ..close();
      canvas.drawPath(path, p);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _AppleTransportIconPainter old) =>
      old.kind != kind || old.color != color;
}

class _ApplePlayPauseMorphButton extends StatefulWidget {
  const _ApplePlayPauseMorphButton({
    required this.isPlaying,
    required this.color,
    required this.tooltip,
    required this.onPressed,
  });

  final bool isPlaying;
  final Color color;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  State<_ApplePlayPauseMorphButton> createState() =>
      _ApplePlayPauseMorphButtonState();
}

class _ApplePlayPauseMorphButtonState extends State<_ApplePlayPauseMorphButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _bubbleCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 150),
    reverseDuration: const Duration(milliseconds: 420),
  );

  @override
  void dispose() {
    _bubbleCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: widget.tooltip,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) {
          if (widget.onPressed != null) _bubbleCtrl.forward();
        },
        onTapUp: (_) {
          _bubbleCtrl.forward().then((_) {
            if (mounted) _bubbleCtrl.reverse();
          });
          widget.onPressed?.call();
        },
        onTapCancel: () => _bubbleCtrl.reverse(),
        child: SizedBox.square(
          dimension: 76,
          child: Stack(
            alignment: Alignment.center,
            children: [
              AnimatedBuilder(
                animation: _bubbleCtrl,
                builder: (context, _) {
                  final t = Curves.easeOutCubic.transform(_bubbleCtrl.value);
                  if (t <= 0.005) return const SizedBox.shrink();
                  return Container(
                    width: 70 * (0.76 + 0.24 * t),
                    height: 70 * (0.76 + 0.24 * t),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withValues(alpha: 0.22 * t),
                    ),
                  );
                },
              ),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 310),
                switchInCurve: Curves.easeOutBack,
                switchOutCurve: Curves.easeInCubic,
                transitionBuilder: (child, anim) => FadeTransition(
                  opacity: anim,
                  child: ScaleTransition(scale: anim, child: child),
                ),
                child: SizedBox.square(
                  key: ValueKey(widget.isPlaying),
                  dimension: 62,
                  child: CustomPaint(
                    painter: _AppleTransportIconPainter(
                      kind: widget.isPlaying ? 3 : 2,
                      color: widget.color,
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

class _AppleSkipReelButton extends StatefulWidget {
  const _AppleSkipReelButton({
    required this.forward,
    required this.color,
    required this.tooltip,
    required this.onPressed,
  });

  final bool forward;
  final Color color;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  State<_AppleSkipReelButton> createState() => _AppleSkipReelButtonState();
}

class _AppleSkipReelButtonState extends State<_AppleSkipReelButton>
    with TickerProviderStateMixin {
  late final AnimationController _bubbleCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 150),
    reverseDuration: const Duration(milliseconds: 420),
  );
  late final AnimationController _reelCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 430),
  );

  @override
  void dispose() {
    _bubbleCtrl.dispose();
    _reelCtrl.dispose();
    super.dispose();
  }

  void _trigger() {
    _bubbleCtrl.forward().then((_) {
      if (mounted) _bubbleCtrl.reverse();
    });
    _reelCtrl.forward(from: 0.0);
    widget.onPressed?.call();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: widget.tooltip,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) {
          if (widget.onPressed != null) _bubbleCtrl.forward();
        },
        onTapUp: (_) => _trigger(),
        onTapCancel: () => _bubbleCtrl.reverse(),
        child: SizedBox.square(
          dimension: 68,
          child: AnimatedBuilder(
            animation: Listenable.merge([_bubbleCtrl, _reelCtrl]),
            builder: (context, _) {
              final b = Curves.easeOutCubic.transform(_bubbleCtrl.value);
              final r = Curves.easeOutQuart.transform(_reelCtrl.value);
              final pressScale = 1.0 - 0.10 * b;
              return Stack(
                alignment: Alignment.center,
                children: [
                  if (b > 0.005)
                    Container(
                      width: 62 * (0.74 + 0.26 * b),
                      height: 62 * (0.74 + 0.26 * b),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: 0.22 * b),
                      ),
                    ),
                  Transform.scale(
                    scale: pressScale,
                    child: SizedBox.square(
                      dimension: 46,
                      child: CustomPaint(
                        painter: _AppleSkipReelPainter(
                          forward: widget.forward,
                          progress: r,
                          color: widget.color,
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _AppleSkipReelPainter extends CustomPainter {
  const _AppleSkipReelPainter({
    required this.forward,
    required this.progress,
    required this.color,
  });

  final bool forward;
  final double progress;
  final Color color;

  void _drawSingleTriangle(
    Canvas canvas,
    double sx,
    double sy,
    double offsetX,
    double alpha,
  ) {
    if (alpha <= 0.01) return;
    final p = Paint()
      ..isAntiAlias = true
      ..style = PaintingStyle.fill
      ..color = color.withValues(alpha: (color.a * alpha).clamp(0.0, 1.0));
    final path = Path()
      ..moveTo((1.5 + offsetX) * sx, 6.4 * sy)
      ..cubicTo(
        (1.5 + offsetX) * sx,
        5.55 * sy,
        (2.45 + offsetX) * sx,
        5.05 * sy,
        (3.22 + offsetX) * sx,
        5.52 * sy,
      )
      ..lineTo((12.0 + offsetX) * sx, 11.22 * sy)
      ..cubicTo(
        (12.68 + offsetX) * sx,
        11.64 * sy,
        (12.68 + offsetX) * sx,
        12.36 * sy,
        (12.0 + offsetX) * sx,
        12.78 * sy,
      )
      ..lineTo((3.22 + offsetX) * sx, 18.48 * sy)
      ..cubicTo(
        (2.45 + offsetX) * sx,
        18.95 * sy,
        (1.5 + offsetX) * sx,
        18.45 * sy,
        (1.5 + offsetX) * sx,
        17.6 * sy,
      )
      ..close();
    canvas.drawPath(path, p);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 24.0;
    final sy = size.height / 24.0;
    canvas.save();
    if (!forward) {
      canvas.translate(size.width, 0);
      canvas.scale(-1, 1);
    }
    final shift = progress * 10.4;
    _drawSingleTriangle(canvas, sx, sy, -10.4 + shift, progress);
    _drawSingleTriangle(canvas, sx, sy, shift, 1.0);
    _drawSingleTriangle(canvas, sx, sy, 10.4 + shift, 1.0 - progress);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _AppleSkipReelPainter old) =>
      old.forward != forward || old.progress != progress || old.color != color;
}

class _PlusPillDecoration extends Decoration {
  const _PlusPillDecoration();
  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) =>
      const _PlusPillBoxPainter();
}

class _PlusPillBoxPainter extends BoxPainter {
  const _PlusPillBoxPainter();
  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final size = configuration.size ?? Size.zero;
    canvas.drawRRect(
      RRect.fromRectAndRadius(offset & size, const Radius.circular(5.2)),
      Paint()
        ..isAntiAlias = true
        ..blendMode = BlendMode.plus
        ..color = const Color(0x24FFFFFF),
    );
  }
}
