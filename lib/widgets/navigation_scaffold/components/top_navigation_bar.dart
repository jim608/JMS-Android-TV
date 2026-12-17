import 'package:jms/widgets/shared/viewing_hub.dart';
import 'package:jms/widgets/shared/jms_guide.dart';
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'package:auto_route/auto_route.dart';
import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:iconsax_plus/iconsax_plus.dart';

import 'package:jms/models/item_base_model.dart';
import 'package:jms/models/library_search/tv_library_section.dart';
import 'package:jms/models/settings/client_settings_model.dart';
import 'package:jms/providers/settings/client_settings_provider.dart';
import 'package:jms/providers/settings/home_settings_provider.dart';
import 'package:jms/providers/user_provider.dart';
import 'package:jms/routes/auto_router.dart';
import 'package:jms/routes/auto_router.gr.dart';
import 'package:jms/screens/shared/jms_icon.dart';
import 'package:jms/screens/video_player/components/syncplay_dialog.dart';
import 'package:jms/theme/tv_palette.dart';
import 'package:jms/util/adaptive_layout/adaptive_layout.dart';
import 'package:jms/util/focus_provider.dart';
import 'package:jms/util/localization_helper.dart';
import 'package:jms/widgets/navigation_scaffold/components/adaptive_fab.dart';
import 'package:jms/widgets/navigation_scaffold/components/background_image.dart';
import 'package:jms/widgets/navigation_scaffold/components/destination_model.dart';
import 'package:jms/widgets/navigation_scaffold/components/navigation_button.dart';
import 'package:jms/widgets/navigation_scaffold/components/settings_user_icon.dart';
import 'package:jms/widgets/navigation_scaffold/components/syncplay_navigation_button.dart';
import 'package:jms/widgets/navigation_scaffold/components/tv_navigation_tabs.dart';
import 'package:jms/widgets/shared/custom_tooltip.dart';
import 'package:jms/widgets/shared/horizontal_list.dart';
import 'package:jms/widgets/shared/remote_control_entry.dart';
import 'package:jms/widgets/shared/syncplay_home_entry.dart';

final topBarNode = FocusScopeNode(debugLabel: 'topBarScope');

FocusNode? _lastContentFocus;
final _contentScopeNode = FocusScopeNode(debugLabel: 'topBarContentScope');

class TopNavigationBar extends ConsumerStatefulWidget {
  final int currentIndex;
  final List<DestinationModel> destinations;
  final String currentLocation;
  final Widget child;
  final GlobalKey<ScaffoldState> scaffoldKey;
  const TopNavigationBar({
    required this.currentIndex,
    required this.destinations,
    required this.currentLocation,
    required this.child,
    required this.scaffoldKey,
    super.key,
  });

  @override
  ConsumerState<TopNavigationBar> createState() => _TopNavigationBarState();
}

class _TopNavigationBarState extends ConsumerState<TopNavigationBar> {
  final _contentGate = FocusNode(canRequestFocus: false, skipTraversal: true);
  final _tabFocus = {
    DashboardRoute.name: FocusNode(debugLabel: 'TV home tab'),
    FavouritesRoute.name: FocusNode(debugLabel: 'TV favorites tab'),
    FladderItemType.movie.name: FocusNode(debugLabel: 'TV movies tab'),
    TvLibrarySection.anime.name: FocusNode(debugLabel: 'TV anime tab'),
    TvLibrarySection.series.name: FocusNode(debugLabel: 'TV series tab'),
  };

  @override
  void didUpdateWidget(TopNavigationBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentLocation != widget.currentLocation && widget.currentLocation == DashboardRoute.name &&
        !_contentGate.descendantsAreFocusable && topBarNode.hasFocus) {
      _tabFocus[DashboardRoute.name]!.requestFocus();
    }
  }

  @override
  void dispose() {
    for (final node in _tabFocus.values) {
      node.dispose();
    }
    _contentGate.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final modernTv = ref.watch(modernTvInterfaceProvider);
    final showBar = !modernTv || widget.currentLocation != DetailsRoute.name;
    final barHeight = showBar ? (modernTv ? 68.0 : 55.0) : 0.0;

    final height = barHeight + (MediaQuery.paddingOf(context).top + 12);
    final classic = ref.watch(classicInterfaceProvider);
    final colors = Theme.of(context).colorScheme;
    final buttonShape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(classic ? 16 : 12));

    final useBlurredBackground = ref.watch(clientSettingsProvider.select(
          (value) => value.backgroundImage == BackgroundType.blurred && value.enableBlurEffects,
        )) &&
        !topBarNoBlurRoutes.contains(widget.currentLocation);

    final adaptiveLayout = AdaptiveLayout.of(context);

    return Padding(
      padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top),
      child: Stack(
        children: [
          Listener(
            onPointerDown: (_) => _contentGate.descendantsAreFocusable = true,
            child: Focus.withExternalFocusNode(
              focusNode: _contentGate,
              child: RepaintBoundary(
                child: FocusScope(
                  node: _contentScopeNode,
                  child: Actions(
                    actions: <Type, Action<Intent>>{
                      DirectionalFocusIntent: CallbackAction<DirectionalFocusIntent>(
                        onInvoke: (intent) {
                          final current = primaryFocus;
                          if (current == null) return null;

                          if (intent.direction == TraversalDirection.up) {
                            final handled = current.focusInDirection(TraversalDirection.up);
                            if (!handled && showBar) {
                              _lastContentFocus = current;
                              _focusTopBar();
                            }
                          } else {
                            current.focusInDirection(intent.direction);
                          }
                          return null;
                        },
                      ),
                    },
                    child: AdaptiveLayoutBuilder(
                      adaptiveLayout: adaptiveLayout.copyWith(
                        statusBarHeight: adaptiveLayout.statusBarHeight + barHeight,
                        topBarHeight: showBar ? adaptiveLayout.statusBarHeight + barHeight : adaptiveLayout.topBarHeight,
                      ),
                      child: (context) => widget.child,
                    ),
                  ),
                ),
              ),
            ),
          ),
          PositionedDirectional(
            top: 0,
            start: 0,
            end: 0,
            height: showBar ? height / 1.3 : 0,
            child: RepaintBoundary(
              child: IgnorePointer(
                child: !modernTv && useBlurredBackground
                    ? ShaderMask(
                        shaderCallback: (bounds) {
                          return LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.white,
                              Colors.white.withAlpha(200),
                              Colors.white.withAlpha(0),
                            ],
                          ).createShader(
                            Rect.fromLTRB(0, 10, bounds.width, bounds.height),
                          );
                        },
                        blendMode: BlendMode.dstIn,
                        child: const BackgroundImage(),
                      )
                    : Container(
                        width: double.infinity,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              (modernTv ? Colors.black : colors.surface).withAlpha(modernTv ? 170 : 255),
                              (modernTv ? Colors.black : colors.surface).withAlpha(modernTv ? 90 : 175),
                              (modernTv ? Colors.black : colors.surface).withAlpha(0),
                            ],
                          ),
                        ),
                      ),
              ),
            ),
          ),
          Visibility(
            visible: showBar,
            maintainState: true,
            child: RepaintBoundary(
            child: FocusScope(
              node: topBarNode,
              child: FocusTraversalGroup(
                policy: _TopBarTraversalPolicy(_contentGate),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: Container(
                    height: height,
                    alignment: Alignment.topCenter,
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: modernTv ? 0 : 12),
                      child: Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: modernTv ? _modernHeader(context) : Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          mainAxisSize: MainAxisSize.max,
                          children: [
                            SizedBox(
                              height: 45,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: actionButton(context).normal,
                              ),
                            ),
                            Flexible(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  mainAxisSize: MainAxisSize.max,
                                  children: [
                                    ...widget.destinations.mapIndexed(
                                      (index, destination) {
                                        final isActive = widget.currentIndex == index;
                                        final icon = isActive ? destination.selectedIcon : destination.icon;
                                        final foreground = classic
                                            ? (isActive ? colors.primary : null)
                                            : (isActive ? colors.onPrimaryContainer : colors.onSurfaceVariant);
                                        return Padding(
                                          padding: const EdgeInsets.symmetric(horizontal: 8.0),
                                          child: FocusButton(
                                            onTap: () {
                                              _lastContentFocus = null;
                                              destination.action?.call();
                                            },
                                            darkOverlay: false,
                                            borderRadius: buttonShape.borderRadius,
                                            child: Container(
                                              decoration: BoxDecoration(
                                                color: classic
                                                    ? colors.primary.withAlpha(isActive ? 50 : 0)
                                                    : (isActive ? colors.primaryContainer : Colors.transparent),
                                                borderRadius: buttonShape.borderRadius,
                                              ),
                                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                                              child: IconTheme(
                                                data: Theme.of(context).iconTheme.copyWith(
                                                      color: foreground,
                                                    ),
                                                child: Row(
                                                  spacing: 8,
                                                  children: [
                                                    ?icon,
                                                    Text(
                                                      destination.label,
                                                      style: Theme.of(context).textTheme.titleMedium!.copyWith(
                                                            color: foreground,
                                                            fontWeight: !classic && isActive ? FontWeight.w700 : null,
                                                          ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SyncPlayNavigationButton(tooltipPosition: TooltipPosition.bottom),
                            const RemoteControlEntry(),
                            _settingsButton(context),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            ),
          )
        ],
      ),
    );
  }

  Widget _settingsButton(BuildContext context) => NavigationButton(
    label: context.localized.settings,
    selected: widget.currentLocation.contains(const SettingsRoute().routeName),
    selectedIcon: const Icon(IconsaxPlusBold.setting_3),
    horizontal: true,
    expanded: false,
    icon: const ExcludeFocusTraversal(child: SettingsUserIcon()),
    onPressed: () => context.router.push(
      AdaptiveLayout.layoutModeOf(context) == LayoutMode.single
          ? const SettingsRoute()
          : const ClientSettingsRoute(),
    ),
  );

  Widget _modernHeader(BuildContext context) {
    void releaseContentFocus() => _contentGate.descendantsAreFocusable = true;

    final args = context.router.current.args;
    final selectedTab = args is LibrarySearchRouteArgs ? args.key : null;
    final width = MediaQuery.sizeOf(context).width;
    final horizontalPadding = (width * .051).clamp(18.0, 140.0);
    final brandWidth = (width * .05).clamp(72.0, 140.0);
    final logoSize = brandWidth * 1024 / 655;
    final theme = Theme.of(context);
    final darkColors = theme.brightness == Brightness.dark
        ? theme.colorScheme
        : ColorScheme.fromSeed(
            seedColor: theme.colorScheme.primary,
            brightness: Brightness.dark,
          );
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
      child: NavigationToolbar(
        middleSpacing: 12,
        leading: Semantics(
          image: true,
          label: 'JMS',
          child: SizedBox(
            width: brandWidth,
            child: OverflowBox(
              minWidth: logoSize,
              maxWidth: logoSize,
              minHeight: logoSize,
              maxHeight: logoSize,
              child: JmsIconOutlined(size: logoSize, color: Colors.white),
            ),
          ),
        ),
        middle: TvNavigationTabs(
          focusNodes: _tabFocus,
          destinations: widget.destinations,
          currentIndex: widget.currentIndex,
          selectedTab: selectedTab,
          onNavigate: (route) {
            final router = context.router;
            _contentGate.descendantsAreFocusable = false;
            if (router.current.name == route.routeName && router.current.args == route.args) return;
            _lastContentFocus = null;
            if (route is DashboardRoute) {
              router.navigate(route);
            } else if (router.current.name == DashboardRoute.name) {
              router.push(route);
            } else {
              router.replace(route);
            }
          },
        ),
        trailing: Listener(
          onPointerDown: (_) => releaseContentFocus(),
          child: Theme(
            data: theme.copyWith(
              colorScheme: darkColors,
              iconButtonTheme: IconButtonThemeData(
                style: ButtonStyle(
                  shape: const WidgetStatePropertyAll(CircleBorder(side: BorderSide(color: Colors.white24))),
                  minimumSize: const WidgetStatePropertyAll(Size.square(48)),
                  backgroundColor: WidgetStateProperty.resolveWith((states) =>
                      states.contains(WidgetState.focused) ? Colors.white : TvPalette.glass),
                  foregroundColor: WidgetStateProperty.resolveWith((states) =>
                      states.contains(WidgetState.focused) ? TvPalette.canvas : Colors.white),
                ),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: context.localized.search,
                  icon: const Icon(IconsaxPlusLinear.search_normal_1),
                  onPressed: () {
                    releaseContentFocus();
                    context.router.push(LibrarySearchRoute());
                  },
                ),
                const SizedBox(width: 12),
                _moreMenu(context, onSelected: releaseContentFocus),
                const SizedBox(width: 12),
                SettingsUserIcon(television: true, onNavigate: releaseContentFocus),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _moreMenu(BuildContext context, {required VoidCallback onSelected}) {
    final signedIn = ref.watch(userProvider.select((account) => account != null));
    final destination = widget.currentIndex < 0 ? null : widget.destinations.elementAtOrNull(widget.currentIndex);
    final contextualAction = destination?.floatingActionButton;
    return SyncPlayHomeEntry(
      builder: (menuContext, openRoom) => PopupMenuButton<VoidCallback>(
        tooltip: context.localized.moreOptions,
        icon: const Icon(Icons.more_horiz),
        onSelected: (action) {
          onSelected();
          action();
        },
        itemBuilder: (_) => [
          const PopupMenuItem(enabled: false, child: _TvHeaderClock()),
          for (final entry in widget.destinations)
            if (entry.route is! DashboardRoute && entry.route is! FavouritesRoute && entry.action != null)
              PopupMenuItem(value: () => entry.action!(), child: Text(entry.label)),
          if (contextualAction != null && (destination?.route is FavouritesRoute || destination?.route is SeerrRoute))
            PopupMenuItem(value: () => contextualAction.onPressed(), child: Text('${destination!.label} · ${contextualAction.title}')),
          if (signedIn)
            PopupMenuItem(value: () => showViewingHub(context), child: Text(hubTitle(context))),
          PopupMenuItem(value: () => showJmsGuide(context), child: Text(guideTitle(context))),
          PopupMenuItem(value: openRoom, child: Text(SyncPlayStrings.of(context).title)),
          if (signedIn)
            PopupMenuItem(value: () => showRemoteControlDialog(context), child: Text(RemoteControlStrings(context).title)),
        ],
      ),
    );
  }

  AdaptiveFab actionButton(BuildContext context) {
    return ((widget.currentIndex >= 0 && widget.currentIndex < widget.destinations.length)
            ? widget.destinations[widget.currentIndex].floatingActionButton
            : null) ??
        AdaptiveFab(
          context: context,
          title: context.localized.search,
          key: const Key("Search"),
          onPressed: () => context.router.navigate(LibrarySearchRoute()),
          child: const Icon(IconsaxPlusLinear.search_normal_1),
        );
  }
}

class _TvHeaderClock extends StatefulWidget {
  const _TvHeaderClock();

  @override
  State<_TvHeaderClock> createState() => _TvHeaderClockState();
}

class _TvHeaderClockState extends State<_TvHeaderClock> {
  late TimeOfDay _time;
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _time = TimeOfDay.now();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) {
      final time = TimeOfDay.now();
      if (time != _time) setState(() => _time = time);
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Text(
        MaterialLocalizations.of(context).formatTimeOfDay(_time, alwaysUse24HourFormat: true),
        key: const ValueKey('tv-header-clock'),
        style: Theme.of(context).textTheme.titleLarge?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w500,
              fontFeatures: const [FontFeature.tabularFigures()],
              shadows: const [Shadow(color: Colors.black87, blurRadius: 6)],
            ),
      );
}

void _focusTopBar() {
  final focused = topBarNode.focusedChild;
  if (focused != null && focused.canRequestFocus) {
    focused.requestFocus();
    return;
  }
  for (final descendant in topBarNode.descendants) {
    if (descendant.canRequestFocus && !descendant.skipTraversal) {
      descendant.requestFocus();
      return;
    }
  }
}

bool _focusFirstInContent() {
  for (final descendant in _contentScopeNode.descendants) {
    if (_usableContentFocus(descendant)) {
      descendant.requestFocus();
      return true;
    }
  }
  WidgetsBinding.instance.addPostFrameCallback((_) {
    for (final descendant in _contentScopeNode.descendants) {
      if (_usableContentFocus(descendant)) {
        descendant.requestFocus();
        return;
      }
    }
  });
  return false;
}

bool _usableContentFocus(FocusNode node) =>
    node is! FocusScopeNode && node.canRequestFocus && !node.skipTraversal && _isLaidOut(node) &&
    (ModalRoute.isCurrentOf(node.context!) ?? true);

class _TopBarTraversalPolicy extends ReadingOrderTraversalPolicy {
  _TopBarTraversalPolicy(this.contentGate) : super(requestFocusCallback: railAwareRequestFocus);
  final FocusNode contentGate;

  @override
  bool inDirection(FocusNode currentNode, TraversalDirection direction) {
    if (direction == TraversalDirection.up) {
      return false;
    }
    if (direction == TraversalDirection.down) {
      contentGate.descendantsAreFocusable = true;
      if (_lastContentFocus != null && _usableContentFocus(_lastContentFocus!)) {
        _lastContentFocus!.requestFocus();
        _lastContentFocus = null;
        return true;
      } else {
        _lastContentFocus = null;
        return _focusFirstInContent();
      }
    }
    if (direction == TraversalDirection.left || direction == TraversalDirection.right) {
      final isRtl = currentNode.context != null ? Directionality.of(currentNode.context!) == TextDirection.rtl : false;
      final isForward = direction == (isRtl ? TraversalDirection.left : TraversalDirection.right);
      final scope = currentNode.enclosingScope;
      if (scope == null) {
        return false;
      }

      final candidates = scope.traversalDescendants
          .where((n) => n.canRequestFocus && FocusTraversalGroup.maybeOfNode(n) == this && _isLaidOut(n))
          .toList();

      if (candidates.isEmpty) return false;

      final sorted = sortDescendants(candidates, currentNode).toList();

      var index = sorted.indexOf(currentNode);
      if (index == -1) {
        index = isForward ? -1 : sorted.length;
      }

      final nextIndex = isForward ? index + 1 : index - 1;

      if (nextIndex < 0 || nextIndex >= sorted.length) {
        return true;
      }

      final next = sorted[nextIndex];
      requestFocusCallback(next);
      final context = next.context;
      final switchingTab = context?.findAncestorWidgetOfExactType<TvNavigationTabs>() != null;
      // Late-loading shelves can claim focus. Only Down or activating a header utility releases the gate.
      if (switchingTab) {
        context!.findAncestorWidgetOfExactType<TextButton>()?.onPressed?.call();
      }
      return true;
    }
    return super.inDirection(currentNode, direction);
  }
}

bool _isLaidOut(FocusNode node) {
  if (node.context == null || node.context?.mounted != true) return false;
  final ro = node.context?.findRenderObject();
  return ro is RenderBox && ro.hasSize;
}
