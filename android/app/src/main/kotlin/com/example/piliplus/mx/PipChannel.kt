package com.example.piliplus.mx

import android.app.Activity
import android.app.PendingIntent
import android.app.PictureInPictureParams
import android.app.RemoteAction
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.graphics.Rect
import android.graphics.drawable.Icon
import android.os.Build
import android.util.Rational
import androidx.annotation.RequiresApi
import androidx.core.content.ContextCompat
import com.example.piliplus.R
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

@RequiresApi(Build.VERSION_CODES.O)
class PipChannel(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "com.example.piliplus/pip")
    private val actionName = "${activity.packageName}.PIP_ACTION"
    private var aspect = Rational(16, 9)
    private var source: Rect? = null
    private var configured = false
    private var autoEnter = false
    private var playing = false
    private var live = false

    private val receiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            if (intent.action == actionName && activity.isInPictureInPictureMode) {
                channel.invokeMethod("action", intent.getStringExtra("name"))
            }
        }
    }

    init {
        ContextCompat.registerReceiver(
            activity, receiver, IntentFilter(actionName), ContextCompat.RECEIVER_NOT_EXPORTED,
        )
        channel.setMethodCallHandler { call, result ->
            if (call.method != "source") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val values = call.arguments as? List<*>
            if (values?.size != 4 || values.any { it !is Int }) {
                result.error("rect", "Expected four window coordinates", null)
                return@setMethodCallHandler
            }
            if (!activity.isInPictureInPictureMode) {
                val rect = Rect(values[0] as Int, values[1] as Int, values[2] as Int, values[3] as Int)
                val content = activity.findViewById<android.view.View>(android.R.id.content)
                val position = IntArray(2)
                content.getLocationInWindow(position)
                rect.offset(position[0], position[1])
                val visible = rect.intersect(
                    position[0], position[1],
                    position[0] + content.width, position[1] + content.height,
                )
                if (visible && rect != source) {
                    source = rect
                    publish()
                }
            }
            result.success(null)
        }
    }

    fun enter(width: Int, height: Int, auto: Boolean, isLive: Boolean, isPlaying: Boolean) {
        aspect = Rational(width, height)
        autoEnter = auto && isPlaying
        playing = isPlaying
        live = isLive
        configured = true
        if (auto) {
            publish()
        } else {
            activity.enterPictureInPictureMode(params())
        }
    }

    fun update(isLive: Boolean, isPlaying: Boolean) {
        if (playing == isPlaying && live == isLive) return
        playing = isPlaying
        live = isLive
        publish()
    }

    fun disableAutoEnter() {
        if (!autoEnter) return
        autoEnter = false
        publish()
    }

    private fun publish() {
        if (configured) activity.setPictureInPictureParams(params())
    }

    private fun params(): PictureInPictureParams {
        val actions = if (live) {
            listOf(
                action(4, "refresh", R.drawable.ic_player_refresh, "刷新直播"),
                playPause(),
                action(3, "danmaku", R.drawable.ic_state_danmaku, "切换弹幕"),
            )
        } else {
            listOf(
                action(0, "rewind", R.drawable.ic_player_rewind_10s, "快退 10 秒"),
                playPause(),
                action(2, "next", R.drawable.ic_player_pip_next, "下一集"),
                action(3, "danmaku", R.drawable.ic_state_danmaku, "切换弹幕"),
            )
        }
        val builder = PictureInPictureParams.Builder().setAspectRatio(aspect)
            .setActions(actions.take(activity.maxNumPictureInPictureActions))
        source?.let(builder::setSourceRectHint)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            builder.setSeamlessResizeEnabled(true)
                .setAutoEnterEnabled(autoEnter && playing)
        }
        return builder.build()
    }

    private fun playPause() = if (playing) {
        action(1, "toggle", R.drawable.ic_player_pause, "暂停")
    } else {
        action(1, "toggle", R.drawable.ic_player_play, "播放")
    }

    private fun action(id: Int, name: String, drawable: Int, title: String): RemoteAction {
        val intent = Intent(actionName).setPackage(activity.packageName)
            .putExtra("name", name)
        val command = PendingIntent.getBroadcast(
            activity, id, intent, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        return RemoteAction(Icon.createWithResource(activity, drawable), title, title, command)
    }

    fun dispose() {
        disableAutoEnter()
        activity.unregisterReceiver(receiver)
        channel.setMethodCallHandler(null)
    }
}
