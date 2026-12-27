import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:jms/jellyfin/jellyfin_open_api.swagger.dart' show BaseItemDto;
import 'package:jms/models/items/audio_model.dart';
import 'package:jms/models/playback/direct_playback_model.dart';
import 'package:jms/models/settings/video_player_settings.dart';
import 'package:jms/providers/video_player_provider.dart';
import 'package:jms/services/playback/android_media_session.dart';
import 'package:jms/util/jms_test_profile_policy.dart';
import 'package:jms/wrappers/media_control_wrapper.dart';
import 'package:jms/wrappers/players/base_player.dart';
import 'package:jms/wrappers/players/player_states.dart';

import 'support/playback_test_ref.dart';

class _Input extends Fake implements BasePlayer {
  final input = StreamController<PlayerState>.broadcast(sync: true);

  @override
  PlayerState lastState = PlayerState(duration: const Duration(seconds: 100), buffering: false);

  @override
  Stream<PlayerState> get stateStream => input.stream;

  @override
  Future<void> init(VideoPlayerSettingsModel settings, {bool lowResourceMode = false}) async {}

  @override
  Future<void> seek(Duration position) async {}

  @override
  Future<void> dispose() => input.close();

  void report(int ms, {bool playing = true, bool buffering = false, double rate = 1}) {
    lastState = PlayerState(
      position: Duration(milliseconds: ms),
      duration: const Duration(seconds: 100),
      playing: playing,
      buffering: buffering,
      rate: rate,
    );
    input.add(lastState);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(JmsTestProfilePolicy.enableRuntimeIsolation);
  tearDownAll(JmsTestProfilePolicy.resetRuntimeIsolationForTesting);

  group('Android media controls', () {
    late _Input player;
    late MediaControlsWrapper controls;
    late ProviderContainer container;
    DirectPlaybackModel model(String id) => DirectPlaybackModel(
      item: AudioModel.fromBaseDto(BaseItemDto(id: id, name: id), null),
      media: null,
    );
    Future<void> flush() => Future<void>.delayed(Duration.zero);

    setUp(() async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      container = ProviderContainer.test(overrides: [playBackModel.overrideWith((ref) => model('first'))]);
      controls = MediaControlsWrapper(ref: playbackTestRef(container));
      addTearDown(controls.dispose);
      player = _Input();
      await controls.setup(player);
    });

    test('idle and steady snapshots still reach renderer consumers but avoid redundant OS writes', () async {
      final raw = <PlayerState>[];
      final sub = controls.stateStream.listen(raw.add);
      addTearDown(sub.cancel);
      player.report(10000, playing: false);
      await flush();
      final paused = controls.playbackState.value;
      for (var i = 0; i < 100; i++) {
        player.report(10000, playing: false);
      }
      await flush();
      expect(raw, hasLength(101));
      expect(controls.playbackState.value, same(paused));
      player.report(10000);
      await flush();
      final running = controls.playbackState.value;
      for (var i = 1; i <= 20; i++) {
        player.report(10000 + i * 20);
      }
      await flush();
      expect(raw, hasLength(122));
      expect(controls.playbackState.value, same(running));
      player.report(10400, playing: false, buffering: true);
      await flush();
      expect(controls.playbackState.value.processingState, AudioProcessingState.buffering);
      player.report(10400, playing: false);
      await flush();
      expect(controls.playbackState.value.playing, isFalse);
    });

    test('short local, remote and paused seeks publish immediately, including after item replacement', () async {
      player.report(10000);
      await flush();
      await controls.seekFromSyncPlay(const Duration(milliseconds: 10050));
      player.report(10050);
      await flush();
      expect(controls.playbackState.value.updatePosition.inMilliseconds, 10050);
      await controls.seekRemotely(const Duration(milliseconds: 10100), isCurrent: () => true);
      player.report(10100);
      await flush();
      expect(controls.playbackState.value.updatePosition.inMilliseconds, 10100);
      container.read(playBackModel.notifier).state = model('second');
      player.report(10150);
      await flush();
      expect(controls.playbackState.value.updatePosition.inMilliseconds, 10150);
      player.report(10150, playing: false);
      await flush();
      await controls.seekFromSyncPlay(const Duration(milliseconds: 10175));
      player.report(10175, playing: false);
      await flush();
      expect(controls.playbackState.value.updatePosition.inMilliseconds, 10175);
      expect(controls.playbackState.value.playing, isFalse);
    });

    test('speed changes are forwarded before the next periodic correction', () async {
      player.report(10000);
      await flush();
      player.report(10100, rate: 2);
      await flush();
      expect(controls.playbackState.value.speed, 2);
    });
  });

  group('System playhead corrections', () {
    final origin = DateTime.utc(2026);
    late AndroidMediaSessionClock clock;
    final previous = PlaybackState(
      processingState: AudioProcessingState.ready,
      updateTime: origin,
      playing: true,
      updatePosition: const Duration(seconds: 10),
      bufferedPosition: const Duration(seconds: 20),
    );

    bool publish({
      PlaybackState? state,
      int elapsed = 100,
      int position = 10100,
      int buffer = 20100,
      bool playing = true,
      bool buffering = false,
      bool completed = false,
      double speed = 1,
    }) => clock.shouldPublish(
      state ?? previous,
      PlayerState(
        position: Duration(milliseconds: position),
        buffer: Duration(milliseconds: buffer),
        playing: playing,
        buffering: buffering,
        rate: speed,
        completed: completed,
      ),
      foreground: playing || buffering,
      completedEdge: completed,
      now: origin.add(Duration(milliseconds: elapsed)),
    );

    setUp(() {
      clock = AndroidMediaSessionClock();
      expect(publish(), isTrue);
    });

    test('steady updates are extrapolated until the refresh limit', () {
      for (var ms = 0; ms < 5000; ms += 50) {
        expect(publish(elapsed: ms, position: 10000 + ms, buffer: 20000 + ms), isFalse);
      }
      expect(publish(elapsed: 5000, position: 15000), isTrue);
      expect(publish(buffer: 25000), isTrue);
      expect(publish(buffer: 14000), isTrue);
    });

    test('corrects clock drift, discontinuities, completion, pause and buffering without waiting', () {
      expect(publish(elapsed: -1), isTrue);
      expect(publish(position: 9999), isTrue);
      expect(publish(position: 11100), isTrue);
      expect(publish(elapsed: 1500, position: 10100), isTrue);
      expect(publish(completed: true), isTrue);
      expect(publish(playing: false), isTrue);
      expect(publish(buffering: true), isTrue);
      clock.resync();
      expect(publish(position: 10125), isTrue);
      expect(publish(position: 10125), isFalse);
    });

    test('lockscreen follows speed changes rather than extrapolating at 1x', () {
      expect(publish(speed: 2), isTrue);
      final fast = PlaybackState(
        processingState: AudioProcessingState.ready,
        updateTime: origin,
        playing: true,
        speed: 2,
        updatePosition: const Duration(seconds: 10),
        bufferedPosition: const Duration(seconds: 20),
      );
      expect(publish(state: fast, elapsed: 1500, position: 13000, speed: 2), isFalse);
      expect(publish(state: fast, elapsed: 1500, position: 11500, speed: 2), isTrue);
      expect(publish(state: fast, speed: 1), isTrue);
      for (final rate in [0.0, -1.0, double.nan, double.infinity]) {
        expect(AndroidMediaSessionClock.speed(rate), 1);
      }
    });

    test('paused playback suppresses duplicates and retains manual seeks and cache progress', () {
      final paused = PlaybackState(
        processingState: AudioProcessingState.ready,
        updateTime: origin,
        updatePosition: const Duration(seconds: 10),
        bufferedPosition: const Duration(seconds: 20),
      );
      expect(publish(state: paused, playing: false, position: 10000, elapsed: 120000), isFalse);
      expect(publish(state: paused, playing: false, position: 10100), isTrue);
      expect(publish(state: paused, playing: false, position: 10000, buffer: 21000), isTrue);
      expect(publish(state: paused), isTrue);
    });
  });
}
