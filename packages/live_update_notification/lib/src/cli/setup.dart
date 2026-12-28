import 'dart:io';

import 'package:meta/meta.dart';

import 'create_ios.dart';
import 'safe_write.dart';

const _usage = '''
Sets up this app for live updates. Run it from the app's root directory once,
and again after updating live_update_notification. Running it again is safe:
it keeps the files that are yours to edit.

Usage: dart run live_update_notification [options]

  iOS       Adds the widget extension, Info.plist keys, URL scheme and App
            Group, and signs the extension with the team of the app. Needs a
            Mac: elsewhere this part is skipped.
  Android   Needs no setup. --status-icon sets an icon of your own.

Options:
  --team <id>           Apple team id for the app and the extension (default:
                        the team of the app, else Flutter picks one when it
                        builds for a device)
  --push                Add the push capability, for updates from a server
  --status-icon <file>  Android status bar icon: a .png or vector .xml file,
                        white on transparent
  --app-group <id>      App Group shared with the extension, for images
                        (default: group.<app bundle id>)
  --no-app-group        Do not set up an App Group
  --ios-dir <dir>       Flutter iOS directory (default: ios)
  --android-dir <dir>   Flutter Android directory (default: android)
  -h, --help            Show this help

"dart run live_update_notification:create" has more options and generates
Android layouts of your own.
''';

const _valueOptions = {
  '--team',
  '--status-icon',
  '--app-group',
  '--ios-dir',
  '--android-dir',
};

/// Name of the drawable that `--status-icon` writes.
const _statusIcon = 'ic_stat_live_update';

/// Entry point of `dart run live_update_notification`.
///
/// [iosTemplates] overrides where the templates are read from (tests run
/// without package URI resolution), and [isMac] whether iOS can be set up.
Future<int> setup(
  List<String> args, {
  Directory? iosTemplates,
  bool? isMac,
}) async {
  final values = <String, String>{};
  var push = false;
  var noAppGroup = false;
  for (var i = 0; i < args.length; i++) {
    final arg = args[i];
    if (_valueOptions.contains(arg)) {
      if (i + 1 >= args.length || args[i + 1].startsWith('--')) {
        stderr.write('$arg needs a value\n\n$_usage');
        return 64;
      }
      values[arg] = args[++i];
      continue;
    }
    switch (arg) {
      case '--push':
        push = true;
      case '--no-app-group':
        noAppGroup = true;
      case '-h' || '--help':
        stdout.write(_usage);
        return 0;
      default:
        stderr.write('Unknown option $arg\n\n$_usage');
        return 64;
    }
  }

  final team = values['--team'];
  if (team != null && !RegExp(r'^[A-Z0-9]{10}$').hasMatch(team)) {
    stderr.writeln('--team must be a team id such as ABCDE12345, got "$team".');
    return 64;
  }
  final iosDir = values['--ios-dir'] ?? 'ios';
  final androidDir = values['--android-dir'] ?? 'android';
  final hasIos = Directory('$iosDir/Runner.xcodeproj').existsSync();
  final hasAndroid = Directory('$androidDir/app/src/main').existsSync();
  if (!hasIos && !hasAndroid) {
    stderr.writeln(
      'Neither $iosDir nor $androidDir has an app project. Run from your app '
      'root.',
    );
    return 66;
  }
  final appGroup = noAppGroup ? null : values['--app-group'] ?? 'auto';
  final icon = values['--status-icon'];

  // Everything that can be wrong with the command, before the first write.
  if (hasIos) {
    final mistake = checkIosArguments(
      name: _widgetName,
      iosDir: iosDir,
      appGroup: appGroup,
    );
    if (mistake != null) return mistake;
  }
  if (icon != null) {
    final mistake = _checkStatusIcon(icon, androidDir);
    if (mistake != null) return mistake;
  }
  final onMac = isMac ?? Platform.isMacOS;
  if (hasLink([
    if (hasIos && onMac)
      ...iosWritePaths(
        name: _widgetName,
        iosDir: iosDir,
        force: false,
        editXcode: true,
        appGroup: appGroup,
      ),
    if (icon != null) ..._iconWritePaths(androidDir),
  ])) {
    return linkExitCode;
  }

  if (hasAndroid) {
    if (icon != null) {
      final result = _setStatusIcon(icon, androidDir);
      if (result != 0) return result;
    }
    stdout.writeln('Android: ready.');
  }
  if (!hasIos) return 0;
  if (!onMac) {
    stdout.writeln(
      'iOS: skipped, because Xcode projects can only be set up on a Mac. Run '
      'this command there before you build for iOS.',
    );
    return 0;
  }
  final result = await createIos(
    name: _widgetName,
    iosDir: iosDir,
    appGroup: appGroup,
    team: team,
    push: push,
    installGem: true,
    templates: iosTemplates,
  );
  if (result == 0) stdout.writeln('\niOS: ready.');
  return result;
}

const _widgetName = 'LiveUpdatesWidget';

String _drawableDir(String androidDir) =>
    '$androidDir/app/src/main/res/drawable';

String _manifest(String androidDir) =>
    '$androidDir/app/src/main/AndroidManifest.xml';

List<String> _iconWritePaths(String androidDir) => [
  _drawableDir(androidDir),
  for (final type in ['png', 'xml'])
    '${_drawableDir(androidDir)}/$_statusIcon.$type',
  _manifest(androidDir),
];

/// Prints what is wrong with the `--status-icon` [icon] and returns the exit
/// code for it, or `null` when it is fine. Reads only.
int? _checkStatusIcon(String icon, String androidDir) {
  final file = File(icon);
  if (!file.existsSync()) {
    stderr.writeln('$icon not found.');
    return 66;
  }
  final manifest = File(_manifest(androidDir));
  if (!manifest.existsSync()) {
    stderr.writeln('${manifest.path} not found.');
    return 66;
  }
  final valid = switch (icon.split('.').last.toLowerCase()) {
    'png' => _isPng(file),
    'xml' => file.readAsStringSync().contains('<vector'),
    _ => false,
  };
  if (!valid) {
    stderr.writeln('--status-icon must be a .png or a vector .xml file.');
    return 65;
  }
  if (withDefaultIcon(manifest.readAsStringSync()) == null) {
    stderr.writeln('${manifest.path} has no <application> with content.');
    return 65;
  }
  return null;
}

bool _isPng(File file) {
  const signature = [0x89, 0x50, 0x4E, 0x47];
  final bytes = file.readAsBytesSync();
  if (bytes.length < signature.length) return false;
  for (var i = 0; i < signature.length; i++) {
    if (bytes[i] != signature[i]) return false;
  }
  return true;
}

int _setStatusIcon(String icon, String androidDir) {
  final type = icon.split('.').last.toLowerCase();
  final bytes = File(icon).readAsBytesSync();
  final dir = Directory(_drawableDir(androidDir))..createSync(recursive: true);
  final target = File('${dir.path}/$_statusIcon.$type')
    ..writeAsBytesSync(bytes);
  stdout.writeln('write  ${target.path}');
  // Two files with one resource name do not build.
  final other = File(
    '${dir.path}/$_statusIcon.${type == 'png' ? 'xml' : 'png'}',
  );
  if (other.existsSync()) {
    other.deleteSync();
    stdout.writeln('delete ${other.path} (replaced)');
  }
  final manifest = File(_manifest(androidDir));
  final before = manifest.readAsStringSync();
  final after = withDefaultIcon(before)!;
  if (after != before) {
    manifest.writeAsStringSync(after);
    stdout.writeln('update ${manifest.path} (default icon)');
  }
  return 0;
}

/// The Android [manifest] with the default icon meta-data naming the icon
/// that `--status-icon` writes, or `null` when it has no `<application>` to
/// add it to. Everything else is kept as it is.
@visibleForTesting
String? withDefaultIcon(String manifest) {
  const name = 'com.zakriakhan.live_update_notification.default_icon';
  const resource = 'android:resource="@drawable/$_statusIcon"';
  // Comments are blanked out, so that nothing in one is found or changed.
  final code = manifest.replaceAllMapped(
    RegExp('<!--.*?-->', dotAll: true),
    (m) => ' ' * m[0]!.length,
  );
  for (final tag in RegExp(r'<meta-data\b[^>]*>').allMatches(code)) {
    if (!tag[0]!.contains('"$name"')) continue;
    final value = RegExp(
      r'android:(?:resource|value)\s*=\s*"[^"]*"',
    ).firstMatch(tag[0]!);
    if (value == null) return null;
    return manifest.replaceRange(
      tag.start + value.start,
      tag.start + value.end,
      resource,
    );
  }
  final end = RegExp(r'[ \t]*</application>').firstMatch(code);
  if (end == null) return null;
  final newline = manifest.contains('\r\n') ? '\r\n' : '\n';
  return manifest.replaceRange(
    end.start,
    end.start,
    [
      '        <meta-data',
      '            android:name="$name"',
      '            $resource />',
      '',
    ].join(newline),
  );
}
