import { useEffect, useState } from "react";
import useSWR from "swr";
import {
  ActionRow,
  Button,
  Dialog,
  EmptyState,
  Pane,
  Stack,
  Sheet,
  ListDetail,
  Tabs,
  Properties,
  WindowFrame,
} from "@strawberry/ui";
import { RequestError } from "../api";
import { loadKeys, revoke, type Catalogue, type DeviceKey } from "./data";
import { NewKey } from "./NewKey";

function status(key: DeviceKey) {
  if (key.revoked_at) {
    return "Revoked";
  }

  if (!key.expires_at) {
    return "No expiry";
  }

  const date = new Date(key.expires_at);

  return date.getTime() <= Date.now()
    ? "Expired"
    : "Expires " + date.toLocaleDateString();
}

type Filter = "Active" | "Revoked" | "Expired";

function group(key: DeviceKey): Filter {
  if (key.revoked_at) {
    return "Revoked";
  }

  return status(key) === "Expired" ? "Expired" : "Active";
}

function IssuedKey({ secret, onDone }: { secret: string; onDone: () => void }) {
  const [notice, setNotice] = useState("");

  async function copy() {
    try {
      await navigator.clipboard.writeText(secret);
      setNotice("Copied.");
    } catch {
      setNotice("Select the key and copy it manually.");
    }
  }

  return (
    <Stack>
      <p>Copy this key now. It is shown once.</p>
      <code>{secret}</code>
      {notice && <p role="status">{notice}</p>}
      <ActionRow>
        <Button onClick={() => void copy()}>Copy key</Button>
        <Button kind="default" onClick={onDone}>
          Done
        </Button>
      </ActionRow>
    </Stack>
  );
}

export function ApiKeys({
  csrf,
  refreshSession,
}: {
  csrf: string;
  refreshSession: (invalidate?: boolean) => Promise<void>;
}) {
  const { data, error, mutate } = useSWR<Catalogue, Error>("/keys", loadKeys);
  const [creating, setCreating] = useState(false);
  const [secret, setSecret] = useState("");
  const [selected, setSelected] = useState<DeviceKey | null>(null);
  const [filter, setFilter] = useState<Filter>("Active");
  const [deviceId, setDeviceId] = useState<string | null>(null);
  const [revoking, setRevoking] = useState(false);
  const [notice, setNotice] = useState("");

  useEffect(() => {
    if (error instanceof RequestError && error.status === 401) {
      void refreshSession(true);
    }
  }, [error, refreshSession]);

  async function confirmRevoke() {
    if (!selected || revoking) {
      return;
    }

    setRevoking(true);
    setSelected(null);
    setNotice("");

    try {
      await revoke(csrf, selected.id);
      await mutate();
      setFilter("Revoked");
      setDeviceId(selected.id);
    } catch (err) {
      if (err instanceof RequestError && err.status === 401) {
        void refreshSession(true);
      } else {
        setNotice("Could not confirm revocation. Refresh the list to check this key.");
      }
    } finally {
      setRevoking(false);
    }
  }

  function keySheet() {
    if (secret) {
      return (
        <Sheet title="Your new key">
          <IssuedKey secret={secret} onDone={() => setSecret("")} />
        </Sheet>
      );
    }

    if (creating && data) {
      return (
        <NewKey
          catalogue={data}
          csrf={csrf}
          onExpired={() => void refreshSession(true)}
          onCancel={() => {
            setCreating(false);
            void mutate();
          }}
          onIssued={(value) => {
            setSecret(value);
            setCreating(false);
            void mutate();
          }}
        />
      );
    }

    return null;
  }

  function contents() {
    if (error) {
      return (
        <Stack>
          <p role="alert">Could not load device keys.</p>
          <Button onClick={() => void mutate()}>Retry</Button>
        </Stack>
      );
    }

    if (!data) {
      return <p>Opening device keys…</p>;
    }

    const devices = data.keys.filter((key) => group(key) === filter);
    const device = devices.find((key) => key.id === deviceId) ?? devices[0];
    const groups: Filter[] = ["Active", "Revoked"];

    if (data.keys.some((key) => group(key) === "Expired") || filter === "Expired") {
      groups.push("Expired");
    }

    const apps = device
      ? data.apps.filter((app) =>
          app.scopes.some((scope) => device.scopes.includes(scope)),
        )
      : [];
    const other =
      device?.scopes.filter((scope) => !apps.some((app) => app.scopes.includes(scope))) ??
      [];

    return (
      <>
        <Tabs
          command={{
            label: "New key…",
            run: () => {
              setNotice("");
              setCreating(true);
            },
          }}
          label="Key status"
          options={groups.map((value) => ({ value, label: value }))}
          value={filter}
          onChange={setFilter}
        >
          {device ? (
            <ListDetail
              label="Devices"
              items={devices.map((key) => ({
                id: key.id,
                title: key.label,
                preview: "stb_" + key.prefix + "…",
              }))}
              selected={device.id}
              onSelect={setDeviceId}
            >
              <h2>{device.label}</h2>
              <Properties
                items={[
                  { label: "Status", value: group(device) },
                  {
                    label: "Expires",
                    value: device.expires_at
                      ? new Date(device.expires_at).toLocaleDateString()
                      : "Never",
                  },
                  { label: "Key prefix", value: <code>stb_{device.prefix}…</code> },
                  ...(device.minecraft_server_id
                    ? [
                        {
                          label: "Server",
                          value:
                            data.servers.find(
                              (server) => server.id === device.minecraft_server_id,
                            )?.name ?? device.minecraft_server_id,
                        },
                      ]
                    : []),
                ]}
              />
              <h3>App access</h3>
              <Properties
                items={[
                  ...apps.map((app) => ({
                    label: app.name,
                    value: device.scopes
                      .filter((scope) => app.scopes.includes(scope))
                      .map((scope) => scope.split(":").slice(1).join(":") || scope)
                      .join(", "),
                  })),
                  ...(other.length
                    ? [{ label: "Other access", value: other.join(", ") }]
                    : []),
                ]}
              />
              {filter === "Active" && (
                <ActionRow>
                  <Button disabled={revoking} onClick={() => setSelected(device)}>
                    Revoke…
                  </Button>
                </ActionRow>
              )}
            </ListDetail>
          ) : (
            <Pane>
              <EmptyState>{"No " + filter.toLowerCase() + " keys."}</EmptyState>
            </Pane>
          )}
        </Tabs>
        {notice && (
          <Pane>
            <Stack>
              <p role="alert">{notice}</p>
              <Button
                onClick={() => {
                  setNotice("");
                  void mutate();
                }}
              >
                Refresh keys
              </Button>
            </Stack>
          </Pane>
        )}
        {selected && (
          <Dialog
            title={"Revoke " + selected.label + "?"}
            message="Devices using this key will lose access."
            confirmLabel="Revoke key"
            onCancel={() => setSelected(null)}
            onConfirm={() => void confirmRevoke()}
          />
        )}
      </>
    );
  }

  return (
    <WindowFrame title="Keychain" size="wide" sheet={keySheet()}>
      {data && !error ? contents() : <Pane>{contents()}</Pane>}
    </WindowFrame>
  );
}
