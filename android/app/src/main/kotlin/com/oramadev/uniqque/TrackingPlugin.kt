package com.oramadev.uniqque

import android.content.Context
import android.util.Log
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class TrackingPlugin : FlutterPlugin, MethodChannel.MethodCallHandler, ActivityAware {

    private var channel: MethodChannel? = null
    private var applicationContext: Context? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        applicationContext = binding.applicationContext
        channel = MethodChannel(binding.binaryMessenger, CHANNEL_NAME).also {
            it.setMethodCallHandler(this)
            instance = this
        }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel?.setMethodCallHandler(null)
        channel = null
        applicationContext = null
        if (instance === this) {
            instance = null
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val context = applicationContext
        if (context == null) {
            result.error("no_context", "Application context unavailable", null)
            return
        }

        when (call.method) {
            "startForeground" -> {
                try {
                    val title = call.argument<String>("title") ?: "Driver tracking active"
                    val text = call.argument<String>("text") ?: "Sharing live location for delivery"
                    val stopLabel = call.argument<String>("stopLabel") ?: "Stop tracking"
                    TrackingForegroundService.start(context, title, text, stopLabel)
                    Log.d(TAG, "startForeground invoked")
                    result.success(null)
                } catch (e: Exception) {
                    Log.e(TAG, "startForeground failed", e)
                    result.error("start_failed", e.message, null)
                }
            }
            "stopForeground" -> {
                try {
                    TrackingForegroundService.stop(context)
                    result.success(null)
                } catch (e: Exception) {
                    Log.e(TAG, "stopForeground failed", e)
                    result.error("stop_failed", e.message, null)
                }
            }
            "isForegroundRunning" -> {
                result.success(TrackingForegroundService.isRunning)
            }
            "consumeStopTrackingRequest" -> {
                result.success(TrackingForegroundService.consumeStopRequested(context))
            }
            else -> result.notImplemented()
        }
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {}

    override fun onDetachedFromActivityForConfigChanges() {}

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {}

    override fun onDetachedFromActivity() {}

    companion object {
        private const val TAG = "TrackingPlugin"
        const val CHANNEL_NAME = "com.oramadev.uniqque/tracking"

        @Volatile
        private var instance: TrackingPlugin? = null

        fun notifyStopTracking() {
            instance?.channel?.invokeMethod("onStopTracking", null)
        }
    }
}
