import { useState, type ReactNode } from "react";
import { MinecraftSettings, MuniSettings } from "./Settings";
import { ConnectionSheet } from "../music/ConnectionSheet";
import useSWR from "swr";
import { z, type ZodType } from "zod";
import {
  Button,
  CoverImage,
  PreviewCard,
  Checkbox,
  Instrument,
  ItemList,
  ListDetail,
  Pane,
  Properties,
  Select,
  SplitView,
  Stack,
  StripChart,
  Table,
  Tabs,
  WindowFrame,
  useWindowActive,
} from "@strawberry/ui";
import { readJson, RequestError } from "../api";
import { music, muni, minecraft, tasks, samples, sampleTime } from "./monitor-data";

export type Source = "sample" | "server";
const origin: unknown = import.meta.env.VITE_BACKOFFICE_ORIGIN;
const legacy =
  (typeof origin === "string" ? origin : "https://jam.matteing.com") + "/admin";

function Feed<T>({
  source,
  id,
  schema,
  sample,
  children,
}: {
  source: Source;
  id: string;
  schema: ZodType<T>;
  sample: T;
  children: (v: T) => ReactNode;
}) {
  const active = useWindowActive();
  const { data, error } = useSWR<T, Error>(
    source === "server" ? "/monitor/" + id : null,
    async (path: string) => schema.parse(await readJson(path)),
    { refreshInterval: active ? 5000 : 0, shouldRetryOnError: false },
  );

  if (source === "sample") {
    return children(sample);
  }

  if (error) {
    let message = "The feed could not be refreshed.";

    if (error instanceof RequestError && error.status === 401) {
      message = "Sign in to JamOS to view this feed.";
    }

    if (error instanceof RequestError && error.status === 403) {
      message = "This feed requires a Strawberry administrator.";
    }

    return (
      <Pane>
        <p>{message}</p>
      </Pane>
    );
  }

  return data ? (
    children(data)
  ) : (
    <Pane>
      <p>Reading Strawberry…</p>
    </Pane>
  );
}

const archive = z.object({
  data: z.array(
    z.object({
      id: z.number().or(z.string()),
      observed_at: z.string(),
      track: z.object({ name: z.string(), artist: z.string().nullish() }),
    }),
  ),
  next_cursor: z.string().nullable(),
});

function History() {
  const [cursor, change] = useState("");
  const result = useSWR(
    "/music/history" + (cursor ? "?cursor=" + encodeURIComponent(cursor) : ""),
    async (path: string) => archive.parse(await readJson(path)),
  );
  const next = result.data?.next_cursor;

  return (
    <Pane>
      <Stack>
        {result.data ? (
          <Table
            label="Listening history"
            columns={["Track", "Artist", "Played"]}
            rows={result.data.data.map((t) => ({
              id: String(t.id),
              cells: [
                t.track.name,
                t.track.artist,
                new Date(t.observed_at).toLocaleString(),
              ],
            }))}
          />
        ) : (
          <p>{result.error ? "Could not open history." : "Reading history…"}</p>
        )}
        {cursor && <Button onClick={() => change("")}>Newest</Button>}
        {next && <Button onClick={() => change(next)}>Older listens</Button>}
      </Stack>
    </Pane>
  );
}

function MusicView({ source }: { source: Source }) {
  const [sourceView, select] = useState("now");
  const [selected, pick] = useState("");
  const [settings, openSettings] = useState(false);

  return (
    <WindowFrame
      title="Music"
      size="wide"
      sheet={
        settings ? (
          <ConnectionSheet
            key={source}
            preview={source === "sample"}
            close={() => openSettings(false)}
          />
        ) : null
      }
    >
      <Feed source={source} id="music" schema={music} sample={samples.music}>
        {(data) => {
          const recent = sourceView === "recent";
          const emptyMusic = recent ? "No recent tracks." : "No current track.";
          const tracks = data.recent.map((t) => ({
            id: JSON.stringify([t.name, t.artist, t.album]),
            title: t.name,
            preview: t.artist ?? "Unknown artist",
            track: t,
          }));
          const items = Array.from(new Map(tracks.map((t) => [t.id, t])).values());
          const entry = items.find((t) => t.id === selected) ?? items[0];
          const song = recent ? entry?.track : data.current;
          const art = song?.artwork_url?.replace("{w}", "480").replace("{h}", "480");

          return (
            <Tabs
              label="Music library"
              command={{ label: "Connection…", run: () => openSettings(true) }}
              value={sourceView}
              onChange={select}
              options={[
                { value: "now", label: "Now playing" },
                { value: "recent", label: "Recently played" },
                ...(source === "server" ? [{ value: "history", label: "History" }] : []),
              ]}
            >
              {sourceView === "history" ? (
                <History />
              ) : (
                <SplitView
                  sidebar={
                    recent && entry ? (
                      <ItemList
                        label="Recent tracks"
                        items={items}
                        selected={entry.id}
                        onSelect={pick}
                      />
                    ) : (
                      <Pane>
                        <Stack>
                          {song ? (
                            <>
                              <h2>{song.name}</h2>
                              <Properties
                                items={[
                                  { label: "Artist", value: song.artist ?? "Unknown" },
                                  { label: "Album", value: song.album ?? "Unknown" },
                                ]}
                              />
                            </>
                          ) : (
                            <p>{emptyMusic}</p>
                          )}
                        </Stack>
                      </Pane>
                    )
                  }
                >
                  {art ? (
                    <CoverImage
                      pixelated
                      src={art}
                      alt={(song?.album ?? "Album") + " artwork"}
                    />
                  ) : (
                    <Pane>
                      <p>{song?.album ?? (song ? "No artwork available." : "")}</p>
                    </Pane>
                  )}
                </SplitView>
              )}
            </Tabs>
          );
        }}
      </Feed>
    </WindowFrame>
  );
}

function arrivalText(
  leg: { status: string; arrivals: { predicted_at: string }[] },
  following: boolean,
  format: string,
  now: number,
) {
  if (leg.status === "waiting") {
    return "Waiting for first update";
  }

  if (leg.status === "stale") {
    return "Feed delayed";
  }

  if (!leg.arrivals.length) {
    return "No upcoming arrivals";
  }

  return leg.arrivals
    .slice(0, following ? 2 : 1)
    .map((a) => {
      const date = new Date(a.predicted_at);

      if (format === "clock") {
        return date.toLocaleTimeString([], {
          hour: "numeric",
          minute: "2-digit",
          timeZone: "America/Los_Angeles",
        });
      }

      const minutes = Math.ceil((date.getTime() - now) / 60000);

      return minutes <= 0 ? "Due" : minutes + " min";
    })
    .join(" · ");
}

function MuniView({ source }: { source: Source }) {
  const [following, setFollowing] = useState(true);
  const [format, setFormat] = useState("minutes");

  const [settings, setSettings] = useState(false);

  return (
    <WindowFrame
      size="wide"
      title="Muni"
      sheet={
        settings ? (
          <MuniSettings
            key={source}
            preview={source === "sample"}
            close={() => setSettings(false)}
          />
        ) : null
      }
    >
      <Tabs
        value="arrivals"
        label="Muni"
        options={[{ value: "arrivals", label: "Arrivals" }]}
        onChange={() => {}}
        command={{ label: "Locations…", run: () => setSettings(true) }}
      >
        <Feed source={source} id="muni" schema={muni} sample={samples.muni}>
          {(data) => (
            <SplitView
              sidebar={
                <Pane>
                  <Stack>
                    <Select
                      label="Arrivals"
                      value={format}
                      onChange={setFormat}
                      options={[
                        { value: "minutes", label: "Minutes away" },
                        { value: "clock", label: "Clock time" },
                      ]}
                    />
                    <Checkbox
                      label="Following arrival"
                      checked={following}
                      onChange={setFollowing}
                    />
                  </Stack>
                </Pane>
              }
            >
              <Pane>
                <Stack>
                  {data.boards.length === 0 && <p>No commutes configured.</p>}
                  {data.boards.map((b) => (
                    <PreviewCard key={b.label} title={b.label}>
                      {b.legs.length === 0 && <p>No route within walking range.</p>}
                      {b.legs.map((l, i) => (
                        <div key={i}>
                          <strong>
                            {l.route} → {l.direction}
                          </strong>
                          <p>{l.stop}</p>
                          <p>
                            {arrivalText(
                              l,
                              following,
                              format,
                              source === "sample" ? sampleTime : Date.now(),
                            )}
                          </p>
                        </div>
                      ))}
                    </PreviewCard>
                  ))}
                </Stack>
              </Pane>
            </SplitView>
          )}
        </Feed>
      </Tabs>
    </WindowFrame>
  );
}

function MinecraftView({ source }: { source: Source }) {
  const [selected, choose] = useState("");

  const [settings, setSettings] = useState(false);

  return (
    <WindowFrame
      size="wide"
      title="Minecraft"
      sheet={
        settings ? (
          <MinecraftSettings
            key={source}
            initial={selected}
            preview={source === "sample"}
            close={() => setSettings(false)}
          />
        ) : null
      }
    >
      <Tabs
        value="servers"
        label="Minecraft"
        options={[{ value: "servers", label: "Servers" }]}
        onChange={() => {}}
        command={{ label: "Settings…", run: () => setSettings(true) }}
      >
        <Feed
          source={source}
          id="minecraft"
          schema={minecraft}
          sample={samples.minecraft}
        >
          {(data) => {
            const server = data.servers.find((s) => s.id === selected) ?? data.servers[0];

            if (!server) {
              return (
                <Pane>
                  <p>No servers registered.</p>
                </Pane>
              );
            }

            const stats = server.stats;

            return (
              <ListDetail
                label="Servers"
                items={data.servers.map((s) => ({
                  id: s.id,
                  title: s.name,
                  preview: s.status,
                }))}
                selected={server.id}
                onSelect={choose}
              >
                <Stack>
                  <Instrument title={server.name} icon="block" scene="world">
                    <p>
                      {new Map([
                        ["waiting", "Waiting for the first server report."],
                        ["stale", "Last known report"],
                      ]).get(server.status) ?? "Server report"}
                    </p>
                    {stats && (
                      <Properties
                        items={[
                          {
                            label: "Players",
                            value: stats.online + " / " + stats.capacity,
                          },
                          { label: "Tick rate", value: stats.tps + " TPS" },
                          { label: "World time", value: stats.world_time + " ticks" },
                          {
                            label: "Received",
                            value: server.received_at
                              ? new Date(server.received_at).toLocaleTimeString()
                              : "—",
                          },
                        ]}
                      />
                    )}
                  </Instrument>
                </Stack>
              </ListDetail>
            );
          }}
        </Feed>
      </Tabs>
    </WindowFrame>
  );
}

function TasksView({ source }: { source: Source }) {
  const [view, setView] = useState("activity");
  const [selected, choose] = useState("");

  return (
    <Feed source={source} id="tasks" schema={tasks} sample={samples.tasks}>
      {(data) => {
        const job = data.jobs.find((j) => j.id === selected) ?? data.jobs[0];
        const chart = (
          <Instrument icon="scope" title="Completed jobs per minute">
            <StripChart values={data.minutes} />
          </Instrument>
        );
        const escape = <a href={legacy + "/tasks"}>Open Oban Web ↗</a>;

        return (
          <Tabs
            label="Tasks views"
            options={[
              { value: "activity", label: "Activity" },
              { value: "queues", label: "Queues" },
            ]}
            value={view}
            onChange={setView}
          >
            {view === "activity" ? (
              <ListDetail
                label="Recent job changes"
                items={data.jobs.map((j) => ({
                  id: j.id,
                  title: j.worker.split(".").pop() ?? j.worker,
                  preview: j.queue + " · " + j.state,
                }))}
                selected={job?.id ?? null}
                onSelect={choose}
              >
                <Stack>
                  {chart}
                  {job ? (
                    <>
                      <h3>Job #{job.id}</h3>
                      <Properties
                        items={[
                          { label: "Worker", value: job.worker },
                          { label: "Queue", value: job.queue },
                          { label: "State", value: job.state },
                          { label: "Attempt", value: job.attempt },
                          {
                            label: "Updated",
                            value: new Date(job.at).toLocaleTimeString(),
                          },
                        ]}
                      />
                    </>
                  ) : (
                    <p>No recent jobs.</p>
                  )}
                  {escape}
                </Stack>
              </ListDetail>
            ) : (
              <Pane>
                <Stack>
                  {chart}
                  <Table
                    label="Queue totals"
                    columns={["Queue", "State", "Jobs"]}
                    rows={data.queues.map((q) => ({
                      id: q.queue + ":" + q.state,
                      cells: [q.queue, q.state, q.count],
                    }))}
                  />
                  {escape}
                </Stack>
              </Pane>
            )}
          </Tabs>
        );
      }}
    </Feed>
  );
}

export const monitorApps = [
  { id: "music", label: "Music", icon: "record", View: MusicView },
  { id: "muni", label: "Muni", icon: "tram", View: MuniView },
  { id: "minecraft", label: "Minecraft", icon: "block", View: MinecraftView },
  { id: "tasks", label: "Tasks", icon: "scope", View: TasksView },
] as const;
export type App = (typeof monitorApps)[number]["id"];

export function MonitorWindow({ id, source = "server" }: { id: App; source?: Source }) {
  switch (id) {
    case "music":
      return <MusicView source={source} />;
    case "muni":
      return <MuniView source={source} />;
    case "minecraft":
      return <MinecraftView source={source} />;
    case "tasks":
      return (
        <WindowFrame title="Tasks" size="wide">
          <TasksView source={source} />
        </WindowFrame>
      );
  }
}
