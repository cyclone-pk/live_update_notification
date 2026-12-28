// Regenerates the iOS FFI bindings.
//
//   dart run tool/ffigen.dart
//
// 1. Emits the Objective-C header of the Swift bridge with `swiftc`.
// 2. Runs FFIgen on that header.
import 'dart:io';

import 'package:ffigen/ffigen.dart';

const _swiftSources = [
  'ios/live_update_notification/Sources/live_update_notification/LiveUpdatesAttributes.swift',
  'ios/live_update_notification/Sources/live_update_notification/LiveUpdatesBridge.swift',
  'ios/live_update_notification/Sources/live_update_notification/LiveUpdatesDelivery.swift',
  'ios/live_update_notification/Sources/live_update_notification/LiveUpdatesSchedule.swift',
  'ios/live_update_notification/Sources/live_update_notification/LiveUpdatesStore.swift',
];

Future<void> main() async {
  final root = Platform.script.resolve('..');
  final header = root.resolve(
    '.dart_tool/live_update_notification/live_update_notification-Swift.h',
  );
  Directory.fromUri(header.resolve('.')).createSync(recursive: true);

  final sdk =
      (Process.runSync('xcrun', ['--sdk', 'iphoneos', '--show-sdk-path']).stdout
              as String)
          .trim();
  final swiftc = Process.runSync('xcrun', [
    'swiftc',
    '-sdk',
    sdk,
    '-target',
    'arm64-apple-ios15.0',
    '-module-name',
    'live_update_notification',
    '-parse-as-library',
    '-typecheck',
    '-emit-objc-header',
    '-emit-objc-header-path',
    header.toFilePath(),
    for (final s in _swiftSources) root.resolve(s).toFilePath(),
  ]);
  if (swiftc.exitCode != 0) {
    stderr.write(swiftc.stderr);
    exit(swiftc.exitCode);
  }

  // FFIgen 21 on purpose: the bindings of later versions need a version of
  // package:objective_c that does not work with the lowest supported Flutter.
  FfiGenerator(
    headers: Headers(entryPoints: [header]),
    output: Output(
      dartFile: root.resolve('lib/src/ios/bindings.g.dart'),
      objectiveCFile: root.resolve(_objcFile),
      preamble: '// ignore_for_file: type=lint',
    ),
    objectiveC: ObjectiveC(
      interfaces: Interfaces.includeSet({'LiveUpdatesBridge'}),
    ),
  ).generate();

  _postProcessObjC(root.resolve(_objcFile));
}

const _objcFile =
    'ios/live_update_notification/Sources/live_update_notification_objc/bindings.g.m';

/// Makes the generated trampolines shippable: drops the import of the
/// temporary Swift header (the trampolines do not use it) and appends an
/// anchor function that Swift calls so the static linker keeps this object.
void _postProcessObjC(Uri file) {
  final f = File.fromUri(file);
  final lines = f
      .readAsLinesSync()
      .where((l) => !l.contains('live_update_notification-Swift.h'))
      .join('\n');
  f.writeAsStringSync(
    '$lines\n\n'
    '#import "live_update_notification_objc.h"\n'
    'void live_update_notification_objc_link(void) {}\n',
  );
}
