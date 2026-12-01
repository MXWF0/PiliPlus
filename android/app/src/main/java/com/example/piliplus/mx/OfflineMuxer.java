package com.example.piliplus.mx;

import android.media.MediaCodec;
import android.media.MediaExtractor;
import android.media.MediaFormat;
import android.media.MediaMuxer;
import android.util.Log;
import java.io.File;
import java.io.IOException;
import java.nio.ByteBuffer;
import java.util.function.BooleanSupplier;
import java.util.function.DoubleConsumer;

public final class OfflineMuxer {
    private OfflineMuxer() {}

    public static final class CacheException extends IOException {
        CacheException(String message) { super(message); }
        CacheException(IOException cause) { super(cause); }
    }

    public static final class UnsupportedCodecException extends IOException {
        public final String mime;

        UnsupportedCodecException(String mime, RuntimeException cause) {
            super("MediaMuxer rejected " + mime, cause);
            this.mime = mime;
        }
    }

    public static boolean write(
            String audioPath, String videoPath, String outputPath,
            BooleanSupplier cancelled, DoubleConsumer progress) throws IOException {
        if (cancelled.getAsBoolean()) return false;
        try (Track audio = new Track(audioPath, "audio/");
             Track video = videoPath == null ? null : new Track(videoPath, "video/")) {
            final long totalBytes = audio.length + (video == null ? 0 : video.length);
            final long first = Math.min(audio.time(), video == null ? Long.MAX_VALUE : video.time());
            final long timestampOffset = first < 0 ? Math.negateExact(first) : 0;
            final MediaMuxer muxer = new MediaMuxer(outputPath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4);
            try {
                if (video != null) {
                    video.outputIndex = addTrack(muxer, video);
                    if (video.format.containsKey(MediaFormat.KEY_ROTATION)) {
                        muxer.setOrientationHint(video.format.getInteger(MediaFormat.KEY_ROTATION));
                    }
                }
                audio.outputIndex = addTrack(muxer, audio);
                if (cancelled.getAsBoolean()) return false;
                try {
                    muxer.start();
                } catch (IllegalArgumentException | IllegalStateException error) {
                    checkKnownCodec(audio, error);
                    if (video != null) checkKnownCodec(video, error);
                    throw error;
                }
                final MediaCodec.BufferInfo info = new MediaCodec.BufferInfo();
                ByteBuffer buffer = ByteBuffer.allocateDirect(256 * 1024);
                long copied = 0;
                long lastReport = 0;
                while (audio.hasSample() || (video != null && video.hasSample())) {
                    if (cancelled.getAsBoolean()) break;
                    final Track track = video != null && video.hasSample()
                            && (!audio.hasSample() || video.time() <= audio.time()) ? video : audio;
                    final long size = track.source.getSampleSize();
                    if (size <= 0 || size > Integer.MAX_VALUE - 64 * 1024) {
                        throw new CacheException("Invalid cached sample size: " + size);
                    }
                    // The extractor can expand NAL length prefixes into start codes.
                    final int capacity = (int) size + 64 * 1024;
                    if (capacity > buffer.capacity()) buffer = ByteBuffer.allocateDirect(capacity);
                    buffer.clear();
                    final int bytes = track.source.readSampleData(buffer, 0);
                    final int flags = track.source.getSampleFlags();
                    if (bytes <= 0 || (flags & MediaExtractor.SAMPLE_FLAG_ENCRYPTED) != 0
                            || (flags & MediaExtractor.SAMPLE_FLAG_PARTIAL_FRAME) != 0) {
                        throw new CacheException("Cached sample is incomplete or encrypted");
                    }
                    final long pts = Math.addExact(track.time(), timestampOffset);
                    if (pts < 0) throw new CacheException("Cached sample precedes the track start");
                    info.set(0, bytes, pts, (flags & MediaExtractor.SAMPLE_FLAG_SYNC) != 0
                            ? MediaCodec.BUFFER_FLAG_KEY_FRAME : 0);
                    muxer.writeSampleData(track.outputIndex, buffer, info);
                    track.source.advance();
                    copied += bytes;
                    final long now = System.nanoTime();
                    if (now - lastReport >= 100_000_000 && !cancelled.getAsBoolean()) {
                        lastReport = now;
                        progress.accept(Math.min(0.99, (double) copied / totalBytes));
                    }
                }
                if (cancelled.getAsBoolean()) return false;
                muxer.stop();
                return !cancelled.getAsBoolean();
            } finally {
                try {
                    muxer.release();
                } catch (IllegalStateException error) {
                    if (!cancelled.getAsBoolean()) throw error;
                    Log.w("OfflineMuxer", "Discarding unfinished cancelled output", error);
                }
            }
        }
    }

    private static int addTrack(MediaMuxer muxer, Track track) throws UnsupportedCodecException {
        try {
            return muxer.addTrack(track.format);
        } catch (IllegalArgumentException | IllegalStateException error) {
            checkKnownCodec(track, error);
            throw error;
        }
    }

    private static void checkKnownCodec(Track track, RuntimeException error)
            throws UnsupportedCodecException {
        String mime = track.format.getString(MediaFormat.KEY_MIME);
        if ("video/av01".equals(mime) || "audio/flac".equals(mime)) {
            throw new UnsupportedCodecException(mime, error);
        }
    }

    private static final class Track implements AutoCloseable {
        final MediaExtractor source = new MediaExtractor();
        final MediaFormat format;
        final long length;
        int outputIndex;

        Track(String path, String type) throws IOException {
            length = new File(path).length();
            try {
                source.setDataSource(path);
                for (int index = 0; index < source.getTrackCount(); index++) {
                    final MediaFormat candidate = source.getTrackFormat(index);
                    final String mime = candidate.getString(MediaFormat.KEY_MIME);
                    if (mime != null && mime.startsWith(type)) {
                        source.selectTrack(index);
                        if (!hasSample()) throw new CacheException("Empty cached " + type + " track");
                        format = candidate;
                        return;
                    }
                }
                throw new CacheException("Missing cached " + type + " track");
            } catch (CacheException | RuntimeException error) {
                source.release();
                throw error;
            } catch (IOException error) {
                source.release();
                throw new CacheException(error);
            }
        }

        boolean hasSample() { return source.getSampleTrackIndex() >= 0; }
        long time() throws CacheException {
            final long time = source.getSampleTime();
            if (time == -1) throw new CacheException("Missing cached sample timestamp");
            return time;
        }
        @Override public void close() { source.release(); }
    }
}
