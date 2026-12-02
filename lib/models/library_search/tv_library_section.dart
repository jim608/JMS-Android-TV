import 'package:fladder/jellyfin/jellyfin_open_api.enums.swagger.dart';
import 'package:fladder/models/view_model.dart';

enum TvLibrarySection {
  anime,
  series;

  bool _matches(String title) {
    var label = title.trim().toUpperCase().replaceAll('（', '(').replaceAll('）', ')');
    final suffix = '(${name.toUpperCase()})';
    if (label.endsWith(suffix)) label = label.substring(0, label.length - suffix.length).trimRight();
    return switch (this) {
      anime => const {'ANIME', '動漫', '動畫', '动漫', '动画'}.contains(label),
      series => const {'SERIES', '影集', '剧集', '劇集'}.contains(label),
    };
  }

  Iterable<ViewModel> libraries(Iterable<ViewModel> accessible) {
    final named = accessible.where((view) => _matches(view.name));
    if (this == anime || named.isNotEmpty) return named;
    // Servers without a SERIES library may use their own names for TV and mixed libraries.
    return accessible.where((view) =>
        !anime._matches(view.name) &&
        (view.collectionType == CollectionType.tvshows || view.collectionType == CollectionType.folders));
  }
}
