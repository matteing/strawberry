import { useState } from "react";
import { Button, Field, FormPanel, WindowFrame } from "@strawberry/ui";
import { RequestError } from "../api";
import { login } from "./session";

function loginError(error: unknown) {
  if (error instanceof RequestError && error.status === 401) {
    return "Username or password is incorrect.";
  }

  if (error instanceof RequestError && error.status === 429) {
    return "Too many attempts. Try again shortly.";
  }

  return "Could not log on. Try again.";
}

export function Login({
  csrf,
  refresh,
}: {
  csrf: string;
  refresh: (invalidate?: boolean) => Promise<void>;
}) {
  const [username, setUsername] = useState("");
  const [password, setPassword] = useState("");
  const [error, setError] = useState("");
  const [busy, setBusy] = useState(false);

  async function submit() {
    if (busy) {
      return;
    }

    setBusy(true);
    setError("");

    try {
      await login(csrf, username, password);
      await refresh(true);
    } catch (err) {
      setError(loginError(err));

      if (err instanceof RequestError && err.status === 403) {
        await refresh();
      }
    } finally {
      setBusy(false);
    }
  }

  return (
    <WindowFrame title="Welcome to JamOS" size="compact">
      <FormPanel
        illustration="keyring"
        instruction="Enter your user name to log on."
        onSubmit={() => void submit()}
        action={
          <Button type="submit" kind="default" pending={busy}>
            Log on
          </Button>
        }
      >
        <Field
          label="User name"
          required
          autoComplete="username"
          value={username}
          onChange={setUsername}
        />
        <Field
          label="Password"
          required
          autoComplete="current-password"
          type="password"
          value={password}
          onChange={setPassword}
          error={error || undefined}
        />
      </FormPanel>
    </WindowFrame>
  );
}
