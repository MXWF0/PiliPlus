package com.example.piliplus.mx

import android.content.Intent
import androidx.core.content.ContextCompat
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodChannel

internal class DownloadProgressChannel : FlutterPlugin {
    private lateinit var channel: MethodChannel

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        val app = binding.applicationContext
        channel = MethodChannel(binding.binaryMessenger, "com.example.piliplus/download_progress")
        DownloadProgressService.onInvalidated = { channel.invokeMethod("invalidated", null) }
        channel.setMethodCallHandler { call, result ->
            if (call.method != "update") {
                result.notImplemented()
            } else {
                val values = call.arguments as List<*>
                val count = values[0] as Int
                val percent = values[1] as Int? ?: -1
                val intent = Intent(app, DownloadProgressService::class.java)
                try {
                    DownloadProgressService.desiredCount = count
                    DownloadProgressService.desiredPercent = percent
                    val running = DownloadProgressService.active
                    if (count == 0) {
                        running?.finish()
                    } else if (running != null) {
                        running.update(count, percent)
                    } else if (DownloadProgressService.isCoolingDown) {
                        result.success(false)
                        return@setMethodCallHandler
                    } else if (!DownloadProgressService.starting) {
                        ContextCompat.startForegroundService(app, intent)
                        DownloadProgressService.starting = true
                    }
                    result.success(true)
                } catch (error: IllegalStateException) {
                    result.error("download_service_unavailable", error.message, null)
                } catch (error: SecurityException) {
                    result.error("download_notification_unavailable", error.message, null)
                }
            }
        }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        DownloadProgressService.onInvalidated = null
        DownloadProgressService.desiredCount = 0
        DownloadProgressService.active?.finish()
    }
}
