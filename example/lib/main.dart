import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supermacaw/supermacaw.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(PartnerDemo(links: AppLinks()));
}

class PartnerDemo extends StatefulWidget {
  const PartnerDemo({super.key, required this.links});
  final AppLinks links;

  @override
  State<PartnerDemo> createState() => _PartnerDemoState();
}

class _PartnerDemoState extends State<PartnerDemo> {
  static const keyValue = String.fromEnvironment('SUPERMACAW_KEY');
  static const host = String.fromEnvironment('SUPERMACAW_HOST');
  final code = TextEditingController();
  StreamSubscription<Uri>? subscription;
  Uri? pending;
  SuperMacaw? client;
  String status = 'Ready to test';
  bool busy = false;

  @override
  void initState() {
    super.initState();
    // A single source for cold and warm links. Nothing is sent before consent.
    subscription = widget.links.uriLinkStream.listen((uri) {
      final sdk = client;
      if (sdk == null) {
        pending = uri;
        return;
      }
      unawaited(
        run(() async {
          final receipt = await sdk.handleURL(uri);
          if (receipt != null) show(receipt);
        }),
      );
    }, onError: (Object _) => update('Unable to read the incoming link.'));
  }

  @override
  void dispose() {
    unawaited(subscription?.cancel());
    code.dispose();
    client?.close();
    super.dispose();
  }

  void update(String value) {
    if (mounted) setState(() => status = value);
  }

  void show(SuperMacawReceipt receipt) {
    update(
      receipt.attributed ? 'Referral matched' : 'Open recorded without a match',
    );
  }

  Future<void> run(Future<void> Function() action) async {
    if (!mounted) return;
    setState(() => busy = true);
    try {
      await action();
    } on SuperMacawException catch (error) {
      update('Check setup · ' + error.code.name);
    } catch (_) {
      update('Check the app configuration and try again.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> begin() async {
    if (keyValue.isEmpty) {
      update('Pass SUPERMACAW_KEY when you run this demo.');
      return;
    }
    if (!await SuperMacaw.requestTrackingAuthorization()) {
      pending = null;
      update('Tracking is off. You can keep using the app.');
      return;
    }
    if (!mounted) return;
    final sdk = SuperMacaw(
      publishableKey: keyValue,
      linkHost: host.isEmpty ? null : host,
      test: true,
    );
    final initial = pending;
    pending = null;
    try {
      final first = await sdk.start(initialLink: initial);
      if (!mounted) {
        sdk.close();
        return;
      }
      client = sdk;
      show(first);
      final later = pending;
      pending = null;
      if (later != null) {
        final receipt = await sdk.handleURL(later);
        if (receipt != null) show(receipt);
      }
    } catch (_) {
      if (client == null) {
        sdk.close();
        pending ??= initial;
      }
      rethrow;
    }
  }

  @override
  Widget build(BuildContext context) {
    final sdk = client;
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: const Color(0xff006fd3)),
      home: Scaffold(
        backgroundColor: const Color(0xfff3f8ff),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 42),
            children: [
              const Text(
                'SuperMacaw · Test mode',
                style: TextStyle(color: Color(0xff006fd3)),
              ),
              const SizedBox(height: 14),
              const Text(
                'Follow a referral',
                style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              const Text(
                'Allow this demo to share an installation ID and referral evidence to measure partner activity. No live revenue or commissions.',
              ),
              const SizedBox(height: 24),
              Card(
                color: Colors.white,
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Semantics(
                        liveRegion: true,
                        child: Text(busy ? 'Checking…' : status),
                      ),
                      const SizedBox(height: 16),
                      if (sdk == null)
                        FilledButton(
                          onPressed: busy ? null : () => run(begin),
                          child: const Text('Allow and test first open'),
                        )
                      else ...[
                        TextField(
                          controller: code,
                          autocorrect: false,
                          decoration: const InputDecoration(
                            labelText: 'Test code or click ID',
                          ),
                        ),
                        const SizedBox(height: 16),
                        FilledButton(
                          onPressed: busy
                              ? null
                              : () => run(
                                  () async => show(await sdk.redeem(code.text)),
                                ),
                          child: const Text('Check referral'),
                        ),
                        OutlinedButton(
                          onPressed: busy
                              ? null
                              : () => run(() async {
                                  await sdk.identify('demo_42');
                                  await sdk.signup('demo_42');
                                  update(
                                    'Signup observed. Server verification is separate.',
                                  );
                                }),
                          child: const Text('Simulate signup'),
                        ),
                        OutlinedButton(
                          onPressed: busy
                              ? null
                              : () => run(() async {
                                  await sdk.track('tutorial.done');
                                  update('Test event recorded');
                                }),
                          child: const Text('Finish tutorial'),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
