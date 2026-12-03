import { useEffect, useState } from "react";
import { Socket } from "phoenix";
import useSWR from "swr";
import { z } from "zod";
import {
  ActionRow,
  Button,
  EmptyState,
  Field,
  ListDetail,
  Pane,
  Sheet,
  Stack,
  Table,
  Tabs,
  Instrument,
  Properties,
  StripChart,
  WindowFrame,
} from "@strawberry/ui";
import { apiBase, readJson, write } from "../api";
import { navigate } from "../route";

const machine = z.object({ id: z.string(), name: z.string(), namespace: z.string() });
const directory = z.object({ hosts: z.array(machine) });
const packet = z.object({
  readings: z.array(
    z.object({ id: z.number(), name: z.string(), at: z.string(), value: z.number() }),
  ),
});
type Reading = z.infer<typeof packet>["readings"][number];

function LiveReadings({ id, csrf, name }: { id: string; csrf: string; name: string }) {
  const [state, setState] = useState("Connecting…");
  const [rows, setRows] = useState<Reading[]>([]);
  const [traffic, setTraffic] = useState<Reading[]>([]);
  const [now, setNow] = useState(Date.now);

  useEffect(() => {
    let active = true;
    const address = new URL("/metrics-socket", new URL(apiBase, window.location.origin));
    const socket = new Socket(address.toString().replace(/^http/, "ws"), {
      params: { _csrf_token: csrf },
    });
    const channel = socket.channel("metrics:" + id);

    function apply(raw: unknown, replace: boolean) {
      const parsed = packet.safeParse(raw);

      if (!active || !parsed.success) {
        return;
      }

      setRows((previous) => {
        const latest = new Map((replace ? [] : previous).map((r) => [r.name, r]));
        for (const r of parsed.data.readings) {
          if ((latest.get(r.name)?.id ?? 0) < r.id) {
            latest.set(r.name, r);
          }
        }

        return Array.from(latest.values()).sort((a, b) => a.name.localeCompare(b.name));
      });
      const downloads = parsed.data.readings.filter(
        (r) => r.name === "network.receive_bps",
      );
      setTraffic((previous) =>
        [...(replace ? [] : previous), ...downloads]
          .filter((r) => Date.now() - Date.parse(r.at) < 60_000)
          .slice(-120),
      );
      setState("Connected");
    }

    function disconnected() {
      if (active) {
        setRows([]);
        setTraffic([]);
        setState("Disconnected · reconnecting");
      }
    }

    socket.onClose(disconnected);
    channel.onError(disconnected);
    channel.on("readings", (raw: unknown) => apply(raw, false));
    socket.connect();
    channel
      .join()
      .receive("ok", (raw: unknown) => apply(raw, true))
      .receive("error", disconnected)
      .receive("timeout", disconnected);
    const tick = window.setInterval(() => setNow(Date.now()), 1000);

    return () => {
      active = false;
      clearInterval(tick);
      channel.leave();
      socket.disconnect();
    };
  }, [id, csrf]);

  const fresh = rows.filter((r) => now - Date.parse(r.at) < 900000);

  const download = fresh.find((r) => r.name === "network.receive_bps");
  const upload = fresh.find((r) => r.name === "network.transmit_bps");
  const other = fresh.filter((r) => r !== download && r !== upload);
  const bins: (number | null)[] = Array.from({ length: 12 }, () => null);
  for (const r of traffic) {
    const bucket = 11 - Math.floor(Math.max(0, now - Date.parse(r.at)) / 5000);

    if (bucket >= 0) {
      bins[bucket] = Math.max(bins[bucket] ?? 0, r.value / 1e6);
    }
  }

  function rate(r: Reading | undefined) {
    if (!r || now - Date.parse(r.at) > 5000) {
      return "Awaiting report";
    }

    return (
      (r.value / 1e6).toLocaleString(undefined, { maximumFractionDigits: 3 }) + " Mbit/s"
    );
  }

  return (
    <Stack>
      <Instrument title={name} icon="scope">
        <p role="status">{state}</p>
        {(download || upload) && (
          <>
            <Properties
              items={[
                { label: "Download", value: rate(download) },
                { label: "Upload", value: rate(upload) },
              ]}
            />
            {bins.some((v) => v !== null) && (
              <StripChart
                label="Download peaks in five-second intervals"
                startLabel="Download · last minute"
                unit=" Mbit/s"
                values={bins}
              />
            )}
          </>
        )}
        {fresh.length === 0 && <EmptyState>No recent readings.</EmptyState>}
      </Instrument>
      {other.length > 0 && (
        <Table
          caption="Reported gauges"
          columns={["Metric", "Value", "Received"]}
          rows={other.map((r) => ({
            id: r.name,
            cells: [
              r.name,
              r.value.toLocaleString(),
              new Date(r.at).toLocaleTimeString(),
            ],
          }))}
        />
      )}
      <div>
        <Button onClick={() => navigate("/keys")}>Open Keychain</Button>
      </div>
    </Stack>
  );
}

export default function Metrics({ csrf }: { csrf: string }) {
  const { data, error, mutate } = useSWR<z.infer<typeof directory>, Error>(
    "/metrics/hosts",
    async (path: string) => directory.parse(await readJson(path)),
  );
  const [selected, setSelected] = useState("");
  const [adding, setAdding] = useState(false);
  const [name, setName] = useState("");
  const [project, setProject] = useState("home");
  const [pending, setPending] = useState(false);
  const [failure, setFailure] = useState("");
  const current = data?.hosts.find((h) => h.id === selected) ?? data?.hosts[0];

  async function create() {
    setPending(true);
    setFailure("");

    try {
      const response = await write("/metrics/hosts", "POST", csrf, {
        name,
        namespace: project,
      });
      const h = machine.parse(await response.json());
      await mutate();
      setSelected(h.id);
      setAdding(false);
      setName("");
    } catch {
      setFailure(
        "Could not add this machine. Use a unique lowercase name and project, then try again.",
      );
    } finally {
      setPending(false);
    }
  }

  function content() {
    if (error) {
      return (
        <Pane>
          <p role="alert">Could not load machines.</p>
          <Button onClick={() => void mutate()}>Retry</Button>
        </Pane>
      );
    }

    if (current && data) {
      return (
        <ListDetail
          label="Machines"
          items={data.hosts.map((h) => ({
            id: h.id,
            title: h.name,
            preview: h.namespace,
          }))}
          selected={current.id}
          onSelect={setSelected}
        >
          <LiveReadings
            key={current.id}
            id={current.id}
            name={current.name}
            csrf={csrf}
          />
        </ListDetail>
      );
    }

    return (
      <Pane>
        <EmptyState>
          {data
            ? "Add a machine, then create its reporter key in Keychain."
            : "Loading machines…"}
        </EmptyState>
      </Pane>
    );
  }

  return (
    <WindowFrame
      title="Metrics"
      size="wide"
      sheet={
        adding ? (
          <Sheet
            title="Add machine"
            onCancel={pending ? undefined : () => setAdding(false)}
          >
            <form
              onSubmit={(e) => {
                e.preventDefault();
                void create();
              }}
            >
              <Stack>
                <Field label="Project" value={project} onChange={setProject} required />
                <Field label="Machine name" value={name} onChange={setName} required />
                {failure && <p role="alert">{failure}</p>}
                <ActionRow>
                  <Button onClick={() => setAdding(false)} disabled={pending}>
                    Cancel
                  </Button>
                  <Button
                    type="submit"
                    kind="default"
                    pending={pending}
                    disabled={!name || !project}
                  >
                    Add machine
                  </Button>
                </ActionRow>
              </Stack>
            </form>
          </Sheet>
        ) : null
      }
    >
      <Tabs
        value="machines"
        label="Metrics views"
        options={[{ value: "machines", label: "Machines" }]}
        onChange={() => {}}
        command={{
          label: "Add machine…",
          run: () => {
            setFailure("");
            setAdding(true);
          },
        }}
      >
        {content()}
      </Tabs>
    </WindowFrame>
  );
}
