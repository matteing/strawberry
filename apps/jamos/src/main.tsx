import { useCallback, useEffect, useRef, useState } from "react";
import { createRoot } from "react-dom/client";
import {
  Button,
  Desktop,
  Field,
  FormPanel,
  Pane,
  Stack,
  WindowFrame,
} from "@strawberry/ui";
import "@strawberry/ui/theme.css";
import { mutation, request, RequestError, type Session } from "./api";
import { Mailbox } from "./mailbox";

function Login({
  session,
  refresh,
}: {
  session: Session;
  refresh: () => Promise<void>;
}) {
  const [username, setName] = useState("");
  const [password, setPassword] = useState("");
  const [error, setError] = useState("");
  const [busy, setBusy] = useState(false);
  async function submit() {
    if (busy) return;
    setBusy(true);
    setError("");
    try {
      await request(
        "/session",
        mutation("POST", session.csrf, { username, password }),
      );
      await refresh();
    } catch (err) {
      setError(
        err instanceof RequestError && err.status === 401
          ? "Username or password is incorrect."
          : err instanceof Error
            ? err.message
            : "Try again.",
      );
      if (err instanceof RequestError && err.status === 403) await refresh();
    } finally {
      setBusy(false);
    }
  }
  return (
    <WindowFrame title="Welcome to JamOS" size="compact">
      <FormPanel
        illustration="keyring"
        instruction="Enter your user name to log on."
        onSubmit={submit}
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
          onChange={setName}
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

function App() {
  const [session, setSession] = useState<Session | null>(null);
  const [error, setError] = useState("");
  const [path, setPath] = useState(location.pathname);
  const [now, setNow] = useState(() => new Date());
  const version = useRef(0);
  const refresh = useCallback(async () => {
    const id = ++version.current;
    try {
      const updated = await request<Session>("/session");
      if (id === version.current) {
        setSession(updated);
        setError("");
      }
    } catch {
      if (id === version.current) {
        setSession(null);
        setError("Could not reach Strawberry.");
      }
    }
  }, []);
  useEffect(() => {
    void refresh();
    const pop = () => setPath(location.pathname);
    window.addEventListener("popstate", pop);
    window.addEventListener("focus", refresh);
    const clock = setInterval(() => setNow(new Date()), 30000);
    return () => {
      window.removeEventListener("focus", refresh);
      window.removeEventListener("popstate", pop);
      clearInterval(clock);
    };
  }, [refresh]);
  useEffect(() => {
    if (!session?.expires_at) return;
    const timer = setTimeout(
      () => {
        setSession(null);
        void refresh();
      },
      Math.max(0, Date.parse(session.expires_at) - Date.now()),
    );
    return () => clearTimeout(timer);
  }, [session?.expires_at, refresh]);
  function navigate(to: string) {
    history.pushState(null, "", to);
    setPath(to);
  }
  async function logout() {
    if (!session) return;
    try {
      await request("/session", mutation("DELETE", session.csrf));
      setSession(null);
      navigate("/");
      await refresh();
    } catch {
      setError("Could not log off. Try again.");
    }
  }
  const hasMailbox = session?.user && session.apps.includes("mailbox");
  const apps = session?.user
    ? [
        ...(hasMailbox
          ? [{ id: "mailbox", label: "Mailbox", icon: "mail" as const }]
          : []),
        { id: "logout", label: "Log off", icon: "key" as const },
      ]
    : [];
  return (
    <Desktop
      apps={apps}
      current={path.startsWith("/mailbox") ? "mailbox" : ""}
      onLaunch={(id) =>
        id === "logout" ? void logout() : navigate("/mailbox/inbox")
      }
      clock={now.toLocaleTimeString([], { hour: "2-digit", minute: "2-digit" })}
    >
      {error ? (
        <WindowFrame title="JamOS">
          <Pane>
            <Stack>
              <p role="alert">{error}</p>
              <Button onClick={refresh}>Retry</Button>
            </Stack>
          </Pane>
        </WindowFrame>
      ) : !session ? null : !session.user ? (
        <Login session={session} refresh={refresh} />
      ) : hasMailbox &&
        (path === "/mailbox" ||
          /^\/mailbox\/(inbox|sent)(\/[^/]+)?\/?$/.test(path)) ? (
        <Mailbox
          key={session.user.id}
          path={path}
          navigate={navigate}
          session={session}
          refreshSession={refresh}
        />
      ) : (
        <WindowFrame title="Applications">
          <Pane>
            <Stack>
              {path !== "/" && <p>This window could not be found.</p>}
              {hasMailbox && (
                <Button onClick={() => navigate("/mailbox/inbox")}>
                  Open Mailbox
                </Button>
              )}
            </Stack>
          </Pane>
        </WindowFrame>
      )}
    </Desktop>
  );
}
createRoot(document.getElementById("root")!).render(<App />);
