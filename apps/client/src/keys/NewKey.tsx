import { useState } from "react";
import { ActionRow, Button, Field, Select, Sheet, Stack } from "@strawberry/ui";
import { KeyPermissions, KeyConnections, needsServer } from "./KeyPermissions";
import { RequestError } from "../api";
import { issue, type Catalogue } from "./data";

const lifetimes = [
  { value: "90", label: "In 90 days" },
  { value: "30", label: "In 30 days" },
  { value: "never", label: "Never" },
];

export function NewKey({
  catalogue,
  csrf,
  onCancel,
  onIssued,
  onExpired,
}: {
  catalogue: Catalogue;
  csrf: string;
  onCancel: () => void;
  onIssued: (secret: string) => void;
  onExpired: () => void;
}) {
  const [label, setLabel] = useState("");
  const [scopes, setScopes] = useState<string[]>([]);
  const [server, setServer] = useState("");
  const [commutes, setCommutes] = useState<string[]>([]);
  const [lifetime, setLifetime] = useState("90");
  const [pending, setPending] = useState(false);
  const [error, setError] = useState("");
  const [machine, setMachine] = useState("");
  const needsMachine = scopes.some((s) => s.startsWith("metrics:"));
  const bound = needsServer(scopes);
  const muni = scopes.includes("muni:read");
  const valid =
    label.trim().length > 0 &&
    label.trim().length <= 80 &&
    scopes.length > 0 &&
    (!needsMachine || machine !== "") &&
    (!bound || server !== "") &&
    (!muni || commutes.length > 0);

  async function submit() {
    if (!valid || pending) {
      return;
    }

    setPending(true);
    setError("");

    try {
      const secret = await issue(csrf, {
        label: label.trim(),
        scopes,
        lifetime,
        ...(needsMachine ? { metric_host_id: machine } : {}),
        server_id: bound ? server : null,
        commute_ids: muni ? commutes : [],
      });
      onIssued(secret);
    } catch (err) {
      if (err instanceof RequestError && err.status === 401) {
        onExpired();

        return;
      }

      if (err instanceof RequestError && err.status === 409) {
        setError("This server already has a publisher key.");
      } else if (err instanceof RequestError && [403, 422].includes(err.status)) {
        setError("Check the device name, permissions, and bindings, then try again.");
      } else {
        setError(
          "Could not confirm creation. Check your device keys before trying again.",
        );
      }
    } finally {
      setPending(false);
    }
  }

  return (
    <Sheet title="New device key" onCancel={pending ? undefined : onCancel}>
      <form
        onSubmit={(event) => {
          event.preventDefault();
          void submit();
        }}
      >
        <Stack>
          <Field
            label="Device name"
            value={label}
            onChange={setLabel}
            required
            error={label.trim().length > 80 ? "Use up to 80 characters." : undefined}
          />
          <KeyPermissions apps={catalogue.apps} scopes={scopes} setScopes={setScopes} />
          {needsMachine && (
            <Select
              label="Metrics machine"
              value={machine}
              onChange={setMachine}
              options={[
                { value: "", label: "Choose a machine" },
                ...(catalogue.metric_hosts ?? []).map((h) => ({
                  value: h.id,
                  label: h.namespace + "/" + h.name,
                })),
              ]}
            />
          )}
          {(bound || muni) && (
            <KeyConnections
              catalogue={catalogue}
              scopes={scopes}
              server={server}
              setServer={setServer}
              commutes={commutes}
              setCommutes={setCommutes}
            />
          )}
          <Select
            label="Expires"
            options={lifetimes}
            value={lifetime}
            onChange={setLifetime}
          />
          {error && <p role="alert">{error}</p>}
          <ActionRow>
            <Button disabled={pending} onClick={onCancel}>
              Cancel
            </Button>
            <Button kind="default" type="submit" disabled={!valid || pending}>
              Create key
            </Button>
          </ActionRow>
        </Stack>
      </form>
    </Sheet>
  );
}
