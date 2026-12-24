import 'dart:io';

/// Generate host scaffolding from the installed Flutter version. Only the
/// plugin's own example is touched. Never overwrite a customized host.
void main() {
  final example = Directory('example');
  if (!File('example/lib/main.dart').existsSync() ||
      !File(
        'example/pubspec.yaml',
      ).readAsStringSync().contains('name: supermacaw_example')) {
    throw StateError('Run from the SuperMacaw Flutter plugin directory.');
  }
  if (Directory('example/android').existsSync() ||
      Directory('example/ios').existsSync()) {
    throw StateError(
      'Example hosts already exist. Use the existing app or a fresh checkout.',
    );
  }
  final result = Process.runSync(
    'flutter',
    [
      'create',
      '--platforms=android,ios',
      '--no-pub',
      '--org',
      'com.example',
      '--project-name',
      'supermacaw_example',
      '.',
    ],
    workingDirectory: example.path,
    runInShell: Platform.isWindows,
  );
  if (result.exitCode != 0) throw StateError(result.stderr.toString());

  void edit(String path, Pattern pattern, String value) {
    final file = File('example/' + path);
    final contents = file.readAsStringSync();
    if (!contents.contains(pattern))
      throw StateError('Check the Flutter template at ' + path);
    file.writeAsStringSync(contents.replaceAll(pattern, value));
  }

  edit('ios/Runner/Info.plist', RegExp(r'</dict>\s*</plist>'), '''
    <key>NSUserTrackingUsageDescription</key>
    <string>Measure which partner referred you to this demo.</string>
    <key>FlutterDeepLinkingEnabled</key>
    <false/>
</dict>
</plist>''');
  edit(
    'ios/Runner.xcodeproj/project.pbxproj',
    RegExp(r'IPHONEOS_DEPLOYMENT_TARGET = [\d.]+;'),
    'IPHONEOS_DEPLOYMENT_TARGET = 15.0;',
  );
  edit(
    'android/app/src/main/AndroidManifest.xml',
    '</activity>',
    '<meta-data android:name="flutter_deeplinking_enabled" android:value="false" />\n        </activity>',
  );
  edit(
    'android/app/build.gradle.kts',
    'minSdk = flutter.minSdkVersion',
    'minSdk = 24',
  );
  stdout.writeln(
    'Generated Android and iOS hosts. Run flutter pub get in example.',
  );
}
