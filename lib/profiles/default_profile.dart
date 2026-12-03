import 'package:flutter/foundation.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import 'package:fladder/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:fladder/models/settings/video_player_settings.dart';
import 'package:fladder/profiles/web_profile.dart';
import 'package:fladder/providers/settings/video_player_settings_provider.dart';

final videoProfileProvider = StateProvider.autoDispose<DeviceProfile>(
    (ref) => defaultProfile(ref.watch(videoPlayerSettingsProvider.select((value) => value.wantedPlayer))));

/// Selects the profile sent with a playback request, including live TV.
DeviceProfile? playbackDeviceProfile({
  required DeviceProfile profile,
  required PlayerOptions player,
  required bool liveTv,
  bool lowResourceTv = false,
  int? requestedBitrate,
}) {
  if (liveTv) return player == PlayerOptions.nativePlayer ? profile : null;
  if (player != PlayerOptions.nativePlayer || !lowResourceTv || requestedBitrate != null) return profile;

  return profile.copyWith(transcodingProfiles: profile.transcodingProfiles?.map((transcode) {
    if (transcode.type != DlnaProfileType.video || transcode.protocol != MediaStreamProtocol.hls) return transcode;
    return transcode.copyWith(conditions: [
      ...?transcode.conditions,
      const ProfileCondition(
        condition: ProfileConditionType.lessthanequal,
        property: ProfileConditionValue.videobitrate,
        value: '10000000',
      ),
    ]);
  }).toList());
}

DeviceProfile defaultProfile(PlayerOptions player) => kIsWeb
    ? webProfile
    : player == PlayerOptions.nativePlayer
        ? _nativeSdrProfile
        : _defaultNonWebProfile;

// Keep the existing MPV/MDK negotiation unchanged. Native/TV has no verified
// display/tone-mapping contract, so it advertises a required SDR input range.
// A server accepting this profile still does not prove that its output is SDR.
final _nativeSdrProfile = _defaultNonWebProfile.copyWith(subtitleProfiles: const [
  SubtitleProfile(format: 'vtt', method: SubtitleDeliveryMethod.$external),
  SubtitleProfile(format: 'srt', method: SubtitleDeliveryMethod.$external),
  SubtitleProfile(format: 'ass', method: SubtitleDeliveryMethod.$external),
  SubtitleProfile(format: 'ssa', method: SubtitleDeliveryMethod.$external),
  SubtitleProfile(format: 'pgssub', method: SubtitleDeliveryMethod.encode),
  SubtitleProfile(format: 'dvdsub', method: SubtitleDeliveryMethod.encode),
  SubtitleProfile(format: 'dvbsub', method: SubtitleDeliveryMethod.encode),
], codecProfiles: const [
  CodecProfile(
    type: CodecType.video,
    conditions: [
      ProfileCondition(
        condition: ProfileConditionType.equalsany,
        property: ProfileConditionValue.videorangetype,
        value: 'SDR',
        isRequired: true,
      ),
    ],
  ),
]);

const _defaultNonWebProfile = DeviceProfile(
  maxStreamingBitrate: 120000000,
  maxStaticBitrate: 120000000,
  musicStreamingTranscodingBitrate: 384000,
  directPlayProfiles: [
    DirectPlayProfile(
      type: DlnaProfileType.video,
    ),
    DirectPlayProfile(
      type: DlnaProfileType.audio,
    )
  ],
  transcodingProfiles: [
    TranscodingProfile(
      audioCodec: 'aac,mp3,mp2',
      container: 'ts',
      maxAudioChannels: '2',
      protocol: MediaStreamProtocol.hls,
      type: DlnaProfileType.video,
      videoCodec: 'h264',
    ),
  ],
  containerProfiles: [],
  subtitleProfiles: [
    SubtitleProfile(format: 'vtt', method: SubtitleDeliveryMethod.$external),
    SubtitleProfile(format: 'ass', method: SubtitleDeliveryMethod.$external),
    SubtitleProfile(format: 'ssa', method: SubtitleDeliveryMethod.$external),
    SubtitleProfile(format: 'pgssub', method: SubtitleDeliveryMethod.$external),
  ],
);
