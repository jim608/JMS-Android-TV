import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:jms/util/update_checker.dart';
import 'package:jms/util/update_controller.dart';
import 'package:jms/util/update_source.dart';

import 'jms_update_test.dart' show manifest;

const platform = UpdateSource.androidTvPlatform;
const version = '0.12.1-jms.66';
const packageName = 'com.jim608.jms';
const arm64 = 'arm64-v8a';
const arm32 = 'armeabi-v7a';
const apkName = 'JMS-Android-TV-$version-universal.apk';
const sourceName = 'JMS-Android-TV-$version-source.zip';

Map<String, dynamic> tvManifest() {
  final data = manifest(code: 100078);
  data.addAll({
    'platform': platform,
    'versionName': version,
    'abis': [arm32, arm64],
  });
  data['apk']['name'] = apkName;
  data['source']['name'] = sourceName;
  return data;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('TV stable fallback is restricted to the official TV source and its matching tag', () async {
    const source = UpdateSource.androidTv;
    const tv = UpdateDevice(packageName, 1077, 35, [arm32], platform: platform);
    Map<String, dynamic> asset(String name, int size) => {
      'name': name,
      'state': 'uploaded',
      'size': size,
      'browser_download_url': 'https://github.com/${source.identity}/releases/download/v$version/$name',
    };
    final stable = {
      'draft': false,
      'prerelease': false,
      'tag_name': 'v$version',
      'published_at': '2026-12-01T00:00:00Z',
      'body': 'Stable update',
      'assets': [asset('update.json', 900), asset(apkName, 100), asset(sourceName, 200)],
    };
    final calls = <Uri>[];
    int latestStatus = 200;
    final checker = UpdateChecker(
      source: source,
      client: MockClient((request) async {
        final uri = request.url;
        calls.add(uri);
        if (uri.host != 'api.github.com') return http.Response(jsonEncode(tvManifest()), 200);
        if (uri.path.endsWith('/latest')) return http.Response(jsonEncode(stable), latestStatus);
        return http.Response(jsonEncode(List.filled(20, {'draft': false, 'prerelease': true})), 200);
      }),
    );
    addTearDown(checker.close);
    expect((await checker.check(tv)).status, UpdateStatus.available);
    expect(calls, hasLength(3));
    expect(calls[1].toString(), 'https://api.github.com/repos/${source.identity}/releases/latest');
    stable['tag_name'] = 'incorrect';
    expect((await checker.check(tv)).status, UpdateStatus.incomplete);
    stable['prerelease'] = true;
    expect((await checker.check(tv)).status, UpdateStatus.incomplete);
    latestStatus = 404;
    expect((await checker.check(tv)).status, UpdateStatus.noRelease);
    expect(calls.every((url) => url.pathSegments.contains('JMS-Android-TV')), isTrue);
  });

  test('native restore parses only the update format compiled into this Android build',
    () async {
      final bridge = AndroidUpdateBridge();
      final channel =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final tvBuild = UpdateSource.androidPlatform == platform;
      Map<String, dynamic> saved = tvBuild ? manifest() : tvManifest();
      channel.setMockMethodCallHandler(AndroidUpdateBridge.channel, (
        MethodCall call,
      ) async {
        final repo = saved['platform'] == platform
            ? 'jim608/JMS-Android-TV'
            : 'jim608/JMS-Android';
        return {
          'status': 'downloaded',
          'metadata': {
            ...saved,
            'url':
                'https://github.com/$repo/releases/download/v${saved['versionName']}/${saved['apk']['name']}',
            'repository': repo,
          },
        };
      });
      addTearDown(
        () =>
            channel.setMockMethodCallHandler(AndroidUpdateBridge.channel, null),
      );
      await expectLater(
        bridge.restoreTransfer(),
        throwsA(isA<UpdateFailure>()),
      );
      saved = tvBuild ? tvManifest() : manifest();
      expect(
        (await bridge.restoreTransfer())?.release.manifest.platform,
        UpdateSource.androidPlatform,
      );
    },
  );
  test(
    'only the TV manifest matches the same-package universal distribution',
    () {
      final parsed = UpdateManifest.parse(tvManifest(), platform: platform);
      for (final abi in [arm32, arm64]) {
        final device = UpdateDevice.fromJson({
          'applicationId': packageName,
          'versionCode': 1077,
          'sdk': 24,
          'abis': [abi],
          'platform': platform,
        });
        expect(parsed.supports(device), isTrue);
      }
      expect(
        parsed.supports(
          const UpdateDevice(packageName, 1077, 35, [
            'x86_64',
          ], platform: platform),
        ),
        isFalse,
      );
      expect(
        parsed.supports(const UpdateDevice(packageName, 2077, 35, [arm64])),
        isFalse,
      );
      expect(
        () => UpdateManifest.parse(tvManifest()),
        throwsA(isA<UpdateFailure>()),
      );
      for (final data in [
        manifest(),
        tvManifest()..['platform'] = 'android',
        tvManifest()..['applicationId'] = '$packageName.dev',
        tvManifest()..['abis'] = [arm64],
        tvManifest()..['abis'] = [arm32, arm32],
        tvManifest()..['abis'] = [arm64, arm32, 'x86_64'],
        tvManifest()..['versionCode'] = 2078,
        tvManifest()..['apk']['name'] = 'JMS.apk',
        tvManifest()..['source']['name'] = 'JMS-source.zip',
      ]) {
        expect(
          () => UpdateManifest.parse(data, platform: platform),
          throwsA(isA<UpdateFailure>()),
        );
      }
    },
  );

  test(
    'TV checks bind repo, tag, APK and source and never fall back to handset releases',
    () async {
      final source = UpdateSource.forPlatform(platform);
      expect(source.identity, 'jim608/JMS-Android-TV');
      var tag = 'v$version';
      var offline = false;
      final visited = <Uri>[];
      Map<String, Object> asset(String name, int size) => {
        'name': name,
        'size': size,
        'state': 'uploaded',
        'browser_download_url':
            'https://github.com/${source.identity}/releases/download/$tag/$name',
      };
      final client = MockClient((request) async {
        visited.add(request.url);
        if (request.url == source.releases) {
          if (offline) return http.Response('', 404);
          return http.Response(
            jsonEncode([
              {
                'tag_name': tag,
                'draft': false,
                'prerelease': true,
                'published_at': '2026-12-01T00:00:00Z',
                'assets': [
                  asset('update.json', 900),
                  asset(apkName, 100),
                  asset(sourceName, 200),
                ],
              },
            ]),
            200,
          );
        }
        expect(request.url.pathSegments.last, 'update.json');
        return http.Response(jsonEncode(tvManifest()), 200);
      });
      final checker = UpdateChecker(source: source, client: client);
      addTearDown(checker.close);
      const tv = UpdateDevice(packageName, 1077, 35, [
        arm32,
      ], platform: platform);
      expect((await checker.check(tv)).status, UpdateStatus.noRelease);
      expect(
        (await checker.check(tv, prerelease: true)).status,
        UpdateStatus.available,
      );
      expect(
        (await checker.check(
          const UpdateDevice(packageName, 100079, 35, [
            arm64,
          ], platform: platform),
          prerelease: true,
        )).status,
        UpdateStatus.ahead,
      );
      tag = 'wrong-tag';
      expect(
        (await checker.check(tv, prerelease: true)).status,
        UpdateStatus.incomplete,
      );
      offline = true;
      expect(
        (await checker.check(tv, prerelease: true)).status,
        UpdateStatus.sourceUnavailable,
      );
      expect(
        visited.every((url) => url.pathSegments.contains('JMS-Android-TV')),
        isTrue,
      );
      visited.clear();
      expect(
        (await checker.check(
          const UpdateDevice(packageName, 2077, 35, [arm64]),
        )).status,
        UpdateStatus.incompatible,
      );
      final phoneSource = UpdateChecker(
        source: const UpdateSource(owner: 'jim608', repo: 'JMS-Android'),
        client: client,
      );
      addTearDown(phoneSource.close);
      expect((await phoneSource.check(tv)).status, UpdateStatus.incompatible);
      expect(visited, isEmpty);
    },
  );
}
