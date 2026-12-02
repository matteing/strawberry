import { useState, type ReactNode } from "react";
import useSWR, { useSWRConfig } from "swr";
import { z } from "zod";
import { ActionRow, Button, Field, Select, Sheet, Stack } from "@strawberry/ui";
import { readJson, write } from "../api";

type Options = { preview: boolean; close: () => void };
const places = z.object({
  places: z.array(
    z.object({
      role: z.string(),
      street_address: z.string().nullable(),
      latitude: z.number(),
      longitude: z.number(),
    }),
  ),
  grants: z.array(
    z.object({ commute: z.string(), label: z.string(), id: z.string(), key: z.string() }),
  ),
});
const servers = z.object({
  servers: z.array(
    z.object({
      id: z.string(),
      name: z.string(),
      join_address: z.string().nullable(),
      readers: z.array(z.object({ id: z.string(), label: z.string() })),
    }),
  ),
});
const phrases = z.object({
  phrases: z.array(
    z.object({ id: z.string(), text: z.string(), retired_at: z.string().nullable() }),
  ),
});
const csrfSchema = z.object({ csrf: z.string() });
const secretSchema = z.object({ secret: z.string() });
const lifetime = [
  { label: "30 days", value: "30" },
  { label: "90 days", value: "90" },
  { label: "Never", value: "never" },
];

function useEditor(preview: boolean, app: string) {
  const { mutate } = useSWRConfig();
  const [busy, setBusy] = useState(false),
    [message, say] = useState(""),
    [secret, reveal] = useState("");

  async function submit(path: string, method: "POST" | "PUT" | "DELETE", body?: object) {
    if (preview) {
      say("Switch Data to Connected Strawberry to save changes.");

      return;
    }

    setBusy(true);
    say("");

    try {
      const { csrf } = csrfSchema.parse(await readJson("/session"));
      const response = await write(path, method, csrf, body);

      if (response.status !== 204) {
        reveal(secretSchema.parse(await response.json()).secret);
      }

      await Promise.all([
        mutate("/" + app + "/settings"),
        mutate("/monitor/" + app),
        mutate("/mailbox/phrases"),
      ]);
      say("Saved.");
    } catch {
      say("Could not save. Check the values and your session, then try again.");
    } finally {
      setBusy(false);
    }
  }

  return { submit, busy, message, secret };
}

function EditorSheet({
  title,
  close,
  editor,
  children,
}: {
  title: string;
  close: () => void;
  editor: ReturnType<typeof useEditor>;
  children: ReactNode;
}) {
  const [copied, setCopied] = useState("");

  return (
    <Sheet title={title} onCancel={editor.busy ? undefined : close}>
      <Stack>
        {editor.secret ? (
          <>
            <p>Copy this now. Strawberry shows the key once.</p>
            <pre>{editor.secret}</pre>
            <Button
              onClick={() =>
                void navigator.clipboard.writeText(editor.secret).then(
                  () => setCopied("Copied."),
                  () => setCopied("Select and copy the key manually."),
                )
              }
            >
              Copy
            </Button>
            {copied && <p role="status">{copied}</p>}
          </>
        ) : (
          children
        )}
        {editor.message && <p role="status">{editor.message}</p>}
        <ActionRow>
          <Button disabled={editor.busy} onClick={close}>
            Done
          </Button>
        </ActionRow>
      </Stack>
    </Sheet>
  );
}

export function MuniSettings({ preview, close }: Options) {
  const editor = useEditor(preview, "muni");
  const feed = useSWR(preview ? null : "/muni/settings", async (p: string) =>
    places.parse(await readJson(p)),
  );
  const [role, setRole] = useState("home");
  const place = feed.data?.places.find((p) => p.role === role);

  return (
    <EditorSheet title="Commute settings" editor={editor} close={close}>
      {feed.error ? (
        <p role="alert">Could not load locations.</p>
      ) : (
        <>
          <Select
            label="Location"
            options={[
              { value: "home", label: "Home" },
              { value: "work", label: "Work" },
            ]}
            value={role}
            onChange={setRole}
          />
          {(preview || feed.data) && (
            <Location
              key={role + JSON.stringify(place)}
              role={role}
              place={place}
              editor={editor}
            />
          )}
          {feed.data?.grants.map((g) => (
            <div key={g.id + g.key}>
              <p>
                {g.commute} · {g.label}
              </p>
              <Button
                disabled={editor.busy}
                onClick={() =>
                  void editor.submit("/muni/grants/" + g.id + "/" + g.key, "DELETE")
                }
              >
                Remove access
              </Button>
            </div>
          ))}
        </>
      )}
    </EditorSheet>
  );
}

function Location({
  role,
  place,
  editor,
}: {
  role: string;
  place?: z.infer<typeof places>["places"][number];
  editor: ReturnType<typeof useEditor>;
}) {
  const [mode, setMode] = useState(place && !place.street_address ? "pin" : "address"),
    [address, setAddress] = useState(place?.street_address ?? "");
  const [lat, setLat] = useState(String(place?.latitude ?? "")),
    [lng, setLng] = useState(String(place?.longitude ?? ""));
  const [confirm, ask] = useState(false);
  const path = "/muni/locations/" + role;

  return (
    <Stack spacing="controls">
      <Select
        label="Locate by"
        value={mode}
        onChange={setMode}
        options={[
          { value: "address", label: "Street address" },
          { value: "pin", label: "Coordinates" },
        ]}
      />
      {mode === "address" ? (
        <>
          <Field label="Street address" value={address} onChange={setAddress} />
          <p>Saving looks up this address with the U.S. Census Geocoder.</p>
        </>
      ) : (
        <>
          <Field label="Latitude" value={lat} onChange={setLat} />
          <Field label="Longitude" value={lng} onChange={setLng} />
        </>
      )}
      <ActionRow>
        {place && (
          <Button
            disabled={editor.busy}
            onClick={() => (confirm ? void editor.submit(path, "DELETE") : ask(true))}
          >
            {confirm ? "Confirm removal" : "Remove location…"}
          </Button>
        )}
        <Button
          kind="default"
          disabled={editor.busy}
          onClick={() =>
            void editor.submit(
              path,
              "PUT",
              mode === "pin"
                ? { mode, latitude: lat, longitude: lng }
                : { street_address: address },
            )
          }
        >
          Save location
        </Button>
      </ActionRow>
    </Stack>
  );
}

export function MinecraftSettings({
  preview,
  close,
  initial,
}: { initial: string } & Options) {
  const editor = useEditor(preview, "minecraft");
  const feed = useSWR(preview ? null : "/minecraft/settings", async (p: string) =>
    servers.parse(await readJson(p)),
  );
  const list = preview
    ? [{ id: "orchard", name: "Orchard", join_address: "", readers: [] }]
    : (feed.data?.servers ?? []);
  const [chosen, choose] = useState(initial);
  const current = list.find((s) => s.id === chosen) ?? list[0];

  return (
    <EditorSheet title="Server settings" editor={editor} close={close}>
      {feed.error ? (
        <p role="alert">Could not load servers.</p>
      ) : (
        (preview || feed.data) && (
          <>
            {current && (
              <Select
                label="Server"
                value={current.id}
                onChange={choose}
                options={list.map((s) => ({ value: s.id, label: s.name }))}
              />
            )}
            <ServerForm key={current?.id ?? "new"} server={current} editor={editor} />
          </>
        )
      )}
    </EditorSheet>
  );
}

function ServerForm({
  server,
  editor,
}: {
  server?: z.infer<typeof servers>["servers"][number];
  editor: ReturnType<typeof useEditor>;
}) {
  const [action, setAction] = useState(server ? "address" : "new"),
    [addr, setAddr] = useState(server?.join_address ?? ""),
    [label, setLabel] = useState(""),
    [ttl, setTtl] = useState("90");
  const options = [{ value: "new", label: "Register server" }];

  if (server) {
    options.unshift(
      { value: "address", label: "Join address" },
      { value: "reader", label: "Reader access" },
      { value: "rotate", label: "Rotate writer key" },
    );
  }

  const path = "/minecraft/servers" + (server ? "/" + server.id : "");

  return (
    <Stack spacing="controls">
      <Select label="Setting" options={options} value={action} onChange={setAction} />
      {action === "address" ? (
        <Field label="Join address" value={addr} onChange={setAddr} />
      ) : (
        <>
          {action !== "rotate" && (
            <Field
              label={action === "new" ? "Server name" : "Reader label"}
              value={label}
              onChange={setLabel}
            />
          )}
          {action === "rotate" && (
            <p>
              Rotating revokes the current writer key. Update the Paper plugin with the
              new configuration.
            </p>
          )}
          <Select label="Key expires" value={ttl} options={lifetime} onChange={setTtl} />
        </>
      )}
      <ActionRow>
        <Button
          kind="default"
          disabled={editor.busy}
          onClick={() =>
            void editor.submit(action === "new" ? "/minecraft/servers" : path, "POST", {
              name: label,
              action,
              label,
              lifetime: ttl,
              join_address: addr,
            })
          }
        >
          {{
            new: "Register server",
            address: "Save address",
            reader: "Issue reader key",
            rotate: "Rotate writer key",
          }[action] ?? "Save"}
        </Button>
      </ActionRow>
      {action === "reader" &&
        server?.readers.map((k) => (
          <div key={k.id}>
            <p>{k.label}</p>
            <Button
              disabled={editor.busy}
              onClick={() =>
                void editor.submit(path, "POST", { action: "revoke", key: k.id })
              }
            >
              Revoke reader
            </Button>
          </div>
        ))}
    </Stack>
  );
}

export function PhraseSettings({ close }: { close: () => void }) {
  const editor = useEditor(false, "mailbox");
  const feed = useSWR("/mailbox/phrases", async (p: string) =>
    phrases.parse(await readJson(p)),
  );
  const [id, choose] = useState(""),
    [value, edit] = useState("");
  const rows = feed.data?.phrases.filter((p) => !p.retired_at) ?? [];
  const path = "/mailbox/phrases" + (id ? "/" + id : "");

  return (
    <EditorSheet title="Mailbox phrases" editor={editor} close={close}>
      <Select
        label="Phrase"
        value={id}
        options={[
          { value: "", label: "New phrase" },
          ...rows.map((p) => ({ value: p.id, label: p.text })),
        ]}
        onChange={(v) => {
          choose(v);
          edit(rows.find((p) => p.id === v)?.text ?? "");
        }}
      />
      <Field label="Text" value={value} onChange={edit} />
      <ActionRow>
        {id && (
          <Button
            disabled={editor.busy}
            onClick={() => void editor.submit(path, "DELETE")}
          >
            Retire phrase
          </Button>
        )}
        <Button
          disabled={editor.busy || !value.trim()}
          onClick={() => void editor.submit(path, id ? "PUT" : "POST", { text: value })}
        >
          Save phrase
        </Button>
      </ActionRow>
    </EditorSheet>
  );
}
