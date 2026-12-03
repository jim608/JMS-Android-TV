import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import 'package:fladder/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:fladder/models/settings/video_player_settings.dart';
import 'package:fladder/profiles/web_profile.dart';
import 'package:fladder/providers/settings/video_player_settings_provider.dart';
import 'package:fladder/src/video_player_helper.g.dart' show NativeVideoActivity;

final videoProfileProvider = StateProvider.autoDispose<DeviceProfile>(
    (ref) => defaultProfile(ref.watch(videoPlayerSettingsProvider.select((value) => value.wantedPlayer))));

final tvHardwareAv1DecoderProvider = FutureProvider<bool?>((ref) async {
  try {
    return await NativeVideoActivity().hasHardwareAv1Decoder();
  } on PlatformException {
    return null;
  } on MissingPluginException {
    return null;
  }
});

/// Selects the profile sent with a playback request, including live TV.
DeviceProfile? playbackDeviceProfile({
  required DeviceProfile profile,
  required PlayerOptions player,
  required bool liveTv,
  bool lowResourceTv = false,
  int? requestedBitrate,
  bool? hardwareAv1Decoder,
}) {
  if (liveTv) return player == PlayerOptions.nativePlayer ? profile : null;
  if (player != PlayerOptions.nativePlayer || !lowResourceTv) return profile;

  final limited = hardwareAv1Decoder == false
      ? profile.copyWith(codecProfiles: [...?profile.codecProfiles, _softwareAv1Profile])
      : profile;
  if (requestedBitrate != null) return limited;

  return limited.copyWith(transcodingProfiles: limited.transcodingProfiles?.map((transcode) {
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

const _softwareAv1Profile = CodecProfile(
  type: CodecType.video,
  codec: 'av1',
  conditions: [
    ProfileCondition(
      condition: ProfileConditionType.lessthanequal,
      property: ProfileConditionValue.width,
      value: '1280',
      isRequired: true,
    ),
    ProfileCondition(
      condition: ProfileConditionType.lessthanequal,
      property: ProfileConditionValue.height,
      value: '720',
      isRequired: true,
    ),
  ],
);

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
