package com.matteing.strawberry;

import com.google.gson.Gson;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardCopyOption;

record Report(long generation, long sequence, Snapshot snapshot) {
    private static final Gson JSON = new Gson();

    String json() {
        return JSON.toJson(this);
    }

    // Allocate once on plugin enable. Persist before the worker can send any sample.
    static long nextGeneration(Path directory) throws IOException {
        Path counter = directory.resolve("report-generation");
        long previous = Files.exists(counter) ? Long.parseLong(Files.readString(counter).trim()) : 0;
        long next = Math.max(System.currentTimeMillis(), Math.incrementExact(previous));
        Path pending = Files.createTempFile(directory, "report-generation-", ".tmp");
        try {
            Files.writeString(pending, Long.toString(next));
            Files.move(pending, counter, StandardCopyOption.ATOMIC_MOVE, StandardCopyOption.REPLACE_EXISTING);
        } finally {
            Files.deleteIfExists(pending);
        }
        return next;
    }
}
