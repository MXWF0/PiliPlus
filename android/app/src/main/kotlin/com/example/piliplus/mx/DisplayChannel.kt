package com.example.piliplus.mx

import android.app.Activity
import android.content.pm.ActivityInfo
import android.os.Build
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

class DisplayChannel(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "com.example.piliplus/display")
    private var previousRate: Pair<Int, Float>? = null
    private var activeRate: Float? = null
    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "rate" -> {
                    val rate = (call.arguments as? Number)?.toFloat()
                    if (rate != null && rate !in listOf(24f, 30f, 60f)) {
                        result.error("rate", "Unsupported video rate", null)
                    } else {
                        setRate(rate)
                        result.success(null)
                    }
                }
                "colorMode" -> {
                    val request = call.arguments as? String
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        val requested = when (request) {
                            "hdr" -> if (hdrTypes().isEmpty()) {
                                ActivityInfo.COLOR_MODE_DEFAULT
                            } else {
                                ActivityInfo.COLOR_MODE_HDR
                            }
                            "wide" -> if (activity.resources.configuration.isScreenWideColorGamut) {
                                ActivityInfo.COLOR_MODE_WIDE_COLOR_GAMUT
                            } else {
                                ActivityInfo.COLOR_MODE_DEFAULT
                            }
                            else -> ActivityInfo.COLOR_MODE_DEFAULT
                        }
                        if (activity.window.colorMode != requested) {
                            activity.window.colorMode = requested
                        }
                    }
                    result.success(null)
                }
                "capabilities" -> result.success(mapOf(
                    "hdrTypes" to hdrTypes().toList(),
                    "wideColor" to (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                        activity.resources.configuration.isScreenWideColorGamut),
                ))
                else -> result.notImplemented()
            }
        }
    }

    @Suppress("DEPRECATION")
    private fun hdrTypes(): IntArray {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) return intArrayOf()
        val display = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            activity.display
        } else {
            activity.windowManager.defaultDisplay
        }
        return display?.hdrCapabilities?.supportedHdrTypes ?: intArrayOf()
    }

    private fun setRate(rate: Float?) {
        if (activeRate == rate) return
        val params = activity.window.attributes
        if (rate == null) {
            val previous = previousRate ?: return
            params.preferredDisplayModeId = previous.first
            params.preferredRefreshRate = previous.second
            previousRate = null
        } else {
            if (previousRate == null) {
                previousRate = params.preferredDisplayModeId to params.preferredRefreshRate
            }
            // The Flutter window composites the player texture. A frame-rate
            // hint on the offscreen decoder surface cannot vote for this display.
            params.preferredDisplayModeId = 0
            params.preferredRefreshRate = rate
        }
        activeRate = rate
        activity.window.attributes = params
    }

    fun dispose() {
        setRate(null)
        channel.setMethodCallHandler(null)
    }
}
