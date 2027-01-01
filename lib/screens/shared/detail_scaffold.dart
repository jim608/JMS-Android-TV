import 'package:material_ui/material_ui.dart';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:iconsax_plus/iconsax_plus.dart';
import 'package:sliver_tools/sliver_tools.dart' show SliverStack;

import 'package:jms/models/item_base_model.dart';
import 'package:jms/models/items/images_models.dart';
import 'package:jms/providers/settings/home_settings_provider.dart';
import 'package:jms/providers/sync/sync_provider_helpers.dart';
import 'package:jms/providers/sync_provider.dart';
import 'package:jms/providers/user_provider.dart';
import 'package:jms/providers/window_title_provider.dart';
import 'package:jms/routes/auto_router.gr.dart';
import 'package:jms/screens/shared/media/tv_slider_banner.dart';
import 'package:jms/screens/shared/detail_viewport.dart';
import 'package:jms/screens/syncing/sync_button.dart';
import 'package:jms/screens/syncing/sync_item_details.dart';
import 'package:jms/shaders/fade_edges.dart';
import 'package:jms/theme.dart';
import 'package:jms/theme/tv_palette.dart';
import 'package:jms/util/adaptive_layout/adaptive_layout.dart';
import 'package:jms/util/interface_motion.dart';
import 'package:jms/util/jms_image.dart';
import 'package:jms/util/jms_smooth_scroll.dart';
import 'package:jms/util/localization_helper.dart';
import 'package:jms/util/refresh_state.dart';
import 'package:jms/util/router_extension.dart';
import 'package:jms/util/themes_data.dart';
import 'package:jms/widgets/navigation_scaffold/components/settings_user_icon.dart';
import 'package:jms/widgets/shared/item_actions.dart';
import 'package:jms/widgets/shared/modal_bottom_sheet.dart';
import 'package:jms/widgets/shared/pull_to_refresh.dart';
import 'package:jms/widgets/shared/theme_overwrite.dart';

class DetailScaffold extends ConsumerStatefulWidget {
  final String label;
  final String? windowTitle;
  final ScrollController? scrollController;
  final ItemBaseModel? item;
  final FladderItemType? initialType;
  final List<ItemAction>? Function(BuildContext context)? actions;
  final Color? backgroundColor;
  final ImagesData? backDrops;
  final List<Widget> Function(BuildContext context, EdgeInsets padding) content;
  final List<Widget> Function(BuildContext context, EdgeInsets padding)? trailingSlivers;
  final Future<void> Function()? onRefresh;
  final bool posterFillsContent;
  final Color? dominantColor;
  const DetailScaffold({
    required this.label,
    this.windowTitle,
    this.scrollController,
    this.item,
    this.initialType,
    this.actions,
    this.backgroundColor,
    required this.content,
    this.trailingSlivers,
    this.backDrops,
    this.onRefresh,
    this.posterFillsContent = false,
    this.dominantColor,
    super.key,
  });

  @override
  ConsumerState<ConsumerStatefulWidget> createState() => _DetailScaffoldState();
}

class _DetailScaffoldState extends ConsumerState<DetailScaffold> {
  ItemBaseModel? get item => widget.item;
  late ImageData? backgroundImage = widget.backDrops?.randomBackDrop;

  WindowTitleNotifier? _windowTitleNotifier;

  void _pushTitle() {
    final isCurrent = ModalRoute.of(context)?.isCurrent ?? false;
    if (!isCurrent) return;

    final newTitle = widget.windowTitle ??
        widget.item?.windowTitle(context.localized) ??
        widget.label;
    if (newTitle.isNotEmpty) {
      ref.read(windowTitleProvider.notifier).updateTitle(this, newTitle);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _windowTitleNotifier = ref.read(windowTitleProvider.notifier);
    _pushTitle();
  }

  @override
  void dispose() {
    _windowTitleNotifier?.removeTitle(this);
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant DetailScaffold oldWidget) {
    super.didUpdateWidget(oldWidget);
    _pushTitle();
    if (widget.backDrops != oldWidget.backDrops) {
      backgroundImage = widget.backDrops?.randomBackDrop;
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    // Keep the same theme and PullToRefresh state while the first request
    // populates the model. Actions still require the loaded item.
    final type = widget.item?.type ?? widget.initialType;
    final tvVideo = ref.watch(modernTvInterfaceProvider) &&
        const {FladderItemType.movie, FladderItemType.series, FladderItemType.episode}.contains(type);
    final fullBleed = tvVideo || widget.posterFillsContent;
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final horizontalBasePadding = size.width / 25;
    final safeArea = MediaQuery.paddingOf(context);
    final backGroundColor =
        Theme.of(context).colorScheme.surface.withValues(alpha: 0.8);
    final minHeight = 450.0.clamp(0, size.height).toDouble();
    final maxHeight = (size.height - 10).clamp(2.0, double.infinity).toDouble();
    final sideBarPadding = AdaptiveLayout.of(context).sideBarWidth;
    final topBarPadding = AdaptiveLayout.of(context).topBarHeight;
    final backdropLimit = (maxHeight.clamp(minHeight, 2500) - 20 - topBarPadding)
        .clamp(0.0, maxHeight)
        .toDouble();
    final directionalSidePadding =
        EdgeInsetsDirectional.only(start: sideBarPadding);
    final horizontalPadding = tvVideo ? TVSliderBanner.contentInset(size.width) : 16.0;
    final outerPadding = tvVideo ? horizontalPadding : horizontalBasePadding;
    final contentPadding = EdgeInsets.only(
      left: isRtl
          ? outerPadding
          : sideBarPadding + horizontalPadding + safeArea.left,
      right: isRtl
          ? sideBarPadding + horizontalPadding + safeArea.right
          : outerPadding,
    );
    final separateToolbar = DetailViewport.separatesToolbar(context);
    final topRowPadding = (separateToolbar ? safeArea.copyWith(bottom: 0) : safeArea)
        .add(directionalSidePadding.resolve(Directionality.of(context)))
        .add(EdgeInsets.only(top: topBarPadding))
        .add(EdgeInsets.symmetric(horizontal: horizontalPadding, vertical: separateToolbar ? 4 : 12));

    Widget viewport(BuildContext context, ScrollController controller, {required List<Widget> artwork}) {
      final content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: widget.content(context, contentPadding),
      );
      final slivers = widget.trailingSlivers;
      if (slivers != null) {
        // The background and the lazily built episode rows share the same viewport.
        return FocusScope(
          autofocus: true,
          child: CustomScrollView(
            controller: controller,
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverStack(
                children: [
                  SliverToBoxAdapter(child: Stack(children: artwork)),
                  SliverMainAxisGroup(
                    slivers: [SliverToBoxAdapter(child: content), ...slivers(context, contentPadding)],
                  ),
                ],
              ),
            ],
          ),
        );
      }
      return SingleChildScrollView(
        controller: controller,
        physics: const AlwaysScrollableScrollPhysics(),
        child: Stack(
          children: [
            ...artwork,
            FocusScope(
              autofocus: true,
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: size.height, maxWidth: size.width),
                child: content,
              ),
            ),
          ],
        ),
      );
    }

    final posters = widget.dominantColor == null ? widget.item?.getPosters : null;
    final detail = ThemeOverwrite(
      image: (posters?.primary ?? posters?.logo)?.imageProvider,
      color: widget.dominantColor,
      child: (context) => PullToRefresh(
        onRefresh: () async {
          await widget.onRefresh?.call();
          if (mounted) {
            setState(() {
              if (widget.backDrops?.backDrop?.contains(backgroundImage) ==
                  true) {
                backgroundImage = widget.backDrops?.randomBackDrop;
              }
            });
          }
        },
        refreshOnStart: true,
        child: (context) => Scaffold(
          backgroundColor: tvVideo ? TVSliderBanner.canvasColor : Theme.of(context).colorScheme.surface,
          extendBodyBehindAppBar: true,
          body: DetailViewport(
            child: JmsScrollControllerScope(
                controller: widget.scrollController,
                builder: (context, controller) {
                  return viewport(
                    context,
                    controller,
                    artwork: [
                      SizedBox(
                        height: maxHeight,
                        width: size.width,
                        child: JmsImage(
                          image: backgroundImage,
                          blurOnly: !fullBleed,
                        ),
                      ),
                      if (backgroundImage != null && !fullBleed)
                        Align(
                          alignment: Alignment.topCenter,
                          child: Padding(
                            padding: EdgeInsetsDirectional.only(
                              start: sideBarPadding / 1.5,
                              top: topBarPadding / 1.5,
                            ),
                            child: RepaintBoundary(
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  minWidth: double.infinity,
                                  minHeight: (minHeight - 22).clamp(0.0, backdropLimit).toDouble(),
                                  maxHeight: backdropLimit,
                                ),
                                child: FadeEdges(
                                  leftFade:
                                      sideBarPadding > 0 && !isRtl ? 0.05 : 0.0,
                                  rightFade:
                                      sideBarPadding > 0 && isRtl ? 0.05 : 0.0,
                                  topFade: topBarPadding > 0 ? 0.1 : 0.0,
                                  bottomFade: 0.2,
                                  child: FadeInImage(
                                    placeholder: ResizeImage(
                                      backgroundImage!.imageProvider,
                                      height: maxHeight ~/ 1.5,
                                    ),
                                    placeholderColor: Colors.transparent,
                                    fit: BoxFit.cover,
                                    alignment: Alignment.topCenter,
                                    placeholderFit: BoxFit.cover,
                                    excludeFromSemantics: true,
                                    image: ResizeImage(
                                      backgroundImage!.imageProvider,
                                      height: maxHeight ~/ 1.5,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      if (tvVideo && backgroundImage != null)
                        SizedBox(
                          width: size.width,
                          height: maxHeight,
                          child: const DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: AlignmentDirectional.centerStart,
                                end: AlignmentDirectional.centerEnd,
                                colors: [Color(0xF2090B0F), Color(0x8C090B0F), Colors.transparent],
                                stops: [0, .38, .78],
                              ),
                            ),
                          ),
                        ),
                      Container(
                        width: double.infinity,
                        height: maxHeight + 10,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            stops: tvVideo ? const [0, .46, 1] : null,
                            colors: tvVideo
                                ? const [Color(0x55090B0F), Color(0x61090B0F), TVSliderBanner.canvasColor]
                                : widget.posterFillsContent
                                ? [
                                    Theme.of(context)
                                        .colorScheme
                                        .surface
                                        .withValues(alpha: 0),
                                    Theme.of(context)
                                        .colorScheme
                                        .surface
                                        .withValues(alpha: 0.95),
                                    Theme.of(context)
                                        .colorScheme
                                        .surface
                                        .withValues(alpha: 1),
                                  ]
                                : [
                                    Theme.of(context)
                                        .colorScheme
                                        .surface
                                        .withValues(alpha: 0),
                                    Theme.of(context)
                                        .colorScheme
                                        .surface
                                        .withValues(alpha: 0.10),
                                    Theme.of(context)
                                        .colorScheme
                                        .surface
                                        .withValues(alpha: 0.35),
                                    Theme.of(context)
                                        .colorScheme
                                        .surface
                                        .withValues(alpha: 0.85),
                                    Theme.of(context).colorScheme.surface,
                                  ],
                          ),
                        ),
                      ),
                      Container(
                        height: size.height,
                        width: size.width,
                        color: widget.backgroundColor ?? DetailViewport.backdropTint(context),
                      ),
                    ],
                  );
                },
              ),
            toolbar: [
              if (tvVideo && AdaptiveLayout.inputDeviceOf(context) == InputDevice.dPad)
                Padding(
                  padding: topRowPadding,
                  child: FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(
                      foregroundColor: Colors.white,
                      backgroundColor: TvPalette.glass,
                      shape: const StadiumBorder(),
                      side: const BorderSide(color: Color(0x4DFFFFFF)),
                    ),
                    onPressed: () => context.router.popBack(),
                    icon: const BackButtonIcon(),
                    label: Text(MaterialLocalizations.of(context).backButtonTooltip),
                  ),
                )
              else if (AdaptiveLayout.inputDeviceOf(context) != InputDevice.dPad)
                IconTheme(
                  data: IconThemeData(
                      color: Theme.of(context).colorScheme.onSurface),
                  child: Padding(
                    padding: topRowPadding,
                    child: Row(
                      children: [
                        IconButton.filledTonal(
                          style: IconButton.styleFrom(
                            backgroundColor: backGroundColor,
                          ),
                          onPressed: () => context.router.popBack(),
                          icon: Padding(
                            padding: EdgeInsets.all(
                                AdaptiveLayout.inputDeviceOf(context) ==
                                        InputDevice.pointer
                                    ? 0
                                    : 4),
                            child: const BackButtonIcon(),
                          ),
                        ),
                        const Spacer(),
                        InterfaceMotion.resize(
                          duration: InterfaceMotion.of(context),
                          curve: InterfaceMotion.curve,
                          child: Container(
                            decoration: BoxDecoration(
                                color: backGroundColor,
                                borderRadius:
                                    JmsTheme.defaultShape.borderRadius),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (item != null) ...[
                                  ref.watch(syncedItemProvider(item)).when(
                                        error: (error, stackTrace) =>
                                            const SizedBox.shrink(),
                                        data: (syncedItem) {
                                          if (syncedItem == null &&
                                              ref.read(userProvider.select(
                                                (value) =>
                                                    value?.canDownload ?? false,
                                              )) &&
                                              item?.syncAble == true) {
                                            return IconButton(
                                              onPressed: () => ref
                                                  .read(syncProvider.notifier)
                                                  .addSyncItem(context, item!),
                                              icon: const Icon(
                                                IconsaxPlusLinear.arrow_down_2,
                                              ),
                                            );
                                          } else if (syncedItem != null) {
                                            return IconButton(
                                              onPressed: () =>
                                                  showSyncItemDetails(
                                                      context, syncedItem, ref),
                                              icon: SyncButton(
                                                  item: item!,
                                                  syncedItem: syncedItem),
                                            );
                                          }
                                          return const SizedBox.shrink();
                                        },
                                        loading: () => const SizedBox.shrink(),
                                      ),
                                  Builder(
                                    builder: (context) {
                                      final newActions =
                                          widget.actions?.call(context);
                                      if (AdaptiveLayout.inputDeviceOf(
                                              context) ==
                                          InputDevice.pointer) {
                                        return PopupMenuButton(
                                          tooltip:
                                              context.localized.moreOptions,
                                          enabled:
                                              newActions?.isNotEmpty == true,
                                          icon: Icon(
                                            item!.type.icon,
                                            color: Theme.of(context)
                                                .colorScheme
                                                .onSurface,
                                          ),
                                          itemBuilder: (context) =>
                                              newActions?.popupMenuItems(
                                                  useIcons: true) ??
                                              [],
                                        );
                                      } else {
                                        return IconButton(
                                          onPressed: () => showBottomSheetPill(
                                            context: context,
                                            content:
                                                (context, scrollController) =>
                                                    ListView(
                                              controller: scrollController,
                                              shrinkWrap: true,
                                              children: newActions
                                                      ?.listTileItems(context,
                                                          useIcons: true) ??
                                                  [],
                                            ),
                                          ),
                                          icon: Icon(
                                            item!.type.icon,
                                          ),
                                        );
                                      }
                                    },
                                  ),
                                ],
                                if (AdaptiveLayout.inputDeviceOf(context) ==
                                    InputDevice.pointer)
                                  Tooltip(
                                    message: context.localized.refresh,
                                    child: IconButton(
                                      onPressed: () => context.refreshData(),
                                      icon:
                                          const Icon(IconsaxPlusLinear.refresh),
                                    ),
                                  ),
                                if (AdaptiveLayout.layoutModeOf(context) ==
                                        LayoutMode.single ||
                                    AdaptiveLayout.viewSizeOf(context) ==
                                        ViewSize.phone)
                                  Container(
                                    margin: const EdgeInsets.symmetric(
                                        horizontal: 6),
                                    child: const SizedBox(
                                      height: 30,
                                      width: 30,
                                      child: SettingsUserIcon(),
                                    ),
                                  ),
                                if (AdaptiveLayout.layoutModeOf(context) ==
                                    LayoutMode.single)
                                  Tooltip(
                                      message: context.localized.home,
                                      child: IconButton(
                                        onPressed: () => context
                                            .navigateTo(const DashboardRoute()),
                                        icon:
                                            const Icon(IconsaxPlusLinear.home),
                                      )),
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
      ),
    );
    if (!tvVideo || Theme.brightnessOf(context) == Brightness.dark) return detail;
    return Theme(
      data: ThemesData.darkOf(context),
      child: detail,
    );
  }
}
