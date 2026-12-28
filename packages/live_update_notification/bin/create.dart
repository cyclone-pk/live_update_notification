import 'dart:io';

import 'package:live_update_notification/src/cli/create.dart';

/// Generates the iOS widget extension and Android notification layouts.
///
/// Usage: `dart run live_update_notification:create [ios|android] [options]`
Future<void> main(List<String> args) async => exit(await create(args));
