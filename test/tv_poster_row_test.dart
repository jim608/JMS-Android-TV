import 'package:auto_route/auto_route.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:transparent_image/transparent_image.dart';

import 'package:fladder/jellyfin/jellyfin_open_api.swagger.dart' as dto;
import 'package:fladder/l10n/generated/app_localizations.dart';
import 'package:fladder/localization_delegates.dart';
import 'package:fladder/models/item_base_model.dart';
import 'package:fladder/models/items/album_model.dart';
import 'package:fladder/models/items/episode_model.dart';
import 'package:fladder/models/items/images_models.dart';
import 'package:fladder/models/items/movie_model.dart';
import 'package:fladder/models/library_search/library_search_options.dart';
import 'package:fladder/providers/settings/home_settings_provider.dart';
import 'package:fladder/routes/auto_router.gr.dart';
import 'package:fladder/screens/library_search/widgets/library_views.dart';
import 'package:fladder/screens/shared/media/components/poster_image.dart';
import 'package:fladder/screens/shared/media/components/poster_overlays.dart';
import 'package:fladder/screens/shared/media/poster_row.dart';
import 'package:fladder/screens/shared/media/tv_poster_row.dart';
import 'package:fladder/util/adaptive_layout/adaptive_layout.dart';
import 'package:fladder/util/adaptive_layout/adaptive_layout_model.dart';
import 'package:fladder/util/focus_provider.dart';
import 'package:fladder/util/fladder_image.dart';
import 'package:fladder/util/poster_defaults.dart';

Widget _television(BuildContext context, Widget? child) => AdaptiveLayout(
  data: const AdaptiveLayoutModel(
    viewSize: ViewSize.television,
    layoutMode: LayoutMode.single,
    inputDevice: InputDevice.dPad,
    platform: TargetPlatform.android,
    isDesktop: false,
    posterDefaults: PosterDefaults(size: 240, ratio: .55),
    controller: {},
    sideBarWidth: 0,
    topBarHeight: 0,
    statusBarHeight: 0,
  ),
  child: child!,
);

class _FixtureArtwork extends ImageData {
  _FixtureArtwork(String key) : super(key: key);
  @override
  final imageProvider = MemoryImage(kTransparentImage);
}

void main() {
  testWidgets('only a resume row with a real position and runtime shows remaining minutes', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 720);
    addTearDown(tester.view.reset);
    const locale = Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant');
    final movie = MovieModel.fromBaseDto(
      const dto.BaseItemDto(
        id: 'movie',
        name: '電影',
        productionYear: 2026,
        userData: dto.UserItemDataDto(playbackPositionTicks: 36500000000),
      ),
      null,
    ).copyWith.overview(runTime: const Duration(minutes: 100));
    final episode = EpisodeModel.fromBaseDto(
      const dto.BaseItemDto(
        id: 'episode',
        name: '山線',
        seriesName: '山線以北',
        indexNumber: 3,
        parentIndexNumber: 1,
        userData: dto.UserItemDataDto(playbackPositionTicks: 22230000000),
      ),
      null,
    ).copyWith.overview(runTime: const Duration(minutes: 40));
    final noPosition = movie.copyWith(id: 'no-position').copyWith.userData(playbackPositionTicks: 0, progress: 41);
    final noRuntime = movie.copyWith(id: 'no-runtime').copyWith.overview(runTime: null);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [modernTvInterfaceProvider.overrideWithValue(true)],
        child: MaterialApp(
          locale: locale,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: FladderLocalizations.localizationsDelegates,
          builder: _television,
          home: Scaffold(
            body: ListView(
              children: [
                PosterRow(label: '續看', posters: [movie, episode, noPosition, noRuntime], showRemainingTime: true),
                PosterRow(label: '最近新增', posters: [movie]),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final l10n = AppLocalizations.of(tester.element(find.byType(Scaffold)));
    final movieRemaining = l10n.jmsSleepRemaining(l10n.minutesShort(40));
    final episodeRemaining = l10n.jmsSleepRemaining(l10n.minutesShort(3));
    expect(find.text(movieRemaining), findsOneWidget);
    final episodeLabel = find.text(episode.seasonEpisodeLabel(l10n));
    expect(episodeLabel, findsOneWidget);
    expect(tester.widget<Text>(episodeLabel).semanticsLabel, contains(episodeRemaining));
    expect(find.text('2026'), findsNWidgets(3));
    tester.view.physicalSize = const Size(960, 540);
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    for (final minutes in [40, 3]) {
      final label = find.textContaining(l10n.minutesShort(minutes));
      expect(label, findsOneWidget);
      final text = find.descendant(of: label, matching: find.byType(RichText));
      expect(tester.renderObject<RenderParagraph>(text).didExceedMaxLines, isFalse);
      expect(tester.widget<Text>(label).semanticsLabel, contains(l10n.jmsSleepRemaining(l10n.minutesShort(minutes))));
    }

    expect(tester.takeException(), isNull);
  });

  testWidgets('backdrops take priority and missing art leaves room for a large caption', (tester) async {
    final primary = _FixtureArtwork('primary');
    final backdrop = _FixtureArtwork('backdrop');
    const title = '在海岸的盡頭等待最後一班穿越山谷的夜行列車';
    final noArt = MovieModel.fromBaseDto(const dto.BaseItemDto(id: 'no-art', name: title), null);
    final illustrated = noArt.copyWith(
      id: 'with-art',
      images: ImagesData(primary: primary, backDrop: [backdrop]),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [modernTvInterfaceProvider.overrideWithValue(true)],
        child: MaterialApp(
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: FladderLocalizations.localizationsDelegates,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(2)),
            child: _television(context, child),
          ),
          home: Scaffold(
            body: PosterRow(label: 'Movies', posters: [illustrated, noArt]),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final art = tester.widget<FladderImage>(
      find.descendant(of: find.byKey(const ValueKey('with-art')), matching: find.byType(FladderImage)),
    );
    expect(art.image, same(backdrop));
    expect(find.image(backdrop.imageProvider), findsOneWidget);
    final blank = find.byKey(const ValueKey('no-art'));
    expect(find.descendant(of: blank, matching: find.text(title)), findsOneWidget);
    expect(find.descendant(of: blank, matching: find.byType(Icon)), findsWidgets);
    expect(tester.takeException(), isNull);
  });
  testWidgets('remote reaches offscreen movie, opens its details and returns to the same card', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 720);
    addTearDown(tester.view.reset);
    final movies = List.generate(
      18,
      (i) => MovieModel.fromBaseDto(
        dto.BaseItemDto(
          id: 'movie-$i',
          name: 'Movie $i',
          userData: dto.UserItemDataDto(playedPercentage: i == 1 ? 36 : 0),
        ),
        null,
      ),
    );
    final router = RootStackRouter.build(
      routes: [
        NamedRouteDef(
          name: 'Rail',
          path: '/',
          builder: (_, _) => Scaffold(
            body: ListView(
              children: [PosterRow(label: 'Movies', posters: movies)],
            ),
          ),
        ),
        NamedRouteDef(
          name: DetailsRoute.name,
          path: '/details',
          builder: (_, route) => Scaffold(body: Text('Details for ${route.argsAs<DetailsRouteArgs>().id}')),
        ),
      ],
    );
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      router.dispose();
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [modernTvInterfaceProvider.overrideWithValue(true)],
        child: MaterialApp.router(
          routerConfig: router.config(),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: FladderLocalizations.localizationsDelegates,
          builder: _television,
        ),
      ),
    );
    await tester.pumpAndSettle();

    Finder card(int i) => find.byKey(ValueKey('movie-$i'));
    Finder artworkButton(int i) => find.descendant(of: card(i), matching: find.byType(FocusButton));
    FocusNode node(int i) => tester.state<FocusButtonState>(artworkButton(i)).focusNode;
    expect(tester.getSize(card(0)).width, inInclusiveRange(290, 315));
    final artwork = tester.getSize(find.descendant(of: card(0), matching: find.byType(PosterImage)));
    expect(artwork.width / artwork.height, closeTo(2.1, 0.02));
    expect(tester.getRect(card(1)).left - tester.getRect(card(0)).right, closeTo(17.28, 0.5));
    expect(tester.getRect(card(3)).right, closeTo(1264, 0.5));
    expect(tester.widget<ProgressOverlay>(find.byType(ProgressOverlay)).progress, 36);
    expect(card(12), findsNothing);
    node(0).requestFocus();
    await tester.pumpAndSettle();
    final rail = tester.widget<ListView>(
      find.byWidgetPredicate((widget) => widget is ListView && widget.scrollDirection == Axis.horizontal),
    );
    final initialOffset = rail.controller!.offset;
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(node(1).hasPrimaryFocus, isTrue);
    expect(rail.controller!.offset, initialOffset, reason: 'A fully visible card needs no scroll');
    for (var i = 2; i <= 7; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      for (var frame = 0; frame < 5; frame++) {
        await tester.pump(const Duration(milliseconds: 15));
      }
      expect(card(i), findsOneWidget, reason: 'ArrowRight should reveal movie $i');
      expect(node(i).hasPrimaryFocus, isTrue, reason: 'ArrowRight should focus movie $i');
    }
    await tester.pumpAndSettle();
    expect(
      tester.widget<AnimatedScale>(find.descendant(of: card(7), matching: find.byType(AnimatedScale))).scale,
      greaterThan(1),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(find.text('Details for movie-7'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(node(7).hasPrimaryFocus, isTrue);
    expect(tester.getRect(card(7)).right, lessThanOrEqualTo(1280));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'modern television categories use four landscape cards in a grid',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 720);
      addTearDown(tester.view.reset);
      final movies = List.generate(
        8,
        (index) => MovieModel.fromBaseDto(
          dto.BaseItemDto(id: 'grid-$index', name: 'Grid film $index'),
          null,
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [modernTvInterfaceProvider.overrideWithValue(true)],
          child: MaterialApp(
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: FladderLocalizations.localizationsDelegates,
            builder: _television,
            home: Scaffold(
              body: CustomScrollView(
                slivers: [
                  LibraryViews(
                    key: const ValueKey(FladderItemType.movie),
                    items: movies,
                    groupByType: GroupBy.none,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Rect bounds(int index) => tester.getRect(find.byKey(ValueKey('grid-$index')));
      final artwork = tester.getSize(
        find.descendant(
          of: find.byKey(const ValueKey('grid-0')),
          matching: find.byType(PosterImage),
        ),
      );
      expect(artwork.width / artwork.height, closeTo(2.1, 0.02));
      expect(bounds(3).top, bounds(0).top);
      expect(bounds(4).top, greaterThan(bounds(3).top));
      expect(tester.takeException(), isNull);

      // The title below the artwork must remain visible when a short card has no image.
      tester.view.physicalSize = const Size(960, 540);
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();
      expect(find.text('Grid film 0').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('modern TV keeps music artwork in its existing layout and skips an empty rail', (tester) async {
    final album = AlbumModel.fromBaseDto(const dto.BaseItemDto(id: 'album', name: 'Album'), null);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [modernTvInterfaceProvider.overrideWithValue(true)],
        child: MaterialApp(
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: FladderLocalizations.localizationsDelegates,
          builder: _television,
          home: Scaffold(
            body: Column(
              children: [
                PosterRow(label: 'Music', posters: [album], tvMode: true),
                const PosterRow(label: 'Empty row', posters: []),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(TVPosterRow), findsOneWidget);
    expect(find.byType(TVLandscapePoster), findsNothing);
    expect(find.text('Empty row'), findsNothing);
  });
}
