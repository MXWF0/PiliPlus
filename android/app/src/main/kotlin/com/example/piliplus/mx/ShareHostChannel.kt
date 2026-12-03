package com.example.piliplus.mx

import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodChannel

internal class ShareHostChannel : FlutterPlugin, ActivityAware {
    private lateinit var channel: MethodChannel
    private var activityAttached = false
    private var waitingForActivity: MethodChannel.Result? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel = MethodChannel(binding.binaryMessenger, "com.example.piliplus/share")
        channel.setMethodCallHandler { call, result ->
            if (call.method != "waitForActivity") {
                result.notImplemented()
            } else if (activityAttached) {
                result.success(null)
            } else {
                waitingForActivity = result
            }
        }
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activityAttached = true
        waitingForActivity?.success(null)
        waitingForActivity = null
    }

    override fun onDetachedFromActivity() {
        activityAttached = false
    }

    override fun onDetachedFromActivityForConfigChanges() = onDetachedFromActivity()

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) =
        onAttachedToActivity(binding)

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        waitingForActivity = null
    }

    companion object {
        fun install(engine: FlutterEngine): MethodChannel {
            val plugins = engine.plugins
            var host = plugins.get(ShareHostChannel::class.java) as? ShareHostChannel
            if (host == null) {
                host = ShareHostChannel()
                plugins.add(host)
            }
            return host.channel
        }
    }
}
