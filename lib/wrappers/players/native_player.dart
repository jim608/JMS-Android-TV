import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import 'package:jms/jellyfin/jellyfin_open_api.enums.swagger.dart' show SubtitleDeliveryMethod;
import 'package:jms/models/items/media_streams_model.dart';
import 'package:jms/models/playback/direct_playback_model.dart';
import 'package:jms/models/playback/offline_playback_model.dart';
import 'package:jms/models/playback/playback_model.dart';
import 'package:jms/models/playback/transcode_playback_model.dart';
import 'package:jms/models/playback/tv_playback_model.dart';
import 'package:jms/models/settings/arguments_model.dart';
import 'package:jms/models/settings/video_player_settings.dart';
import 'package:jms/services/remote_control/native_remote_tracks.dart';
import 'package:jms/src/video_player_helper.g.dart';
import 'package:jms/wrappers/players/base_player.dart';
import 'package:jms/wrappers/players/player_states.dart';

bool nativeActivityStarted = false;

typedef NativeRemoteState = ({bool paused, Duration position, Duration duration});

List<SubtitleTrack> nativeSubtitleTracks(PlaybackModel model) {
  final transcoded = model.isServerTranscoded;
  final url = transcoded ? Uri.tryParse(model.media?.url ?? '') : null;
  final query = {
    for (final entry in (url?.queryParameters ?? const <String, String>{}).entries)
      entry.key.toLowerCase(): entry.value,
  };
  final encodedIndex = query['subtitlemethod']?.toLowerCase() == 'encode'
      ? int.tryParse(query['subtitlestreamindex'] ?? '') ?? model.mediaStreams?.defaultSubStreamIndex
      : null;
  return (model.subStreams ?? []).map((sub) {
    final delivery = transcoded ? sub.deliveryMethod : null;
    final inStream = delivery == SubtitleDeliveryMethod.embed || delivery == SubtitleDeliveryMethod.hls;
    final bitmapNeedsServer = sub.isBitmapSubtitle &&
        !inStream &&
        (transcoded || (model is DirectPlaybackModel && sub.isExternal));
    final onServer = sub.index >= 0 &&
        (sub.index == encodedIndex ||
            delivery == SubtitleDeliveryMethod.encode ||
            delivery == SubtitleDeliveryMethod.drop ||
            bitmapNeedsServer);
    final sidecar = !onServer && !inStream && (delivery == SubtitleDeliveryMethod.$external || sub.isExternal);
    return SubtitleTrack(
      name: sub.displayTitle,
      languageCode: sub.language,
      codec: sub.codec,
      index: sub.index,
      external: sidecar,
      url: sidecar ? sub.url : null,
      serverRendered: onServer,
    );
  }).toList();
}

class NativePlayer extends BasePlayer implements VideoPlayerListenerCallback {
  bool? playWhenReady;
  bool _foreground = false;
  int _streamEpoch = 0;
  bool _acceptRemoteState = false;
  NativeRemoteState? _confirmedState;

  // Flutter's activity is paused even while the TV video is visible. Only the
  // player activity can distinguish that from the TV returning to its launcher.
  bool get foreground => leanBackMode && nativeActivityStarted && _foreground;
  NativeRemoteState? get remoteState => foreground ? _confirmedState : null;

  @override
  Future<void> onActivityForegroundChanged(bool foreground) async {
    _foreground = foreground;
  }

  final player = VideoPlayerApi();
  final activity = NativeVideoActivity();

  void _clearRemoteState() {
    _streamEpoch++;
    _acceptRemoteState = false;
    _confirmedState = null;
  }

  @override
  Future<void> dispose() async {
    _clearRemoteState();
    _foreground = false;
    nativeActivityStarted = false;
    return activity.disposeActivity();
  }

  @override
  Future<void> init(VideoPlayerSettingsModel settings, {bool lowResourceMode = false}) async =>
      VideoPlayerListenerCallback.setUp(this);

  @override
  Future<void> loop(bool loop) {
    return player.setLooping(loop);
  }

  @override
  Future<void> loadVideo(String url, bool play, {Duration startPosition = Duration.zero}) async {
    // Media3 can still emit the previous item's position during a pending open.
    _clearRemoteState();
    final epoch = _streamEpoch;
    playWhenReady = play;
    lastState.update(position: startPosition, duration: Duration.zero, completed: false);
    final accepted = await player.open(url, play);
    if (epoch == _streamEpoch) _acceptRemoteState = accepted;
  }

  @override
  Future<StartResult> open(BuildContext newContext) async {
    nativeActivityStarted = true;
    try {
      return await activity.launchActivity();
    } finally {
      _foreground = false;
      _clearRemoteState();
      nativeActivityStarted = false;
    }
  }

  @override
  Future<void> pause() async {
    await player.pause();
    playWhenReady = false;
    lastState = lastState.update(playing: false);
    _stateController.add(lastState);
  }

  @override
  Future<void> play() async {
    await player.play();
    playWhenReady = true;
    lastState = lastState.update(playing: true);
    _stateController.add(lastState);
  }

  @override
  Future<void> playOrPause() async {
    if (playWhenReady ?? lastState.playing) {
      return pause();
    } else {
      return play();
    }
  }

  @override
  Future<void> seek(Duration position) {
    return player.seekTo(position.inMilliseconds);
  }

  @override
  Future<int> setAudioTrack(AudioStreamModel? model, PlaybackModel playbackModel) async {
    return model?.index ?? 0;
  }

  @override
  Future<void> setSpeed(double speed) async {}

  @override
  Future<int> setSubtitleTrack(SubStreamModel? model, PlaybackModel playbackModel) async {
    return model?.index ?? 0;
  }

  @override
  Future<void> setVolume(double volume) async {
    return player.setVolume(volume);
  }

  @override
  Future<void> stop() async {
    // stopBeforePlayback also stops the stream when reusing the same TV
    // activity for the next title. Only an activity exit ends its foreground.
    _clearRemoteState();
    return player.stop();
  }

  @override
  Future<Uint8List?> takeScreenshot() async {
    return null;
  }

  @override
  Widget? subtitles(bool showOverlay, {GlobalKey<State<StatefulWidget>>? controlsKey}) => null;

  @override
  Widget? videoWidget(Key key, BoxFit fit) => null;

  @override
  Future<void> onPlaybackStateChanged(PlaybackState state) async {
    playWhenReady = state.playWhenReady;
    lastState = lastState.update(
      playing: state.playing,
      completed: state.completed && !state.failed,
      // Media3 reports TIME_UNSET while preparing or changing tracks.
      duration: state.duration > 0 ? Duration(milliseconds: state.duration) : Duration.zero,
      position: Duration(milliseconds: state.position),
      buffer: Duration(milliseconds: state.buffered),
      buffering: state.buffering,
    );
    final ready = state.playWhenReady;
    if (!_acceptRemoteState || state.failed || state.completed || state.position < 0 || ready == null) {
      _confirmedState = null;
    } else {
      // A play request during initial buffering isn't playback confirmation.
      // Preserve an existing transport state through rebuffering, but require
      // Media3's isPlaying before reporting a new play or resume as successful.
      final paused = !ready ? true : state.playing ? false : _confirmedState?.paused;
      _confirmedState = paused == null
          ? null
          : (paused: paused, position: lastState.position, duration: lastState.duration);
    }
    _stateController.add(lastState);
  }

  final StreamController<PlayerState> _stateController = StreamController.broadcast();

  @override
  Stream<PlayerState> get stateStream => _stateController.stream;

  Future<void> sendTVGuideModel(TVGuideModel guide) async {
    await player.sendTVGuideModel(guide);
  }

  Future<void> sendPlaybackDataToNative(
    BuildContext? context,
    PlaybackModel model,
    Duration startPosition,
  ) async {
    final nativeCurrentItem = switch (model) {
      TvPlaybackModel tvModel => SimpleItemModel(
          id: tvModel.channel.id,
          title: tvModel.channel.name,
          subTitle: tvModel.playingProgram?.name,
          overview: tvModel.playingProgram?.overview ?? tvModel.channel.overview.summary,
          logoUrl: tvModel.channel.getPosters?.logo?.path ?? tvModel.channel.images?.logo?.path,
          primaryPoster: tvModel.playingProgram?.images?.primary?.path ?? tvModel.channel.images?.primary?.path ?? "",
        ),
      _ => model.item.toSimpleItem(context),
    };

    final sourceStreams = model.mediaStreams ?? model.item.streamModel;
    final sourceVideo = sourceStreams?.videoStreams.firstOrNull;
    final playableData = PlayableData(
      currentItem: nativeCurrentItem,
      startPosition: startPosition.inMilliseconds,
      description: model.item.overview.summary,
      defaultAudioTrack: model.mediaStreams?.defaultAudioStreamIndex ?? 1,
      nextVideo: model.nextVideo?.toSimpleItem(context),
      previousVideo: model.previousVideo?.toSimpleItem(context),
      audioTracks: model.audioStreams
              ?.map(
                (audio) => AudioTrack(
                  name: audio.displayTitle,
                  languageCode: audio.language,
                  codec: audio.codec,
                  index: audio.index,
                  external: false,
                ),
              )
              .toList() ??
          [],
      defaultSubtrack: model.mediaStreams?.defaultSubStreamIndex ?? -1,
      subtitleTracks: nativeSubtitleTracks(model),
      segments: model.mediaSegments?.segments
              .where((segment) => segment.explicitBounds)
              .map(
                (e) => MediaSegment(
                  type: MediaSegmentType.values.firstWhere((element) => element.name == e.type.name),
                  name: context != null ? e.type.label(context) : e.type.name,
                  start: e.start.inMilliseconds,
                  end: e.end.inMilliseconds,
                ),
              )
              .toList() ??
          [],
      trickPlayModel: model.trickPlay != null
          ? TrickPlayModel(
              width: model.trickPlay!.width,
              height: model.trickPlay!.height,
              tileWidth: model.trickPlay!.tileWidth,
              tileHeight: model.trickPlay!.tileHeight,
              thumbnailCount: model.trickPlay!.thumbnailCount,
              interval: model.trickPlay!.interval.inMilliseconds,
              images: model.trickPlay?.images ?? [])
          : null,
      chapters: model.chapters
              ?.map((e) => Chapter(name: e.name, url: e.imageUrl, time: e.startPosition.inMilliseconds))
              .toList() ??
          [],
      mediaInfo: MediaInfo(
        playbackType: switch (model) {
          DirectPlaybackModel() => PlaybackType.direct,
          OfflinePlaybackModel() => PlaybackType.offline,
          TranscodePlaybackModel() => PlaybackType.transcoded,
          TvPlaybackModel() => PlaybackType.tv,
          _ => PlaybackType.direct,
        },
        videoInformation: sourceStreams?.mediaInfoTag ?? " ",
        sourceVideoCodec: sourceVideo?.codec,
        sourceVideoBitrate: sourceVideo?.bitRate,
      ),
      url: model.media?.url ?? "",
      videoWidth: model.mediaStreams?.videoStreams.firstOrNull?.width,
      videoHeight: model.mediaStreams?.videoStreams.firstOrNull?.height,
      videoFrameRate: model.mediaStreams?.videoStreams.firstOrNull?.frameRate,
    );
    await player.sendPlayableModel(playableData);
    await NativeRemoteTracks.bind(model);
  }
}
