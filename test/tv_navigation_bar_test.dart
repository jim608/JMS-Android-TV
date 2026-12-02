import 'dart:convert';

import 'package:fladder/models/item_base_model.dart';
import 'package:fladder/models/settings/client_settings_model.dart';
import 'package:fladder/providers/settings/client_settings_provider.dart';
import 'package:fladder/providers/settings/home_settings_provider.dart';
import 'package:fladder/screens/library_search/library_search_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/widgets.dart';

void main() {
  test('browsing a TV category keeps the keyboard closed while explicit search can autofocus', () {
    expect(const LibrarySearchScreen().autofocusSearch, isTrue);
    for (final type in [FladderItemType.movie, FladderItemType.series]) {
      expect(LibrarySearchScreen(types: {type: true}, recursive: true).autofocusSearch, isTrue);
      expect(LibrarySearchScreen(key: ValueKey(type), types: {type: true}, recursive: true).autofocusSearch, isFalse);
    }
  });
  for (final modernTv in [true, false]) {
    test(
      'legacy layout and explicit TV navigation choice round-trip, modern=$modernTv',
      () {
        final container = ProviderContainer(
          overrides: [modernTvInterfaceProvider.overrideWithValue(modernTv)],
        );
        addTearDown(container.dispose);
        final client = container.read(clientSettingsProvider.notifier);
        final legacy =
            jsonDecode(jsonEncode(container.read(clientSettingsProvider)))
                  as Map<String, dynamic>
              ..remove('preferTVSideNavigation');
        for (final wasExpanded in [false, true]) {
          client.applyRestoredSettings(
            ClientSettingsModel.fromJson({
              ...legacy,
              'useTVExpandedLayout': wasExpanded,
            }),
          );
          expect(
            container.read(tvTopNavigationProvider),
            modernTv || wasExpanded,
          );
        }
        client.setExpandedTVLayout(false);
        final saved =
            jsonDecode(jsonEncode(container.read(clientSettingsProvider)))
                as Map<String, dynamic>;
        client.applyRestoredSettings(ClientSettingsModel.fromJson(saved));
        expect(container.read(tvTopNavigationProvider), isFalse);
        client.setExpandedTVLayout(true);
        expect(container.read(tvTopNavigationProvider), isTrue);
      },
    );
  }
}
