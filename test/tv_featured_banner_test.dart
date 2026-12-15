import 'package:auto_route/auto_route.dart';
import 'package:fladder/models/account_model.dart';
import 'package:fladder/models/credentials_model.dart';
import 'package:fladder/providers/user_provider.dart';
import 'package:fladder/routes/auto_router.gr.dart';
import 'package:fladder/jellyfin/jellyfin_open_api.swagger.dart' as dto;
import 'package:fladder/localization_delegates.dart';
import 'package:fladder/models/item_base_model.dart';
import 'package:fladder/models/items/images_models.dart';
import 'package:fladder/models/items/movie_model.dart';
import 'package:fladder/models/settings/home_settings_model.dart';
import 'package:fladder/providers/low_resource_provider.dart';
import 'package:fladder/providers/settings/home_settings_provider.dart';
import 'package:fladder/screens/dashboard/home_banner_widget.dart';
import 'package:fladder/screens/shared/media/tv_slider_banner.dart';
import 'package:fladder/util/adaptive_layout/adaptive_layout.dart';
import 'package:fladder/util/adaptive_layout/adaptive_layout_model.dart';
import 'package:fladder/util/focus_provider.dart';
import 'package:fladder/util/image_sizing.dart';
import 'package:fladder/util/poster_defaults.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:transparent_image/transparent_image.dart';

MovieModel movie(String id, {double progress = 0}) => MovieModel.fromBaseDto(
  dto.BaseItemDto(
    id: id,
    name: '電影 $id',
    originalTitle: 'Original $id',
    productionYear: 2026,
    genres: const ['懸疑'],
    userData: dto.UserItemDataDto(playedPercentage: progress),
  ),
  null,
);

const zhHant = Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant');

class _FeaturedArtwork extends ImageData {
  _FeaturedArtwork() : super(key: 'test-featured-art');

  @override
  final imageProvider = MemoryImage(kTransparentImage);
  String? requestedSize;
  BoxFit? requestedFit;

  @override
  ImageProvider sizedImageProvider(ImageRequestSize size, BoxFit fit) {
    requestedSize = size.cacheSuffix;
    requestedFit = fit;
    return imageProvider;
  }
}

Future<void> mount(
  WidgetTester tester,
  List<ItemBaseModel> items, {
  ValueChanged<ItemBaseModel>? onSelect,
  bool modern = true,
  double textScale = 1,
  bool denyPlayback = false,
  bool disableAnimations = true,
  bool lowResource = false,
  Size physicalSize = const Size(960, 540),
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = physicalSize;
  final home = Builder(
    builder: (context) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        disableAnimations: disableAnimations,
        textScaler: TextScaler.linear(textScale),
      ),
      child: AdaptiveLayout(
        data: const AdaptiveLayoutModel(
          viewSize: ViewSize.television,
          inputDevice: InputDevice.dPad,
          layoutMode: LayoutMode.dual,
          platform: TargetPlatform.android,
          isDesktop: false,
          sideBarWidth: 0,
          topBarHeight: 0,
          statusBarHeight: 0,
          controller: {},
          posterDefaults: PosterDefaults(size: 240, ratio: 0.55),
        ),
        child: Scaffold(
          body: ListView(
            children: [
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(onPressed: () {}, child: const Text('上方導覽')),
              ),
              HomeBannerWidget(posters: items, onSelect: onSelect ?? (_) {}),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(onPressed: () {}, child: const Text('下方片列')),
              ),
              const SizedBox(height: 540),
            ],
          ),
        ),
      ),
    ),
  );
  final router = denyPlayback
      ? RootStackRouter.build(
          routes: [
            NamedRouteDef(name: 'Home', path: '/', builder: (_, _) => home),
            NamedRouteDef(
              name: DetailsRoute.name,
              path: '/details',
              builder: (_, data) => Scaffold(body: Text(data.argsAs<DetailsRouteArgs>().id)),
            ),
          ],
        )
      : null;
  if (router != null) {
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      router.dispose();
    });
  }
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        modernTvInterfaceProvider.overrideWithValue(modern),
        lowResourceModeProvider.overrideWithValue(lowResource),
        homeSettingsProvider.overrideWith(
          (ref) => HomeSettingsNotifier(ref)..initialize(HomeSettingsModel(homeBanner: HomeBanner.tvSliderBanner)),
        ),
        if (denyPlayback)
          userProvider.overrideWithBuild(
            (ref, _) => AccountModel(
              id: 'guest',
              name: 'Guest',
              avatar: '',
              lastUsed: DateTime.utc(2026),
              credentials: CredentialsModel(),
              policy: const dto.UserPolicy(
                authenticationProviderId: 'fixture',
                passwordResetProviderId: 'fixture',
                enableMediaPlayback: false,
              ),
            ),
          ),
      ],
      child: router != null
          ? MaterialApp.router(
              routerConfig: router.config(),
              locale: zhHant,
              supportedLocales: const [zhHant],
              localizationsDelegates: FladderLocalizations.localizationsDelegates,
            )
          : MaterialApp(
              home: home,
              locale: zhHant,
              supportedLocales: const [zhHant],
              localizationsDelegates: FladderLocalizations.localizationsDelegates,
            ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('cinematic TV hero follows the reference proportions', (tester) async {
    addTearDown(tester.view.reset);
    const display = Size(1600, 900);
    await mount(tester, [movie('A')], physicalSize: display);

    final art = tester.getRect(find.byKey(const ValueKey('A')));
    final title = find.text('電影 A');
    expect(art.height, closeTo(display.height * 0.618, 0.01));
    expect(tester.getTopLeft(title).dx, closeTo(display.width * 0.051, 0.01));
    expect(tester.widget<Text>(title).style?.fontSize, closeTo(display.width * 0.052, 0.01));
    expect(tester.widget<Text>(title).style?.fontFamily, 'serif');
    expect(find.textContaining('2026  ·  電影'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('low resource TV bounds featured artwork downloads and skips both fades', (tester) async {
    addTearDown(tester.view.reset);
    final artwork = _FeaturedArtwork();
    final featured = movie('A').copyWith(images: ImagesData(backDrop: [artwork]));
    await mount(
      tester,
      [featured],
      disableAnimations: false,
      lowResource: true,
      physicalSize: const Size(1920, 1080),
    );

    final hero = find.byKey(const ValueKey('A'));
    final switcher = find.ancestor(of: hero, matching: find.byType(AnimatedSwitcher));
    final image = tester.widget<Image>(find.descendant(of: hero, matching: find.byType(Image)));
    expect(artwork.requestedSize, '1280x720');
    expect(artwork.requestedFit, BoxFit.contain);
    expect(image.fit, BoxFit.cover);
    expect(
      image.image,
      isA<ResizeImage>().having((provider) => provider.width, 'width', 1280)
        .having((provider) => provider.height, 'height', 720),
    );
    expect(image.opacity, isNull);
    expect(tester.widget<AnimatedSwitcher>(switcher).duration, Duration.zero);
    expect(tester.takeException(), isNull);
  });

  for (final reduceMotion in [false, true]) {
    testWidgets('featured copy respects reduced motion $reduceMotion and never moves the focused pager', (tester) async {
      addTearDown(tester.view.reset);
      await mount(
        tester,
        [movie('A'), movie('B'), movie('C')],
        disableAnimations: reduceMotion,
        lowResource: true,
      );
      double copyOffset(String id) => tester
          .widget<Transform>(
            find.descendant(of: find.byKey(ValueKey(('tv-feature-copy', id))), matching: find.byType(Transform)),
          )
          .transform
          .getTranslation()
          .y;

      expect(copyOffset('A'), 0);
      final pager = find.byKey(const ValueKey('tv-feature-next'));
      final focus = tester.state<FocusButtonState>(find.descendant(of: pager, matching: find.byType(FocusButton)));
      focus.focusNode.requestFocus();
      await tester.pumpAndSettle();
      final bounds = tester.getRect(pager);
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pump();
      expect(find.text('電影 B'), findsOneWidget);
      expect(copyOffset('B'), reduceMotion ? 0 : 4);
      expect(tester.getRect(pager), bounds);
      expect(focus.focusNode.hasPrimaryFocus, isTrue);

      await tester.pump(const Duration(milliseconds: 60));
      expect(copyOffset('B'), reduceMotion ? 0 : inExclusiveRange(0, 4));
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pump();
      expect(find.text('電影 B'), findsNothing);
      expect(find.text('電影 C'), findsOneWidget);
      expect(copyOffset('C'), reduceMotion ? 0 : 4);
      expect(tester.getRect(pager), bounds);
      expect(focus.focusNode.hasPrimaryFocus, isTrue);
      await tester.pump(const Duration(milliseconds: 120));
      expect(copyOffset('C'), 0);
      expect(tester.takeException(), isNull);
    });
  }

  for (final canPlay in [true, false]) {
    final action = canPlay ? 'play' : 'details';
    testWidgets('returning to $action from a scrolled row restores the full featured artwork', (tester) async {
      addTearDown(tester.view.reset);
      await mount(tester, [movie('A', progress: 38)], denyPlayback: !canPlay, disableAnimations: !canPlay);
      final artwork = find.byKey(const ValueKey('A'));
      final initialBounds = tester.getRect(artwork);
      final scroll = Scrollable.of(tester.element(artwork)).position;

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(Focus.of(tester.element(find.text('下方片列'))).hasFocus, isTrue);
      scroll.jumpTo(initialBounds.bottom - 65);
      await tester.pumpAndSettle();
      expect(tester.getRect(artwork).top, lessThan(0));
      expect(tester.getRect(artwork).bottom, greaterThan(0));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();

      final button = find.descendant(
        of: find.byKey(ValueKey('tv-feature-$action')),
        matching: find.byType(FocusButton),
      );
      expect(tester.state<FocusButtonState>(button).focusNode.hasPrimaryFocus, isTrue);
      expect(tester.getRect(artwork), initialBounds);
      expect(scroll.pixels, 0);
    });
  }

  testWidgets('TV remote reaches each featured action and can leave the banner vertically', (tester) async {
    addTearDown(tester.view.reset);
    final selected = <String>[];
    await mount(tester, [movie('A', progress: 38), movie('B')], onSelect: (item) => selected.add(item.id));
    expect(find.text('電影 A'), findsOneWidget);
    expect(find.text('Original A'), findsOneWidget);
    expect(find.textContaining('38%'), findsOneWidget);
    expect(find.textContaining('懸疑'), findsOneWidget);
    bool focused(String name) => tester
        .state<FocusButtonState>(
          find.descendant(of: find.byKey(ValueKey('tv-feature-$name')), matching: find.byType(FocusButton)),
        )
        .focusNode
        .hasPrimaryFocus;
    Future<void> press(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }

    expect(focused('play'), isTrue);
    await press(LogicalKeyboardKey.arrowUp);
    expect(Focus.of(tester.element(find.text('上方導覽'))).hasFocus, isTrue);
    await press(LogicalKeyboardKey.arrowDown);
    expect(focused('play'), isTrue);
    await press(LogicalKeyboardKey.arrowDown);
    expect(Focus.of(tester.element(find.text('下方片列'))).hasFocus, isTrue);
    await press(LogicalKeyboardKey.arrowUp);
    await press(LogicalKeyboardKey.arrowRight);
    expect(focused('favorite'), isTrue);
    await press(LogicalKeyboardKey.arrowRight);
    expect(focused('details'), isTrue);
    await press(LogicalKeyboardKey.arrowRight);
    expect(focused('previous'), isTrue);
    await press(LogicalKeyboardKey.enter);
    expect(find.text('電影 B'), findsOneWidget);
    await press(LogicalKeyboardKey.arrowRight);
    expect(focused('next'), isTrue);
    await press(LogicalKeyboardKey.select);
    expect(find.text('電影 A'), findsOneWidget);
    expect(selected, ['B', 'A']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('refresh preserves the featured ID and handles one or zero items', (tester) async {
    addTearDown(tester.view.reset);
    await mount(tester, [movie('A'), movie('B')], textScale: 2);
    await tester.tap(find.byKey(const ValueKey('tv-feature-next')));
    await tester.pumpAndSettle();
    await mount(tester, [movie('B'), movie('C')], textScale: 2);
    expect(find.text('電影 B'), findsOneWidget);
    expect(tester.getSize(find.byKey(const ValueKey(('tv-feature-dot', 0)))).width, 24);
    expect(tester.getSize(find.byKey(const ValueKey(('tv-feature-dot', 1)))).width, 7);
    await mount(tester, [movie('C')], textScale: 2);
    expect(find.text('電影 C'), findsOneWidget);
    expect(find.byKey(const ValueKey('tv-feature-next')), findsNothing);
    await mount(tester, []);
    expect(find.byKey(const ValueKey('tv-feature-play')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a restricted account can enter and return from the selected film details', (tester) async {
    addTearDown(tester.view.reset);
    await mount(tester, [movie('A'), movie('B')], denyPlayback: true);
    expect(find.byKey(const ValueKey('tv-feature-play')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('tv-feature-next')));
    await tester.pumpAndSettle();
    final details = tester.state<FocusButtonState>(
      find.descendant(of: find.byKey(const ValueKey('tv-feature-details')), matching: find.byType(FocusButton)),
    );
    details.focusNode.requestFocus();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(find.text('B'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('電影 B'), findsOneWidget);
    expect(details.focusNode.hasPrimaryFocus, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an explicitly selected TV slider also retains its classic presentation', (tester) async {
    addTearDown(tester.view.reset);
    await mount(tester, [movie('A')], modern: false);
    expect(tester.widget<TVSliderBanner>(find.byType(TVSliderBanner)).cinematic, isFalse);
    expect(find.byKey(const ValueKey('tv-feature-details')), findsNothing);
  });
}
