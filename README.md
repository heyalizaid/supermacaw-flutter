# SuperMacaw for Flutter · Beta 0.1.2

## What is SuperMacaw?

[SuperMacaw](https://supermacaw.com) helps founders run partner programs for websites and mobile apps. A creator shares a referral link, a customer signs up and a verified payment determines what the creator earns.

This plugin connects a referral to a first open and a signed-in Flutter account on Android or iOS. Your backend verifies the account. RevenueCat, Superwall or your own verified payment flow supplies transactions. Only the app's publishable key belongs in Flutter.

**Need help?** Email [support@supermacaw.com](mailto:support@supermacaw.com) with your Flutter version, platform, package version and sanitized error code. Keep customer IDs, referral URLs and credentials out of your message.

> **Availability**
>
> You can build the plugin and run its local fixtures independently of the hosted service. Hosted events require the mobile API rollout and a mobile-enabled brand. Authorized SuperMacaw accounts can test with their app’s publishable key. Live tracking requires a valid key, an active program and paid coverage.

## Install the Flutter plugin

Use Flutter 3.29 or later with Dart 3.7 or later, Android API 24 or later and iOS 15.0 or later. Choose one installation source per app.

### Install from pub.dev

Once [pub.dev](https://pub.dev/) lists `supermacaw` version `0.1.2`, run this command in your Flutter application directory.

```sh
flutter pub add supermacaw:0.1.2
```

The first release uses an individual uploader account. Pub.dev may display **unverified uploader**. Check that the package links to the [SuperMacaw Flutter repository](https://github.com/heyalizaid/supermacaw-flutter) and review the [SDK license](LICENSE).

### Install the Git release

While the registry release is pending or if your project pins Git dependencies, merge this entry into the existing `dependencies` in `pubspec.yaml`.

```yaml
dependencies:
  supermacaw:
    git:
      url: https://github.com/heyalizaid/supermacaw-flutter.git
      ref: 0.1.2
```

Run `flutter pub get` after editing the file. For either source, commit the app lockfile and rebuild both native targets. A hot restart cannot add native plugin code. The plugin supports Flutter’s Android embedding and iOS builds using either CocoaPods or Swift Package Manager.

## Start once after consent

Keep one client per app and mode. Set `NSUserTrackingUsageDescription` in your iOS app’s `Info.plist` to describe partner advertising measurement. Ask for [tracking authorization](https://developer.apple.com/support/user-privacy-and-data-use/) while the app is active. If your app already handles permission, use that flow. The plugin checks iOS authorization before sending. It never prompts automatically.

```dart
import 'package:supermacaw/supermacaw.dart';

Future<SuperMacaw?> beginAttribution(Uri? incomingLink) async {
  // Call after your own consent flow and from an active screen.
  if (!await SuperMacaw.requestTrackingAuthorization()) return null;

  final client = SuperMacaw(
    publishableKey: 'YOUR_PUBLIC_APP_KEY',
    linkHost: 'links.example.com',
    test: true,
  );
  try {
    final receipt = await client.start(initialLink: incomingLink);
    // Use receipt.attributed for the referral state.
    return client;
  } catch (_) {
    client.close();
    rethrow;
  }
}
```

Handle `SuperMacawException` using its safe `code` and optional HTTP `status`. Keep normal app access, account creation and checkout available even when tracking fails. On Android the authorization helper returns true without requesting any permission. The app still owns consent, disclosures and user controls.

Pass an original HTTPS `Uri` to `start(initialLink:)` if available. For subsequent links use `await client.handleURL(uri)`. Links outside the exact app route return null. Your existing router retains navigation control. You can also forward the cold and warm link stream from [app_links](https://pub.dev/packages/app_links), as in the example. Route a given link once. On logout, stop forwarding account events. Call `client.close()` on disposal or consent withdrawal. A new client restores the same app-scoped installation ID.

```dart
// Example callbacks after the app opens and the user signs in.
await client.identify(account.id);
if (createdNow) await client.signup(account.id);
await yourAuthenticatedApi.bindInstallation(await client.installId());

// Optional non-financial observation.
await client.track('tutorial.completed');
```

Supply an opaque account ID using at most 128 letters, digits, underscores, hyphens, colons or periods. Each event name starts with a letter and uses up to 64 letters, digits, underscores, hyphens or periods. Customer IDs, raw link URLs and event bodies never need to appear in logs.

## Android first opens

The native plugin includes [Google Play Install Referrer](https://developer.android.com/google/play/installreferrer/library) 2.2. When a direct link is absent, startup reads the `sm_click` parameter from the Play referrer and marks it complete after successful delivery. A disconnected Play service permits a later retry. Installs from other stores may be unmatched. Test a fresh installation through a Play test track.

For installed apps, configure verified [Android App Links](https://developer.android.com/training/app-links/add-applinks) for the exact HTTPS host and `/sm/PUBLIC_KEY` path. Publish `/.well-known/assetlinks.json` with your app package name and Play signing certificate digest. Keep browser fallback and verified link destinations aligned.

## Run the example and tests

Use Flutter 3.50 or later for the example, which uses the standalone Material UI package. The plugin itself has no dependency on a design library. From a fresh checkout with Flutter on your path, run these commands.

```sh
flutter pub get
flutter analyze
flutter test
dart run tool/prepare_example.dart
cd example
flutter pub get
flutter run --dart-define=SUPERMACAW_KEY=YOUR_PUBLIC_APP_KEY --dart-define=SUPERMACAW_HOST=links.example.com
```

The helper creates only the example’s Android and iOS hosts from your Flutter template. It sets the deployment targets, adds the iOS tracking purpose and routes links through the example’s `app_links` listener. Run it once. For device links, supply your own app IDs, association files, signing identities, intent filters and entitlements. The example always sends test events, uses a fictional account and includes no server credentials. Fixtures mock the native channel and HTTP service. Verify real devices and store deliveries separately.

## Link a domain you control

Copy the **publishable key** from the app’s dashboard. Use its optional `linkHost` as a bare hostname without a scheme, wildcard, port or path. Only the exact host and exact key match.

```text
https://links.example.com/sm/PUBLIC_KEY?ref=PARTNER_REFERENCE
```

The operating system opens the installed app after domain verification. If a browser receives the request, redirect that app path to `https://api.supermacaw.com/api/mobile/r/PUBLIC_KEY?ref=ENCODED_REFERENCE`. Fix the origin and app key on your server. Forward just one validated reference, URL-encoded. Leave the store selection to SuperMacaw.

On the link host, serve `/.well-known/apple-app-site-association` over HTTPS with JSON content and no redirect. Replace the app prefix, bundle ID and app key. Merge with existing paths and preserve unrelated application associations.

```json
{
  "applinks": {
    "details": [{
      "appIDs": ["APP_PREFIX.com.example.mobile"],
      "components": [{ "/": "/sm/PUBLIC_KEY" }]
    }]
  }
}
```

Enable Associated Domains for your signing profile and add `applinks:links.example.com` to the iOS target. See [Apple’s associated domains guide](https://developer.apple.com/documentation/xcode/supporting-associated-domains).

### Recover a referral after the App Store

iOS does not guarantee a referral survives an App Store download. Offer one of these paths before the account is verified.

- Ask the customer to reopen the original Universal Link.
- Let them enter a partner code. Call `redeem(code)` on explicit submission.
- For an authenticated website handoff, request the redirect URL with `&format=json` **once** from the mobile browser. Associate the resulting click ID with the signed-in account through your backend before navigating to the returned store URL. Preserve the original browser platform when proxying and restrict navigation to your own configured store destinations. Send the saved click ID during signed verification after login.

A user without reliable evidence stays unmatched. The SDK never reads the clipboard, requests an advertising identifier or guesses a match from device characteristics.

## Verify the account on your backend

The client sends observations. It cannot authorize payments or rewards. After opening and resolving referral evidence, send `installId` to your own authenticated server. Have that server derive the opaque customer ID from the session and use it consistently with RevenueCat or Superwall. Avoid names and email addresses. Identify on login and signal signup only for a new account.

Your server calls `POST https://api.supermacaw.com/api/mobile/v1/verify` with a signed body. Example test payload with placeholder values follows.

```json
{
  "type": "mobile.verify",
  "programId": "PROGRAM_UUID",
  "publishableKey": "PUBLIC_KEY",
  "installId": "INSTALL_UUID",
  "customerId": "acct_42",
  "signup": true,
  "test": true
}
```

Use `Content-Type: application/json`. Set `x-sm-timestamp` to current Unix seconds and `x-sm-signature` to the hex HMAC-SHA256 of `timestamp.programId.rawBody` with the Custom API key. Sign the exact JSON bytes you send. Keep the key on the server. Re-sign retries without changing identity. Include `clickId` for the account handoff. Only use `verifiedInstall: true` and `installProofId` after your server independently validates installation evidence and enforces replay protection. A client-provided UUID or referrer alone cannot prove an install. Use authenticated provider webhooks for sales, renewals and refunds.

## Test and troubleshoot

1. Set `test: true` in the client and server. Use the dashboard’s test link or reference. Check the matching test indicators. Keep provider test deliveries isolated.
2. Try an unrelated link, an unmatched first open, a matched open, an account handoff, repeated registration and a denied request. Confirm the account from your own backend. Never send live customer records in tests.
3. Confirm that duplicate deliveries cannot create new awards. Check a sandbox purchase, renewal and refund in your provider and SuperMacaw. Test traffic must leave live customers, commissions and revenue unchanged.
4. Verify installed and freshly installed flows on physical devices before publishing. Remove test mode on both sides together.

| Symptom | What to check |
| --- | --- |
| Consent declined | Continue normal app use and stop sending events. Never gate access on permission. |
| No match | Confirm the host, exact app path, platform, key, reference and attribution window. Resolve evidence before signing the account handoff. |
| HTTP 404 | Check mode, key, app store listing and link eligibility. Live tracking requires an active program. |
| HTTP 409 | Check for a missing open or an existing binding. Keep the original ID and resolve the conflicting evidence on the server. |
| HTTP 422 | Check IDs and field formats. Use opaque account IDs with letters, digits, dots, colons, underscores or hyphens, up to 128 characters. |
| HTTP 429 | Back off. Check for listeners mounted more than once. |
| Network error | Transient transport or server failures retry once with the same event ID. No persistent offline queue is used. Retry failed startup after connectivity returns. |

Each accepted receipt includes `installId`, `firstOpen`, `attributed`, optional `clickId` and `verified`. A matched receipt alone does not establish commission eligibility. App-local UUIDs are excluded from backup and scoped to the app key and mode. Reinstalling or clearing app data can create a new ID. Preserve the original account binding on the backend.

## Privacy and license

The iOS privacy manifest declares tracking on `api.supermacaw.com` for partner advertising measurement. Update your privacy disclosures and store forms as appropriate. Follow the [SuperMacaw SDK License](LICENSE) for authorized customer use. Keep billing API keys, webhook secrets and signing keys on your backend.

[AI setup instructions](llms.txt) · [SuperMacaw documentation](https://supermacaw.com/docs) · [Support](https://supermacaw.com/contact)
