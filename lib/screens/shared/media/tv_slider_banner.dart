import 'package:material_ui/material_ui.dart';
import 'package:jms/util/interface_motion.dart';
import 'package:flutter/services.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'package:jms/models/item_base_model.dart';
import 'package:jms/models/items/episode_model.dart';
import 'package:jms/models/items/movie_model.dart';
import 'package:jms/models/items/series_model.dart';
import 'package:jms/models/items/watched_state.dart';
import 'package:jms/providers/low_resource_provider.dart';
import 'package:jms/providers/rewatch_provider.dart';
import 'package:jms/providers/user_provider.dart';
import 'package:jms/screens/details_screens/components/overview_header.dart';
import 'package:jms/screens/shared/media/components/media_header.dart';
import 'package:jms/screens/shared/media/components/media_play_button.dart';
import 'package:jms/screens/shared/media/components/small_detail_widgets.dart';
import 'package:jms/theme.dart';
import 'package:jms/theme/tv_palette.dart';
import 'package:jms/util/adaptive_layout/adaptive_layout.dart';
import 'package:jms/util/jms_image.dart';
import 'package:jms/util/focus_provider.dart';
import 'package:jms/util/image_sizing.dart';
import 'package:jms/util/item_base_model/item_base_model_extensions.dart';
import 'package:jms/util/item_base_model/play_item_helpers.dart';
import 'package:jms/util/localization_helper.dart';
import 'package:jms/widgets/navigation_scaffold/components/top_navigation_bar.dart';
import 'package:jms/widgets/shared/ensure_visible.dart';
import 'package:jms/widgets/shared/item_actions.dart';
import 'package:jms/widgets/shared/modal_bottom_sheet.dart';
import 'package:jms/widgets/shared/rewatch_controls.dart';


enum _SlideDirection { left, right }

class TVSliderBanner extends ConsumerStatefulWidget {
  final List<ItemBaseModel> items;
  final Function(ItemBaseModel selected) onSelect;
  final double maxHeight;
  final bool cinematic;

  static const canvasColor = TvPalette.canvas;
  static double contentInset(double width) => (width * 0.051).clamp(16, 112).toDouble();

  const TVSliderBanner({
    required this.items,
    required this.onSelect,
    required this.maxHeight,
    this.cinematic = false,
    super.key,
  });

  @override
  ConsumerState<TVSliderBanner> createState() => _FocusedFullBannerState();
}

class _FocusedFullBannerState extends ConsumerState<TVSliderBanner> {
  int _currentIndex = 0;
  _SlideDirection _slideDirection = _SlideDirection.right;

  ItemBaseModel get _currentItem => widget.items[_currentIndex];

  bool _hasFocus = false;
  bool _animateFeaturedCopy = false;

  @override
  void didUpdateWidget(TVSliderBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (identical(widget.items, oldWidget.items)) return;
    final previous = oldWidget.items.elementAtOrNull(_currentIndex)?.id;
    final index = widget.items.indexWhere((item) => item.id == previous);
    _currentIndex = index < 0 ? 0 : index;
  }

  void _navigateLeft() {
    setState(() {
      _slideDirection = _SlideDirection.left;
      _currentIndex = _currentIndex > 0 ? _currentIndex - 1 : widget.items.length - 1;
    });
  }

  void _navigateRight() {
    setState(() {
      _slideDirection = _SlideDirection.right;
      _currentIndex = (_currentIndex + 1) % widget.items.length;
    });
  }

  bool _focusTopBar() {
    if (!topBarNode.canRequestFocus || topBarNode.context?.mounted != true) {
      return false;
    }

    final focused = topBarNode.focusedChild;
    if (focused != null && focused.canRequestFocus) {
      focused.requestFocus();
      return true;
    }

    for (final descendant in topBarNode.descendants) {
      if (descendant.canRequestFocus && !descendant.skipTraversal) {
        descendant.requestFocus();
        return true;
      }
    }

    return false;
  }

  KeyEventResult _handleFocusKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }

    if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
      _navigateLeft();
      return KeyEventResult.handled;
    } else if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
      _navigateRight();
      return KeyEventResult.handled;
    } else if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
      if (_focusTopBar()) {
        return KeyEventResult.handled;
      }
      Actions.maybeInvoke(context, const DirectionalFocusIntent(TraversalDirection.up));
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.items.isEmpty) return const SizedBox.shrink();
    final radius = JmsTheme.largeShape.borderRadius;

    final isDpad = AdaptiveLayout.inputDeviceOf(context) == InputDevice.dPad;
    if (widget.cinematic) {
      final item = _currentItem;
      final canPlay = ref.watch(userProvider.select((account) => account?.policy?.enableMediaPlayback != false));
      void details() => item.navigateTo(context, ref: ref);
      void actions() => _showBottomSheet(context);
      void contextMenu(TapDownDetails details) => _showContextMenu(context, details.globalPosition);
      return GestureDetector(
        excludeFromSemantics: true,
        behavior: HitTestBehavior.opaque,
        onTap: details,
        onLongPress: actions,
        onSecondaryTapDown: contextMenu,
        child: Focus(
          canRequestFocus: false,
          includeSemantics: false,
          onFocusChange: (focused) {
            if (!focused) return;
            // Keep the bottom controls visible as well when large text makes the banner taller than the viewport.
            Scrollable.ensureVisible(
              context,
              alignment: 1,
              duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 200),
              curve: Curves.easeOut,
            );
          },
          child: _FeaturedBanner(
            item: item, index: _currentIndex, count: widget.items.length, autoFocus: isDpad,
            next: widget.items[(_currentIndex + 1) % widget.items.length],
            animateCopy: _animateFeaturedCopy,
            onPlay: canPlay && item.playAble ? () => item.play(context, ref) : null,
            onDetails: details, onLongPress: actions, onSecondaryTapDown: contextMenu,
            onStep: (delta) {
              setState(() {
                _currentIndex = (_currentIndex + delta) % widget.items.length;
                _animateFeaturedCopy = true;
              });
              widget.onSelect(_currentItem);
            },
          ),
        ),
      );
    }

    final lowResource = ref.watch(lowResourceModeProvider);
    final duration = lowResource ? Duration.zero : InterfaceMotion.of(context);
    final showPager = !isDpad || _hasFocus;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: SizedBox(
        height: widget.maxHeight * 1.3,
        child: FocusButton(
          onTap: () => isDpad ? _currentItem.play(context, ref) : _currentItem.navigateTo(context),
          onLongPress: () => _showBottomSheet(context),
          onSecondaryTapDown: (details) => _showContextMenu(context, details.globalPosition),
          visualizeFocus: false,
          autoFocus: isDpad,
          borderRadius: radius,
          onKeyEvent: _handleFocusKeyEvent,
          onFocusChanged: (focused) {
            setState(() => _hasFocus = focused);
            if (focused) {
              context.ensureVisible();
            }
          },
          child: Container(
            decoration: BoxDecoration(borderRadius: radius, color: Theme.of(context).colorScheme.surfaceContainer),
            foregroundDecoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(width: 1, color: Colors.white.withAlpha(45)),
            ),
            clipBehavior: Clip.hardEdge,
            child: AnimatedSwitcher(
              duration: duration,
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              // Held direction keys should never composite more than two large images.
              layoutBuilder: (current, previous) => Stack(
                fit: StackFit.expand,
                children: [if (duration != Duration.zero && previous.isNotEmpty) previous.last, ?current],
              ),
              transitionBuilder: (child, animation) {
                final offsetAnimation = Tween<Offset>(
                  begin: Offset(_slideDirection == _SlideDirection.right ? 0.035 : -0.035, 0),
                  end: Offset.zero,
                ).animate(animation);
                return SlideTransition(
                  position: offsetAnimation,
                  child: FadeTransition(opacity: animation, child: child),
                );
              },
              child: JmsImage(
                key: ValueKey(_currentItem.id),
                image: _currentItem.tvPosterLarge,
                preload: lowResource ? null : widget.items[(_currentIndex + 1) % widget.items.length].tvPosterLarge,
                frameBuilder: (_, child, _, _) => child,
                fit: BoxFit.cover,
              ),
            ),
          ),
          overlays: [
            Align(
              alignment: Alignment.bottomLeft,
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  mainAxisSize: MainAxisSize.max,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.end,
                  spacing: 8,
                  children: [
                    Flexible(
                      child: IgnorePointer(child: _BannerInfoOverlay(poster: _currentItem)),
                    ),
                    Row(
                      spacing: 16,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        MediaPlayButton(
                          item: _currentItem,
                          forceFocusOutline: _hasFocus,
                          showRestartOption: !isDpad,
                          onPressed: (restart) {
                            if (restart) {
                              _currentItem.play(context, ref, startPosition: Duration.zero);
                            } else {
                              _currentItem.play(context, ref);
                            }
                          },
                        ),
                        if (widget.items.length > 1)
                          Flexible(
                            child: IgnorePointer(
                              ignoring: !showPager,
                              child: ExcludeSemantics(
                                excluding: !showPager,
                                child: AnimatedOpacity(
                                  opacity: showPager ? 1 : 0,
                                  duration: lowResource ? Duration.zero : InterfaceMotion.of(context, quick: true),
                                  child: ExcludeFocus(
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: _NavigationIndicator(
                                        count: widget.items.length,
                                        currentIndex: _currentIndex,
                                        duration: duration,
                                        onTap: (index) {
                                          setState(() {
                                            _slideDirection = index > _currentIndex
                                                ? _SlideDirection.right
                                                : _SlideDirection.left;
                                            _currentIndex = index;
                                          });
                                        },
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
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

  void _showBottomSheet(BuildContext context) {
    // Capture the item before a dashboard refresh can replace the selection under an open menu.
    final item = _currentItem;
    final actions = _actionsFor(item);
    showBottomSheetPill(
      context: context,
      item: item,
      content: (scrollContext, scrollController) => ListView(
        shrinkWrap: true,
        controller: scrollController,
        children: actions.listTileItems(scrollContext, useIcons: true),
      ),
    );
  }

  Future<void> _showContextMenu(BuildContext context, Offset globalPos) async {
    final position = RelativeRect.fromLTRB(globalPos.dx, globalPos.dy, globalPos.dx, globalPos.dy);
    await showMenu(
      context: context,
      position: position,
      items: _actionsFor(_currentItem).popupMenuItems(useIcons: true),
    );
  }

  List<ItemAction> _actionsFor(ItemBaseModel item) {
    final denied = widget.cinematic && ref.read(userProvider)?.policy?.enableMediaPlayback == false;
    return item.generateActions(
      context, ref,
      exclude: {if (denied) ItemActions.play},
      otherActions: [
        if (widget.cinematic && !denied && item.playAble && item.progress > 0)
          ItemActionButton(
            icon: const Icon(Icons.replay_rounded),
            label: Text(context.localized.restart),
            action: () => item.play(context, ref, startPosition: Duration.zero),
          ),
      ],
    );
  }
}

class _FeaturedBanner extends ConsumerWidget {
  final ItemBaseModel item;
  final ItemBaseModel next;
  final int index;
  final int count;
  final bool autoFocus;
  final bool animateCopy;
  final VoidCallback? onPlay;
  final VoidCallback onDetails;
  final VoidCallback onLongPress;
  final GestureTapDownCallback onSecondaryTapDown;
  final ValueChanged<int> onStep;

  const _FeaturedBanner({
    required this.item,
    required this.next,
    required this.index,
    required this.count,
    required this.autoFocus,
    required this.animateCopy,
    required this.onPlay,
    required this.onDetails,
    required this.onLongPress,
    required this.onSecondaryTapDown,
    required this.onStep,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = context.localized;
    final material = MaterialLocalizations.of(context);
    final theme = Theme.of(context);
    final size = MediaQuery.sizeOf(context);
    final pixelRatio = MediaQuery.devicePixelRatioOf(context);
    final lowResource = ref.watch(lowResourceModeProvider);
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final reduceMotion = disableAnimations || lowResource;
    final copyMoves = animateCopy && !disableAnimations;
    final original = switch (item) {
      MovieModel(:final originalTitle) || SeriesModel(:final originalTitle) => originalTitle.trim(),
      _ => '',
    };
    final replay = item is EpisodeModel &&
        ref.watch(rewatchProvider.select((entries) => entries[rewatchSeriesId(item)]?.episodeId == item.id));
    final info = item.overview;
    final genres = info.genres.isNotEmpty ? info.genres : info.genreItems.map((genre) => genre.name);
    final year = info.productionYear ?? info.yearAired;
    final minutes = info.runTime?.inMinutes;
    final streams = item.streamModel;
    final video = streams?.videoStreams.firstOrNull;
    final badges = <String>[
      if (video != null && (video.width >= 3840 || video.height >= 2160)) '4K',
      if (streams?.displayProfile?.value case final profile? when video?.videoRangeType != null) profile,
    ];
    final metadata = [
      if (year != null) year.toString(),
      [item.type.label(strings), ...genres.where((name) => name.isNotEmpty).take(2)].join('・'),
      if (item case EpisodeModel episode) episode.episodeLabel(strings),
      if (minutes != null && minutes > 0) strings.minutesShort(minutes),
      if (info.parentalRating?.isNotEmpty == true) info.parentalRating!,
      if ((replay || !item.watched) && item.progress > 0 && item.progress < 100)
        NumberFormat.percentPattern(strings.localeName).format(item.progress / 100)
      else if (item.watchedState(strings) case PartiallyPlayed(:final label))
        label
      else if (item.watched && !replay)
        strings.played,
    ].join('  ·  ');
    final titleSize = (size.width * 0.052).clamp(42.0, 160.0);
    final originalSize = (size.width * 0.0105).clamp(12.0, 26.0);
    final actionSize = (size.width * 0.0128).clamp(17.0, 30.0);
    final controls = Wrap(
      spacing: actionSize * 0.45,
      runSpacing: 4,
      children: [
        if (onPlay != null)
          _FeaturedButton(
            key: const ValueKey('tv-feature-play'),
            label: switch (item) {
              MovieModel() || EpisodeModel() => item.progress > 0 ? strings.resumeVideo : strings.playLabel,
              _ => item.playButtonLabel(strings),
            },
            icon: Icons.play_arrow_rounded,
            primary: true,
            autoFocus: autoFocus,
            onTap: onPlay!,
            onLongPress: onLongPress,
            onSecondaryTapDown: onSecondaryTapDown,
          ),
        _FeaturedButton(
          key: const ValueKey('tv-feature-favorite'),
          label: item.userData.isFavourite ? strings.removeAsFavorite : strings.addAsFavorite,
          icon: item.userData.isFavourite ? Icons.check_rounded : Icons.add_rounded,
          iconOnly: true,
          onTap: () => item.toggleFavorite(context, ref),
        ),
        _FeaturedButton(
          key: const ValueKey('tv-feature-details'),
          iconOnly: true,
          label: strings.showDetails,
          icon: Icons.info_outline_rounded,
          autoFocus: autoFocus && onPlay == null,
          onTap: onDetails,
          onLongPress: onLongPress,
          onSecondaryTapDown: onSecondaryTapDown,
        ),
      ],
    );
    final dotCount = count.clamp(1, 5);
    final firstDot = (index - dotCount ~/ 2).clamp(0, count - dotCount);
    final pager = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _FeaturedButton(
          key: const ValueKey('tv-feature-previous'),
          label: material.previousPageTooltip,
          icon: Icons.chevron_left_rounded,
          iconOnly: true,
          onTap: () => onStep(-1),
        ),
        Semantics(
          label: material.tabLabel(tabIndex: index + 1, tabCount: count),
          child: Row(
            spacing: 6,
            children: [
              for (int i = firstDot; i < firstDot + dotCount; i++)
                AnimatedContainer(
                  key: ValueKey(('tv-feature-dot', i)),
                  duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 150),
                  width: i == index ? 24 : 7,
                  height: 7,
                  decoration: ShapeDecoration(
                    color: i == index ? Colors.white : Colors.white38,
                    shape: const StadiumBorder(),
                  ),
                ),
            ],
          ),
        ),
        _FeaturedButton(
          key: const ValueKey('tv-feature-next'),
          label: material.nextPageTooltip,
          icon: Icons.chevron_right_rounded,
          iconOnly: true,
          onTap: () => onStep(1),
        ),
      ],
    );
    final inset = TVSliderBanner.contentInset(size.width);
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: size.height * 0.618),
      child: Stack(
        alignment: AlignmentDirectional.bottomStart,
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: const BoxDecoration(gradient: LinearGradient(colors: [TvPalette.canvas, TvPalette.panel])),
              child: AnimatedSwitcher(
                duration: reduceMotion ? Duration.zero : InterfaceMotion.transition,
                layoutBuilder: (current, previous) => Stack(
                  fit: StackFit.expand,
                  children: [if (!reduceMotion && previous.isNotEmpty) previous.last, ?current],
                ),
                child: JmsImage(
                  key: ValueKey(item.id),
                  image: item.tvPosterLarge,
                  preload: lowResource ? null : next.tvPosterLarge,
                  alignment: const Alignment(0, -0.12),
                  decodeHeight: lowResource ? null : (size.height * pixelRatio).clamp(520, 1080).round(),
                  maxImageSize: lowResource
                      ? ImageRequestSize(
                          width: (size.width * pixelRatio).clamp(1, 1280).round(),
                          height: (size.height * pixelRatio).clamp(1, 720).round(),
                        )
                      : null,
                  frameBuilder: reduceMotion ? (_, child, _, _) => child : null,
                  imageErrorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            ),
          ),
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: AlignmentDirectional.centerStart,
                  end: AlignmentDirectional.centerEnd,
                  colors: [Color(0xE5090B0F), Color(0x80090B0F), Colors.transparent],
                  stops: [0, 0.34, 0.68],
                ),
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0x72090B0F),
                      Colors.transparent,
                      Colors.transparent,
                      Color(0xB8090B0F),
                      TVSliderBanner.canvasColor,
                    ],
                    stops: [0, 0.29, 0.71, 0.94, 1],
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              inset,
              AdaptiveLayout.of(context).topBarHeight + MediaQuery.paddingOf(context).top + 12,
              inset,
              (size.height * 0.032).clamp(14.0, 60.0),
            ),
            child: LayoutBuilder(
              builder: (context, bounds) {
                final narrow = bounds.maxWidth < MediaQuery.textScalerOf(context).scale(535);
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TweenAnimationBuilder<double>(
                      key: ValueKey(('tv-feature-copy', item.id)),
                      tween: Tween(begin: copyMoves ? 4 : 0, end: 0),
                      duration: copyMoves ? const Duration(milliseconds: 120) : Duration.zero,
                      curve: Curves.easeOutCubic,
                      builder: (context, offset, child) => Transform.translate(
                        offset: Offset(0, copyMoves ? offset : 0),
                        child: child,
                      ),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: bounds.maxWidth * (narrow ? 1 : 0.65)),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (replay) RewatchBadge(item: item),
                            Semantics(
                              header: true,
                              child: Text(
                                item.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.headlineLarge?.copyWith(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  fontFamily: 'serif',
                                  fontStyle: FontStyle.italic,
                                  fontFamilyFallback: const ['NotoSansTC'],
                                  fontSize: titleSize,
                                  letterSpacing: titleSize * 0.065,
                                  height: 1.15,
                                ),
                              ),
                            ),
                            if (original.isNotEmpty && original != item.title)
                              Text(
                                original,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelLarge?.copyWith(
                                  color: const Color(0xFFE4E8ED),
                                  fontWeight: FontWeight.w600,
                                  fontSize: originalSize,
                                  letterSpacing: originalSize * 0.34,
                                ),
                              ),
                            SizedBox(height: (size.height * 0.016).clamp(8.0, 30.0)),
                            Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 9,
                              runSpacing: 4,
                              children: [
                                Text(
                                  metadata,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: const Color(0xFFD9DDE2),
                                    fontSize: (size.width * 0.0121).clamp(16.0, 28.0),
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                for (final badge in badges)
                                  DecoratedBox(
                                    decoration: BoxDecoration(
                                      border: Border.all(color: Colors.white54),
                                      borderRadius: BorderRadius.circular(5),
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                      child: Text(
                                        badge,
                                        style: theme.textTheme.labelMedium?.copyWith(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w700,
                                          fontSize: originalSize,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            if (info.summary.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                info.summary,
                                maxLines: narrow ? 2 : 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodyLarge?.copyWith(
                                  color: const Color(0xFFD3D7DC),
                                  fontSize: (size.width * 0.0127).clamp(16.0, 30.0),
                                  height: 1.55,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    SizedBox(height: (size.height * 0.022).clamp(12.0, 48.0)),
                    if (count <= 1)
                      controls
                    else if (narrow)
                      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [controls, pager])
                    else
                      Row(
                        children: [
                          Expanded(child: controls),
                          const SizedBox(width: 8),
                          pager,
                        ],
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _FeaturedButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool iconOnly;
  final bool primary;
  final bool autoFocus;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final GestureTapDownCallback? onSecondaryTapDown;

  const _FeaturedButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onTap,
    this.iconOnly = false,
    this.primary = false,
    this.autoFocus = false,
    this.onLongPress,
    this.onSecondaryTapDown,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final labelSize = (width * 0.0128).clamp(17.0, 30.0);
    final isPager = icon == Icons.chevron_left_rounded || icon == Icons.chevron_right_rounded;
    final diameter = isPager ? 38.0 : (width * 0.042).clamp(44.0, 80.0);
    final radius = BorderRadius.circular(100);
    final color = primary ? TVSliderBanner.canvasColor : Colors.white;
    final button = Theme(
      data: theme.copyWith(colorScheme: theme.colorScheme.copyWith(primary: Colors.white)),
      child: Semantics(
        button: true,
        child: FocusButton(
          autoFocus: autoFocus,
          darkOverlay: false,
          borderRadius: radius,
          onTap: onTap,
          onLongPress: onLongPress,
          onSecondaryTapDown: onSecondaryTapDown,
          child: Padding(
            padding: const EdgeInsets.all(5),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: primary ? Colors.white : isPager ? Colors.transparent : TvPalette.glass,
                borderRadius: radius,
                border: isPager ? null : Border.all(color: primary ? Colors.white : Colors.white30),
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: diameter, minWidth: diameter),
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: iconOnly ? 6 : labelSize * 1.25, vertical: 6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(icon, color: color, size: isPager ? 22 : labelSize * 1.42, semanticLabel: iconOnly ? label : null),
                      if (!iconOnly) ...[
                        SizedBox(width: labelSize * 0.5),
                        Flexible(
                          child: Text(
                            label,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium?.copyWith(
                              color: color,
                              fontSize: labelSize,
                              fontWeight: FontWeight.w700,
                              height: 1.2,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return iconOnly ? Tooltip(message: label, excludeFromSemantics: true, child: button) : button;
  }
}

class _BannerInfoOverlay extends StatelessWidget {
  final ItemBaseModel poster;

  const _BannerInfoOverlay({required this.poster});

  @override
  Widget build(BuildContext context) {
    const opacity = 0.95;
    final playState = poster.watchedState(context.localized);

    final labelWidget = switch (playState) {
      PartiallyPlayed(:final label) => SimpleLabel(
          color: Theme.of(context).colorScheme.primaryContainer,
          iconColor: Theme.of(context).colorScheme.primary,
          label: Text(label),
        ),
      Played() => SimpleLabel(
          color: Theme.of(context).colorScheme.primaryContainer,
          iconColor: Theme.of(context).colorScheme.primary,
          label: const Icon(
            Icons.check_rounded,
            size: 18,
          ),
        ),
      Unplayed() => null,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.max,
      spacing: 8,
      children: [
        Expanded(
          child: FractionallySizedBox(
            heightFactor: 0.65,
            child: MediaHeader(
              name: poster.name,
              alignment: Alignment.topLeft,
              textAlign: TextAlign.start,
              logo: poster.tvPosterLogo,
            ),
          ),
        ),
        ...switch (poster) {
          EpisodeModel episode => [
              Row(
                spacing: 12,
                children: [
                  Text(
                    episode.episodeLabel(context.localized),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold, color: Colors.white),
                  ),
                  const CircleAvatar(
                    radius: 3,
                    backgroundColor: Colors.white,
                  ),
                  MetadataLabels(
                    favourite: poster.userData.isFavourite ? true : null,
                    officialRating: episode.overview.parentalRating,
                    productionYear: episode.overview.productionYear?.toString(),
                    communityRating: episode.overview.communityRating,
                    runTime: episode.overview.runTime,
                    additionalLabels: [?labelWidget],
                  ),
                ],
              ),
              Text(
                episode.overview.summary,
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      color: Colors.white.withValues(alpha: opacity),
                      fontWeight: FontWeight.bold,
                    ),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          _ => [
              MetadataLabels(
                favourite: poster.userData.isFavourite ? true : null,
                officialRating: poster.overview.parentalRating,
                productionYear: poster.overview.productionYear?.toString(),
                communityRating: poster.overview.communityRating,
                runTime: poster.overview.runTime,
                additionalLabels: [?labelWidget],
              ),
              Genres(
                genres: poster.overview.genreItems.take(6).toList(),
              ),
              Text(
                poster.overview.summary,
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      color: Colors.white.withValues(alpha: opacity),
                      fontWeight: FontWeight.bold,
                    ),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
            ],
        },
      ],
    );
  }
}

class _NavigationIndicator extends StatelessWidget {
  final int count;
  final int currentIndex;
  final ValueChanged<int> onTap;
  final Duration duration;

  const _NavigationIndicator({
    required this.count,
    required this.currentIndex,
    required this.duration,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final visible = count.clamp(1, 7);
    final start = (currentIndex - visible ~/ 2).clamp(0, count - visible);
    final material = MaterialLocalizations.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(visible, (offset) {
        final index = start + offset;
        final selected = index == currentIndex;
        return Semantics(
          key: ValueKey(index),
          label: material.tabLabel(tabIndex: index + 1, tabCount: count),
          selected: selected,
          button: true,
          child: InkWell(
            onTap: () => onTap(index),
            child: SizedBox.square(
              dimension: 40,
              child: Center(
                child: AnimatedContainer(
                  key: ValueKey(('tv-legacy-dot', index)),
                  duration: duration,
                  curve: Curves.easeOutCubic,
                  width: selected ? 24 : 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: Colors.white.withAlpha(selected ? 225 : 100),
                    borderRadius: BorderRadius.circular(64),
                  ),
                ),
              ),
            ),
          ),
        );
      }),
    );
  }
}
