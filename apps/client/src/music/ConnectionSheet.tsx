import { useState, useRef } from "react";
import useSWR, { useSWRConfig } from "swr";
import {
  Sheet,
  Stack,
  Properties,
  Button,
  Field,
  FileField,
  ActionRow,
} from "@strawberry/ui";
import {
  authorize,
  ConnectionError,
  getSettings,
  postConnection,
  prepare,
  type Settings,
} from "./connection";

const sample: Settings = {
  status: "healthy",
  verified_at: "2026-07-01T19:30:00Z",
  last_success_at: "2026-07-01T19:30:00Z",
  team_id: null,
  key_id: null,
  has_key: true,
  encryption_ready: true,
  csrf: "",
};

export function ConnectionSheet({
  preview,
  close,
}: {
  preview: boolean;
  close: () => void;
}) {
  const { mutate } = useSWRConfig();
  const {
    data,
    error,
    mutate: refresh,
  } = useSWR<Settings, Error>(preview ? null : "music-connection", getSettings, {
    revalidateOnFocus: false,
  });
  const config = preview ? sample : data;
  const [page, setPage] = useState<"overview" | "apple" | "key" | "clear">("overview");
  const [busy, setBusy] = useState(false);
  const [notice, say] = useState("");
  const [team, setTeam] = useState(""),
    [key, setKey] = useState(""),
    [password, setPassword] = useState("");
  const [file, setFile] = useState<File | null>(null);
  const attempt = useRef<Awaited<ReturnType<typeof prepare>> | null>(null);
  const [grant, setGrant] = useState<string | null>(null);

  function back() {
    setPage("overview");
    setPassword("");
    setFile(null);
    setGrant(null);
    attempt.current = null;
    say("");
  }

  async function run(action: () => Promise<void>) {
    setBusy(true);
    say("");

    try {
      await action();
    } catch (e) {
      say(e instanceof Error ? e.message : "Apple Music authorization did not finish.");
    } finally {
      setBusy(false);
    }
  }

  async function setup() {
    if (!config) {
      return;
    }

    if (!preview) {
      attempt.current = await prepare(config.csrf);
    }

    setPage("apple");
  }

  async function connect() {
    if (!config) {
      return;
    }

    if (preview) {
      back();
      say("Sample authorization complete.");

      return;
    }

    if (!attempt.current || performance.now() >= attempt.current.expires) {
      await setup();

      if (!grant) {
        say("Sign-in is ready. Continue with Apple.");

        return;
      }
    }

    const session = attempt.current;

    if (!session) {
      return;
    }

    const token = grant ?? (await authorize(session.player));
    setGrant(token);

    if (!token?.trim()) {
      setGrant(null);
      throw new Error("Apple did not return an authorization. Try again.");
    }

    try {
      await postConnection("complete", config.csrf, {
        nonce: session.nonce,
        music_user_token: token.trim(),
      });
    } catch (e) {
      if (e instanceof ConnectionError && e.status === 409) {
        attempt.current = null;
      }

      if (e instanceof ConnectionError && [403, 422].includes(e.status)) {
        attempt.current = null;
        setGrant(null);
      }

      throw e;
    }

    back();
    say("Apple Music connected.");
    await Promise.all([refresh(), mutate("/monitor/music")]);
  }

  async function save() {
    if (!config || !file) {
      return;
    }

    if (file.size > 8192) {
      throw new Error("Choose a .p8 file under 8 KB.");
    }

    await postConnection("signing-key", config.csrf, {
      team_id: team,
      key_id: key,
      password,
      signing_key: await file.text(),
    });
    back();
    say("Apple verified the signing key.");
    await refresh();
  }

  return (
    <Sheet
      title={page === "key" ? "Apple Music signing key" : "Apple Music connection"}
      onCancel={busy ? undefined : close}
    >
      <Stack>
        {error && !preview && (
          <p role="alert">
            Could not load connection settings. Sign in to JamOS and try again.
          </p>
        )}
        {!config && !error && <p>Reading connection settings…</p>}
        {config && page === "overview" && (
          <>
            <Properties
              items={[
                {
                  label: "Status",
                  value:
                    config.status === "healthy"
                      ? "Connected"
                      : config.status.replaceAll("_", " "),
                },
                {
                  label: "Last verified",
                  value: config.verified_at
                    ? new Date(config.verified_at).toLocaleString()
                    : "Never",
                },
                {
                  label: "Last sync",
                  value: config.last_success_at
                    ? new Date(config.last_success_at).toLocaleString()
                    : "Never",
                },
              ]}
            />
            {!config.encryption_ready && (
              <p>Configure Music encryption on the server to enable sign-in.</p>
            )}
            {config.encryption_ready && (
              <ActionRow>
                <Button
                  disabled={busy}
                  onClick={() => {
                    setTeam(config.team_id ?? "");
                    setKey(config.key_id ?? "");
                    say("");
                    setPage("key");
                  }}
                >
                  {config.has_key ? "Replace signing key…" : "Add signing key…"}
                </Button>
                {config.has_key && (
                  <Button disabled={busy} onClick={() => void run(setup)}>
                    {config.verified_at ? "Reconnect…" : "Connect…"}
                  </Button>
                )}
              </ActionRow>
            )}
          </>
        )}
        {config && page === "apple" && (
          <>
            <p>
              {preview
                ? "Sample mode previews Apple authorization."
                : "Continue with Apple to authorize Strawberry to read your listening activity."}
            </p>
            <ActionRow>
              <Button
                disabled={busy}
                onClick={() => {
                  say("");
                  setPage("clear");
                }}
              >
                Clear browser sign-in…
              </Button>
              <Button kind="default" disabled={busy} onClick={() => void run(connect)}>
                {grant ? "Retry verification" : "Continue with Apple"}
              </Button>
            </ActionRow>
          </>
        )}
        {config && page === "clear" && (
          <>
            <p>Clear the Apple Music sign-in from this browser?</p>
            <ActionRow>
              <Button
                disabled={busy}
                onClick={() =>
                  void run(async () => {
                    if (!preview) {
                      if (!attempt.current) {
                        await setup();
                      }

                      await attempt.current?.player.unauthorize();
                    }

                    back();
                    say("Browser sign-in cleared.");
                  })
                }
              >
                Clear sign-in
              </Button>
            </ActionRow>
          </>
        )}
        {config && page === "key" && (
          <>
            {preview ? (
              <p>Switch Data to Connected Strawberry to manage a real signing key.</p>
            ) : (
              <form
                onSubmit={(e) => {
                  e.preventDefault();
                  void run(save);
                }}
              >
                <Stack spacing="controls">
                  <Field label="Apple Team ID" value={team} onChange={setTeam} required />
                  <Field label="Apple Key ID" value={key} onChange={setKey} required />
                  <FileField label="Signing key (.p8)" accept=".p8" onChange={setFile} />
                  <Field
                    label="Strawberry password"
                    type="password"
                    autoComplete="current-password"
                    value={password}
                    onChange={setPassword}
                    required
                  />
                  <Button type="submit" disabled={busy}>
                    Verify and save
                  </Button>
                </Stack>
              </form>
            )}
          </>
        )}
        {notice && <p role="status">{notice}</p>}
        <ActionRow>
          {page !== "overview" && (
            <Button disabled={busy} onClick={back}>
              Back
            </Button>
          )}
          <Button disabled={busy} onClick={close}>
            Done
          </Button>
        </ActionRow>
      </Stack>
    </Sheet>
  );
}
