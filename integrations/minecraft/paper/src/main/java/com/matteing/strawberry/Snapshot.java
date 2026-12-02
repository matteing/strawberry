package com.matteing.strawberry;

import com.google.gson.Gson;
import com.google.gson.annotations.SerializedName;

record Snapshot(int version, int online, int capacity, double tps,
                @SerializedName("world_time") long worldTime,
                @SerializedName("interval_ticks") int intervalTicks, String motd) {
    private static final Gson JSON = new Gson();

    String json() {
        return JSON.toJson(this);
    }
}
