import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:jms/jellyfin/jellyfin_open_api.swagger.dart' as dto;
import 'package:jms/l10n/generated/app_localizations.dart';
import 'package:jms/localization_delegates.dart';
import 'package:jms/models/account_model.dart';
import 'package:jms/models/credentials_model.dart';
import 'package:jms/models/item_base_model.dart';
import 'package:jms/models/items/episode_model.dart';
import 'package:jms/models/items/movie_model.dart';
import 'package:jms/providers/settings/home_settings_provider.dart';
import 'package:jms/providers/syncplay_provider.dart';
import 'package:jms/providers/user_provider.dart';
import 'package:jms/providers/video_player_provider.dart';
import 'package:jms/screens/details_screens/components/overview_header.dart';
import 'package:jms/screens/video_player/components/syncplay_dialog.dart';
import 'package:jms/services/syncplay/syncplay_models.dart';
import 'package:jms/util/adaptive_layout/adaptive_layout.dart';
import 'package:jms/util/adaptive_layout/adaptive_layout_model.dart';
import 'package:jms/util/poster_defaults.dart';
import 'package:jms/widgets/shared/controller_navigation.dart';
import 'package:jms/widgets/shared/syncplay_item_button.dart';

final _account = AccountModel(
  id: '44444444444444444444444444444444',
  name: 'Fixture viewer',
  avatar: '',
  lastUsed: DateTime.utc(2026),
  credentials: CredentialsModel(
    url: 'https://fixture.example.invalid',
    token: 'synthetic',
    serverId: 'fixture-server',
    deviceId: 'living-room',
  ),
  policy: const dto.UserPolicy(
    authenticationProviderId: 'fixture',
    passwordResetProviderId: 'fixture',
    syncPlayAccess: dto.SyncPlayUserAccessType.createandjoingroups,
  ),
);

final _movie = MovieModel.fromBaseDto(
  const dto.BaseItemDto(
    id: '11111111111111111111111111111111',
    name: 'Fixture movie',
    locationType: dto.LocationType.filesystem,
  ),
  null,
);

EpisodeModel _episode(dto.LocationType location) => EpisodeModel.fromBaseDto(
  dto.BaseItemDto(
    id: '22222222222222222222222222222222',
    name: 'Episode',
    seriesName: 'Series',
    seriesId: '33333333333333333333333333333333',
    indexNumber: 3,
    parentIndexNumber: 1,
    locationType: location,
  ),
  null,
);

class _User extends User {
  _User(this.viewer);
  final AccountModel? viewer;

  @override
  AccountModel? build() => viewer;
}

class _Room extends SyncPlayNotifier {
  _Room(super.ref);

  final createdItems = <String>[];
  final cancelled = <int>[];
  int? _ticket;

  @override
  Future<void> refreshPermission() async {}

  @override
  int? beginHomeCreate(String itemId) {
    createdItems.add(itemId);
    _ticket = 7;
    state = const SyncPlayViewState(busy: true, preparingPlayback: true);
    return _ticket;
  }

  @override
  Future<void> cancelHomeJoin(int ticket) async {
    cancelled.add(ticket);
    _ticket = null;
    state = const SyncPlayViewState();
  }

  @override
  bool consumeHomeJoin(int ticket) {
    if (ticket != _ticket || ticket != state.readyHomeJoin) return false;
    _ticket = null;
    return true;
  }

  void ready() {
    state = SyncPlayViewState(
      readyHomeJoin: 7,
      room: SyncPlayControllerState(
        status: SyncPlayStatus.joined,
        group: SyncPlayGroup(
          groupId: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
          groupName: 'JMS-123456',
          participants: const ['Host'],
          lastUpdatedAt: DateTime.utc(2026),
        ),
      ),
    );
  }
}

class _Player extends VideoPlayerNotifier {
  _Player(super.ref, this.open);

  final VoidCallback open;

  @override
  Future<void> openPlayer(BuildContext context) async => open();
}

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

Future<void> _details(
  WidgetTester tester,
  ItemBaseModel item,
  AccountModel? account, {
  Locale locale = const Locale('en'),
  VoidCallback? open,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(960, 540);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        userProvider.overrideWith(() => _User(account)),
        modernTvInterfaceProvider.overrideWithValue(true),
        syncPlayProvider.overrideWith(_Room.new),
        videoPlayerProvider.overrideWith(
          (ref) => open == null
              ? throw StateError('Normal playback must remain closed')
              : _Player(ref, open),
        ),
      ],
      child: MaterialApp(
        locale: locale,
        localizationsDelegates: JmsLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: _television,
        home: Scaffold(
          body: ControllerNavigation(
            onBack: () {},
            child: ListView(
              children: [
                OverviewHeader(
                  name: item.name,
                  mainButton: FilledButton(
                    autofocus: true,
                    onPressed: () {},
                    child: const Text('Play'),
                  ),
                  centerButtons: Wrap(
                    children: [
                      SyncPlayItemButton(item: item, showLabel: true),
                      IconButton(
                        onPressed: () {},
                        icon: const Icon(Icons.favorite),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  for (final episode in [false, true]) {
    testWidgets(
      'TV D-pad opens the right ${episode ? "episode" : "movie"} and returns to its host button',
      (tester) async {
        final item = episode ? _episode(dto.LocationType.filesystem) : _movie;
        final label = episode ? '一起看' : 'Watch together';
        await _details(
          tester,
          item,
          _account,
          locale: episode
              ? const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant')
              : const Locale('en'),
        );
        final button = find.text(label);
        expect(button.hitTestable(), findsOneWidget);
        expect(Focus.of(tester.element(find.text('Play'))).hasFocus, isTrue);
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pumpAndSettle();
        expect(Focus.of(tester.element(button)).hasFocus, isTrue);
        await tester.sendKeyEvent(LogicalKeyboardKey.select);
        await tester.pumpAndSettle();
        final dialog = tester.widget<SyncPlayDialog>(
          find.byType(SyncPlayDialog),
        );
        expect(dialog.joinFromHome, isTrue);
        expect(dialog.createItemId, item.id);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.byType(SyncPlayDialog), findsNothing);
        expect(Focus.of(tester.element(button)).hasFocus, isTrue);
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final cancelled in [false, true]) {
    testWidgets(
      'TV episode starts once after Ready unless cancelled ($cancelled)',
      (tester) async {
        final item = _episode(dto.LocationType.filesystem);
        var opens = 0;
        await _details(tester, item, _account, open: () => opens++);
        final entry = find.byType(SyncPlayItemButton);
        final scope = ProviderScope.containerOf(
          tester.element(entry),
          listen: false,
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.select);
        await tester.pumpAndSettle();
        final room = scope.read(syncPlayProvider.notifier) as _Room;
        expect(room.createdItems, isEmpty);
        expect(find.byType(TextField), findsNothing);
        expect(
          find.byKey(const Key('syncplay-home-create')).hitTestable(),
          findsOneWidget,
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.select);
        await tester.pump();
        expect(room.createdItems, [item.id]);
        expect(opens, 0);
        if (cancelled) {
          await tester.sendKeyEvent(LogicalKeyboardKey.gameButtonB);
          await tester.pumpAndSettle();
          expect(room.cancelled, [7]);
        }
        room.ready();
        await tester.pumpAndSettle();
        expect(opens, cancelled ? 0 : 1);
        expect(find.byType(SyncPlayDialog), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('a missing episode cannot start a room', (tester) async {
    await _details(tester, _episode(dto.LocationType.virtual), _account);
    expect(find.text('Watch together'), findsNothing);
  });

  testWidgets('a join-only user has no create button on a title', (
    tester,
  ) async {
    await _details(
      tester,
      _movie,
      _account.copyWith(
        policy: _account.policy!.copyWith(
          syncPlayAccess: dto.SyncPlayUserAccessType.joingroups,
        ),
      ),
    );
    expect(find.text('Watch together'), findsNothing);
  });

  testWidgets('a signed-out user has no create button on a title', (
    tester,
  ) async {
    await _details(tester, _movie, null);
    expect(find.text('Watch together'), findsNothing);
  });
}
