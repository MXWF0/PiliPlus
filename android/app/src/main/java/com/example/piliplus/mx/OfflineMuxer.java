package com.example.piliplus.mx;

import android.media.MediaCodec;
import android.media.MediaExtractor;
import android.media.MediaFormat;
import android.media.MediaMuxer;
import android.util.Log;
import androidx.annotation.OptIn;
import androidx.media3.common.util.MediaFormatUtil;
import androidx.media3.common.util.UnstableApi;
import androidx.media3.container.Mp4OrientationData;
import androidx.media3.muxer.BufferInfo;
import androidx.media3.muxer.Mp4Muxer;
import androidx.media3.muxer.MuxerException;
import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.RandomAccessFile;
import java.nio.ByteBuffer;
import java.util.function.BooleanSupplier;
import java.util.function.DoubleConsumer;

@OptIn(markerClass = UnstableApi.class)
public final class OfflineMuxer {
    private static final int MAX_SAMPLE_SIZE = 32 * 1024 * 1024;
    private static final int NAL_PADDING = 64 * 1024;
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
        boolean done = false;
        try {
            if (cancelled.getAsBoolean()) return false;
            try (Track audio = new Track(audioPath, "audio/");
                 Track video = videoPath == null ? null : new Track(videoPath, "video/")) {
                final long totalBytes = audio.length + (video == null ? 0 : video.length);
                // Extractors deliver decode order. An edit list can place a B-frame
                // before the first I-frame's presentation time.
                final long audioMin = minimumTime(audioPath, "audio/", cancelled);
                final long videoMin = video == null ? Long.MAX_VALUE
                        : minimumTime(videoPath, "video/", cancelled);
                if (cancelled.getAsBoolean()) return false;
                final long minTime = Math.min(audioMin, videoMin);
                final long timestampOffset = minTime < 0 ? Math.negateExact(minTime) : 0;
                // Framework MediaMuxer subtracts the first PTS again per track and
                // rejects earlier presentation times. Media3 writes signed CTTS.
                final boolean needsSignedCtts = video != null && videoMin < video.time();
                final MediaMuxer muxer = needsSignedCtts ? null
                        : new MediaMuxer(outputPath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4);
                final Mp4Muxer signedMuxer = needsSignedCtts
                        ? new Mp4Muxer.Builder(new FileOutputStream(outputPath))
                                .setSampleBatchingEnabled(false)
                                .setAttemptStreamableOutputEnabled(false)
                                .build()
                        : null;
                Throwable failure = null;
                try {
                    if (signedMuxer != null) {
                        if ("audio/flac".equals(audio.format.getString(MediaFormat.KEY_MIME))) {
                            throw new UnsupportedCodecException("audio/flac",
                                    new IllegalArgumentException("Media3 MP4 muxer does not support FLAC"));
                        }
                        video.outputIndex = signedMuxer.addTrack(MediaFormatUtil.createFormatFromMediaFormat(video.format));
                        audio.outputIndex = signedMuxer.addTrack(MediaFormatUtil.createFormatFromMediaFormat(audio.format));
                        if (video.format.containsKey(MediaFormat.KEY_ROTATION)) {
                            signedMuxer.addMetadataEntry(new Mp4OrientationData(
                                    video.format.getInteger(MediaFormat.KEY_ROTATION)));
                        }
                    } else {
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
                        if (size == 0 || size > MAX_SAMPLE_SIZE) {
                            throw new CacheException("Invalid cached sample size: " + size);
                        }
                        final int declared = size > 0 ? (int) size
                                : track.format.containsKey(MediaFormat.KEY_MAX_INPUT_SIZE)
                                ? track.format.getInteger(MediaFormat.KEY_MAX_INPUT_SIZE) : 0;
                        // Allow room for NAL length prefixes expanded into start codes.
                        final int capacity = Math.max(0, Math.min(MAX_SAMPLE_SIZE, declared)) + NAL_PADDING;
                        int bytes;
                        while (true) {
                            if (capacity > buffer.capacity()) buffer = grow(buffer, capacity);
                            buffer.clear();
                            try {
                                bytes = track.source.readSampleData(buffer, 0);
                            } catch (IllegalArgumentException error) {
                                if (size >= 0 || buffer.capacity() >= MAX_SAMPLE_SIZE + NAL_PADDING) throw error;
                                buffer = grow(buffer, buffer.capacity() + 1);
                                continue;
                            }
                            if (bytes >= 0 || size >= 0 || buffer.capacity() == MAX_SAMPLE_SIZE + NAL_PADDING) break;
                            buffer = grow(buffer, buffer.capacity() + 1);
                        }
                        final int flags = track.source.getSampleFlags();
                        if (bytes <= 0 || bytes > buffer.capacity()
                                || (flags & MediaExtractor.SAMPLE_FLAG_ENCRYPTED) != 0
                                || (flags & MediaExtractor.SAMPLE_FLAG_PARTIAL_FRAME) != 0) {
                            throw new CacheException("Cached sample is incomplete or encrypted");
                        }
                        final long pts = Math.addExact(track.time(), timestampOffset);
                        if (pts < 0) throw new CacheException("Cached sample precedes the track start");
                        final int muxerFlags = (flags & MediaExtractor.SAMPLE_FLAG_SYNC) != 0
                                ? MediaCodec.BUFFER_FLAG_KEY_FRAME : 0;
                        if (signedMuxer != null) {
                            buffer.position(0);
                            buffer.limit(bytes);
                            signedMuxer.writeSampleData(track.outputIndex, buffer,
                                    new BufferInfo(pts, bytes, muxerFlags));
                        } else {
                            info.set(0, bytes, pts, muxerFlags);
                            muxer.writeSampleData(track.outputIndex, buffer, info);
                        }
                        track.source.advance();
                        copied += bytes;
                        final long now = System.nanoTime();
                        if (totalBytes > 0 && now - lastReport >= 100_000_000 && !cancelled.getAsBoolean()) {
                            lastReport = now;
                            progress.accept(Math.min(0.99, (double) copied / totalBytes));
                        }
                    }
                    if (cancelled.getAsBoolean()) return false;
                    if (muxer != null) muxer.stop();
                } catch (MuxerException error) {
                    final IOException writeError = new IOException("Could not write the MP4 container", error);
                    failure = writeError;
                    throw writeError;
                } catch (IOException | RuntimeException | Error error) {
                    failure = error;
                    throw error;
                } finally {
                    try {
                        if (signedMuxer != null) signedMuxer.close();
                        else muxer.release();
                    } catch (Throwable error) {
                        if (failure != null) {
                            failure.addSuppressed(error);
                        } else if (cancelled.getAsBoolean()) {
                            Log.w("OfflineMuxer", "Discarding unfinished cancelled output", error);
                        } else if (error instanceof Error) {
                            throw (Error) error;
                        } else if (error instanceof RuntimeException) {
                            throw (RuntimeException) error;
                        } else {
                            throw new IOException("Could not finalize the MP4 container", error);
                        }
                    }
                }
                if (needsSignedCtts && !cancelled.getAsBoolean()) {
                    normalizeCompositionOffsets(outputPath);
                }
            }
            done = !cancelled.getAsBoolean();
            return done;
        } finally {
            if (!done) {
                final File output = new File(outputPath);
                if (output.exists() && !output.delete()) {
                    Log.w("OfflineMuxer", "Could not discard unfinished output");
                }
            }
        }
    }

    // Keep all compressed samples in decode order. Some Android extractors stop
    // on a CTTS entry whose raw composition time is negative. Express the same
    // timeline using unsigned CTTS and a compensating media-time edit instead.
    // Media3 writes moov after mdat in this mode, so adding an edit cannot move
    // the media payload or invalidate chunk offsets.
    private static void normalizeCompositionOffsets(String path) throws IOException {
        try (RandomAccessFile file = new RandomAccessFile(path, "rw")) {
            final long end = file.length();
            long start = 0;
            long size;
            while (true) {
                file.seek(start);
                size = Integer.toUnsignedLong(file.readInt());
                final int type = file.readInt();
                if (type == 0x6d6f6f76 && size == end - start) break; // moov
                final boolean extended = size == 1;
                if (extended) size = file.readLong();
                if (size < (extended ? 16 : 8) || size > end - start) {
                    throw new IOException("Cannot locate MP4 movie metadata");
                }
                start += size;
            }
            if (size > 64 * 1024 * 1024) throw new IOException("MP4 movie metadata is too large");
            final byte[] bytes = new byte[(int) size];
            file.seek(start);
            file.readFully(bytes);
            final ByteBuffer movie = ByteBuffer.wrap(bytes);

            // Video is the first track added to Media3.
            final int track = childBox(movie, 0, 0x7472616b); // trak
            final int media = childBox(movie, track, 0x6d646961); // mdia
            final int mediaInfo = childBox(movie, media, 0x6d696e66); // minf
            final int table = childBox(movie, mediaInfo, 0x7374626c); // stbl
            final int ctts = childBox(movie, table, 0x63747473);
            if (ctts < 0 || movie.get(ctts + 8) != 1) return;
            final int tableEnd = ctts + movie.getInt(ctts);
            long shift = 0;
            for (int offset = ctts + 20; offset < tableEnd; offset += 8) {
                shift = Math.max(shift, -(long) movie.getInt(offset));
            }
            if (shift == 0) return;
            for (int offset = ctts + 20; offset < tableEnd; offset += 8) {
                movie.putInt(offset, (int) (movie.getInt(offset) + shift));
            }
            movie.put(ctts + 8, (byte) 0);

            final int edits = childBox(movie, track, 0x65647473); // edts
            file.seek(start);
            if (edits >= 0) {
                final int elst = childBox(movie, edits, 0x656c7374);
                final boolean wide = movie.get(elst + 8) == 1;
                final int entries = movie.getInt(elst + 12);
                for (int i = 0; i < entries; i++) {
                    final int offset = elst + 16 + i * (wide ? 20 : 12) + (wide ? 8 : 4);
                    final long mediaTime = wide ? movie.getLong(offset) : movie.getInt(offset);
                    if (mediaTime < 0) continue; // Empty edit delays the track.
                    if (wide) movie.putLong(offset, mediaTime + shift);
                    else movie.putInt(offset, Math.toIntExact(mediaTime + shift));
                }
                file.write(bytes);
            } else {
                final int tkhd = childBox(movie, track, 0x746b6864);
                final long duration = movie.get(tkhd + 8) == 1
                        ? movie.getLong(tkhd + 36)
                        : Integer.toUnsignedLong(movie.getInt(tkhd + 28));
                final ByteBuffer edit = ByteBuffer.allocate(44);
                edit.putInt(44).putInt(0x65647473).putInt(36).putInt(0x656c7374);
                edit.putInt(1 << 24).putInt(1).putLong(duration).putLong(shift).putInt(1 << 16);
                movie.putInt(0, bytes.length + edit.capacity());
                movie.putInt(track, movie.getInt(track) + edit.capacity());
                file.write(bytes, 0, media);
                file.write(edit.array());
                file.write(bytes, media, bytes.length - media);
            }
        }
    }

    private static int childBox(ByteBuffer box, int parent, int type) throws IOException {
        if (parent < 0) throw new IOException("Missing MP4 parent box");
        final int end = parent + box.getInt(parent);
        for (int cursor = parent + 8; cursor + 8 <= end;) {
            final int size = box.getInt(cursor);
            if (size < 8 || size > end - cursor) throw new IOException("Invalid MP4 box size");
            if (box.getInt(cursor + 4) == type) return cursor;
            cursor += size;
        }
        return -1;
    }

    private static long minimumTime(String path, String type, BooleanSupplier cancelled)
            throws IOException {
        try (Track scan = new Track(path, type)) {
            long min = Long.MAX_VALUE;
            while (scan.hasSample() && !cancelled.getAsBoolean()) {
                min = Math.min(min, scan.time());
                scan.source.advance();
            }
            return min;
        }
    }

    private static ByteBuffer grow(ByteBuffer buffer, int required) {
        int capacity = buffer.capacity();
        while (capacity < required) {
            capacity = Math.min(MAX_SAMPLE_SIZE + NAL_PADDING, capacity * 2);
        }
        return ByteBuffer.allocateDirect(capacity);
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
        long time() { return source.getSampleTime(); }
        @Override public void close() { source.release(); }
    }
}
