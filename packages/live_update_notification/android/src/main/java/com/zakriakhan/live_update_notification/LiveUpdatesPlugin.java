package com.zakriakhan.live_update_notification;

import android.content.Intent;
import android.content.pm.PackageManager;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import androidx.annotation.NonNull;
import androidx.annotation.Nullable;
import io.flutter.embedding.engine.plugins.FlutterPlugin;
import io.flutter.embedding.engine.plugins.activity.ActivityAware;
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding;
import io.flutter.plugin.common.PluginRegistry;

/**
 * Registration entry point required by Flutter.
 *
 * <p>All functionality is exposed to Dart through JNIgen-generated bindings to {@link
 * LiveUpdatesBridge}, not through platform channels. The plugin only provides the context, the
 * engines, the activity, tap intents and permission results.
 */
public final class LiveUpdatesPlugin
    implements FlutterPlugin,
        ActivityAware,
        PluginRegistry.NewIntentListener,
        PluginRegistry.RequestPermissionsResultListener,
        ActivityPluginBinding.OnSaveInstanceStateListener {
  @Nullable private ActivityPluginBinding binding;
  private long engineId;

  @Override
  public void onAttachedToEngine(@NonNull FlutterPluginBinding binding) {
    engineId = engineId(binding);
    LiveUpdatesBridge.engineAttached(
        binding.getApplicationContext(),
        engineId,
        LiveUpdatesBackgroundRunner.registeringPlugins);
  }

  @Override
  public void onDetachedFromEngine(@NonNull FlutterPluginBinding binding) {
    LiveUpdatesBridge.engineDetached(engineId(binding));
  }

  /**
   * The engine's id, {@code PlatformDispatcher.instance.engineId} in Dart. {@code
   * FlutterPluginBinding.getEngineId()} does the same, but only from Flutter 3.50 on.
   */
  @SuppressWarnings("deprecation")
  private static long engineId(@NonNull FlutterPluginBinding binding) {
    return binding.getFlutterEngine().getEngineId();
  }

  @Override
  public void onAttachedToActivity(@NonNull ActivityPluginBinding binding) {
    this.binding = binding;
    LiveUpdatesBridge.activity = binding.getActivity();
    binding.addOnNewIntentListener(this);
    binding.addRequestPermissionsResultListener(this);
    binding.addOnSaveStateListener(this);
    // The intent that started the activity: a tap there is the launch tap of this engine's Dart
    // program. Read now; delivered once it is known that the activity is new
    // (onRestoreInstanceState, which FlutterActivity calls right after this, before Dart runs).
    LiveUpdatesBridge.activityAttached(engineId);
    LiveUpdatesBridge.launchIntent(binding.getActivity().getIntent());
    // Hosts that do not pass the saved state to plugins: taken as new.
    new Handler(Looper.getMainLooper()).post(() -> LiveUpdatesBridge.launchIntentDecided(false));
    // Presses queued while the app was in the background.
    LiveUpdatesBridge.deliverQueuedActions();
  }

  @Override
  public void onSaveInstanceState(@NonNull Bundle bundle) {}

  /**
   * A saved state means the system created the activity again with the intent that first started it
   * (after the process ended in the background, for example): its tap or press was handled then.
   */
  @Override
  public void onRestoreInstanceState(@Nullable Bundle bundle) {
    LiveUpdatesBridge.launchIntentDecided(bundle != null);
  }

  @Override
  public void onDetachedFromActivity() {
    detach();
    // The activity is gone: a prompt that was showing gets no result.
    LiveUpdatesBridge.permissionPromptGone();
  }

  private void detach() {
    if (binding != null) {
      binding.removeOnNewIntentListener(this);
      binding.removeRequestPermissionsResultListener(this);
      binding.removeOnSaveStateListener(this);
    }
    binding = null;
    LiveUpdatesBridge.activity = null;
  }

  @Override
  public void onReattachedToActivityForConfigChanges(@NonNull ActivityPluginBinding binding) {
    onAttachedToActivity(binding);
  }

  /** The prompt survives a configuration change; its result still arrives. */
  @Override
  public void onDetachedFromActivityForConfigChanges() {
    detach();
  }

  @Override
  public boolean onNewIntent(@NonNull Intent intent) {
    LiveUpdatesBridge.handleIntent(intent, false);
    return false;
  }

  @Override
  public boolean onRequestPermissionsResult(
      int requestCode, @NonNull String[] permissions, @NonNull int[] grantResults) {
    if (requestCode != LiveUpdatesBridge.PERMISSION_REQUEST_CODE) return false;
    LiveUpdatesBridge.permissionResult(
        grantResults.length > 0 && grantResults[0] == PackageManager.PERMISSION_GRANTED);
    return true;
  }
}
