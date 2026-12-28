import 'live_update_notification_platform.dart';

/// Backend for platforms without dart:ffi (the web).
LiveUpdatesPlatform createDefaultPlatform() => NoopLiveUpdatesPlatform();
