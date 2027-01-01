import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:chopper/chopper.dart';
import 'package:jms/fake/fake_jellyfin_open_api.dart';
import 'package:jms/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:jms/localization_delegates.dart';
import 'package:jms/models/account_model.dart';
import 'package:jms/models/credentials_model.dart';
import 'package:jms/models/item_base_model.dart';
import 'package:jms/models/items/movie_model.dart';
import 'package:jms/models/library_filter_model.dart';
import 'package:jms/models/library_search/library_search_model.dart';
import 'package:jms/models/library_search/library_search_options.dart';
import 'package:jms/models/syncing/sync_item.dart';
import 'package:jms/models/syncing/sync_settings_model.dart';
import 'package:jms/providers/api_provider.dart';
import 'package:jms/providers/settings/home_settings_provider.dart';
import 'package:jms/theme/tv_palette.dart';
import 'package:jms/providers/connectivity_provider.dart';
import 'package:jms/providers/dashboard_provider.dart';
import 'package:jms/providers/jellyfin_websocket_provider.dart';
import 'package:jms/providers/library_screen_provider.dart';
import 'package:jms/providers/library_search_provider.dart';
import 'package:jms/models/library_search/tv_library_section.dart';
import 'package:jms/providers/service_provider.dart';
import 'package:jms/providers/settings/client_settings_provider.dart';
import 'package:jms/providers/sync_provider.dart';
import 'package:jms/providers/user_provider.dart';
import 'package:jms/providers/views_provider.dart';
import 'package:jms/routes/auto_router.gr.dart';
import 'package:jms/screens/library_search/library_search_screen.dart';
import 'package:jms/screens/library_search/widgets/library_views.dart';
import 'package:jms/util/adaptive_layout/adaptive_layout.dart';
import 'package:jms/util/adaptive_layout/adaptive_layout_model.dart';
import 'package:jms/util/poster_defaults.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

Response<T> _ok<T>(T body) => Response(http.Response('', 200), body);

MovieModel _movie(String id, [String? name]) =>
    MovieModel.fromBaseDto(BaseItemDto(id: id, name: name ?? id, type: BaseItemKind.movie), null);

class _Api extends JellyApi {
  _Api(this.create);

  final JellyService Function(Ref) create;

  @override
  JellyService build() => create(ref);
}

class _SignedIn extends User {
  @override
  AccountModel build() => AccountModel(
        name: 'Account',
        id: 'account',
        avatar: '',
        lastUsed: DateTime.utc(2026),
        credentials: CredentialsModel(),
      );
}

class _Service implements JellyService {
  final queries = <({int? limit, int? offset, String? query, bool? favourite})>[];
  final requests = <Completer<Response<ServerQueryResult>>>[];
  final sortFields = <List<ItemSortBy>?>[];
  final itemScopes = <({String? parentId, bool? recursive, List<BaseItemKind>? types})>[];
  final libraryContent = <({Symbol operation, String? view})>[];
  int viewRequests = 0;
  int latestRequests = 0;
  Completer<Response<BaseItemDtoQueryResult>>? heldViews;
  Completer<Response<List<BaseItemDto>>>? heldLatest;
  Completer<Response<BaseItemDtoQueryResult>>? heldResume;
  Future<Response<List<BaseItemDto>>> Function(String)? latest;

  @override
  dynamic noSuchMethod(Invocation call) {
    final args = call.namedArguments;
    final request = call.memberName;
    switch (request) {
      case #usersUserIdViewsGet:
        viewRequests++;
        if (heldViews != null) return heldViews!.future;
        return Future.value(_ok(const BaseItemDtoQueryResult(items: [
          BaseItemDto(id: 'movies', name: 'Movies', collectionType: CollectionType.movies),
          BaseItemDto(id: 'shows', name: 'Shows', collectionType: CollectionType.tvshows),
        ])));
      case #usersUserIdItemsLatestGet:
        latestRequests++;
        if (heldLatest != null) return heldLatest!.future;
        if (latest != null) return latest!(args[#parentId] as String);
        return Future.value(_ok(<BaseItemDto>[]));
      case #usersUserIdItemsResumeGet:
      case #showsNextUpGet:
      case #usersUserIdItemsGet:
        libraryContent.add((operation: request, view: args[#parentId] as String?));
        if (request == #usersUserIdItemsResumeGet && heldResume != null) return heldResume!.future;
        return Future.value(_ok(const BaseItemDtoQueryResult()));
      case #moviesRecommendationsGet:
        libraryContent.add((operation: request, view: args[#parentId] as String?));
        return Future.value(_ok(<RecommendationDto>[]));
      case #itemsGet:
        if (args[#parentId] != null && args[#isFavorite] == true) {
          libraryContent.add((operation: request, view: args[#parentId] as String?));
          return Future.value(_ok(ServerQueryResult(items: [])));
        }
        sortFields.add(args[#sortBy] as List<ItemSortBy>?);
        itemScopes.add((
          parentId: args[#parentId] as String?,
          recursive: args[#recursive] as bool?,
          types: args[#includeItemTypes] as List<BaseItemKind>?,
        ));
        queries.add((
          limit: args[#limit] as int?,
          offset: args[#startIndex] as int?,
          query: args[#searchTerm] as String?,
          favourite: args[#isFavorite] as bool?,
        ));
        final requestFuture = Completer<Response<ServerQueryResult>>();
        requests.add(requestFuture);
        return requestFuture.future;
      default:
        throw UnsupportedError('Unexpected operation ${call.memberName}');
    }
  }

  void complete(int index, String id, int? total) {
    requests[index].complete(_ok(ServerQueryResult(items: [_movie(id)], totalRecordCount: total)));
  }
}

class _Downloads extends StateNotifier<SyncSettingsModel> implements SyncNotifier {
  _Downloads(List<SyncedItem> items) : super(SyncSettingsModel(items: items));

  @override
  Future<List<SyncedItem>> getOfflineLibrary(List<SyncedItem> items) async => items;

  @override
  Future<SyncedItem?> getSyncedItem(String? id) async => state.items.first.id == id ? state.items.first : null;

  @override
  Future<List<SyncedItem>> getNestedChildren(SyncedItem? item) async => item == null ? [] : state.items.skip(1).toList();

  @override
  dynamic noSuchMethod(Invocation call) => super.noSuchMethod(call);
}

const _search = ValueKey('synthetic-library-search');
Future<void> _nextTurn() => Future<void>.delayed(Duration.zero);

ProviderContainer _libraryContainer(_Service api) {
  final container = ProviderContainer(overrides: [
    jellyApiProvider.overrideWith(() => _Api((_) => api)),
    jellyfinWebSocketProvider.overrideWith((_) => const Stream.empty()),
    userProvider.overrideWith(_SignedIn.new),
  ]);
  addTearDown(container.dispose);
  return container;
}

Response<List<BaseItemDto>> _row(String id) =>
    _ok([BaseItemDto(id: id, name: id, type: BaseItemKind.movie)]);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final section in TvLibrarySection.values) {
    test('TV ${section.name} browses only the matching Jellyfin library', () async {
      final api = _Service()..heldViews = Completer();
      final container = ProviderContainer(overrides: [jellyApiProvider.overrideWith(() => _Api((_) => api))]);
      addTearDown(container.dispose);
      final provider = librarySearchProvider(ValueKey(section));
      container.listen(provider, (_, _) {});
      final request = container.read(provider.notifier).initRefresh(parentIds: [], filters: LibraryFilterModel(
        recursive: true, types: {if (section == TvLibrarySection.anime) FladderItemType.movie: true, FladderItemType.series: true},
      ));
      api.heldViews!.complete(_ok(const BaseItemDtoQueryResult(items: [
        BaseItemDto(id: 'animation', name: ' Anime ', collectionType: CollectionType.tvshows),
        BaseItemDto(id: 'drama', name: '影集 (SERIES)', collectionType: CollectionType.tvshows),
        BaseItemDto(id: 'other', name: 'Other shows', collectionType: CollectionType.tvshows),
      ])));
      await _nextTurn();
      final scope = api.itemScopes.single;
      expect(scope.parentId, section == TvLibrarySection.anime ? 'animation' : 'drama');
      expect(scope.recursive, true);
      expect(scope.types, unorderedEquals([if (section == TvLibrarySection.anime) BaseItemKind.movie, BaseItemKind.series]));
      api.complete(0, 'first-title', 1);
      await request;
      expect(container.read(provider).posters.single.id, 'first-title');
    });
  }

  test('a missing ANIME library cannot fall back to an unrestricted search', () async {
    final api = _Service();
    final container = ProviderContainer(overrides: [jellyApiProvider.overrideWith(() => _Api((_) => api))]);
    addTearDown(container.dispose);
    final provider = librarySearchProvider(const ValueKey(TvLibrarySection.anime));
    container.listen(provider, (_, _) {});
    await container.read(provider.notifier).initRefresh(parentIds: [], filters: const LibraryFilterModel(searchQuery: 'test'));
    expect(api.queries, isEmpty);
    expect(container.read(provider).posters, isEmpty);
  });

  test('servers without a SERIES-named library keep their other shows separate from anime', () async {
    final api = _Service()..heldViews = Completer();
    final container = ProviderContainer(overrides: [jellyApiProvider.overrideWith(() => _Api((_) => api))]);
    addTearDown(container.dispose);
    final provider = librarySearchProvider(const ValueKey(TvLibrarySection.series));
    container.listen(provider, (_, _) {});
    final first = container.read(provider.notifier).initRefresh(parentIds: [], filters: const LibraryFilterModel(
      types: {FladderItemType.series: true}, recursive: true,
    ));
    api.heldViews!.complete(_ok(const BaseItemDtoQueryResult(items: [
      BaseItemDto(id: 'anime', name: '動漫（ANIME）', collectionType: CollectionType.tvshows),
      BaseItemDto(id: 'drama', name: 'TV Shows', collectionType: CollectionType.tvshows),
      BaseItemDto(id: 'audio', name: 'Music', collectionType: CollectionType.music),
    ])));
    await _nextTurn();
    expect(api.itemScopes.single.parentId, 'drama');
    api.complete(0, 'show', 1);
    await first;
  });

  for (final type in [FladderItemType.movie, FladderItemType.series]) {
    test('TV ${type.name} tab pages through matching items across libraries without a search term', () async {
      final api = _Service();
      final container = ProviderContainer(overrides: [jellyApiProvider.overrideWith(() => _Api((_) => api))]);
      addTearDown(container.dispose);
      final provider = librarySearchProvider(ValueKey(type));
      container.listen(provider, (_, _) {});
      final notifier = container.read(provider.notifier);
      final kind = type == FladderItemType.movie ? BaseItemKind.movie : BaseItemKind.series;

      final first = notifier.initRefresh(
        parentIds: [],
        filters: LibraryFilterModel(types: {type: true}, recursive: true),
      );
      await _nextTurn();
      expect(api.queries, [(limit: 500, offset: 0, query: null, favourite: null)]);
      for (final (index, library) in ['a', 'b'].indexed) {
        final page = index == 0 ? first : notifier.loadMore();
        final scope = api.itemScopes[index];
        expect(scope.parentId, isNull);
        expect(scope.recursive, isTrue);
        expect(scope.types, [kind]);
        expect(api.queries[index].offset, index);
        api.requests[index].complete(_ok(ServerQueryResult(
          items: [ItemBaseModel.fromBaseDto(BaseItemDto(id: 'item-$library', parentId: library, type: kind), null)],
          totalRecordCount: 2,
        )));
        await page;
      }
      await notifier.loadMore();
      expect(container.read(provider).posters.map((item) => item.parentId), ['a', 'b']);
      expect(api.queries, hasLength(2));

      notifier.toggleType(type);
      await notifier.initRefresh(parentIds: []);
      expect(container.read(provider).posters, isEmpty);
      expect(api.queries, hasLength(2));
    });

    testWidgets('opening the TV ${type.name} route displays titles without interaction', (tester) async {
      final api = _Service();
      final router = RootStackRouter.build(routes: [AutoRoute(page: LibrarySearchRoute.page, path: '/')]);
      addTearDown(router.dispose);
      final route = LibrarySearchRoute(
        key: ValueKey(type),
        types: {type: true},
        recursive: true,
      );
      await tester.pumpWidget(ProviderScope(
        overrides: [
          jellyApiProvider.overrideWith(() => _Api((_) => api)),
          modernTvInterfaceProvider.overrideWithValue(true),
        ],
        child: MaterialApp.router(
          localizationsDelegates: JmsLocalizations.localizationsDelegates,
          routerConfig: router.config(deepLinkBuilder: (_) => DeepLink([route])),
          builder: (context, child) => AdaptiveLayout(
            data: const AdaptiveLayoutModel(
              viewSize: ViewSize.television,
              layoutMode: LayoutMode.dual,
              inputDevice: InputDevice.dPad,
              controllerMode: true,
              platform: TargetPlatform.android,
              isDesktop: false,
              posterDefaults: PosterDefaults(size: 240, ratio: 0.55),
              controller: {},
              sideBarWidth: 0,
              topBarHeight: 0,
              statusBarHeight: 0,
            ),
            child: child!,
          ),
        ),
      ));
      for (var frame = 0; frame < 20 && api.requests.isEmpty; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(tester.widget<LibrarySearchScreen>(find.byType(LibrarySearchScreen)).tvCategoryKey, route.args!.key);
      expect(api.viewRequests, 1);
      expect(api.requests, hasLength(1));
      const title = 'Title from the library';
      api.requests.single.complete(_ok(ServerQueryResult(
        items: [ItemBaseModel.fromBaseDto(BaseItemDto(id: 'item', name: title, type: type.dtoKind.single), null)],
        totalRecordCount: 1,
      )));
      await tester.pumpAndSettle();
      expect(tester.widget<LibraryViews>(find.byType(LibraryViews)).items.single.name, title);
      final background = find.byWidgetPredicate(
        (w) => w is DecoratedBox && w.decoration == TvPalette.pinnedBarBackground,
      );
      expect(tester.getRect(background), tester.getRect(find.byType(LibraryAppBar)));
      for (final type in [LibraryAppBar, LibraryViews]) {
        final theme = Theme.of(tester.element(find.byType(type)));
        expect(theme.brightness, Brightness.dark);
        expect(theme.colorScheme.onSurface.computeLuminance(), greaterThan(.5));
      }
      expect(tester.takeException(), isNull);
    });
  }

  test('ordinary global search stays empty until the user enters a query', () async {
    final api = _Service();
    final container = ProviderContainer(overrides: [jellyApiProvider.overrideWith(() => _Api((_) => api))]);
    addTearDown(container.dispose);
    final provider = librarySearchProvider(_search);
    container.listen(provider, (_, _) {});
    await container.read(provider.notifier).initRefresh(parentIds: []);
    expect(container.read(provider).posters, isEmpty);
    expect(api.queries, isEmpty);
  });

  for (final favourite in [false, true]) {
    test('global ${favourite ? 'favourites' : 'search'} loads bounded pages and stops at the total', () async {
      final api = _Service();
      final container = ProviderContainer(overrides: [jellyApiProvider.overrideWith(() => _Api((_) => api))]);
      addTearDown(container.dispose);
      final provider = librarySearchProvider(_search);
      container.listen(provider, (_, _) {});
      final notifier = container.read(provider.notifier);

      final first = notifier.initRefresh(
        parentIds: [],
        filters: LibraryFilterModel(searchQuery: favourite ? '' : 'test', favourites: favourite ? true : null),
      );
      await _nextTurn();
      expect(api.queries.single,
          (limit: 500, offset: 0, query: favourite ? null : 'test', favourite: favourite ? true : null));
      api.complete(0, 'a', 2);
      await first;

      final second = notifier.loadMore();
      expect(api.queries.last.offset, 1);
      api.complete(1, 'b', 2);
      await second;
      expect(container.read(provider).posters.map((item) => item.id), ['a', 'b']);
      expect(container.read(provider).totalItemCount, 2);
      await notifier.loadMore();
      expect(api.queries, hasLength(2));
    });
  }

  test('an old global search result cannot replace a newer search', () async {
    final api = _Service();
    final container = ProviderContainer(overrides: [jellyApiProvider.overrideWith(() => _Api((_) => api))]);
    addTearDown(container.dispose);
    final provider = librarySearchProvider(_search);
    container.listen(provider, (_, _) {});
    final notifier = container.read(provider.notifier);
    final older = notifier.initRefresh(parentIds: [], filters: const LibraryFilterModel(searchQuery: 'old'));
    await _nextTurn();
    notifier.setSearch('new');
    final newer = notifier.initRefresh(parentIds: []);
    await _nextTurn();
    api.complete(1, 'new', 1);
    await newer;
    api.complete(0, 'old', 1);
    await older;
    expect(container.read(provider).posters.single.id, 'new');
  });

  (LibrarySearchNotifier, LibrarySearchModel Function()) randomBrowse(_Service api, int size) {
    final container = _libraryContainer(api);
    final provider = librarySearchProvider(_search);
    container.listen(provider, (_, _) {});
    final search = container.read(provider.notifier);
    final client = container.read(clientSettingsProvider);
    container.read(clientSettingsProvider.notifier).applyRestoredSettings(client.copyWith(libraryPageSize: size));
    search.setSortBy(SortingOptions.random);
    return (search, () => container.read(provider));
  }

  for (final folder in [false, true]) {
    test('Random visits every item once and preserves prior pages, folder=$folder', () async {
      final api = _Service();
      final (search, read) = randomBrowse(api, 2);
      if (folder) {
        search.setFolderOverwrite({_movie('folder'): true});
      } else {
        search.setViews(await search.loadViews(['movies']));
      }

      final first = search.loadMore();
      api.requests.single.complete(_ok(ServerQueryResult(items: [_movie('a'), _movie('b')], totalRecordCount: 4)));
      await first;
      final visible = read().posters.toList();
      final second = search.loadMore();
      // A server allowed to reshuffle can return CDAB at offset two, repeating AB.
      final repeated = api.sortFields.last?.contains(ItemSortBy.random) ?? false;
      api.requests.last.complete(
        _ok(
          ServerQueryResult(
            items: repeated ? [_movie('a'), _movie('b')] : [_movie('c'), _movie('d')],
            totalRecordCount: 4,
          ),
        ),
      );
      await second;
      await search.loadMore();
      final state = read();
      expect(state.posters.map((item) => item.id), unorderedEquals(['a', 'b', 'c', 'd']));
      expect(state.posters.take(2), orderedEquals(visible));
      expect(state.allDoneFetching, isTrue);
      expect(api.queries.map((query) => query.offset), [null, 2]);
      expect(api.queries.map((query) => query.limit), [2, 2]);
      expect(api.sortFields, everyElement(isNot(contains(ItemSortBy.random))));
    });
  }

  test('Random with a one-item page rotates once and wraps without repeating the first entry', () async {
    final api = _Service();
    final (search, read) = randomBrowse(api, 1);
    search.setFolderOverwrite({_movie('folder'): true});

    final first = search.loadMore();
    expect(api.queries.single.limit, 0);
    api.requests.single.complete(_ok(ServerQueryResult(items: [], totalRecordCount: 4)));
    await _nextTurn();
    for (var i = 0; i < 4; i++) {
      final pending = i == 0 ? first : search.loadMore();
      expect(api.queries.last.limit, 1);
      api.complete(i + 1, 'item-${api.queries.last.offset}', 4);
      await pending;
    }
    await search.loadMore();
    expect(api.queries, hasLength(5));
    expect(api.sortFields, everyElement(isNot(contains(ItemSortBy.random))));
    expect(read().posters.map((item) => item.id), unorderedEquals(['item-0', 'item-1', 'item-2', 'item-3']));
  });

  test('a changed sort discards the pending Random count before requesting any media', () async {
    final api = _Service();
    final (search, read) = randomBrowse(api, 1);
    search.setFolderOverwrite({_movie('folder'): true});

    final first = search.loadMore();
    expect(api.queries.single.limit, 0);
    search.setSortBy(SortingOptions.sortName);
    api.requests.single.complete(_ok(ServerQueryResult(items: [], totalRecordCount: 5)));
    await first;
    expect(api.queries, hasLength(1));
    expect(read().posters, isEmpty);
  });

  test('Random skips disabled folders even when only one item fits and the server omits totals', () async {
    final api = _Service();
    final (search, read) = randomBrowse(api, 1);
    search.setFolderOverwrite({_movie('a'): true, _movie('b'): false});

    final first = search.loadMore();
    expect(api.queries.single.limit, 0);
    api.requests.single.complete(_ok(ServerQueryResult(items: [])));
    await _nextTurn();
    api.complete(1, 'one', null);
    await first;
    final more = search.loadMore();
    api.complete(2, 'two', null);
    await more;
    final end = search.loadMore();
    api.requests.last.complete(_ok(ServerQueryResult(items: [])));
    await end;
    expect(api.queries.map((q) => q.limit), [0, 1, 1, 1]);
    expect(api.queries.skip(1).map((q) => q.offset), [null, 1, 2]);
    expect(read().posters.map((item) => item.id), ['one', 'two']);
    expect(read().allDoneFetching, isTrue);
  });

  test('Random keeps separate offsets across unequal libraries with no per-source count probes', () async {
    final api = _Service();
    final (search, read) = randomBrowse(api, 2);
    search.setViews(await search.loadViews(['movies', 'shows']));

    final first = search.loadMore();
    api.complete(1, 'show', 1);
    api.complete(0, 'movie-1', 2);
    await first;
    final more = search.loadMore();
    api.complete(2, 'movie-2', 2);
    await more;
    await search.loadMore();
    expect(api.queries.map((q) => q.limit), [1, 1, 1]);
    expect(api.queries.map((q) => q.offset), [null, null, 1]);
    expect(api.sortFields, everyElement(isNot(contains(ItemSortBy.random))));
    expect(read().posters.map((item) => item.id), unorderedEquals(['movie-1', 'movie-2', 'show']));
  });

  test('an unpaged random library still delegates its single shuffle to the server', () async {
    final api = _Service();
    final (search, read) = randomBrowse(api, 0);
    search.setViews(await search.loadViews(['movies']));

    final first = search.loadMore();
    expect(api.queries.single.limit, isNull);
    expect(api.sortFields.single?.first, ItemSortBy.random);
    api.requests.single.complete(_ok(ServerQueryResult(items: [_movie('b'), _movie('a')])));
    await first;
    await search.loadMore();
    expect(api.queries, hasLength(1));
    expect(read().posters.map((item) => item.id), ['b', 'a']);
  });

  test('global Random advances through stable server pages and keeps every item', () async {
    final api = _Service();
    final container = ProviderContainer(overrides: [jellyApiProvider.overrideWith(() => _Api((_) => api))]);
    addTearDown(container.dispose);
    final provider = librarySearchProvider(_search);
    container.listen(provider, (_, _) {});
    final notifier = container.read(provider.notifier);
    final first = notifier.initRefresh(
      parentIds: [],
      filters: const LibraryFilterModel(searchQuery: 'test', sortingOption: SortingOptions.random),
    );
    await _nextTurn();
    api.requests.first.complete(_ok(ServerQueryResult(items: [_movie('a'), _movie('b')], totalRecordCount: 4)));
    await first;
    final second = notifier.loadMore();
    api.requests.last.complete(_ok(ServerQueryResult(items: [_movie('c'), _movie('d')], totalRecordCount: 4)));
    await second;
    expect(api.sortFields, List.filled(2, [ItemSortBy.sortname, ItemSortBy.datecreated]));
    expect(api.queries.map((query) => query.offset), [0, 2]);
    expect(container.read(provider).posters.map((item) => item.id), unorderedEquals(['a', 'b', 'c', 'd']));
  });

  test('offline playlist paging counts only usable entries and respects the requested slice', () async {
    final items = [
      SyncedItem(id: 'p', userId: 'u', itemModel: _movie('p')),
      SyncedItem(id: 'a', userId: 'u', itemModel: _movie('a')),
      SyncedItem(id: 'damaged', userId: 'u'),
      SyncedItem(id: 'b', userId: 'u', itemModel: _movie('b')),
      SyncedItem(id: 'c', userId: 'u', itemModel: _movie('c')),
    ];
    final container = ProviderContainer(
      overrides: [
        offlineStateProvider.overrideWithValue(true),
        syncProvider.overrideWith((_) => _Downloads(items)),
        jellyApiProvider.overrideWith(() => _Api((ref) => JellyService(ref, FakeJellyfinOpenApi()))),
      ],
    );
    addTearDown(container.dispose);
    final service = container.read(jellyApiProvider);
    final page = await service.playlistsPlaylistIdItemsGet(playlistId: 'p', limit: 1, startIndex: 1);
    expect(page.body!.items.map((v) => v.id), ['b']);
    expect(page.body!.totalRecordCount, 3);
    expect(page.body!.startIndex, 1);
    expect((await service.playlistsPlaylistIdItemsGet(playlistId: 'p', startIndex: 3, limit: 1)).body!.items, isEmpty);
    expect((await service.playlistsPlaylistIdItemsGet(playlistId: 'p', limit: 0)).body!.items, isEmpty);
    expect((await service.playlistsPlaylistIdItemsGet(playlistId: 'p')).body!.items.map((v) => v.id), ['a', 'b', 'c']);
    expect((await service.playlistsPlaylistIdItemsGet(playlistId: 'other')).body!.items, isEmpty);
  });

  test('offline search matches the keyword, then slices the results with the full filtered total', () async {
    final downloads = [
      SyncedItem(id: 'a', userId: 'u', itemModel: _movie('a', 'Alpha One')),
      SyncedItem(id: 'b', userId: 'u', itemModel: _movie('b', 'Alpha Two')),
      SyncedItem(id: 'c', userId: 'u', itemModel: _movie('c', 'Beta')),
    ];
    final container = ProviderContainer(overrides: [
      offlineStateProvider.overrideWithValue(true),
      syncProvider.overrideWith((_) => _Downloads(downloads)),
      jellyApiProvider.overrideWith(() => _Api((ref) => JellyService(ref, FakeJellyfinOpenApi()))),
    ]);
    addTearDown(container.dispose);
    final api = container.read(jellyApiProvider);

    final result = (await api.itemsGet(searchTerm: ' ALPHA ', startIndex: 1, limit: 1)).body!;
    expect(result.items, hasLength(1));
    expect(result.items.single.name, startsWith('Alpha'));
    expect(result.startIndex, 1);
    expect(result.totalRecordCount, 2);
    final empty = (await api.itemsGet(searchTerm: 'CHANGING KEYWORD')).body!;
    expect(empty.items, isEmpty);
    expect(empty.totalRecordCount, 0);
  });

  test('navigation, dashboard and the picker join a pending library listing without retaining stale views', () async {
    final gate = Completer<Response<BaseItemDtoQueryResult>>();
    final api = _Service()..heldViews = gate;
    final container = _libraryContainer(api);
    final views = container.read(viewsProvider.notifier);
    final jobs = List.generate(12, (_) => views.fetchLibraryList());
    gate.complete(
      _ok(
        const BaseItemDtoQueryResult(
          items: [BaseItemDto(id: 'films', name: 'Films', collectionType: CollectionType.movies)],
        ),
      ),
    );
    final lists = await Future.wait(jobs);
    expect(api.viewRequests, 1);
    expect(lists.every((items) => items?.single.id == 'films'), isTrue);
    api.heldViews = null;
    await views.fetchViews();
    expect(api.viewRequests, 2);
    expect(container.read(viewsProvider).views, hasLength(2));
  });

  test('initial home rows start independently and keep recent items when resume is slow', () async {
    final api = _Service()
      ..heldResume = Completer()
      ..latest = (id) async => _row('recent-$id');
    final container = _libraryContainer(api);
    final home = container.read(dashboardProvider.notifier);
    final loading = home.refreshDashboard();
    await _nextTurn();
    await _nextTurn();
    final launched = api.latestRequests;
    final next = api.libraryContent.where((c) => c.operation == #showsNextUpGet).length;
    api.heldResume!.complete(_ok(const BaseItemDtoQueryResult()));
    await loading;
    expect(launched, 2);
    expect(next, 1);
    expect(container.read(dashboardProvider).loading, isFalse);
    expect(container.read(viewsProvider).dashboardViews.expand((v) => v.recentlyAdded).map((i) => i.id), [
      'recent-movies',
      'recent-shows',
    ]);
  });

  test('rotating a session clears home and library data before old views return', () async {
    final api = _Service();
    final container = _libraryContainer(api);
    final home = container.read(dashboardProvider.notifier);
    final library = container.read(libraryScreenProvider.notifier);
    final views = container.read(viewsProvider.notifier);
    await home.refreshDashboard();
    await library.fetchAllLibraries();
    expect(container.read(dashboardProvider).loadedSections, isNotEmpty);
    expect(container.read(libraryScreenProvider).views, isNotEmpty);
    api.heldViews = Completer();
    final pending = views.fetchLibraryList();
    final current = container.read(userProvider)!;
    container
        .read(userProvider.notifier)
        .loginUser(current.copyWith(credentials: current.credentials.copyWith(token: 'two')));
    await container.pump();
    api.heldViews!.complete(
      _ok(
        const BaseItemDtoQueryResult(
          items: [BaseItemDto(id: 'stale', name: 'Old', collectionType: CollectionType.movies)],
        ),
      ),
    );
    expect(await pending, isNull);
    expect(container.read(viewsProvider).views, isEmpty);
    expect(container.read(dashboardProvider).loadedSections, isEmpty);
    expect(container.read(libraryScreenProvider).views, isEmpty);
  });

  test('library entry reuses already loaded views, and switching fetches only the selected library', () async {
    final api = _Service();
    final container = ProviderContainer(overrides: [
      jellyApiProvider.overrideWith(() => _Api((_) => api)),
      jellyfinWebSocketProvider.overrideWith((_) => const Stream.empty()),
    ]);
    addTearDown(container.dispose);
    await container.read(viewsProvider.notifier).fetchViews();

    final library = container.read(libraryScreenProvider.notifier);
    await library.fetchAllLibraries();
    final shows = container.read(libraryScreenProvider).views.last;
    api.libraryContent.clear();
    await library.selectLibrary(shows);

    expect(api.viewRequests, 1);
    expect(api.latestRequests, 0);
    expect(api.libraryContent.map((entry) => entry.view), List.filled(4, 'shows'));

    await library.fetchAllLibraries(refreshViews: true);
    expect(api.viewRequests, 2);
    expect(api.latestRequests, 0);
    expect(container.read(libraryScreenProvider).selectedViewModel?.id, 'shows');
  });

  test('pending dashboard and library metadata cannot publish after signing out', () async {
    final api = _Service()..heldLatest = Completer();
    final container = ProviderContainer(overrides: [
      jellyApiProvider.overrideWith(() => _Api((_) => api)),
      jellyfinWebSocketProvider.overrideWith((_) => const Stream.empty()),
      userProvider.overrideWith(_SignedIn.new),
    ]);
    addTearDown(container.dispose);
    final views = container.read(viewsProvider.notifier);
    final library = container.read(libraryScreenProvider.notifier);
    await views.fetchViews();
    final dashboard = views.fetchRecentlyAdded();
    await _nextTurn();
    expect(api.latestRequests, 2);
    api.heldViews = Completer();
    final picker = library.fetchAllLibraries(refreshViews: true);
    views.clear();
    library.clear();

    api.heldLatest!.complete(_ok(const [
      BaseItemDto(id: 'old-latest', name: 'Old account latest', type: BaseItemKind.movie),
    ]));
    api.heldViews!.complete(_ok(const BaseItemDtoQueryResult(items: [
      BaseItemDto(id: 'old', name: 'Old account', collectionType: CollectionType.movies),
    ])));
    await dashboard;
    await picker;
    expect(container.read(viewsProvider).views, isEmpty);
    expect(container.read(libraryScreenProvider).views, isEmpty);
    expect(api.libraryContent, isEmpty);
  });
}
