import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:iconsax_plus/iconsax_plus.dart';

import 'package:jms/jellyfin/jellyfin_open_api.enums.swagger.dart' as jelly;
import 'package:jms/l10n/generated/app_localizations.dart';
import 'package:jms/models/item_base_model.dart';
import 'package:jms/models/items/channel_model.dart';
import 'package:jms/models/items/episode_model.dart';
import 'package:jms/providers/low_resource_provider.dart';
import 'package:jms/providers/settings/client_settings_provider.dart';
import 'package:jms/screens/details_screens/components/overview_header.dart';
import 'package:jms/screens/shared/media/components/media_header.dart';
import 'package:jms/screens/shared/media/components/poster_image.dart';
import 'package:jms/screens/shared/media/components/poster_overlays.dart';
import 'package:jms/theme.dart';
import 'package:jms/theme/tv_palette.dart';
import 'package:jms/util/adaptive_layout/adaptive_layout.dart';
import 'package:jms/util/interface_motion.dart';
import 'package:jms/util/jms_image.dart';
import 'package:jms/util/focus_provider.dart';
import 'package:jms/util/item_base_model/item_base_model_extensions.dart';
import 'package:jms/util/item_base_model/play_item_helpers.dart';
import 'package:jms/util/localization_helper.dart';
import 'package:jms/widgets/shared/animated_visibility.dart';
import 'package:jms/widgets/shared/clickable_text.dart';
import 'package:jms/widgets/shared/horizontal_list.dart';
import 'package:jms/widgets/shared/item_actions.dart';
import 'package:jms/widgets/shared/modal_bottom_sheet.dart';


class TVLandscapePoster extends ConsumerWidget {
  static const Widget placeholder = _TVPosterPlaceholder();
  static const artworkRatio = 2.1;
  static double spacing(double width) => (width * 0.0135).clamp(8, 36).toDouble();
  static int columns(double width) => width > 850
      ? 4
      : width > 600
          ? 3
          : 2;

  static bool _compactCaption(BuildContext context, double width) =>
      width >= MediaQuery.textScalerOf(context).scale(245);

  static double cardHeight(BuildContext context, double width, {bool compact = false}) {
    final scaler = MediaQuery.textScalerOf(context);
    final secondLine = compact && _compactCaption(context, width) ? 0.0 : scaler.scale(15) * 1.3;
    return width / artworkRatio + scaler.scale(18) * 1.25 + secondLine + 14;
  }

  const TVLandscapePoster({
    required this.poster,
    this.width,
    this.showSyncStatus = false,
    this.showRemainingTime = false,
    this.imagePriority,
    this.onFocused,
    this.artworkBuilder,
    this.extraMetadata,
    super.key,
  });

  final ItemBaseModel poster;
  final double? width;
  final bool showSyncStatus;
  final bool showRemainingTime;
  final List<jelly.ImageType>? imagePriority;
  final Function(ItemBaseModel)? onFocused;
  final WidgetBuilder? artworkBuilder;
  final Widget? extraMetadata;

  Widget _subtitle(AppLocalizations l10n, TextStyle? style, {required bool compact}) {
    Text label(String value, {String? semantics}) => Text(
          value,
          semanticsLabel: semantics,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: style,
        );

    final episodeLabel = switch (poster) {
      EpisodeModel episode when episode.episode > 0 => episode.seasonEpisodeLabel(l10n),
      _ => null,
    };
    if (showRemainingTime) {
      final total = poster.overview.runTime;
      final position = poster.userData.playBackPosition;
      if (total != null && position > Duration.zero && position < total && !poster.watched) {
        final minutes = ((total - position).inMicroseconds / Duration.microsecondsPerMinute).ceil();
        final duration = l10n.minutesShort(minutes);
        final remaining = l10n.jmsSleepRemaining(duration);
        final description = episodeLabel ?? poster.type.label(l10n);
        if (compact) {
          return label(episodeLabel ?? remaining, semantics: '$description · $remaining');
        }
        // Reserve space for the time first so larger type only shortens the description.
        return Row(
          spacing: 8,
          children: [
            Expanded(child: label(description)),
            label('−$duration', semantics: remaining),
          ],
        );
      }
    }
    if (compact && episodeLabel != null) return label(episodeLabel, semantics: poster.label(l10n));
    return label(
      poster is EpisodeModel
          ? poster.label(l10n) ?? ''
          : poster.subText ?? poster.subTextShort(l10n) ?? poster.type.label(l10n),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final text = theme.textTheme;
    final metadataStyle = text.bodyMedium?.copyWith(
      fontSize: 15,
      height: 1.3,
      color: TvPalette.muted,
    );
    final compact = extraMetadata == null && _compactCaption(context, width ?? 0);
    final title = Text(
      poster.title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: text.titleMedium?.copyWith(
        fontSize: 18,
        height: 1.25,
        fontWeight: FontWeight.w700,
        color: Colors.white,
      ),
    );
    final subtitle = _subtitle(context.localized, metadataStyle, compact: compact);
    final reduceMotion = MediaQuery.disableAnimationsOf(context) || ref.watch(lowResourceModeProvider);
    return SizedBox(
      width: width,
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onFocusChange: (focused) {
          if (focused) onFocused?.call(poster);
        },
        child: Builder(
          builder: (context) {
            final focused = Focus.of(context).hasFocus;
            return Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: AnimatedScale(
                      scale: focused ? 1.035 : 1,
                      duration: reduceMotion
                          ? Duration.zero
                          : const Duration(milliseconds: 150),
                      curve: Curves.easeOutCubic,
                      child: Theme(
                        data: theme.copyWith(
                          colorScheme: theme.colorScheme.copyWith(primary: Colors.white),
                          progressIndicatorTheme: theme.progressIndicatorTheme.copyWith(
                            color: TvPalette.accent,
                          ),
                        ),
                        child: artworkBuilder?.call(context) ??
                            PosterImage(
                              poster: poster,
                              revealContext: context,
                              placeholder: TVLandscapePoster.placeholder,
                              playVideo: (_) => poster.play(context, ref),
                              imagePriority: imagePriority,
                              showSyncStatus: showSyncStatus,
                              tvLandscape: true,
                            ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (compact)
                    Row(
                      spacing: 8,
                      children: [
                        Expanded(flex: 3, child: title),
                        Flexible(flex: 2, child: Align(alignment: AlignmentDirectional.centerEnd, child: subtitle)),
                      ],
                    )
                  else ...[
                    title,
                    Row(
                      spacing: 8,
                      children: [
                        if (extraMetadata != null)
                          Flexible(
                            child: DefaultTextStyle.merge(
                              style: metadataStyle,
                              child: extraMetadata!,
                            ),
                          ),
                        Expanded(child: subtitle),
                      ],
                    ),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class TVPosterRow extends ConsumerStatefulWidget {
  final List<ItemBaseModel> posters;
  final String label;
  final double primaryRatio;
  final EdgeInsets contentPadding;
  final Function()? onLabelClick;
  final Function(ItemBaseModel focused)? onFocused;
  final bool autoFocus;

  const TVPosterRow({
    required this.posters,
    required this.label,
    this.contentPadding = const EdgeInsets.symmetric(horizontal: 16),
    this.primaryRatio = 0.67,
    this.onLabelClick,
    this.onFocused,
    this.autoFocus = false,
    super.key,
  });

  @override
  ConsumerState<TVPosterRow> createState() => _TVPosterRowState();
}

class _TVPosterRowState extends ConsumerState<TVPosterRow> {
  static const double _smallAspectRatio = 0.67;
  static const double _largeAspectRatio = 1.76;

  int _selectedIndex = 0;
  int _expandedIndex = 0;
  bool _expanded = true;
  bool _hasFocus = false;
  bool _repeating = false;

  @override
  void didUpdateWidget(covariant TVPosterRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_selectedIndex >= widget.posters.length && widget.posters.isNotEmpty) {
      setState(() {
        _selectedIndex = widget.posters.length - 1;
        _expandedIndex = _selectedIndex;
      });
    }
  }

  void _select(int index) {
    if (index == _selectedIndex && _hasFocus && (_expanded || _repeating)) return;
    setState(() {
      _selectedIndex = index;
      _hasFocus = true;
      _expanded = !_repeating;
      if (!_repeating) _expandedIndex = index;
    });
  }

  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    if (event.logicalKey != LogicalKeyboardKey.arrowLeft && event.logicalKey != LogicalKeyboardKey.arrowRight) {
      return KeyEventResult.ignored;
    }
    _repeating = event is KeyRepeatEvent;
    if (event is KeyUpEvent && !_expanded) {
      setState(() {
        _expanded = true;
        _expandedIndex = _selectedIndex;
      });
    }
    return KeyEventResult.ignored;
  }

  bool _isExpanded(int index) => _hasFocus && _expanded && index == _expandedIndex;

  double _basePosterHeight(BuildContext context) {
    final posterSize = ref.watch(clientSettingsProvider.select((value) => value.posterSize));
    final posterDefaults = AdaptiveLayout.poster(context);
    return ((posterDefaults.size * posterSize) / math.pow(_smallAspectRatio, 0.55)) * 0.7;
  }

  double _itemWidth(int index, double posterHeight) {
    if (_isExpanded(index)) {
      return posterHeight * _largeAspectRatio;
    }
    return posterHeight * _smallAspectRatio;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.posters.isEmpty) return const SizedBox.shrink();

    final expandedPoster = widget.posters[_expandedIndex];
    final posterHeight = _basePosterHeight(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Flexible(
          child: Focus(
            canRequestFocus: false,
            skipTraversal: true,
            onKeyEvent: _onKeyEvent,
            child: HorizontalList(
              autoFocus: widget.autoFocus,
              label: widget.label.isNotEmpty ? widget.label : null,
              onLabelClick: widget.onLabelClick,
              contentPadding: widget.contentPadding,
              height: posterHeight,
              items: widget.posters,
              itemWidthBuilder: (index) => _itemWidth(index, posterHeight),
              revealContext: context,
              trailingSpace: posterHeight * (_largeAspectRatio - _smallAspectRatio),
              onFocusChange: (hasFocus) {
                if (!hasFocus) _repeating = false;
                if (hasFocus != _hasFocus) setState(() => _hasFocus = hasFocus);
              },
              onFocused: _select,
              itemBuilder: (context, index) {
                final poster = widget.posters[index];
                final isFocused = _isExpanded(index);
                return _TVPosterItem(
                  poster: poster,
                  height: posterHeight,
                  width: _itemWidth(index, posterHeight),
                  focused: isFocused,
                  showLarge: (index - _selectedIndex).abs() <= 2,
                  onFocusChanged: (focused) {
                    if (focused) {
                      _select(index);
                      widget.onFocused?.call(poster);
                    }
                  },
                  onTap: () => poster.navigateTo(context, ref: ref),
                );
              },
            ),
          ),
        ),
        InterfaceMotion.resize(
          duration: ref.watch(lowResourceModeProvider) || _hasFocus ? Duration.zero : InterfaceMotion.of(context),
          curve: Curves.easeInOut,
          alignment: AlignmentDirectional.topStart,
          child: _hasFocus
              ? Padding(
                  padding: widget.contentPadding.copyWith(top: 8),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 125),
                    child: _TVBottomInfo(
                      key: ValueKey(expandedPoster.id),
                      poster: expandedPoster,
                    ),
                  ),
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}

class _TVPosterItem extends ConsumerWidget {
  final ItemBaseModel poster;
  final double width;
  final double height;
  final bool focused;
  final bool showLarge;
  final Function(bool focused)? onFocusChanged;
  final VoidCallback onTap;

  const _TVPosterItem({
    required this.poster,
    required this.width,
    required this.height,
    required this.focused,
    required this.showLarge,
    this.onFocusChanged,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final duration = ref.watch(lowResourceModeProvider) ? Duration.zero : InterfaceMotion.of(context);
    final overlayColor = Theme.of(context).colorScheme.surfaceContainer.harmonizeWith(Colors.black);

    final radius = JmsTheme.defaultShape.borderRadius;

    return FocusButton(
      onTap: onTap,
      onLongPress: () => _showBottomSheet(context, ref),
      onSecondaryTapDown: (details) => _showContextMenu(context, ref, details.globalPosition),
      onFocusChanged: onFocusChanged,
      child: AnimatedContainer(
        duration: duration,
        curve: Curves.easeInOut,
        width: width,
        height: height,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: radius,
            color: Theme.of(context).colorScheme.surfaceContainer,
          ),
          foregroundDecoration: BoxDecoration(
            borderRadius: radius,
            border: Border.all(width: 1, color: Colors.white.withAlpha(45)),
          ),
          clipBehavior: Clip.hardEdge,
          child: Stack(
            children: [
              if (showLarge)
                JmsImage(
                  key: ValueKey(poster.tvPosterLarge?.key ?? "${poster.id}_large"),
                  image: poster.tvPosterLarge,
                  placeHolder: TVLandscapePoster.placeholder,
                ),
              AnimatedOpacity(
                duration: duration,
                opacity: focused ? 0 : 1,
                child: JmsImage(
                  key: ValueKey(poster.tvPosterSmall?.key ?? "${poster.id}_small"),
                  image: poster.tvPosterSmall,
                  placeHolder: TVLandscapePoster.placeholder,
                ),
              ),
              if (showLarge)
                AnimatedVisibility(
                  duration: duration,
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.bottomLeft,
                        end: Alignment.topRight,
                        colors: [
                          overlayColor.withAlpha(200),
                          overlayColor.withAlpha(25),
                          overlayColor.withAlpha(0),
                        ],
                      ),
                    ),
                    alignment: Alignment.bottomLeft,
                    child: Padding(
                      padding: const EdgeInsets.all(12.0),
                      child: FractionallySizedBox(
                        widthFactor: 0.6,
                        child: FittedBox(
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            child: MediaHeader(
                              name: poster.name,
                              alignment: Alignment.bottomLeft,
                              logo: poster.tvPosterLogo,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  visible: focused,
                ),
              if (focused) ...[
                BottomOverlaysContainer(
                  showFavourite: false,
                  showProgress: true,
                  progress: poster.progress,
                  progressHeight: 8.5,
                  itemType: poster.type,
                  progressPadding: const EdgeInsets.all(6),
                ),
              ] else ...[
                Padding(
                  padding: const EdgeInsets.all(2.0),
                  child: UnplayedWatchedOverlay(poster: poster),
                ),
              ],
              VideoDurationOverlay(
                poster: poster,
                padding: const EdgeInsets.all(6.0),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showBottomSheet(BuildContext context, WidgetRef ref) {
    showBottomSheetPill(
      context: context,
      item: poster,
      content: (scrollContext, scrollController) => ListView(
        shrinkWrap: true,
        controller: scrollController,
        children: poster
            .generateActions(
              context,
              ref,
            )
            .listTileItems(scrollContext, useIcons: true),
      ),
    );
  }

  Future<void> _showContextMenu(BuildContext context, WidgetRef ref, Offset globalPos) async {
    final position = RelativeRect.fromLTRB(globalPos.dx, globalPos.dy, globalPos.dx, globalPos.dy);
    await showMenu(
      context: context,
      position: position,
      items: poster
          .generateActions(
            context,
            ref,
          )
          .popupMenuItems(useIcons: true),
    );
  }
}

class _TVBottomInfo extends StatelessWidget {
  final ItemBaseModel poster;
  const _TVBottomInfo({
    required this.poster,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final opacity = 0.65;

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 1500),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 6,
        children: switch (poster) {
          ChannelModel model => [
              ClickableText(
                onTap: AdaptiveLayout.inputDeviceOf(context) == InputDevice.pointer
                    ? () => poster.parentBaseModel.navigateTo(context)
                    : null,
                text: model.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  if (model.subText?.isNotEmpty ?? false)
                    Flexible(
                      child: ClickableText(
                        opacity: opacity,
                        text: model.subText ?? "",
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                      ),
                    )
                  else
                    Flexible(
                      child: ClickableText(
                        opacity: opacity,
                        text: model.subTextShort(context.localized) ?? "",
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                      ),
                    ),
                ],
              ),
              ClickableText(
                opacity: opacity,
                text: model.subText?.isNotEmpty ?? false ? model.subTextShort(context.localized) ?? "" : "",
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
              ),
            ],
          EpisodeModel episode => [
              Row(
                spacing: 12,
                children: [
                  Text(
                    episode.episodeLabel(context.localized),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  CircleAvatar(
                    radius: 3,
                    backgroundColor: Theme.of(context).colorScheme.onSurface,
                  ),
                  MetadataLabels(
                    favourite: poster.userData.isFavourite ? true : null,
                    officialRating: episode.overview.parentalRating,
                    productionYear: episode.overview.productionYear?.toString(),
                    communityRating: episode.overview.communityRating,
                    runTime: episode.overview.runTime,
                    playLabel: poster.watchedState(context.localized),
                  ),
                ],
              ),
              Text(
                episode.overview.summary,
                style: Theme.of(context).textTheme.bodyLarge,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          _ => [
              Row(
                spacing: 12,
                children: [
                  Text(
                    poster.detailedName(context.localized) ?? "",
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  MetadataLabels(
                    favourite: poster.userData.isFavourite ? true : null,
                    officialRating: poster.overview.parentalRating,
                    productionYear: poster.overview.productionYear?.toString(),
                    communityRating: poster.overview.communityRating,
                    runTime: poster.overview.runTime,
                    playLabel: poster.watchedState(context.localized),
                  ),
                ],
              ),
              Text(
                poster.overview.summary,
                style: Theme.of(context).textTheme.bodyLarge,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
              ),
            ],
        },
      ),
    );
  }
}

class _TVPosterPlaceholder extends StatelessWidget {
  const _TVPosterPlaceholder();

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Center(
        child: Icon(
          IconsaxPlusLinear.image,
          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.5),
          size: 36,
        ),
      ),
    );
  }
}
