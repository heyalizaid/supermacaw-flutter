import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supermacaw/supermacaw.dart';

final key = 'smpk_' + ('a' * 48);
const host = 'links.example.org';
const install = 'ab9ba83a-a8c3-4491-82d3-12b855409398';
const click = '26705470-6828-43e1-b412-640fe3f3d5fd';
const channel = MethodChannel('com.supermacaw/flutter');
final link = Uri.https(host, '/sm/$key', {'ref': 'river', 'utm_id': 'unused'});

class Harness {
  bool allowed = true;
  int sequence = 0;
  String? referrer;
  bool completed = false;
  bool storageError = false;
  int playReads = 0;
  final scopes = <String>[];
  final requests = <http.Request>[];
  final statuses = <int>[];

  Future<Object?> native(MethodCall call) async {
    switch (call.method) {
      case 'authorize':
      case 'authorized':
        return allowed;
      case 'installation':
        if (!allowed) throw PlatformException(code: 'consent');
        if (storageError) throw PlatformException(code: 'storage');
        scopes.add(call.arguments as String);
        return install;
      case 'uuid':
        sequence++;
        return '196e4b4a-7253-4ca0-a913-' +
            sequence.toString().padLeft(12, '0');
      case 'playReferrer':
        playReads++;
        return completed ? null : referrer;
      case 'finishPlayReferrer':
        completed = true;
        return null;
      default:
        throw MissingPluginException();
    }
  }

  Map<String, dynamic> event(int index) =>
      jsonDecode(requests[index].body) as Map<String, dynamic>;

  MockClient client() => MockClient((request) async {
    requests.add(request);
    final status = statuses.isEmpty ? 200 : statuses.removeAt(0);
    if (status == 0) throw http.ClientException('Private network detail');
    if (status == 204) return http.Response('', 204);
    final e = event(requests.length - 1);
    return http.Response(
      jsonEncode(<String, Object?>{
        'installId': status == 201 ? click : install,
        'firstOpen': requests.length == 1,
        'attributed': e['ref'] != null || e['clickId'] != null,
        'clickId': e['clickId'],
        'verified': false,
      }),
      status,
    );
  });
}

Matcher failure(SuperMacawError code) =>
    throwsA(isA<SuperMacawException>().having((e) => e.code, 'code', code));

SuperMacaw sdk({bool test = false}) =>
    SuperMacaw(publishableKey: key, linkHost: host, test: test);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late Harness sink;
  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    sink = Harness();
    messenger.setMockMethodCallHandler(channel, sink.native);
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
  });

  void scenario(String name, Future<void> Function() body) {
    test(name, () => http.runWithClient(body, sink.client));
  }

  scenario('complete Android journey with Play referrer', () async {
    sink.referrer = 'utm_source=campaign&sm_click=$click';
    final client = sdk();
    final receipt = await client.start();
    expect(receipt.firstOpen, isTrue);
    expect(receipt.attributed, isTrue);
    expect(receipt.verified, isFalse);
    expect(receipt.clickId, click);
    expect(sink.playReads, 1);
    expect(sink.completed, isTrue);
    expect(await client.installId(), install);
    await Future.wait([
      client.identify('acct_42'),
      client.signup('acct_42'),
      client.track('tutorial.done'),
    ]);
    expect(sink.requests.length, 4);
    expect(
      sink.requests.first.url.toString(),
      'https://api.supermacaw.com/api/mobile/v1/events',
    );
    expect(sink.requests.first.headers['Authorization'], 'Bearer $key');
    expect(sink.requests.first.method, 'POST');
    expect(sink.event(0)['clickId'], click);
    expect(sink.event(0)['platform'], 'android');
    expect(sink.event(0)['test'], isFalse);
    expect(sink.event(1)['type'], 'identify');
    expect(sink.event(2)['type'], 'signup');
    expect(sink.event(2)['customerId'], 'acct_42');
    expect(sink.event(3)['name'], 'tutorial.done');
    expect(sink.event(3).containsKey('customerId'), isFalse);
    expect(
      sink.requests.map((r) => r.body).join(),
      isNot(contains('campaign')),
    );
    expect(sink.scopes.toSet(), {'live-$key'});
    client.close();
  });

  scenario(
    'direct cold link outranks Play and coalesces concurrent starts',
    () async {
      sink.referrer = 'sm_click=$click';
      final client = sdk();
      final results = await Future.wait([
        client.start(initialLink: link),
        client.start(),
      ]);
      expect(results.first, same(results.last));
      expect(sink.requests.length, 1);
      expect(sink.event(0)['ref'], 'river');
      expect(sink.requests.first.body, isNot(contains('unused')));
      expect(sink.playReads, 0);
      expect(sink.completed, isTrue);
      client.close();
    },
  );

  scenario(
    'iOS handles unmatched open, warm link, code and account handoff',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      final client = sdk();
      expect(await SuperMacaw.requestTrackingAuthorization(), isTrue);
      final receipt = await client.start();
      expect(receipt.attributed, isFalse);
      expect(sink.event(0)['platform'], 'ios');
      expect((await client.handleURL(link))?.attributed, isTrue);
      await client.redeem(' river ');
      await client.redeem(click);
      expect(sink.event(2)['ref'], 'river');
      expect(sink.event(3)['clickId'], click);
      expect(sink.playReads, 0);
      client.close();
    },
  );

  scenario('test links and installation scope stay isolated', () async {
    final preview = Uri.https('api.supermacaw.com', '/api/mobile/r/$key', {
      'ref': 'smtest_fixture',
    });
    final live = sdk();
    expect(await live.handleURL(preview), isNull);
    final client = SuperMacaw(publishableKey: key, test: true);
    expect(await client.handleURL(link), isNull);
    await client.start(initialLink: preview);
    expect(sink.event(0)['test'], isTrue);
    expect(sink.event(0)['ref'], 'smtest_fixture');
    expect(sink.scopes.single, 'test-$key');
    live.close();
    client.close();
  });

  scenario('malformed and ambiguous links stay local', () async {
    final client = sdk();
    for (final url in [
      'http://$host/sm/$key?ref=river',
      'https://$host.invalid/sm/$key?ref=river',
      'https://fake@$host/sm/$key?ref=river',
      'https://$host:8080/sm/$key?ref=river',
      'https://$host/sm/other?ref=river',
      'https://$host/sm/$key?ref=river&ref=snow',
      'https://$host/sm/$key?ref=river&sm_click=$click',
      'https://$host/sm/$key?sm_click=invalid',
      'https://$host/sm/$key?ref=mail%40example.com',
    ]) {
      expect(await client.handleURL(Uri.parse(url)), isNull, reason: url);
    }
    expect(sink.requests, isEmpty);
    client.close();
  });

  scenario('invalid key, host, identity, code and event never send', () async {
    expect(
      () => SuperMacaw(publishableKey: 'secret'),
      failure(SuperMacawError.configuration),
    );
    expect(
      () => SuperMacaw(publishableKey: key, linkHost: 'https://$host'),
      failure(SuperMacawError.configuration),
    );
    final client = sdk();
    await expectLater(
      client.signup('bad@example.org'),
      failure(SuperMacawError.input),
    );
    await expectLater(client.identify(''), failure(SuperMacawError.input));
    await expectLater(client.track('bad name'), failure(SuperMacawError.input));
    await expectLater(client.redeem('x'), failure(SuperMacawError.input));
    expect(sink.requests, isEmpty);
    client.close();
  });

  scenario(
    'denied permission, bad storage and closed client fail safely',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      final client = sdk();
      sink.allowed = false;
      expect(await SuperMacaw.requestTrackingAuthorization(), isFalse);
      await expectLater(client.start(), failure(SuperMacawError.consent));
      sink.allowed = true;
      sink.storageError = true;
      await expectLater(client.start(), failure(SuperMacawError.storage));
      client.close();
      await expectLater(client.installId(), failure(SuperMacawError.closed));
      expect(sink.requests, isEmpty);
    },
  );

  scenario(
    'transient server and network failures use identical event bodies',
    () async {
      final client = sdk();
      sink.statuses.addAll([503, 200, 0, 200]);
      await client.start();
      await client.identify('acct_42');
      expect(sink.requests[0].body, sink.requests[1].body);
      expect(sink.requests[2].body, sink.requests[3].body);
      expect(sink.event(0)['eventId'], isNot(sink.event(2)['eventId']));
      client.close();
    },
  );

  scenario(
    'rejection preserves Play evidence, retry permits later success',
    () async {
      final client = sdk();
      sink.referrer = 'sm_click=$click';
      sink.statuses.add(409);
      await expectLater(client.start(), failure(SuperMacawError.rejected));
      expect(sink.completed, isFalse);
      await client.start();
      expect(sink.requests.length, 2);
      expect(sink.event(1)['clickId'], click);
      expect(sink.completed, isTrue);
      client.close();
    },
  );

  scenario('rejects malformed, redirected and mismatched responses', () async {
    final client = sdk();
    sink.statuses.addAll([204, 302, 201]);
    await expectLater(client.start(), failure(SuperMacawError.response));
    await expectLater(client.start(), failure(SuperMacawError.rejected));
    await expectLater(client.start(), failure(SuperMacawError.response));
    client.close();
  });
}
