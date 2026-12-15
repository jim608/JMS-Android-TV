import 'package:material_ui/material_ui.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:fladder/jellyfin/jellyfin_open_api.enums.swagger.dart' as jelly;
import 'package:fladder/models/item_base_model.dart';
import 'package:fladder/providers/arguments_provider.dart';
import 'package:fladder/providers/settings/client_settings_provider.dart';
import 'package:fladder/providers/settings/home_settings_provider.dart';
import 'package:fladder/screens/shared/media/poster_widget.dart';
import 'package:fladder/screens/shared/media/tv_poster_row.dart';
import 'package:fladder/util/focus_provider.dart';
import 'package:fladder/util/item_base_model/item_base_model_extensions.dart';
import 'package:fladder/widgets/shared/horizontal_list.dart';

class PosterRow extends ConsumerWidget {
  final List<ItemBaseModel> posters;
  final String label;
  final double? collectionAspectRatio;
  final Function()? onLabelClick;
  final EdgeInsets contentPadding;
  final Function(ItemBaseModel focused)? onFocused;
  final List<jelly.ImageType>? imagePriority;
  final bool tvMode;
  final bool showSyncStatus;
  final bool showRemainingTime;
  final double revealAlignment;
  const PosterRow({
    required this.posters,
    this.contentPadding = const EdgeInsets.symmetric(horizontal: 16),
    required this.label,
    this.collectionAspectRatio,
    this.onLabelClick,
    this.onFocused,
    this.imagePriority,
    this.tvMode = false,
    this.showSyncStatus = false,
    this.showRemainingTime = false,
    this.revealAlignment = 0.5,
    super.key,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final modernTv = ref.watch(modernTvInterfaceProvider);
    if (modernTv && posters.isEmpty) return const SizedBox.shrink();
    late final type = posters.getMostCommonType;
    final autoFocus = ref.read(argumentsStateProvider).htpcMode && FocusProvider.autoFocusOf(context);
    if (modernTv &&
        const {
          FladderItemType.movie,
          FladderItemType.series,
          FladderItemType.season,
          FladderItemType.episode,
          FladderItemType.video,
        }.contains(type)) {
      final posterSize = ref.watch(clientSettingsProvider.select((settings) => settings.posterSize));
      return LayoutBuilder(
        builder: (context, constraints) {
          final viewport = constraints.hasBoundedWidth ? constraints.maxWidth : MediaQuery.sizeOf(context).width;
          final available = (viewport - contentPadding.horizontal).clamp(
            1.0,
            double.infinity,
          );
          final columns = TVLandscapePoster.columns(viewport);
          final gap = TVLandscapePoster.spacing(viewport);
          final width = ((available - (columns - 1) * gap) / columns * posterSize).clamp(
            1.0,
            available,
          );
          final height = TVLandscapePoster.cardHeight(context, width, compact: true);
          return HorizontalList<ItemBaseModel>(
            autoFocus: autoFocus,
            label: label.isNotEmpty ? label : null,
            contentPadding: contentPadding,
            itemSpacing: gap,
            onLabelClick: onLabelClick,
            items: posters,
            height: height + contentPadding.vertical,
            dominantRatio: width / height,
            itemWidthBuilder: (_) => width,
            revealAlignment: revealAlignment,
            alignFocusedItem: false,
            itemBuilder: (context, index) {
              final poster = posters[index];
              return TVLandscapePoster(
                key: ValueKey(poster.id),
                poster: poster,
                width: width,
                imagePriority: imagePriority,
                showSyncStatus: showSyncStatus,
                showRemainingTime: showRemainingTime,
                onFocused: onFocused,
              );
            },
          );
        },
      );
    }
    final dominantRatio = collectionAspectRatio ?? type.aspectRatio;
    if (tvMode) {
      return TVPosterRow(
        posters: posters,
        label: label,
        primaryRatio: dominantRatio,
        contentPadding: contentPadding,
        onLabelClick: onLabelClick,
        onFocused: onFocused,
        autoFocus: autoFocus,
      );
    }
    return HorizontalList(
      contentPadding: contentPadding,
      label: label,
      autoFocus: autoFocus,
      onLabelClick: onLabelClick,
      dominantRatio: dominantRatio,
      items: posters,
      revealAlignment: revealAlignment,
      onFocused: (index) => onFocused?.call(posters[index]),
      itemBuilder: (context, index) {
        final poster = posters[index];
        return PosterWidget(
          key: Key(poster.id),
          poster: poster,
          aspectRatio: dominantRatio,
          showSyncStatus: showSyncStatus,
          imagePriority: imagePriority,
        );
      },
    );
  }
}
