package com.matteing.strawberry;

import java.io.IOException;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.time.Duration;
import java.util.concurrent.ArrayBlockingQueue;
import java.util.concurrent.TimeUnit;
import java.util.function.Consumer;

final class Publisher implements AutoCloseable {
    private final ArrayBlockingQueue<Report> pending = new ArrayBlockingQueue<>(1);
    private final HttpClient client = HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(5)).build();
    private final URI uri;
    private final String key;
    private final Consumer<String> warn;
    private final Thread worker;
    private final long generation;
    private long sequence;

    Publisher(URI uri, String key, long generation, Consumer<String> warn) {
        this.uri = uri;
        this.generation = generation;
        this.key = key;
        this.warn = warn;
        worker = Thread.ofPlatform().daemon().name("strawberry-publisher").start(this::publish);
    }

    // Paper calls this from its single game thread.
    void offer(Snapshot snapshot) {
        pending.poll();
        pending.offer(new Report(generation, ++sequence, snapshot));
    }

    private void publish() {
        int delay = 1;
        try {
            Report report = pending.take();
            while (!Thread.currentThread().isInterrupted()) {
                var request = HttpRequest.newBuilder(uri)
                    .timeout(Duration.ofSeconds(5))
                    .header("Authorization", "Bearer " + key)
                    .header("Content-Type", "application/json")
                    .POST(HttpRequest.BodyPublishers.ofString(report.json())).build();
                long wait = delay;
                try {
                    var response = client.send(request, HttpResponse.BodyHandlers.discarding());
                    int status = response.statusCode();
                    if (status == 204) {
                        delay = 1;
                        report = pending.take();
                        continue;
                    }
                    if (status == 401 || status == 403 || status == 404 || status == 422) {
                        warn.accept("Publisher stopped (HTTP " + status + "). Check the server ID, writer key and API version, then restart the plugin.");
                        return;
                    }
                    if (status == 429) {
                        String value = response.headers().firstValue("Retry-After").orElse("");
                        if (value.matches("[0-9]{1,8}")) {
                            wait = Math.max(wait, Long.parseLong(value));
                        }
                    }
                } catch (IOException unavailable) {
                    // Retry this observation unless a newer sample supersedes it.
                }
                if (delay == 1) warn.accept("Strawberry is unavailable. Retrying in the background.");
                TimeUnit.SECONDS.sleep(wait);
                delay = Math.min(delay * 2, 60);
                var newer = pending.poll();
                if (newer != null) report = newer;
            }
        } catch (InterruptedException stopping) {
            Thread.currentThread().interrupt();
        } finally {
            client.shutdownNow();
        }
    }

    @Override public void close() {
        worker.interrupt();
        pending.clear();
    }
}
