import 'package:material_ui/material_ui.dart';

import 'package:auto_route/auto_route.dart';
import 'package:fladder/models/item_base_model.dart';
import 'package:fladder/models/library_search/tv_library_section.dart';
import 'package:fladder/routes/auto_router.gr.dart';
import 'package:fladder/theme/tv_palette.dart';
import 'package:fladder/util/localization_helper.dart';
import 'package:fladder/widgets/navigation_scaffold/components/destination_model.dart';

class TvNavigationTabs extends StatelessWidget {
  const TvNavigationTabs({
    required this.destinations,
    required this.focusNodes,
    required this.currentIndex,
    required this.selectedTab,
    required this.onNavigate,
    super.key,
  });

  final List<DestinationModel> destinations;
  final Map<String, FocusNode> focusNodes;
  final int currentIndex;
  final Key? selectedTab;
  final ValueChanged<PageRouteInfo> onNavigate;

  @override
  Widget build(BuildContext context) {
    Widget tab(
      String label,
      bool selected,
      VoidCallback? action, {
      VoidCallback? onLongPress,
      required FocusNode focusNode,
    }) {
      return Semantics(
        selected: selected,
        child: TextButton(
          focusNode: focusNode,
          onPressed: action == null
              ? null
              : () {
                  focusNode.requestFocus();
                  action();
                },
          onHover: (hovering) {
            if (hovering && !focusNode.hasPrimaryFocus) {
              focusNode.requestFocus();
              action?.call();
            }
          },
          onLongPress: onLongPress,
          style: ButtonStyle(
            visualDensity: VisualDensity.standard,
            minimumSize: const WidgetStatePropertyAll(Size(52, 42)),
            padding: const WidgetStatePropertyAll(
              EdgeInsets.symmetric(horizontal: 18),
            ),
            shape: const WidgetStatePropertyAll(StadiumBorder()),
            backgroundColor: WidgetStateProperty.resolveWith((states) {
              if (states.contains(WidgetState.focused)) return Colors.white;
              return selected ? const Color(0x34FFFFFF) : Colors.transparent;
            }),
            foregroundColor: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.focused)
                  ? TvPalette.canvas
                  : selected
                      ? Colors.white
                      : const Color(0xFFD5D9DE),
            ),
            overlayColor: const WidgetStatePropertyAll(Colors.white12),
            textStyle: WidgetStatePropertyAll(
              Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
          child: Text(label, maxLines: 1),
        ),
      );
    }

    return DecoratedBox(
      decoration: const ShapeDecoration(
        color: TvPalette.glass,
        shape: StadiumBorder(side: BorderSide(color: Color(0x30FFFFFF))),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (index, destination) in destinations.indexed) ...[
                if (destination.route is DashboardRoute || destination.route is FavouritesRoute)
                  tab(
                    destination.route is DashboardRoute ? context.localized.home : destination.label,
                    index == currentIndex && selectedTab == null,
                    () => onNavigate(destination.route!),
                    focusNode: focusNodes[destination.route!.routeName]!,
                    onLongPress: destination.onLongPress,
                  ),
                if (destination.route is DashboardRoute) ...[
                  tab(
                    FladderItemType.movie.label(context.localized, count: 2),
                    selectedTab == const ValueKey(FladderItemType.movie),
                    () => onNavigate(LibrarySearchRoute(
                      types: const {FladderItemType.movie: true}, recursive: true, key: const ValueKey(FladderItemType.movie),
                    )),
                    focusNode: focusNodes[FladderItemType.movie.name]!,
                  ),
                  for (final section in TvLibrarySection.values)
                    tab(
                      section == TvLibrarySection.anime
                          ? context.localized.jmsTvAnimeTab
                          : context.localized.jmsTvSeriesTab(FladderItemType.series.label(context.localized, count: 2)),
                      selectedTab == ValueKey(section),
                      () => onNavigate(LibrarySearchRoute(
                        types: {if (section == TvLibrarySection.anime) FladderItemType.movie: true, FladderItemType.series: true},
                        recursive: true,
                        key: ValueKey(section),
                      )),
                      focusNode: focusNodes[section.name]!,
                    ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}
