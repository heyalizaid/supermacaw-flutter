part of '../supermacaw.dart';

final _appKey = RegExp(r'^smpk_[a-f0-9]{48}$');
final _domain = RegExp(
  r'^(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$',
  caseSensitive: false,
);
final _uuid = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
  caseSensitive: false,
);
final _reference = RegExp(r'^[a-zA-Z0-9_-]{2,128}$');
final _eventName = RegExp(r'^[a-zA-Z][a-zA-Z0-9_.-]{0,63}$');
final _accountId = RegExp(r'^[a-zA-Z0-9_.:-]{1,128}$');

bool _validUuid(Object? value) => value is String && _uuid.hasMatch(value);

Map<String, String>? _parse(String query, {required bool allowReference}) {
  if (query.length > 4096) return null;
  Map<String, String>? result;
  try {
    for (final field in query.split('&')) {
      final parts = field.split('=');
      final key = Uri.decodeQueryComponent(parts.first);
      if (key != 'ref' && key != 'sm_click') continue;
      if (result != null || parts.length != 2) return null;
      final value = Uri.decodeQueryComponent(parts[1]);
      if (key == 'sm_click' && _validUuid(value)) {
        result = {'clickId': value};
      } else if (key == 'ref' && allowReference && _reference.hasMatch(value)) {
        result = {'ref': value};
      } else {
        return null;
      }
    }
  } on ArgumentError {
    return null;
  } on FormatException {
    return null;
  }
  return result;
}

Map<String, String>? _link(Uri? url, String? host, String key, bool test) {
  if (url == null ||
      url.scheme != 'https' ||
      url.userInfo.isNotEmpty ||
      url.hasPort ||
      url.toString().length > 4096)
    return null;
  final merchant = url.host == host && url.path == '/sm/' + key;
  final preview =
      test &&
      url.host == 'api.supermacaw.com' &&
      url.path == '/api/mobile/r/' + key;
  if (!merchant && !preview) return null;
  return _parse(url.query, allowReference: true);
}

Map<String, String>? _play(String? raw) =>
    raw == null ? null : _parse(raw, allowReference: false);
