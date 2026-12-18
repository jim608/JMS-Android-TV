import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:chopper/chopper.dart' show Response;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jms/providers/shared_provider.dart';
import 'package:jms/jellyfin/jellyfin_open_api.swagger.dart' as jellyfin;
import 'package:jms/l10n/generated/app_localizations.dart';
import 'package:jms/localization_delegates.dart';
import 'package:jms/models/account_model.dart';
import 'package:jms/models/credentials_model.dart';
import 'package:jms/models/item_base_model.dart';
import 'package:jms/models/items/movie_model.dart';
import 'package:jms/models/settings/home_settings_model.dart';
import 'package:jms/theme/tv_palette.dart';
import 'package:jms/models/settings/client_settings_model.dart';
import 'package:jms/models/views_model.dart';
import 'package:jms/providers/api_provider.dart';
import 'package:jms/providers/connectivity_provider.dart';
import 'package:jms/providers/dashboard_mode_provider.dart';
import 'package:jms/providers/dashboard_provider.dart';
import 'package:jms/models/library_search/tv_library_section.dart';
import 'package:jms/providers/jellyfin_websocket_provider.dart';
import 'package:jms/providers/music_dashboard_provider.dart';
import 'package:jms/providers/playlist_provider.dart';
import 'package:jms/providers/settings/client_settings_provider.dart';
import 'package:jms/providers/settings/home_settings_provider.dart';
import 'package:jms/providers/syncplay_provider.dart';
import 'package:jms/providers/update_provider.dart';
import 'package:jms/providers/user_provider.dart';
import 'package:jms/providers/video_player_provider.dart';
import 'package:jms/providers/views_provider.dart';
import 'package:jms/routes/auto_router.gr.dart';
import 'package:jms/screens/dashboard/dashboard_screen.dart';
import 'package:jms/screens/dashboard/music_dashboard_screen.dart';
import 'package:jms/screens/home_screen.dart';
import 'package:jms/screens/shared/user_icon.dart';
import 'package:jms/screens/video_player/components/syncplay_dialog.dart';
import 'package:jms/services/syncplay/syncplay_models.dart';
import 'package:jms/util/adaptive_layout/adaptive_layout.dart';
import 'package:jms/util/adaptive_layout/adaptive_layout_model.dart';
import 'package:jms/util/poster_defaults.dart';
import 'package:jms/util/string_extensions.dart';
import 'package:jms/widgets/navigation_scaffold/components/collapse_button.dart';
import 'package:jms/widgets/navigation_scaffold/components/destination_model.dart';
import 'package:jms/widgets/navigation_scaffold/components/navigation_button.dart';
import 'package:jms/widgets/navigation_scaffold/components/side_navigation_bar.dart';
import 'package:jms/widgets/navigation_scaffold/components/syncplay_navigation_button.dart';
import 'package:jms/widgets/navigation_scaffold/components/top_navigation_bar.dart';
import 'package:jms/widgets/navigation_scaffold/components/tv_navigation_tabs.dart';
import 'package:jms/widgets/navigation_scaffold/navigation_scaffold.dart';
import 'package:jms/widgets/shared/controller_navigation.dart';
import 'package:jms/widgets/shared/syncplay_home_entry.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iconsax_plus/iconsax_plus.dart';
import 'package:cached_network_image/cached_network_image.dart';

final _account = AccountModel(
  name: 'Synthetic navigation fixture',
  id: '44444444444444444444444444444444',
  avatar: '',
  lastUsed: DateTime.utc(2026),
  credentials: CredentialsModel(
    url: 'https://fixture.example.invalid',
    token: 'synthetic-only',
    serverId: '55555555555555555555555555555555',
    deviceId: 'synthetic-device',
  ),
  policy: const jellyfin.UserPolicy(
    authenticationProviderId: 'fixture',
    passwordResetProviderId: 'fixture',
    syncPlayAccess: jellyfin.SyncPlayUserAccessType.joingroups,
  ),
);

class _User extends User {
  _User(this.signedIn);
  final bool signedIn;
  @override
  AccountModel? build() => signedIn ? _account : null;
  @override
  Future<Response<AccountModel>?> updateInformation() async => null;
}

class _HomeEditorUser extends _User {
  _HomeEditorUser() : super(true);

  @override
  AccountModel build() => _account.copyWith(userSettings: UserSettings());

  @override
  Future<Response<dynamic>> updateCustomConfig(UserSettings settings) async =>
      Response(http.Response('', 200), null);
}

class _Views extends ViewsNotifier {
  _Views(super.ref);
  @override
  Future<ViewsModel?> fetchViews() async => state;
}

class _Dashboard extends DashboardNotifier {
  _Dashboard(super.ref);

  void loadFilms() {
    final films = List.generate(8, (i) => MovieModel.fromBaseDto(
      jellyfin.BaseItemDto(id: '$i', name: 'Feature $i', type: jellyfin.BaseItemKind.movie),
      null,
    ));
    state = state.copyWith(resumeVideo: films, nextUp: films, loadedSections: DashboardSorting.values.toSet());
  }

  @override
  Future<void> fetchNextUpAndResume() async {}

  @override
  Future<void> refreshDashboard() async {}
}

class _Music extends MusicDashboardNotifier {
  _Music(super.ref);
  @override
  Future<void> fetchMusicHome({bool silent = false}) async {}
}

class _Playlist extends PlaylistNotifier {
  _Playlist(super.ref);
  @override
  Future<void> setItems(List<ItemBaseModel> items) async {}
}

class _Client extends ClientSettingsNotifier {
  _Client(super.ref, bool expanded, bool television) {
    applyRestoredSettings(state.copyWith(
      expandSideBar: expanded,
      useTVExpandedLayout: television,
      backgroundImage: BackgroundType.disabled,
      enableBlurEffects: false,
    ));
  }
  @override
  void update(Function(ClientSettingsModel current) value) =>
      applyRestoredSettings(value(state));
}

class _Room extends SyncPlayNotifier {
  _Room(super.ref, this.signedIn);
  final bool signedIn;
  int permissionReads = 0;
  int joins = 0, cancels = 0;
  int? ticket;
  Completer<void>? cancelGate;
  @override
  Future<void> refreshPermission() async {
    permissionReads++;
  }

  @override
  bool get permissionKnown => true;
  @override
  bool get canJoinFromHome => signedIn;
  @override
  int? beginHomeJoin(String code) {
    ticket = ++joins;
    state = const SyncPlayViewState(busy: true, preparingPlayback: true);
    return ticket;
  }

  @override
  Future<void> cancelHomeJoin(int expected) async {
    if (ticket != expected) return;
    cancels++;
    ticket = null;
    await cancelGate?.future;
    state = const SyncPlayViewState();
  }

  void lateReady(int expected) {
    state = SyncPlayViewState(
      readyHomeJoin: expected,
      room: SyncPlayControllerState(
        status: SyncPlayStatus.joined,
        group: SyncPlayGroup(
          groupId: '11111111111111111111111111111111',
          groupName: 'JMS-123456',
          participants: const ['Fixture'],
          lastUpdatedAt: DateTime.utc(2026),
        ),
      ),
    );
  }
}

void main() {
  Future<ProviderContainer> dashboard(
    WidgetTester tester, {
    Size size = const Size(1280, 800),
    bool expanded = false,
    bool music = false,
    bool rtl = false,
    bool phone = false,
    bool television = false,
    bool controller = false,
    FocusNode? contentFocus,
    FocusNode? favoriteCardFocus,
    bool signedIn = true,
    bool editing = false,
    double textScale = 1,
    bool? classic,
    bool modernTv = false,
    bool realTvDashboard = false,
    Locale locale = const Locale('en'),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(const MethodChannel('window_manager'),
        (call) async => call.method.startsWith('is') ? false : null);
    addTearDown(() => messenger.setMockMethodCallHandler(
        const MethodChannel('window_manager'), null));
    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(await SharedPreferences.getInstance()),
      if (modernTv || realTvDashboard) modernTvInterfaceProvider.overrideWithValue(true),
      if (classic != null) classicInterfaceProvider.overrideWithValue(classic),
      userProvider.overrideWith(() => editing ? _HomeEditorUser() : _User(signedIn)),
      jellyfinWebSocketProvider.overrideWith((_) => const Stream.empty()),
      viewsProvider.overrideWith((ref) => _Views(ref)),
      dashboardProvider.overrideWith((ref) => _Dashboard(ref)),
      musicDashboardProvider.overrideWith((ref) => _Music(ref)),
      musicDashboardModeProvider.overrideWith((ref) => music),
      playlistProvider.overrideWith((ref) => _Playlist(ref)),
      clientSettingsProvider
          .overrideWith((ref) => _Client(ref, expanded, television)),
      offlineStateProvider.overrideWithValue(false),
      hasNewUpdateProvider.overrideWithValue(false),
      syncPlayProvider.overrideWith((ref) => _Room(ref, signedIn)),
      jellyApiProvider.overrideWith(
          () => throw StateError('No HTTP in navigation fixture')),
      videoPlayerProvider.overrideWith((ref) =>
          throw StateError('Home navigation must not initialize a player')),
    ]);
    final controllers = {
      for (final tab in HomeTabs.values) tab: ScrollController()
    };
    final destinations = [
      for (final tab in HomeTabs.values)
        DestinationModel(
          label: tab.name,
          route: switch (tab) {
            HomeTabs.dashboard => const DashboardRoute(),
            HomeTabs.library => const LibraryRoute(),
            HomeTabs.favorites => const FavouritesRoute(),
            _ => null,
          },
          icon: Icon(tab.icon),
          selectedIcon: Icon(tab.selectedIcon),
          action: () {},
        ),
    ];
    final observer = ControllerFocusObserver(enabled: () => true);
    final router = RootStackRouter.build(routes: [
      if (modernTv)
        NamedRouteDef(
          name: HomeRoute.name,
          path: '/',
          builder: (_, _) => AutoRouter(
            inheritNavigatorObservers: false,
            navigatorObservers: () => [ControllerFocusObserver(enabled: () => true)],
            builder: (context, child) => NavigationScaffold(
              currentRouteName: context.router.current.name,
              destinations: destinations,
              nestedChild: child,
            ),
          ),
          children: [
            NamedRouteDef(
              name: DashboardRoute.name,
              path: '',
              builder: (_, _) => Focus(focusNode: contentFocus, child: const Text('dashboard content')),
            ),
            NamedRouteDef(
              name: LibrarySearchRoute.name,
              path: 'library',
              builder: (context, data) {
                final key = data.argsAs<LibrarySearchRouteArgs>().key as ValueKey;
                final type = (key.value as Enum).name;
                return Center(child: TextButton(key: ValueKey(type), autofocus: true,
                    onPressed: () => context.router.push(DetailsRoute(id: type)), child: Text(type)));
              },
            ),
            NamedRouteDef(
              name: FavouritesRoute.name,
              path: 'favourites',
              builder: (_, _) => TextButton(
                autofocus: true,
                onPressed: () {},
                focusNode: favoriteCardFocus,
                child: const Text('favorite card'),
              ),
            ),
            NamedRouteDef(name: DetailsRoute.name, path: 'details', builder: (context, _) =>
              Center(child: TextButton(onPressed: () => context.router.maybePop(), child: const Text('Back to category')))),
            NamedRouteDef(name: SettingsRoute.name, path: 'settings', builder: (_, _) => const Text('settings content')),
            NamedRouteDef(
                name: ClientSettingsRoute.name,
                path: 'client-settings',
                builder: (_, _) => const Text('settings content')),
          ],
        )
      else
        NamedRouteDef(
          name: DashboardRoute.name,
          path: '/',
          builder: (context, data) => NavigationScaffold(
            currentRouteName: DashboardRoute.name,
            destinations: destinations,
              nestedChild: contentFocus == null
                  ? const DashboardScreen()
                  : Focus(focusNode: contentFocus, child: const DashboardScreen()),
          ),
        ),
    ]);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      router.dispose();
      container.dispose();
      for (final scroll in controllers.values) {
        scroll.dispose();
      }
    });
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        routerConfig: router.config(navigatorObservers: () => [observer]),
        locale: locale,
        localizationsDelegates: JmsLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            padding: EdgeInsets.only(top: phone ? 24 : 35),
            viewPadding: EdgeInsets.only(top: phone ? 24 : 35),
          ),
          child: Directionality(
            textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
            child: AdaptiveLayout(
              data: AdaptiveLayoutModel(
              viewSize: television
                  ? ViewSize.television
                  : phone
                      ? ViewSize.phone
                      : ViewSize.tablet,
                layoutMode: phone || size.width < 960
                    ? LayoutMode.single
                    : LayoutMode.dual,
                inputDevice: controller
                    ? InputDevice.dPad
                    : phone
                        ? InputDevice.touch
                        : InputDevice.pointer,
                controllerMode: controller,
                platform:
                    phone ? TargetPlatform.android : TargetPlatform.windows,
                isDesktop: !phone,
                posterDefaults: const PosterDefaults(size: 240, ratio: 0.55),
                controller: controllers,
                sideBarWidth: 0,
                topBarHeight: 0,
                statusBarHeight: 0,
              ),
              child: ControllerNavigation(
                onBack: () => router.maybePopTop(),
                child: child!,
              ),
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(modernTv ? find.text('dashboard content') : find.byType(DashboardScreen), findsOneWidget);
    expect(find.byType(MusicDashboardScreen),
        music ? findsOneWidget : findsNothing);
    return container;
  }

  testWidgets('TV keeps the artwork visible at rest and shields navigation while scrolling', (tester) async {
    final container = await dashboard(
      tester,
      size: const Size(1280, 720),
      television: true,
      controller: true,
      realTvDashboard: true,
    );
    (container.read(dashboardProvider.notifier) as _Dashboard).loadFilms();
    await tester.pumpAndSettle();
    final background = find.byWidgetPredicate(
      (w) => w is DecoratedBox && w.decoration == TvPalette.pinnedBarBackground,
    );
    final feed = find.descendant(of: find.byType(DashboardScreen), matching: find.byType(CustomScrollView)).first;
    final scroll = tester.widget<CustomScrollView>(feed).controller!;
    expect(background, findsNothing);
    expect(scroll.position.maxScrollExtent, greaterThan(0));
    scroll.jumpTo(scroll.position.maxScrollExtent / 2);
    await tester.pumpAndSettle();
    expect(background, findsOneWidget);
    expect(tester.getRect(background).bottom, greaterThanOrEqualTo(tester.getRect(find.byType(TvNavigationTabs)).bottom));
    scroll.jumpTo(0);
    await tester.pumpAndSettle();
    expect(background, findsNothing);
  });

  Finder entry() => find.byType(SyncPlayNavigationButton).hitTestable();
  for (final classic in [false, true]) {
    for (final phone in [false, true]) {
      testWidgets('selected destination uses the chosen style: classic=$classic, drawer=$phone', (tester) async {
        await dashboard(tester, classic: classic, expanded: true, phone: phone,
            size: phone ? const Size(390, 844) : const Size(1280, 800));
        if (phone) {
          await tester.tap(find.byIcon(IconsaxPlusLinear.menu));
          await tester.pumpAndSettle();
        }
        final active = find.byWidgetPredicate((widget) =>
            widget is NavigationButton && widget.selected && widget.label == HomeTabs.dashboard.name).hitTestable();
        expect(active, findsOneWidget);
        final scheme = Theme.of(tester.element(active)).colorScheme;
        final tile = tester.widget<AnimatedContainer>(
          find.descendant(of: active, matching: find.byType(AnimatedContainer)).first,
        );
        expect((tile.decoration! as BoxDecoration).color, classic ? scheme.primary : scheme.primaryContainer);
        final label = find.descendant(of: active, matching: find.text(HomeTabs.dashboard.name));
        expect(DefaultTextStyle.of(tester.element(label)).style.color,
            classic ? scheme.onPrimary : scheme.onPrimaryContainer);
        final avatars = find.byType(UserIcon);
        expect(find.descendant(of: avatars, matching: find.byType(CachedNetworkImage)), findsNothing);
        expect(find.descendant(of: avatars, matching: find.text(_account.name.getInitials())), findsWidgets);
      });
    }
  }
  testWidgets('a narrow touch screen can reorder and hide home rows without losing the editor', (tester) async {
    final container = await dashboard(tester,
        phone: true, size: const Size(320, 640), classic: false, editing: true, textScale: 1.3);
    await tester.tap(find.text('Customize Home').hitTestable());
    await tester.pumpAndSettle();
    final live = find.byKey(const ValueKey(DashboardSorting.liveTV));
    final down = find.descendant(of: live, matching: find.byTooltip('Move down'));
    await tester.tap(down.hitTestable());
    await tester.pumpAndSettle();
    Map<DashboardSorting, bool> rows() => container.read(userProvider)!.userSettings!.dashboardSorting;
    expect(rows().keys.toList()[1], DashboardSorting.liveTV);
    final check = find.descendant(of: live, matching: find.byType(Checkbox));
    await tester.tap(check.hitTestable());
    await tester.pumpAndSettle();
    expect(rows()[DashboardSorting.liveTV], isFalse);
    expect(rows().keys.toList()[1], DashboardSorting.liveTV);
    await tester.tap(find.text('Done').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('Customize Home'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  Finder entryInk() =>
      find.descendant(of: entry(), matching: find.byType(InkWell)).first;

  for (final (locale, anime, series) in const [
    (Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'), '動漫', '影集'),
    (Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hans'), '动漫', '剧集'),
  ]) {
    testWidgets('TV category tabs follow ${locale.toLanguageTag()}', (tester) async {
      await dashboard(tester, modernTv: true, television: true, controller: true, locale: locale);
      expect(find.text(anime), findsOneWidget);
      expect(find.text(series), findsOneWidget);
    });
  }

  testWidgets('TV remote can return from Series to Home and a pointer can hover between tabs', (tester) async {
    final contentFocus = FocusNode();
    addTearDown(contentFocus.dispose);
    await dashboard(tester,
        modernTv: true, television: true, controller: true, size: const Size(960, 540), contentFocus: contentFocus);
    contentFocus.requestFocus();
    await tester.pump();
    Future<void> move(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }

    void expectFocused(String label) {
      expect(FocusManager.instance.primaryFocus!.rect.contains(tester.getCenter(find.text(label))), isTrue,
          reason: 'Focus should stay on $label');
    }

    await move(LogicalKeyboardKey.arrowUp);
    await move(LogicalKeyboardKey.arrowRight);
    await move(LogicalKeyboardKey.arrowRight);
    expectFocused('Anime');
    await move(LogicalKeyboardKey.arrowRight);
    expectFocused('Series');
    await move(LogicalKeyboardKey.arrowLeft);
    expectFocused('Anime');
    await move(LogicalKeyboardKey.arrowLeft);
    expectFocused('Movies');
    await move(LogicalKeyboardKey.arrowLeft);
    expect(find.text('dashboard content'), findsOneWidget);
    expectFocused('Home');
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    for (final label in ['Series', 'Home']) {
      await mouse.moveTo(tester.getCenter(find.text(label)));
      await tester.pumpAndSettle();
      expectFocused(label);
      expect(find.text(label == 'Home' ? 'dashboard content' : 'series'), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('modern TV account avatar stays visible and opens settings with the controller', (tester) async {
    final favoriteCardFocus = FocusNode();
    addTearDown(favoriteCardFocus.dispose);
    await dashboard(tester,
        modernTv: true,
        television: true,
        controller: true,
        size: const Size(960, 540),
        favoriteCardFocus: favoriteCardFocus);
    final avatar = find.byKey(const ValueKey('tv-account-avatar'));
    final more = find.byIcon(Icons.more_horiz);
    final account = find.descendant(of: avatar, matching: find.byType(UserIcon));
    expect(account, findsOneWidget);
    expect(tester.widget<UserIcon>(account).user, _account);
    expect(tester.getCenter(avatar).dx, greaterThan(tester.getCenter(more).dx));
    final avatarFocus = topBarNode.traversalDescendants
        .singleWhere((node) => node.rect.contains(tester.getCenter(avatar)));
    await tester.tap(find.widgetWithText(TextButton, 'Home'));
    await tester.pumpAndSettle();
    for (var step = 0; step < 7; step++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(topBarNode.hasFocus, isTrue, reason: 'Right step ${step + 1}');
    }
    expect(find.text('favorite card'), findsOneWidget);
    favoriteCardFocus.requestFocus();
    await tester.pump();
    expect(FocusManager.instance.primaryFocus, same(avatarFocus));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus, isNot(same(avatarFocus)));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus, same(avatarFocus));
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('settings content'), findsOneWidget);
    expect(account, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('modern TV tabs use filtered library routes and return focus to content', (tester) async {
    final contentFocus = FocusNode();
    addTearDown(contentFocus.dispose);
    await dashboard(tester,
        modernTv: true, television: true, controller: true, size: const Size(960, 540), contentFocus: contentFocus);
    contentFocus.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(topBarNode.hasFocus, isTrue);
    final home = find.widgetWithText(TextButton, 'Home');
    expect(FocusManager.instance.primaryFocus!.rect.contains(tester.getCenter(home)), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    final movieFocus = FocusManager.instance.primaryFocus!;
    expect(topBarNode.hasFocus, isTrue);
    expect(movieFocus.rect.contains(tester.getCenter(find.text('Movies'))), isTrue);
    expect(find.text('movie'), findsOneWidget);
    final router = tester.element(find.byType(TvNavigationTabs)).router;
    expect(router.stackData.map((data) => data.name), [DashboardRoute.name, LibrarySearchRoute.name]);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus!.rect.contains(tester.getCenter(find.text('movie'))), isTrue);
    final selectedCard = FocusManager.instance.primaryFocus;
    expect(selectedCard?.context?.findAncestorWidgetOfExactType<TextButton>()?.key, const ValueKey('movie'),
        reason: 'Content focus should be on the selected card: $selectedCard');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(router.current.name, DetailsRoute.name);
    expect(find.byType(TvNavigationTabs), findsNothing);
    await tester.tap(find.text('Back to category'));
    await tester.pumpAndSettle();
    expect(find.byType(TvNavigationTabs), findsOneWidget);
    expect(FocusManager.instance.primaryFocus, same(selectedCard));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus, same(movieFocus));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(find.text('anime'), findsOneWidget);
    expect(tester.widget<TvNavigationTabs>(find.byType(TvNavigationTabs)).selectedTab, const ValueKey(TvLibrarySection.anime));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(find.text('series'), findsOneWidget);
    expect(topBarNode.hasFocus, isTrue);
    expect(tester.widget<TvNavigationTabs>(find.byType(TvNavigationTabs)).selectedTab, const ValueKey(TvLibrarySection.series));
    expect(router.stackData.length, 2);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(find.text('series'), findsOneWidget);
    expect(router.stackData.length, 2);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('dashboard content'), findsOneWidget);
    expect(router.stackData.length, 1);
    expect(tester.widget<TvNavigationTabs>(find.byType(TvNavigationTabs)).currentIndex, 0);
    if (topBarNode.hasFocus) {
      expect(FocusManager.instance.primaryFocus!.rect.contains(tester.getCenter(home)), isTrue);
    }
    expect(find.descendant(of: find.byType(TvNavigationTabs), matching: find.byType(TextButton)), findsNWidgets(5));
    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    expect(find.text(HomeTabs.library.name), findsOneWidget);
    final room = find.text(SyncPlayStrings.of(tester.element(find.byType(TvNavigationTabs))).title);
    expect(room, findsOneWidget);
    await tester.tap(room);
    await tester.pumpAndSettle();
    expect(find.byType(SyncPlayDialog), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('Android TV home Back asks to exit and defaults to Cancel', (tester) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    var exits = 0;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'SystemNavigator.pop') exits++;
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));

    final contentFocus = FocusNode();
    addTearDown(contentFocus.dispose);
    await dashboard(
      tester,
      modernTv: true,
      television: true,
      controller: true,
      size: const Size(960, 540),
      contentFocus: contentFocus,
      locale: const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
    );
    contentFocus.requestFocus();
    await tester.pump();
    exits = 0;

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    final dialog = find.byType(AlertDialog);
    final cancel = find.descendant(of: dialog, matching: find.byType(ElevatedButton)).first;
    expect(dialog, findsOneWidget);
    expect(find.text('是否要退出 JMS？'), findsOneWidget);
    expect(FocusManager.instance.primaryFocus!.rect.contains(tester.getCenter(cancel)), isTrue);
    expect(exits, 0);

    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(dialog, findsNothing);
    expect(FocusManager.instance.primaryFocus, same(contentFocus));
    expect(exits, 0);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(dialog, findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(dialog, findsNothing);
    expect(exits, 1);
  }, variant: const TargetPlatformVariant({TargetPlatform.android}));

  for (final rtl in [false, true]) {
    testWidgets('TV top navigation opens one watch room and restores D-pad focus, rtl=$rtl', (tester) async {
      final contentFocus = FocusNode();
      addTearDown(contentFocus.dispose);
      await dashboard(tester,
          television: true,
          controller: true,
          rtl: rtl,
          size: const Size(1920, 1080),
          contentFocus: contentFocus);
      final bar = find.byType(TopNavigationBar);
      expect(find.descendant(of: bar, matching: find.byType(SyncPlayNavigationButton)).hitTestable(), findsOneWidget);
      expect(find.byType(SyncPlayHomeEntry).hitTestable(), findsOneWidget);
      contentFocus.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump();
      expect(topBarNode.hasFocus, isTrue);
      final lastTab = find.descendant(of: bar, matching: find.text(HomeTabs.values.last.name));
      final tabCenter = tester.getCenter(lastTab);
      final tabFocus = topBarNode.traversalDescendants
          .singleWhere((node) => node.rect.contains(tabCenter));
      tabFocus.requestFocus();
      await tester.pump();
      final forward = rtl ? LogicalKeyboardKey.arrowLeft : LogicalKeyboardKey.arrowRight;
      final backward = rtl ? LogicalKeyboardKey.arrowRight : LogicalKeyboardKey.arrowLeft;
      await tester.sendKeyEvent(forward);
      await tester.pump();
      final opener = FocusManager.instance.primaryFocus!;
      expect(opener.context!.findAncestorWidgetOfExactType<SyncPlayNavigationButton>(), isNotNull);
      await tester.sendKeyEvent(backward);
      await tester.pump();
      expect(FocusManager.instance.primaryFocus, same(tabFocus));
      await tester.sendKeyEvent(forward);
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.gameButtonA, platform: 'android');
      await tester.pumpAndSettle();
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.gameButtonA, platform: 'android');
      await tester.pump();
      expect(find.byType(SyncPlayDialog, skipOffstage: false), findsOneWidget);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.gameButtonA, platform: 'android');
      await tester.sendKeyEvent(LogicalKeyboardKey.gameButtonB, platform: 'android');
      await tester.pumpAndSettle();
      expect(find.byType(SyncPlayDialog), findsNothing);
      expect(FocusManager.instance.primaryFocus, same(opener));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(contentFocus.hasPrimaryFocus, isTrue);
    }, variant: const TargetPlatformVariant({TargetPlatform.windows}));
  }

  void expectSideNavigationGeometry(WidgetTester tester) {
    expect(entry(), findsOneWidget);
    final action = tester.getRect(entryInk());
    final rail = tester.getRect(find.byKey(const Key('navigation_rail')));
    expect(action.left, greaterThanOrEqualTo(rail.left));
    expect(action.right, lessThanOrEqualTo(rail.right));
    expect(action.height, greaterThanOrEqualTo(48));
    for (final menu in find.byType(CollapseButton).evaluate()) {
      expect(
          action.overlaps(tester.getRect(find.byWidget(menu.widget))), isFalse);
    }
    expect(
        find.descendant(
            of: find.byType(DashboardScreen),
            matching: find.byType(SyncPlayNavigationButton)),
        findsNothing);
    expect(
        find.descendant(
            of: find.byType(DashboardScreen),
            matching: find.byType(SyncPlayHomeEntry)),
        findsNothing);
  }

  for (final size in [
    const Size(1280, 800),
    const Size(1920, 1080),
    const Size(853, 533),
    const Size(640, 400)
  ]) {
    for (final expanded in [false, true]) {
      testWidgets(
          'actual Dashboard side navigation ${size.width} expanded=$expanded remains clickable',
          (tester) async {
        final container =
            await dashboard(tester, size: size, expanded: expanded);
        await tester.ensureVisible(find.byType(SyncPlayNavigationButton));
        await tester.pumpAndSettle();
        expectSideNavigationGeometry(tester);
        await tester.tap(entryInk());
        await tester.pumpAndSettle();
        expect(find.byType(SyncPlayDialog), findsOneWidget);
        expect(container.read(syncPlayProvider.notifier), isA<_Room>());
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.byType(SyncPlayDialog), findsNothing);
      }, variant: const TargetPlatformVariant({TargetPlatform.windows}));
    }
  }

  testWidgets('music Dashboard and RTL share the actual side navigation action',
      (tester) async {
    await dashboard(tester, music: true, rtl: true, expanded: true);
    expectSideNavigationGeometry(tester);
    await tester.tap(entryInk());
    await tester.pumpAndSettle();
    expect(find.byType(SyncPlayDialog), findsOneWidget);
  }, variant: const TargetPlatformVariant({TargetPlatform.windows}));

  testWidgets(
      'Tab Enter and held controller A open one dialog and B returns focus',
      (tester) async {
    await dashboard(tester, controller: true);
    navBarNode.requestFocus();
    await tester.pump();
    for (var index = 0; index < 12; index++) {
      final context = FocusManager.instance.primaryFocus?.context;
      if (context?.findAncestorWidgetOfExactType<SyncPlayNavigationButton>() !=
          null) {
        break;
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    final opener = FocusManager.instance.primaryFocus!;
    expect(
        opener.context!
            .findAncestorWidgetOfExactType<SyncPlayNavigationButton>(),
        isNotNull);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byType(SyncPlayDialog), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.gameButtonB,
        platform: 'android');
    await tester.pumpAndSettle();
    expect(find.byType(SyncPlayDialog), findsNothing);
    expect(FocusManager.instance.primaryFocus, same(opener));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.gameButtonA,
        platform: 'android');
    await tester.pumpAndSettle();
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.gameButtonA,
        platform: 'android');
    await tester.pump();
    expect(find.byType(SyncPlayDialog), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.gameButtonB,
        platform: 'android');
    await tester.pumpAndSettle();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.gameButtonA,
        platform: 'android');
    await tester.pumpAndSettle();
    expect(find.byType(SyncPlayDialog), findsNothing);
    expect(FocusManager.instance.primaryFocus, same(opener));
  }, variant: const TargetPlatformVariant({TargetPlatform.windows}));

  testWidgets(
      'phone home opens the shared navigation drawer before joining a room',
      (tester) async {
    await dashboard(tester,
        phone: true, size: const Size(390, 844), signedIn: false);
    expect(entry(), findsNothing);
    await tester.tap(find.byIcon(IconsaxPlusLinear.menu));
    await tester.pumpAndSettle();
    expect(entry(), findsOneWidget);
    await tester.tap(entryInk());
    await tester.pumpAndSettle();
    expect(find.byType(SyncPlayDialog), findsOneWidget);
    expect(find.text('Sign in to Jellyfin before entering a room code.'),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  }, variant: const TargetPlatformVariant({TargetPlatform.android}));

  testWidgets(
      'signed-in phone drawer cancels pending join and ignores late ready without a disposed ref',
      (tester) async {
    final container =
        await dashboard(tester, phone: true, size: const Size(390, 844));
    await tester.tap(find.byIcon(IconsaxPlusLinear.menu));
    await tester.pumpAndSettle();
    navBarNode.requestFocus();
    await tester.pump();
    for (var index = 0; index < 12; index++) {
      final context = FocusManager.instance.primaryFocus?.context;
      if (context?.findAncestorWidgetOfExactType<SyncPlayNavigationButton>() !=
          null) {
        break;
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    final opener = FocusManager.instance.primaryFocus!;
    expect(
        opener.context!
            .findAncestorWidgetOfExactType<SyncPlayNavigationButton>(),
        isNotNull);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '123456');
    await tester.pump();
    await tester.ensureVisible(find.text('Join room'));
    await tester.tap(find.text('Join room'));
    await tester.pump();
    final room = container.read(syncPlayProvider.notifier) as _Room;
    final ticket = room.ticket!;
    room.cancelGate = Completer<void>();
    await tester.ensureVisible(find.text('Cancel'));
    await tester.tap(find.text('Cancel'));
    await tester.pump();
    expect(room.cancels, 1);
    expect(room.ticket, isNull);
    room.lateReady(ticket);
    await tester.pump();
    expect(container.read(videoPlayerProvider.exists), isFalse);
    room.cancelGate!.complete();
    await tester.pumpAndSettle();
    expect(find.byType(SyncPlayDialog), findsNothing);
    room.lateReady(ticket);
    await tester.pumpAndSettle();
    expect(container.read(videoPlayerProvider.exists), isFalse);
    expect(entry(), findsOneWidget);
    expect(opener.hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byType(SyncPlayDialog), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(tester.takeException(), isNull);
  }, variant: const TargetPlatformVariant({TargetPlatform.android}));
}
