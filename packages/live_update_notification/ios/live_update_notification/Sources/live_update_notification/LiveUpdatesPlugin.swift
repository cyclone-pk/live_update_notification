import Flutter
import UIKit

#if canImport(live_update_notification_objc)
  import live_update_notification_objc
#endif

/// Registration entry point required by Flutter.
///
/// All functionality is exposed to Dart through FFIgen-generated Objective-C
/// bindings to `LiveUpdatesBridge`, not through platform channels. The plugin
/// starts watching activities when it registers and listens for tap URLs
/// opened from a Live Activity.
public class LiveUpdatesPlugin: NSObject, FlutterPlugin, FlutterSceneLifeCycleDelegate {
  /// Registers plugins for the headless engine that runs the background
  /// action handler, so the handler can use plugins with platform channels.
  /// Call it from AppDelegate:
  ///
  ///     LiveUpdatesPlugin.setPluginRegistrantCallback { registry in
  ///       GeneratedPluginRegistrant.register(with: registry)
  ///     }
  public static func setPluginRegistrantCallback(
    _ callback: @escaping (FlutterPluginRegistry) -> Void
  ) {
    LiveUpdatesBackgroundRunner.registrant = callback
  }

  /// Flutter keeps lifecycle delegates weakly, so the plugin keeps itself alive.
  private static var instances: [LiveUpdatesPlugin] = []

  public static func register(with registrar: FlutterPluginRegistrar) {
    // Keeps the FFIgen block trampolines linked into the app.
    live_update_notification_objc_link()
    // Every engine: tell the bridge when it goes away, so the handlers of its
    // dead isolate are dropped.
    let engineId = LiveUpdatesEngine.id(of: registrar)
    registrar.publish(LiveUpdatesEngineWatcher(engineId: engineId))
    // Watch activities from now on, before Dart runs, so starts, tokens,
    // taps and presses during the launch are kept for the app.
    LiveUpdatesBridge.engineAttached(
      engineId, background: LiveUpdatesBackgroundRunner.registeringPlugins)
    // Background engines register plugins again; the URL handling delegate
    // is process-wide, so it is added only once, by an app engine (a
    // headless engine never receives scene callbacks).
    guard instances.isEmpty, !LiveUpdatesBackgroundRunner.registeringPlugins else { return }
    let instance = LiveUpdatesPlugin()
    instances.append(instance)
    // Scheduled Live Activities may have started while the app was not
    // running.
    LiveUpdatesBridge.resumeSchedules()
    // Scene-based apps get URLs through the scene delegate only; registering
    // both would deliver every tap twice.
    if Bundle.main.object(forInfoDictionaryKey: "UIApplicationSceneManifest") == nil {
      registrar.addApplicationDelegate(instance)
    } else {
      registrar.addSceneDelegate(instance)
    }
  }

  // A launch URL is not handled in didFinishLaunching: UIKit passes it to
  // application(_:open:options:) as well, which would deliver it twice.

  public func application(
    _ app: UIApplication, open url: URL,
    options: [UIApplication.OpenURLOptionsKey: Any] = [:]
  ) -> Bool {
    LiveUpdatesBridge.handleURL(url)
  }

  public func scene(
    _ scene: UIScene, willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions?
  ) -> Bool {
    connectionOptions?.urlContexts.contains { LiveUpdatesBridge.handleURL($0.url) } ?? false
  }

  public func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) -> Bool {
    URLContexts.contains { LiveUpdatesBridge.handleURL($0.url) }
  }
}

/// Published once per engine; Flutter calls `detachFromEngine` when that
/// engine is destroyed.
final class LiveUpdatesEngineWatcher: NSObject, FlutterPlugin {
  private let engineId: Int64

  init(engineId: Int64) {
    self.engineId = engineId
  }

  static func register(with registrar: FlutterPluginRegistrar) {}

  func detachFromEngine(for registrar: FlutterPluginRegistrar) {
    LiveUpdatesBridge.engineDetached(engineId)
  }
}

/// The id of a Flutter engine, `PlatformDispatcher.instance.engineId` in Dart.
enum LiveUpdatesEngine {
  /// `FlutterPluginRegistrar.engineIdentifier`, which is new in Flutter 3.50.
  /// It is read by name so that the plugin also compiles with Flutter 3.41 to
  /// 3.47, where only the engine behind the registrar has it. 0 when neither
  /// does, the id Dart uses when it knows none.
  static func id(of registrar: FlutterPluginRegistrar) -> Int64 {
    let name = "engineIdentifier"
    func has(_ object: NSObject, _ key: String) -> Bool {
      object.responds(to: NSSelectorFromString(key))
    }
    guard let registrar = registrar as? NSObject else { return 0 }
    if has(registrar, name) {
      return (registrar.value(forKey: name) as? NSNumber)?.int64Value ?? 0
    }
    guard has(registrar, "flutterEngine"),
      let engine = registrar.value(forKey: "flutterEngine") as? NSObject, has(engine, name)
    else { return 0 }
    return (engine.value(forKey: name) as? NSNumber)?.int64Value ?? 0
  }
}
