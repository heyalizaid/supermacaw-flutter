import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

part 'src/links.dart';
part 'src/transport.dart';

/// Stable error categories. Do not expose account IDs, raw URLs or response bodies.
enum SuperMacawError {
  configuration,
  input,
  native,
  storage,
  consent,
  network,
  rejected,
  response,
  closed,
}

/// Safe to display as a diagnostic code. [status] is the HTTP status, if known.
final class SuperMacawException implements Exception {
  const SuperMacawException(this.code, {this.status});

  final SuperMacawError code;
  final int? status;

  @override
  String toString() =>
      'SuperMacawException(' +
      code.name +
      (status == null ? '' : ', HTTP ' + status.toString()) +
      ')';
}

/// An accepted observation. A receipt never authorizes a financial reward.
final class SuperMacawReceipt {
  const SuperMacawReceipt._(
    this.installId,
    this.attributed,
    this.clickId,
    this.firstOpen,
    this.verified,
  );

  final String installId;
  final bool attributed;
  final String? clickId;
  final bool firstOpen;
  final bool verified;

  static SuperMacawReceipt _decode(String body, String expected) {
    final data = jsonDecode(body);
    if (data is! Map<String, dynamic> ||
        data['installId'] != expected ||
        data['firstOpen'] is! bool ||
        data['verified'] is! bool ||
        data['attributed'] is! bool ||
        !data.containsKey('clickId') ||
        (data['clickId'] != null && !_validUuid(data['clickId']))) {
      throw const SuperMacawException(SuperMacawError.response);
    }
    return SuperMacawReceipt._(
      expected,
      data['attributed'] as bool,
      data['clickId'] as String?,
      data['firstOpen'] as bool,
      data['verified'] as bool,
    );
  }
}

/// Keep one instance per app and mode. Start only after obtaining consent.
final class SuperMacaw {
  /// [linkHost] is the exact hostname associated with the installed application.
  /// Omit it for store redirects, manual codes or authenticated account handoff.
  SuperMacaw({
    required String publishableKey,
    String? linkHost,
    bool test = false,
  }) : _key = publishableKey,
       _host = linkHost?.toLowerCase(),
       _test = test,
       _platform = defaultTargetPlatform.name {
    if (!_appKey.hasMatch(_key) ||
        (linkHost != null &&
            (linkHost.length > 253 || !_domain.hasMatch(linkHost))) ||
        (_platform != 'iOS' && _platform != 'android')) {
      throw const SuperMacawException(SuperMacawError.configuration);
    }
  }

  static const _channel = MethodChannel('com.supermacaw/flutter');
  final String _key;
  final String? _host;
  final bool _test;
  final String _platform;
  final _transport = _Transport();
  Future<void> _tail = Future<void>.value();
  Future<SuperMacawReceipt>? _startup;
  bool _closed = false;

  String get _scope => (_test ? 'test-' : 'live-') + _key;

  /// Optional iOS ATT prompt. Call only from an active app with a purpose string.
  /// Android returns true here. Your app still owns any required consent flow.
  static Future<bool> requestTrackingAuthorization() async {
    if (defaultTargetPlatform == TargetPlatform.android) return true;
    if (defaultTargetPlatform != TargetPlatform.iOS) {
      throw const SuperMacawException(SuperMacawError.configuration);
    }
    return await _native<bool>('authorize') == true;
  }

  static Future<T?> _native<T>(String method, [String? argument]) async {
    try {
      return await _channel.invokeMethod<T>(method, argument);
    } on PlatformException catch (error) {
      final code = switch (error.code) {
        'consent' => SuperMacawError.consent,
        'configuration' => SuperMacawError.configuration,
        'storage' => SuperMacawError.storage,
        _ => SuperMacawError.native,
      };
      throw SuperMacawException(code);
    } on MissingPluginException {
      throw const SuperMacawException(SuperMacawError.native);
    }
  }

  void _checkOpen() {
    if (_closed) throw const SuperMacawException(SuperMacawError.closed);
  }

  /// The persistent app-local UUID for your signed-in server handoff.
  Future<String> installId() async {
    _checkOpen();
    final value = await _native<String>('installation', _scope);
    if (value == null || !_validUuid(value)) {
      throw const SuperMacawException(SuperMacawError.storage);
    }
    return value;
  }

  Future<SuperMacawReceipt> _queue(
    Future<SuperMacawReceipt> Function() operation,
  ) {
    final next = _tail.then((_) {
      _checkOpen();
      return operation();
    });
    _tail = next.then<void>((_) {}, onError: (Object _) {});
    return next;
  }

  Future<SuperMacawReceipt> _send(
    String type,
    Map<String, String> fields,
  ) async {
    final installation = await installId();
    final id = await _native<String>('uuid');
    if (id == null || !_validUuid(id)) {
      throw const SuperMacawException(SuperMacawError.native);
    }
    final body = jsonEncode(<String, Object>{
      'type': type,
      'installId': installation,
      'platform': _platform.toLowerCase(),
      'eventId': id,
      'test': _test,
      ...fields,
    });
    return _transport.deliver(_key, body, installation, () async {
      _checkOpen();
      if (_platform == 'iOS' && await _native<bool>('authorized') != true) {
        throw const SuperMacawException(SuperMacawError.consent);
      }
      _checkOpen();
    });
  }

  /// Record first open. Pass the original HTTPS link from your router, when known.
  /// Repeated calls coalesce. Failed startup can be retried on this client.
  Future<SuperMacawReceipt> start({Uri? initialLink}) {
    _checkOpen();
    return _startup ??= _queue(() async {
      try {
        final evidence = _link(initialLink, _host, _key, _test);
        String? raw;
        if (_platform == 'android' && evidence == null) {
          try {
            raw = await _native<String>(
              'playReferrer',
              _scope,
            ).timeout(const Duration(seconds: 4), onTimeout: () => null);
          } on SuperMacawException {
            // An unavailable Play service can be retried on the next launch.
          }
        }
        final receipt = await _send('open', evidence ?? _play(raw) ?? const {});
        if (_platform == 'android' && (evidence != null || raw != null)) {
          try {
            await _native<void>('finishPlayReferrer', _scope);
          } on SuperMacawException {
            // A later Play read uses the same installation and server-side claim.
          }
        }
        return receipt;
      } catch (_) {
        _startup = null;
        rethrow;
      }
    });
  }

  /// Accept a warm Universal Link or Android App Link. Unrelated routes return null.
  Future<SuperMacawReceipt?> handleURL(Uri url) async {
    _checkOpen();
    final evidence = _link(url, _host, _key, _test);
    if (evidence == null) return null;
    return _queue(() => _send('open', evidence));
  }

  /// Explicit partner code or a click ID from an authenticated handoff.
  Future<SuperMacawReceipt> redeem(String code) async {
    final value = code.trim();
    if (!_reference.hasMatch(value)) {
      throw const SuperMacawException(SuperMacawError.input);
    }
    return _queue(
      () => _send(
        'open',
        _validUuid(value) ? {'clickId': value} : {'ref': value},
      ),
    );
  }

  /// Observe a successful login with an opaque account ID.
  Future<SuperMacawReceipt> identify(String customerId) =>
      _account('identify', customerId);

  /// Observe a newly registered account. Server-side verification is separate.
  Future<SuperMacawReceipt> signup(String customerId) =>
      _account('signup', customerId);

  Future<SuperMacawReceipt> _account(String type, String id) async {
    if (!_accountId.hasMatch(id)) {
      throw const SuperMacawException(SuperMacawError.input);
    }
    return _queue(() => _send(type, {'customerId': id}));
  }

  /// Record a named observation without arbitrary properties or financial amounts.
  Future<SuperMacawReceipt> track(String name) async {
    if (!_eventName.hasMatch(name)) {
      throw const SuperMacawException(SuperMacawError.input);
    }
    return _queue(() => _send('event', {'name': name}));
  }

  /// Stop requests on consent withdrawal or disposal. Create a new client to resume.
  void close() {
    _closed = true;
    _transport.close();
  }
}
