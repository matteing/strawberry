# Strawberry for Paper

Built for Paper 1.21.11 and Java 21. From the repository root, run `mise install` and `mise run paper:build`. Install the JAR from `integrations/minecraft/paper/build/libs/` into the server’s `plugins/` directory.

1. Start Paper once to generate the defaults. The plugin disables itself until configured.
2. In Strawberry, sign in as a superuser and open **Minecraft → Create server**. Copy the configuration shown once into `plugins/Strawberry/config.yml`. Restrict access to this file to the server operator.
3. Use the externally reachable HTTPS Strawberry endpoint. Restart Paper, then open the server detail in the backoffice. A live server with zero players is a valid reading.
4. Issue a reader key on that server’s detail screen for each consuming device. To replace a writer, rotate it, update the plugin configuration, and restart Paper. Rotation preserves the server UUID.

The plugin reports every 20 ticks by default (range 20–1200). It sends occupancy, capacity, the one-minute TPS average capped at 20, and time of day in the primary world. It keeps one pending report during network delays. Strawberry marks the last receipt stale after three expected intervals. One Strawberry node owns the live cache. Restarting that node returns servers to waiting until their next report.

## Reading state

Send the reader key as an Authorization bearer to `GET /v1/minecraft/servers/{id}/state`. To stream, use the existing authenticated device socket at `/socket` and join `minecraft:server:{id}`. The join reply contains the current envelope. Subsequent events are `snapshot` and `stale`. Each envelope has status, revision, received_at and snapshot. A fresh connection establishes a new revision baseline.

The plugin authenticates with its writer key and posts to `/v1/minecraft/servers/{id}/reports` with a generation, sequence, and snapshot. Paper persists its generation in the plugin data folder and advances it on restart. Preserve that folder when moving the publisher. Within a generation each sample has a new sequence. Strawberry stores the highest accepted pair in PostgreSQL. Duplicate and older reports return 204 without refreshing the state or emitting a socket event. The legacy state PUT is accepted during rollout and ignored once this server has sent an ordered report. Successful writes return 204. See the root OpenAPI spec and the shared snapshot fixture under `integrations/minecraft/fixtures/`.

## Discovering servers

In the backoffice, open **API keys → Create a key** and choose **Minecraft · Server directory**. Set the player-facing hostname or IP (and optional port) on each Minecraft server’s detail screen. Clear the field to remove its join address.

```sh
curl -fsS -H "Authorization: Bearer $DIRECTORY_KEY" \
  https://jam.matteing.com/v1/minecraft/servers
```

The response contains a `servers` array ordered by name. Each entry includes the UUID, name, join address, plain-text MOTD, status, and online and maximum player counts. Waiting servers have null snapshot fields. Stale servers retain the last report. Plugin 1.1.0 supplies the MOTD. Older publishers continue to work with a null MOTD. The directory key can list the owner’s servers. Use a server-specific reader key for detailed state and channel subscriptions.
