import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:live_update_notification/src/cli/setup.dart';

void main() {
  late Directory root;
  setUp(() => root = Directory.systemTemp.createTempSync('lu_s_'));
  tearDown(() => root.deleteSync(recursive: true));

  Future<int> run(List<String> args, {bool isMac = false}) => setup(
    [
      '--ios-dir',
      '${root.path}/ios',
      '--android-dir',
      '${root.path}/android',
      ...args,
    ],
    iosTemplates: Directory('lib/src/cli/ios_widget'),
    isMac: isMac,
  );

  const manifest = '''
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <!-- </application> -->
    <application android:label="app">
        <activity android:name=".MainActivity" />
    </application>
</manifest>
''';
  late File manifestFile;
  void makeAndroid() => manifestFile =
      File('${root.path}/android/app/src/main/AndroidManifest.xml')
        ..createSync(recursive: true)
        ..writeAsStringSync(manifest);
  void makeIos() => Directory(
    '${root.path}/ios/Runner.xcodeproj',
  ).createSync(recursive: true);
  File drawable(String type) => File(
    '${root.path}/android/app/src/main/res/drawable/ic_stat_live_update.$type',
  );
  String vector() =>
      (File('${root.path}/icon.xml')..writeAsStringSync('<vector />')).path;
  String png() => (File(
    '${root.path}/icon.png',
  )..writeAsBytesSync([0x89, 0x50, 0x4E, 0x47, 1])).path;

  test('changes nothing in an Android app', () async {
    makeAndroid();
    expect(await run([]), 0);
    expect(manifestFile.readAsStringSync(), manifest);
    expect(drawable('png').parent.existsSync(), isFalse);
  });

  test('skips iOS where Xcode projects cannot be set up', () async {
    makeAndroid();
    makeIos();
    expect(await run([]), 0);
    expect(Directory('${root.path}/ios/LiveUpdatesWidget').existsSync(), false);
  });

  test('needs an app', () async {
    expect(await run([]), 66);
  });

  test('sets a status icon, and again without a second entry', () async {
    makeAndroid();
    expect(await run(['--status-icon', vector()]), 0);
    expect(drawable('xml').readAsStringSync(), '<vector />');
    final first = manifestFile.readAsStringSync();
    expect(
      first,
      manifest.replaceFirst(
        '    </application>\n</manifest>',
        '        <meta-data\n'
            '            android:name="com.zakriakhan.live_update_notification.default_icon"\n'
            '            android:resource="@drawable/ic_stat_live_update" />\n'
            '    </application>\n</manifest>',
      ),
    );

    // Another type replaces the first file: both would not build.
    expect(await run(['--status-icon', png()]), 0);
    expect(drawable('png').existsSync(), isTrue);
    expect(drawable('xml').existsSync(), isFalse);
    expect(manifestFile.readAsStringSync(), first);
  });

  test('points existing meta-data at the new icon', () {
    const before =
        '<application>\n<meta-data android:resource="@drawable/old"\n'
        ' android:name="com.zakriakhan.live_update_notification.default_icon"/>'
        '\n</application>';
    expect(
      withDefaultIcon(before),
      before.replaceFirst('@drawable/old', '@drawable/ic_stat_live_update'),
    );
    expect(withDefaultIcon('<manifest />'), isNull);
  });

  test('mistakes are reported before anything is written', () async {
    makeAndroid();
    final text = File('${root.path}/icon.txt')..writeAsStringSync('x');
    final fake = File('${root.path}/fake.png')..writeAsStringSync('x');
    for (final (args, code) in [
      (['--unknown'], 64),
      (['--team'], 64),
      (['--team', 'me'], 64),
      (['--status-icon', '${root.path}/missing.png'], 66),
      (['--status-icon', text.path], 65),
      (['--status-icon', fake.path], 65),
    ]) {
      expect(await run(args), code, reason: '$args');
    }
    expect(manifestFile.readAsStringSync(), manifest);
    expect(drawable('png').parent.existsSync(), isFalse);
  });
}
