package com.example.piliplus.mx;

import android.app.Activity;
import android.app.Instrumentation;
import android.media.MediaExtractor;
import android.media.MediaFormat;
import android.os.Bundle;
import android.util.Log;
import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.nio.ByteBuffer;
import java.util.List;
import java.util.ArrayList;
import java.util.concurrent.atomic.AtomicBoolean;

/**
 * Device regression for OfflineMuxer. Package audio.m4a and video.mp4 as
 * instrumentation assets. The video fixture needs an edit list and B-frames
 * with negative presentation times after the first sample in decode order.
 */
public final class OfflineMuxerRegression extends Instrumentation {
    // Shell entry point for running the same fixture without installing a test APK.
    public static void main(String[] args) throws IOException {
        System.out.println(testExport(new File(args[0])));
    }

    @Override public void onCreate(Bundle arguments) {
        super.onCreate(arguments);
        start();
    }

    @Override public void onStart() {
        final Bundle result = new Bundle();
        try {
            final File directory = getTargetContext().getCacheDir();
            for (String name : new String[]{"audio.m4a", "video.mp4"}) {
                try (InputStream input = getContext().getAssets().open(name);
                     FileOutputStream output = new FileOutputStream(new File(directory, name))) {
                    final byte[] buffer = new byte[4096];
                    for (int count; (count = input.read(buffer)) != -1;) {
                        output.write(buffer, 0, count);
                    }
                }
            }
            result.putString("stream", testExport(directory));
            finish(Activity.RESULT_OK, result);
        } catch (IOException | RuntimeException | AssertionError error) {
            result.putString("stream", Log.getStackTraceString(error));
            finish(Activity.RESULT_CANCELED, result);
        }
    }

    private static String testExport(File directory) throws IOException {
        final File audio = new File(directory, "audio.m4a");
        final File video = new File(directory, "video.mp4");
        final File output = new File(directory, "export.part");

        final MediaExtractor source = new MediaExtractor();
        final String timing;
        final List<Long> decodedTimestamps = new ArrayList<>();
        final List<ByteBuffer> decodedSamples = new ArrayList<>();
        try {
            source.setDataSource(video.getPath());
            source.selectTrack(0);
            final long first = source.getSampleTime();
            long previous = first;
            long minimum = first;
            boolean reordered = false;
            do {
                final long pts = source.getSampleTime();
                final ByteBuffer sample = ByteBuffer.allocate((int) source.getSampleSize());
                require(source.readSampleData(sample, 0) > 0, "Missing fixture sample");
                decodedSamples.add(sample);
                decodedTimestamps.add(pts - first);
                reordered |= pts < previous;
                minimum = Math.min(minimum, pts);
                previous = pts;
            } while (source.advance());
            require(reordered, "Video fixture must have reordered presentation timestamps");
            require(first >= 0 && minimum < 0, "Video fixture must contain a later negative PTS");
            timing = "Video first PTS: " + first + ", minimum PTS: " + minimum;
        } finally {
            source.release();
        }

        require(OfflineMuxer.write(audio.getPath(), video.getPath(), output.getPath(),
                () -> false, fraction -> require(Double.isFinite(fraction), "Invalid progress")),
                "AV export did not finish");
        final MediaExtractor exported = new MediaExtractor();
        try {
            exported.setDataSource(output.getPath());
            require(exported.getTrackCount() == 2, "Export must contain both tracks");
            boolean hasAudio = false;
            boolean hasVideo = false;
            for (int i = 0; i < exported.getTrackCount(); i++) {
                final String mime = exported.getTrackFormat(i).getString(MediaFormat.KEY_MIME);
                hasAudio |= "audio/mp4a-latm".equals(mime);
                if ("video/avc".equals(mime)) {
                    hasVideo = true;
                    exported.selectTrack(i);
                }
            }
            require(hasAudio && hasVideo, "Export changed the codecs");
            final long first = exported.getSampleTime();
            int index = 0;
            do {
                require(index < decodedTimestamps.size(), "Export added video samples");
                require(Math.abs(exported.getSampleTime() - first - decodedTimestamps.get(index)) <= 100,
                        "Export changed the relative presentation timestamp for sample " + index);
                final ByteBuffer sample = ByteBuffer.allocate((int) exported.getSampleSize());
                require(exported.readSampleData(sample, 0) > 0
                                && sample.equals(decodedSamples.get(index++)),
                        "Export changed the compressed video sample");
            } while (exported.advance());
            require(index == decodedTimestamps.size(),
                    "Extractor exposes " + index + " of " + decodedTimestamps.size() + " video samples");
        } finally {
            exported.release();
        }
        require(output.delete(), "Could not remove the completed test output");

        final AtomicBoolean cancelled = new AtomicBoolean();
        require(!OfflineMuxer.write(audio.getPath(), video.getPath(), output.getPath(),
                cancelled::get, fraction -> cancelled.set(true)), "Cancelled export reported success");
        require(cancelled.get() && !output.exists(), "Cancel left behind staging output");

        final IllegalArgumentException primary = new IllegalArgumentException("Writer callback failed");
        try {
            OfflineMuxer.write(audio.getPath(), null, output.getPath(), () -> false,
                    fraction -> { throw primary; });
            throw new AssertionError("Writing failure did not propagate");
        } catch (IllegalArgumentException error) {
            require(error == primary && !output.exists(),
                    "Cleanup replaced the primary failure or left staging output");
        }

        require(output.createNewFile(), "Could not stage the failing test output");
        try {
            OfflineMuxer.write(new File(directory, "missing.m4a").getPath(),
                    video.getPath(), output.getPath(), () -> false, fraction -> {});
            throw new AssertionError("Missing cache did not fail");
        } catch (OfflineMuxer.CacheException expected) {
            require(!output.exists(), "Cache failure left behind staging output");
        }
        return timing + "\nOfflineMuxer device regression passed";
    }

    private static void require(boolean condition, String message) {
        if (!condition) throw new AssertionError(message);
    }
}
