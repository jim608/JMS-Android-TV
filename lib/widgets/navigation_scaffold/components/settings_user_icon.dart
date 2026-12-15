import 'package:material_ui/material_ui.dart';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:iconsax_plus/iconsax_plus.dart';

import 'package:fladder/providers/update_provider.dart';
import 'package:fladder/providers/user_provider.dart';
import 'package:fladder/routes/auto_router.gr.dart';
import 'package:fladder/screens/shared/flat_button.dart';
import 'package:fladder/screens/shared/user_icon.dart';
import 'package:fladder/theme/tv_palette.dart';
import 'package:fladder/util/adaptive_layout/adaptive_layout.dart';
import 'package:fladder/util/localization_helper.dart';
import 'package:fladder/util/theme_extensions.dart';

class SettingsUserIcon extends ConsumerWidget {
  const SettingsUserIcon({this.television = false, this.onNavigate, super.key});

  final bool television;
  final VoidCallback? onNavigate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final size = television ? 14.0 : 24.0;
    final user = ref.watch(userProvider);
    final hasNewUpdate = ref.watch(hasNewUpdateProvider);
    void openSettings() {
      onNavigate?.call();
      context.router.push(
        AdaptiveLayout.layoutModeOf(context) == LayoutMode.single
            ? const SettingsRoute()
            : const ClientSettingsRoute(),
      );
    }

    void lock() {
      onNavigate?.call();
      context.router.push(const LockRoute());
    }

    final icon = Stack(
      alignment: Alignment.bottomRight,
      children: [
        if (television && user == null)
          const Center(child: Icon(Icons.person_outline_rounded))
        else
          UserIcon(user: user, cornerRadius: television ? 24 : 8),
        if (hasNewUpdate)
          Transform.translate(
            offset: Offset(size / 4, size / 4),
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                color: context.colors.surface,
                shape: BoxShape.circle,
              ),
              child: Padding(
                padding: const EdgeInsets.all(2),
                child: FittedBox(
                  child: Icon(
                    IconsaxPlusBold.information,
                    color: context.colors.primary,
                  ),
                ),
              ),
            ),
          ),
      ],
    );

    return Tooltip(
      message: context.localized.settings,
      waitDuration: const Duration(seconds: 1),
      child: television
          ? OutlinedButton(
              key: const ValueKey('tv-account-avatar'),
              onPressed: openSettings,
              onLongPress: lock,
              style: OutlinedButton.styleFrom(
                fixedSize: const Size.square(48),
                minimumSize: const Size.square(44),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding: const EdgeInsets.all(4),
                shape: const CircleBorder(),
                backgroundColor: TvPalette.glass,
                foregroundColor: Colors.white,
              ).copyWith(
                side: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.focused)
                    ? const BorderSide(color: Colors.white, width: 2)
                    : const BorderSide(color: Color(0x8CFFFFFF))),
              ),
              child: SizedBox.square(dimension: 38, child: HeroMode(enabled: false, child: icon)),
            )
          : FlatButton(onLongPress: lock, onTap: openSettings, child: icon),
    );
  }
}
