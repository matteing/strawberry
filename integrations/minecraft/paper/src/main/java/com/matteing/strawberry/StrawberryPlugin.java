package com.matteing.strawberry;

import java.net.URI;
import java.util.UUID;
import net.kyori.adventure.text.serializer.plain.PlainTextComponentSerializer;
import org.bukkit.plugin.java.JavaPlugin;
import org.bukkit.scheduler.BukkitTask;

public final class StrawberryPlugin extends JavaPlugin {
    private Publisher publisher;
    private BukkitTask sampler;

    @Override public void onEnable() {
        saveDefaultConfig();
        try {
            URI base = URI.create(getConfig().getString("endpoint", ""));
            UUID id = UUID.fromString(getConfig().getString("server-id", ""));
            String key = getConfig().getString("writer-key", "");
            int ticks = getConfig().getInt("interval-ticks", 20);
            if (!"https".equalsIgnoreCase(base.getScheme()) || base.getHost() == null
                || base.getUserInfo() != null || base.getQuery() != null || base.getFragment() != null
                || !key.matches("stb_[A-Za-z0-9_-]{12}\\.[A-Za-z0-9_-]{43}")
                || ticks < 20 || ticks > 1200) {
                throw new IllegalArgumentException();
            }
            publisher = new Publisher(base.resolve("/v1/minecraft/servers/" + id + "/state"),
                key, getLogger()::warning);
            sampler = getServer().getScheduler().runTaskTimer(this, () -> {
                var server = getServer();
                if (server.getWorlds().isEmpty()) return;
                String motd = PlainTextComponentSerializer.plainText().serialize(server.motd());
                int end = motd.offsetByCodePoints(0, Math.min(1024, motd.codePointCount(0, motd.length())));
                publisher.offer(new Snapshot(1, server.getOnlinePlayers().size(), server.getMaxPlayers(),
                    Math.clamp(server.getTPS()[0], 0.0, 20.0),
                    server.getWorlds().getFirst().getTime(), ticks, motd.substring(0, end)));
            }, 1L, ticks);
        } catch (IllegalArgumentException invalid) {
            getLogger().warning("Check endpoint, server-id, writer-key and interval-ticks in config.yml.");
            getServer().getPluginManager().disablePlugin(this);
        }
    }

    @Override public void onDisable() {
        if (sampler != null) sampler.cancel();
        if (publisher != null) publisher.close();
    }
}
