package com.example.piliplus.mx

import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.IOException
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

internal class OfflineExportChannel(messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "com.example.piliplus/offline_export")
    private val executor = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private val jobs = mutableMapOf<String, AtomicBoolean>()

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "cancel" -> {
                    jobs[call.arguments as String]?.set(true)
                    result.success(null)
                }
                "export" -> {
                    val id = call.argument<String>("id")!!
                    val audio = call.argument<String>("audio")!!
                    val video = call.argument<String>("video")
                    val output = call.argument<String>("output")!!
                    val cancelled = AtomicBoolean()
                    jobs[id] = cancelled
                    executor.execute {
                        try {
                            val done = OfflineMuxer.write(audio, video, output, cancelled::get) { fraction ->
                                main.post { channel.invokeMethod("progress", listOf(id, fraction)) }
                            }
                            main.post { result.success(done) }
                        } catch (error: OfflineMuxer.CacheException) {
                            main.post { result.error("offline_export_cache", error.message, null) }
                        } catch (error: OfflineMuxer.UnsupportedCodecException) {
                            val code = if (error.mime == "video/av01") "offline_export_av1" else "offline_export_flac"
                            main.post { result.error(code, error.message, null) }
                        } catch (error: IOException) {
                            main.post { result.error("offline_export_write", error.message, null) }
                        } catch (error: IllegalArgumentException) {
                            main.post { result.error("offline_export_format", error.message, null) }
                        } catch (error: Throwable) {
                            main.post { result.error("offline_export", error.message, null) }
                        } finally {
                            main.post {
                                if (jobs[id] === cancelled) jobs.remove(id)
                            }
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
        jobs.values.forEach { it.set(true) }
        // Drain queued requests so each still receives its cancellation result.
        executor.shutdown()
    }
}
