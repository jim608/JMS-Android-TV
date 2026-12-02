import 'package:material_ui/material_ui.dart';

import 'package:auto_route/auto_route.dart';
import 'package:fladder/models/item_base_model.dart';
import 'package:fladder/routes/auto_router.gr.dart';
import 'package:fladder/util/localization_helper.dart';
import 'package:fladder/widgets/navigation_scaffold/components/destination_model.dart';

class TvNavigationTabs extends StatelessWidget {
  const TvNavigationTabs({
    required this.destinations,
    required this.focusNodes,
    required this.currentIndex,
    required this.selectedType,
    required this.onNavigate,
    super.key,
  });

  final List<DestinationModel> destinations;
  final Map<String, FocusNode> focusNodes;
  final int currentIndex;
  final FladderItemType? selectedType;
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
          onPressed: action,
          onHover: (hovering) {
            if (hovering && !focusNode.hasPrimaryFocus) {
              focusNode.requestFocus();
              action?.call();
            }
          },
          onLongPress: onLongPress,
          style: ButtonStyle(
            visualDensity: VisualDensity.compact,
            minimumSize: const WidgetStatePropertyAll(Size(52, 42)),
            padding: const WidgetStatePropertyAll(
              EdgeInsets.symmetric(horizontal: 18),
            ),
            shape: const WidgetStatePropertyAll(StadiumBorder()),
            backgroundColor: WidgetStateProperty.resolveWith((states) {
              if (states.contains(WidgetState.focused)) return Colors.white;
              return selected ? const Color(0xFF34403F) : Colors.transparent;
            }),
            foregroundColor: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.focused)
                  ? const Color(0xFF14201E)
                  : Colors.white,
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
      decoration: ShapeDecoration(
        color: const Color(0xEF131D1D),
        shape: StadiumBorder(
          side: BorderSide(color: Colors.white.withAlpha(48)),
        ),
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
                    index == currentIndex && selectedType == null,
                    () => onNavigate(destination.route!),
                    focusNode: focusNodes[destination.route!.routeName]!,
                    onLongPress: destination.onLongPress,
                  ),
                if (destination.route is DashboardRoute)
                  for (final type in [FladderItemType.movie, FladderItemType.series])
                    tab(
                      type.label(context.localized, count: 2),
                      selectedType == type,
                      () => onNavigate(LibrarySearchRoute(types: {type: true}, recursive: true, key: ValueKey(type))),
                      focusNode: focusNodes[type.name]!,
                    ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
