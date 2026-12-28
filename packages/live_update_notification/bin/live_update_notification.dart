import 'dart:io';

import 'package:live_update_notification/src/cli/setup.dart';

/// Sets up the app for live updates: everything in one command.
///
/// Usage: `dart run live_update_notification [options]`
Future<void> main(List<String> args) async => exit(await setup(args));
