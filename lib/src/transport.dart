part of '../supermacaw.dart';

final class _Transport {
  static final _endpoint = Uri.https(
    'api.supermacaw.com',
    '/api/mobile/v1/events',
  );
  http.Client? _client;

  void close() {
    _client?.close();
    _client = null;
  }

  Future<SuperMacawReceipt> deliver(
    String key,
    String body,
    String installation,
    Future<void> Function() authorize,
  ) async {
    for (var attempt = 0; attempt < 2; attempt++) {
      await authorize();
      try {
        final client = _client ??= http.Client();
        final request =
            http.Request('POST', _endpoint)
              ..followRedirects = false
              ..headers.addAll({
                'Authorization': 'Bearer ' + key,
                'Content-Type': 'application/json',
              })
              ..body = body;
        final response = await client
            .send(request)
            .timeout(const Duration(seconds: 8));
        final bytes = await response.stream.toBytes().timeout(
          const Duration(seconds: 5),
        );
        if (response.statusCode >= 200 && response.statusCode < 300) {
          if (bytes.length > 8192) {
            throw const SuperMacawException(SuperMacawError.response);
          }
          return SuperMacawReceipt._decode(utf8.decode(bytes), installation);
        }
        if (response.statusCode < 500 || attempt == 1) {
          throw SuperMacawException(
            SuperMacawError.rejected,
            status: response.statusCode,
          );
        }
      } on SuperMacawException {
        rethrow;
      } on FormatException {
        throw const SuperMacawException(SuperMacawError.response);
      } catch (_) {
        close();
        if (attempt == 1) {
          throw const SuperMacawException(SuperMacawError.network);
        }
      }
      await Future<void>.delayed(
        Duration(milliseconds: 250 + Random().nextInt(250)),
      );
    }
    throw const SuperMacawException(SuperMacawError.network);
  }
}
