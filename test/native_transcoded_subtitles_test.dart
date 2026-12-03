import 'package:fladder/jellyfin/jellyfin_open_api.enums.swagger.dart';
import 'package:fladder/models/items/media_streams_model.dart';
import 'package:fladder/models/playback/playback_model.dart';
import 'package:fladder/models/settings/video_player_settings.dart';
import 'package:fladder/profiles/default_profile.dart';
import 'package:fladder/src/video_player_helper.g.dart' show PlaybackState;
import 'package:fladder/wrappers/players/native_player.dart';
import 'package:flutter_test/flutter_test.dart';

class _Media extends Fake implements PlaybackModel {
  _Media(
    this.subStreams, {
    String url = 'https://example.invalid/main.m3u8',
    this.isServerTranscoded = true,
  }) : media = Media(url: url);
  @override
  final List<SubStreamModel> subStreams;
  @override
  final Media media;
  @override
  final bool isServerTranscoded;
}

SubStreamModel _track(
  int index,
  String codec,
  String method, {
  bool external = true,
}) => SubStreamModel.fromMap({
  'index': index,
  'codec': codec,
  'deliveryMethod': method,
  'isExternal': external,
  'url': 'https://example.invalid/Stream.$codec',
});

void main() {
  test('low-resource TV bounds default video transcodes without limiting direct playback', () {
    final tv = defaultProfile(PlayerOptions.nativePlayer);
    final limited = playbackDeviceProfile(
      profile: tv,
      player: PlayerOptions.nativePlayer,
      liveTv: false,
      lowResourceTv: true,
    )!;

    expect(limited.maxStreamingBitrate, tv.maxStreamingBitrate);
    expect(limited.directPlayProfiles, tv.directPlayProfiles);
    expect(limited.subtitleProfiles, tv.subtitleProfiles);
    final condition = limited.transcodingProfiles!.single.conditions!.single;
    expect(condition.property, ProfileConditionValue.videobitrate);
    expect(condition.condition, ProfileConditionType.lessthanequal);
    expect(condition.value, '10000000');

    for (final (player, liveTv, lowResourceTv, requestedBitrate) in [
      (PlayerOptions.nativePlayer, false, false, null),
      (PlayerOptions.nativePlayer, true, true, null),
      (PlayerOptions.nativePlayer, false, true, 0),
      (PlayerOptions.nativePlayer, false, true, 20000000),
      (PlayerOptions.libMPV, false, true, null),
    ]) {
      final profile = defaultProfile(player);
      expect(
        playbackDeviceProfile(
          profile: profile,
          player: player,
          liveTv: liveTv,
          lowResourceTv: lowResourceTv,
          requestedBitrate: requestedBitrate,
        ),
        same(profile),
      );
    }
  });

  test('only a confirmed missing hardware decoder limits AV1 direct playback', () {
    final tv = defaultProfile(PlayerOptions.nativePlayer);
    for (final decoder in [null, true, false]) {
      final profile = playbackDeviceProfile(
        profile: tv,
        player: PlayerOptions.nativePlayer,
        liveTv: false,
        lowResourceTv: true,
        requestedBitrate: 20000000,
        hardwareAv1Decoder: decoder,
      )!;
      if (decoder != false) {
        expect(profile, same(tv));
        continue;
      }
      final av1 = profile.codecProfiles!.singleWhere((codec) => codec.codec == 'av1');
      expect(
        {for (final condition in av1.conditions!) condition.property: condition.value},
        {ProfileConditionValue.width: '1280', ProfileConditionValue.height: '720'},
      );
      expect(av1.conditions!.every((condition) =>
        condition.isRequired == true && condition.condition == ProfileConditionType.lessthanequal), isTrue);
      expect(profile.codecProfiles!.first, same(tv.codecProfiles!.first));
      expect(profile.transcodingProfiles, tv.transcodingProfiles);
    }
  });

  test(
    'native negotiates styled and plain text sidecars and burns bitmap formats',
    () {
      final formats = {
        for (final p in defaultProfile(
          PlayerOptions.nativePlayer,
        ).subtitleProfiles!)
          p.format: p.method,
      };
      for (final codec in ['ass', 'ssa', 'srt', 'vtt']) {
        expect(formats[codec], SubtitleDeliveryMethod.$external);
      }
      expect(formats['pgssub'], SubtitleDeliveryMethod.encode);
    },
  );

  test(
    'a transcoded ASS file has exactly one renderer even when server delivery overrides the profile',
    () {
      final ass = _track(2, 'ass', 'External');
      final external = nativeSubtitleTracks(_Media([ass])).single;
      expect(external.external, isTrue);
      expect(external.url, endsWith('.ass'));
      expect(external.serverRendered, isFalse);
      for (final media in [
        _Media([_track(2, 'ass', 'Encode')]),
        _Media(
          [ass],
          url:
              'https://example.invalid/main.m3u8?SubtitleMethod=Encode&SubtitleStreamIndex=2',
        ),
      ]) {
        final encoded = nativeSubtitleTracks(media).single;
        expect(encoded.serverRendered, isTrue);
        expect(encoded.external, isFalse);
        expect(encoded.url, isNull);
      }
    },
  );

  test(
    'mixed tracks keep Off, server-only bitmap and extracted text independently selectable',
    () {
      final pg = _track(3, 'pgssub', 'Encode', external: false);
      final srt = _track(4, 'srt', 'External', external: false);
      final tracks = nativeSubtitleTracks(
        _Media([SubStreamModel.no(), pg, srt]),
      );
      expect(tracks.map((s) => s.index), [-1, 3, 4]);
      expect(tracks.map((s) => s.serverRendered), [false, true, false]);
      expect(tracks.map((s) => s.external), [false, false, true]);
      expect(pg.isBitmapSubtitle, isTrue);
      expect(srt.isBitmapSubtitle, isFalse);
      expect(
        nativeSubtitleTracks(
          _Media([pg], isServerTranscoded: false),
        ).single.serverRendered,
        isFalse,
      );
    },
  );

  test(
    'buffering and explicit pause keep distinct native play intentions',
    () async {
      final player = NativePlayer();
      for (final wanted in [true, false]) {
        await player.onPlaybackStateChanged(
          PlaybackState(
            position: 2319000,
            buffered: 0,
            duration: 4200000,
            playing: false,
            buffering: true,
            completed: false,
            failed: false,
            playWhenReady: wanted,
          ),
        );
        expect(player.lastState.playing, isFalse);
        expect(player.playWhenReady, wanted);
      }
    },
  );
}
