package com.matteing.strawberry;

import com.google.gson.JsonParser;
import com.sun.net.httpserver.HttpServer;
import java.net.InetSocketAddress;
import java.net.URI;
import java.nio.charset.StandardCharsets;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.LinkedBlockingQueue;
import java.util.concurrent.TimeUnit;
import org.junit.jupiter.api.Test;
import static org.junit.jupiter.api.Assertions.*;

class PublisherTest {
    private static Snapshot sample(int players) {
        return new Snapshot(1, players, 20, 19.9, 6000, 20, "Bring a bed.");
    }

    @Test void generationSurvivesRestart(@org.junit.jupiter.api.io.TempDir java.nio.file.Path directory) throws Exception {
        long first = Report.nextGeneration(directory);
        assertTrue(Report.nextGeneration(directory) > first);
    }

    @Test void matchesSharedApiFixture() throws Exception {
        try (var stream = getClass().getResourceAsStream("/snapshot-v1.json")) {
            assertNotNull(stream);
            var fixture = new String(stream.readAllBytes(), StandardCharsets.UTF_8);
            assertEquals(JsonParser.parseString(fixture), JsonParser.parseString(sample(0).json()));
        }
    }

    @Test void sendsOnlyNewestPendingSampleWhileFirstRequestIsBlocked() throws Exception {
        var requests = new LinkedBlockingQueue<String>();
        var release = new CountDownLatch(1);
        var server = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
        server.createContext("/reports", exchange -> {
            try (exchange) {
                var body = new String(exchange.getRequestBody().readAllBytes(), StandardCharsets.UTF_8);
                requests.add(exchange.getRequestMethod() + " " + exchange.getRequestHeaders().getFirst("Authorization") + " " + body);
                try {
                    release.await(3, TimeUnit.SECONDS);
                } catch (InterruptedException stop) {
                    Thread.currentThread().interrupt();
                }
                exchange.sendResponseHeaders(204, -1);
            }
        });
        server.start();
        var uri = URI.create("http://127.0.0.1:" + server.getAddress().getPort() + "/reports");
        try (var publisher = new Publisher(uri, "test", 17, warning -> {})) {
            publisher.offer(sample(0));
            assertEquals("POST Bearer test " + new Report(17, 1, sample(0)).json(), requests.poll(4, TimeUnit.SECONDS));
            publisher.offer(sample(1));
            publisher.offer(sample(2));
            release.countDown();
            assertEquals("POST Bearer test " + new Report(17, 3, sample(2)).json(), requests.poll(4, TimeUnit.SECONDS));
        } finally {
            release.countDown();
            server.stop(0);
        }
    }
}
