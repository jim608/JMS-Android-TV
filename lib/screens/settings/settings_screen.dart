import 'package:jms/widgets/shared/viewing_hub.dart';
import 'package:jms/widgets/shared/jms_guide.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:iconsax_plus/iconsax_plus.dart';

import 'package:jms/providers/arguments_provider.dart';
import 'package:jms/providers/auth_provider.dart';
import 'package:jms/providers/settings/home_settings_provider.dart';
import 'package:jms/providers/update_provider.dart';
import 'package:jms/providers/user_provider.dart';
import 'package:jms/routes/auto_router.gr.dart';
import 'package:jms/screens/settings/quick_connect_window.dart';
import 'package:jms/screens/settings/settings_list_tile.dart';
import 'package:jms/screens/settings/settings_scaffold.dart';
import 'package:jms/screens/shared/default_alert_dialog.dart';
import 'package:jms/screens/shared/jms_icon.dart';
import 'package:jms/screens/shared/media/tv_slider_banner.dart';
import 'package:jms/theme/tv_palette.dart';
import 'package:jms/util/adaptive_layout/adaptive_layout.dart';
import 'package:jms/util/jms_smooth_scroll.dart';
import 'package:jms/util/localization_helper.dart';
import 'package:jms/util/theme_extensions.dart';
import 'package:jms/util/window_actions.dart';
import 'package:jms/widgets/shared/tab_back_gesture.dart';

@RoutePage()
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<ConsumerStatefulWidget> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final scrollController = JmsSmoothScrollController();
  final minVerticalPadding = 20.0;
  late LayoutMode lastAdaptiveLayout = AdaptiveLayout.layoutModeOf(context);

  @override
  Widget build(BuildContext context) {
    final classic = ref.watch(classicInterfaceProvider);
    final cinematic = ref.watch(modernTvInterfaceProvider);
    final tabs = AutoTabsRouter(
      builder: (context, content) {
        _selectDefaultDesktopTab(context);
        final singleLayout = AdaptiveLayout.layoutModeOf(context) == LayoutMode.single;
        return PopScope(
          canPop: context.tabsRouter.activeIndex == 0 || AdaptiveLayout.layoutModeOf(context) == LayoutMode.dual,
          onPopInvokedWithResult: (didPop, result) {
            if (!didPop) {
              context.tabsRouter.setActiveIndex(0);
            }
          },
          child: singleLayout
              ? _singlePane(context, classic, cinematic, content)
              : LayoutBuilder(
                  builder: (context, constraints) {
                    final categoryWidth = constraints.maxWidth * 0.4;
                    final categories = _leftPane(context, classic, cinematic);
                    final page = Padding(
                      padding: EdgeInsets.only(left: MediaQuery.paddingOf(context).left),
                      child: content,
                    );
                    return Row(
                      mainAxisSize: MainAxisSize.max,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: cinematic ? 20 : 0,
                      children: [
                        SizedBox(
                          width: cinematic
                              ? (constraints.maxWidth * 0.29).clamp(220.0, 320.0)
                              : classic
                              ? categoryWidth
                              : categoryWidth.clamp(0.0, AdaptiveLayout.of(context).sideBarWidth + 336),
                          child: cinematic ? _cinematicPanel(context, categories) : categories,
                        ),
                        Expanded(child: cinematic ? _cinematicPanel(context, page) : page),
                      ],
                    );
                  },
                ),
        );
      },
    );
    if (!cinematic) return tabs;

    final theme = Theme.of(context);
    final inset = TVSliderBanner.contentInset(MediaQuery.sizeOf(context).width);
    return TvSettingsStyle(
      child: Theme(
        data: theme.copyWith(
          colorScheme: theme.colorScheme.copyWith(
            primary: TvPalette.accent,
            onPrimary: TvPalette.canvas,
            primaryContainer: const Color(0xFF263E45),
            onPrimaryContainer: const Color(0xFFCAF4F8),
            secondaryContainer: const Color(0xFF2B3944),
            onSecondaryContainer: const Color(0xFFDCECF5),
            surface: const Color(0xFF13171D),
            surfaceContainer: TvPalette.panel,
            surfaceContainerLow: const Color(0xFF1F262F),
            surfaceContainerHighest: const Color(0xFF303942),
            onSurface: Colors.white,
            onSurfaceVariant: TvPalette.muted,
            outline: const Color(0xFF88939D),
            outlineVariant: const Color(0xFF343C46),
          ),
          focusColor: const Color(0x26FFFFFF),
        ),
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
              colors: [TvPalette.panel, TVSliderBanner.canvasColor],
            ),
          ),
          child: Padding(
            padding: EdgeInsets.fromLTRB(inset, AdaptiveLayout.of(context).topBarHeight + 12, inset, 20),
            child: tabs,
          ),
        ),
      ),
    );
  }

  Widget _singlePane(BuildContext context, bool classic, bool cinematic, Widget content) {
    final panes = Stack(
      children: [
        _leftPane(context, classic, cinematic),
        TabBackGesture(
          enabled: context.tabsRouter.activeIndex != 0,
          onBack: () => context.tabsRouter.setActiveIndex(0),
          child: content,
        ),
      ],
    );
    return cinematic ? _cinematicPanel(context, panes) : Card(elevation: 0, child: panes);
  }

  Widget _cinematicPanel(BuildContext context, Widget child) => Material(
    color: context.colors.surface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(20),
      side: BorderSide(color: context.colors.outlineVariant),
    ),
    clipBehavior: Clip.antiAlias,
    child: child,
  );

  void _selectDefaultDesktopTab(BuildContext context) {
    if (AdaptiveLayout.layoutModeOf(context) != LayoutMode.dual || context.tabsRouter.activeIndex != 0) return;

    // Switch after the scheduler is idle so lazy tab loading and router notification stay in sync.
    WidgetsBinding.instance.endOfFrame.then((_) {
      if (context.mounted &&
          AdaptiveLayout.layoutModeOf(context) == LayoutMode.dual &&
          context.tabsRouter.activeIndex == 0) {
        context.tabsRouter.setActiveIndex(1);
      }
    });
  }

  IconData get deviceIcon {
    if (AdaptiveLayout.of(context).isDesktop) {
      return IconsaxPlusLinear.monitor;
    }
    switch (AdaptiveLayout.viewSizeOf(context)) {
      case ViewSize.phone:
        return IconsaxPlusLinear.mobile;
      case ViewSize.tablet:
        return IconsaxPlusLinear.monitor;
      case ViewSize.desktop:
        return IconsaxPlusLinear.monitor;
      case ViewSize.television:
        return IconsaxPlusLinear.mirroring_screen;
    }
  }

  Widget _leftPane(BuildContext context, bool classic, bool cinematic) {
    void navigateTo(PageRouteInfo route) => context.tabsRouter.navigate(route);

    bool containsRoute(PageRouteInfo route) =>
        AdaptiveLayout.layoutModeOf(context) == LayoutMode.dual && context.tabsRouter.current.name == route.routeName;

    final quickConnectAvailable = ref.watch(
      userProvider.select((value) => value?.serverConfiguration?.quickConnectAvailable ?? false),
    );

    final newRelease = kIsWeb ? null : ref.watch(updateProvider.select((value) => value.latestRelease));

    final hasNewUpdate = ref.watch(hasNewUpdateProvider);

    final isAdmin = ref.watch(userProvider.select((value) => value?.policy?.isAdministrator ?? false));

    Widget? categoryIndicator(bool selected) => classic
        ? null
        : Icon(
            selected ? Icons.check_rounded : Icons.chevron_right,
            size: 20,
            color: selected ? context.colors.primary : context.colors.onSurfaceVariant,
          );

    Widget category(
      PageRouteInfo route,
      String label, {
      String? description,
      IconData? icon,
      Widget? leading,
      bool autoFocus = false,
    }) {
      final selected = containsRoute(route);
      final tile = SettingsListTile(
        label: Text(label),
        subLabel: classic || description == null
            ? null
            : Text(
                description,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: context.colors.onSurfaceVariant),
              ),
        icon: icon,
        leading: leading,
        trailing: categoryIndicator(selected),
        autoFocus: autoFocus,
        selected: selected,
        onTap: () => navigateTo(route),
      );
      return classic
          ? tile
          : MergeSemantics(
              child: Semantics(button: true, selected: selected, child: tile),
            );
    }

    final categories = [
      category(
        const ClientSettingsRoute(),
        context.localized.general,
        description: context.localized.settingsClientDesc,
        autoFocus: true,
        icon: deviceIcon,
      ),
      if (isAdmin)
        SettingsListTile(
          label: Text(context.localized.controlPanel),
          subLabel: Text(context.localized.controlPanelDesc),
          selected: containsRoute(const ControlPanelSelectionRoute()),
          icon: IconsaxPlusLinear.chart_3,
          trailing: categoryIndicator(containsRoute(const ControlPanelSelectionRoute())),
          onTap: () => const ControlPanelSelectionRoute().navigate(context),
        ),
      category(
        const ProfileSettingsRoute(),
        context.localized.settingsProfileTitle,
        description: context.localized.settingsProfileDesc,
        icon: IconsaxPlusLinear.security_user,
      ),
      category(
        const PlayerSettingsRoute(),
        context.localized.settingsPlayerTitle,
        description: context.localized.settingsPlayerDesc,
        icon: IconsaxPlusLinear.video_play,
      ),
      category(
        const AboutSettingsRoute(),
        context.localized.about,
        leading: JmsIconOutlined(size: 24, color: context.colors.onSurfaceVariant),
      ),
    ];

    return Padding(
      padding: EdgeInsetsDirectional.only(start: cinematic ? 0 : AdaptiveLayout.of(context).sideBarWidth),
      child: Container(
        color: cinematic ? null : context.colors.surface,
        child: SettingsScaffold(
          label: context.localized.settings,
          scrollController: scrollController,
          showBackButtonNested: AdaptiveLayout.inputDeviceOf(context) != InputDevice.dPad,
          showUserIcon: !cinematic,
          items: [
            if (hasNewUpdate && newRelease != null) ...[
              Card(
                color: context.colors.secondaryContainer,
                child: SettingsListTile(
                  label: Text(context.localized.newReleaseFoundTitle(newRelease.version)),
                  subLabel: Text(context.localized.newUpdateFoundOnGithub),
                  icon: IconsaxPlusLinear.information,
                  onTap: () => navigateTo(const AboutSettingsRoute()),
                ),
              ),
              const SizedBox(height: 8),
            ],
            if (cinematic)
              ...categories
            else if (classic) ...[
              ...categories,
              const FractionallySizedBox(widthFactor: 0.25, child: Divider()),
            ] else
              Card.filled(
                margin: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                clipBehavior: Clip.antiAlias,
                child: Column(children: categories),
              ),
            SettingsListTile(
              label: Text(hubTitle(context)),
              icon: Icons.calendar_month_outlined,
              onTap: () => showViewingHub(context),
            ),
            SettingsListTile(
              label:Text(guideTitle(context)),
              icon:Icons.help_outline_rounded,
              onTap:()=>showJmsGuide(context),
            ),
            if (quickConnectAvailable)
              SettingsListTile(
                label: Text(context.localized.settingsQuickConnectTitle),
                icon: IconsaxPlusLinear.password_check,
                onTap: () => openQuickConnectDialog(context),
              ),
            if (ref.watch(argumentsStateProvider.select((value) => value.htpcMode)))
              SettingsListTile(
                label: Text(context.localized.exitFladderTitle),
                icon: IconsaxPlusLinear.close_square,
                onTap: () async {
                  showDefaultAlertDialog(
                    context,
                    context.localized.exitFladderTitle,
                    context.localized.exitFladderDesc,
                    (context) async {
                      if (AdaptiveLayout.of(context).isDesktop) {
                        await quitApplication(context);
                      } else {
                        SystemNavigator.pop();
                      }
                    },
                    context.localized.close,
                    (context) => context.pop(),
                    context.localized.cancel,
                  );
                },
              ),
            SettingsListTile(
              label: Text(context.localized.switchUser),
              icon: IconsaxPlusLinear.arrow_swap_horizontal,
              contentColor: classic ? Colors.greenAccent : context.colors.primary,
              onTap: () async {
                await ref.read(userProvider.notifier).logoutUser();
                context.router.replaceAll([LoginRoute()]);
              },
            ),
            SettingsListTile(
              label: Text(context.localized.logout),
              icon: IconsaxPlusLinear.logout,
              contentColor: Theme.of(context).colorScheme.error,
              onTap: () {
                final user = ref.read(userProvider);
                showDialog(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: Text(context.localized.logoutUserPopupTitle(user?.name ?? "")),
                    scrollable: true,
                    content: Text(
                      context.localized.logoutUserPopupContent(user?.name ?? "", user?.credentials.url ?? ""),
                    ),
                    actions: [
                      ElevatedButton(onPressed: () => Navigator.pop(context), child: Text(context.localized.cancel)),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom().copyWith(
                          iconColor: WidgetStatePropertyAll(Theme.of(context).colorScheme.onErrorContainer),
                          foregroundColor: WidgetStatePropertyAll(Theme.of(context).colorScheme.onErrorContainer),
                          backgroundColor: WidgetStatePropertyAll(Theme.of(context).colorScheme.errorContainer),
                        ),
                        onPressed: () async {
                          await ref.read(authProvider.notifier).logOutUser();
                          if (context.mounted) {
                            context.router.replaceAll([LoginRoute()]);
                          }
                        },
                        child: Text(context.localized.logout),
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
