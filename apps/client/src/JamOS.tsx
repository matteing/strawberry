import { lazy, Suspense, useState } from "react";
import { SWRConfig } from "swr";

import { Button, WindowDesktop, Desktop, Pane, Stack, WindowFrame } from "@strawberry/ui";

import { useRoute, navigate, openFolder, type MailboxRoute } from "./route";
import { Login } from "./session/Login";
import { logout, useSession, type Session } from "./session/session";
import { Mailbox } from "./mailbox/Mailbox";

import { ApiKeys } from "./keys/ApiKeys";

const Metrics = lazy(() => import("./metrics/Metrics"));
const MonitorWindow = lazy(() =>
  import("./monitors/Monitors").then((m) => ({ default: m.MonitorWindow })),
);
const monitors = [
  { id: "music", label: "Music", icon: "record" },
  { id: "muni", label: "Muni", icon: "tram" },
  { id: "minecraft", label: "Minecraft", icon: "block" },
  { id: "tasks", label: "Tasks", icon: "scope" },
] as const;
const keys = { id: "keys", label: "Keychain", icon: "key" } as const;
const mailbox = { id: "mailbox", label: "Mailbox", icon: "mail" } as const;

// A new login gets a fresh message cache, including when the same person signs in again.
const privateCache = { provider: () => new Map(), shouldRetryOnError: false };

type ErrorWindowProps = {
  message: string;
  onRetry: () => Promise<void>;
};

function ErrorWindow({ message, onRetry }: ErrorWindowProps) {
  return (
    <WindowFrame title="JamOS">
      <Pane>
        <Stack>
          <p role="alert">{message}</p>
          <Button onClick={() => void onRetry()}>Retry</Button>
        </Stack>
      </Pane>
    </WindowFrame>
  );
}

function Applications({
  session,
  userId,
  refresh,
  signOut,
}: {
  session: Session;
  userId: string;
  refresh: (invalidate?: boolean) => Promise<void>;
  signOut: () => void;
}) {
  const route = useRoute();
  const [mail, setMail] = useState<MailboxRoute>({
    kind: "mailbox",
    folder: "inbox",
    messageId: null,
  });

  if (
    route.kind === "mailbox" &&
    (mail.folder !== route.folder || mail.messageId !== route.messageId)
  ) {
    setMail(route);
  }

  const activeMail = route.kind === "mailbox" ? route : mail;
  const apps = [
    {
      ...mailbox,
      content: (
        <Mailbox
          managePhrases={session.user?.role === "superuser"}
          route={activeMail}
          userId={userId}
          csrf={session.csrf}
          refreshSession={refresh}
        />
      ),
    },
    {
      id: "metrics",
      label: "Metrics",
      icon: "scope" as const,
      content: (
        <Suspense fallback={null}>
          <Metrics csrf={session.csrf} />
        </Suspense>
      ),
    },
    ...monitors.map((app) => ({
      ...app,
      content: (
        <Suspense fallback={null}>
          <MonitorWindow id={app.id} />
        </Suspense>
      ),
    })),
    { ...keys, content: <ApiKeys csrf={session.csrf} refreshSession={refresh} /> },
  ].filter((app) => session.apps.includes(app.id));

  return (
    <WindowDesktop
      apps={apps}
      current={route.kind === "missing" || route.kind === "launcher" ? null : route.kind}
      onLogOff={signOut}
      onActivate={(id) => {
        if (id === "mailbox") {
          navigate(
            "/mailbox/" +
              activeMail.folder +
              (activeMail.messageId ? "/" + activeMail.messageId : ""),
          );
        } else {
          navigate(id ? "/" + id : "/");
        }
      }}
    />
  );
}

export function JamOS() {
  const { session, error, refresh } = useSession();
  const route = useRoute();
  const [logoutFailed, setLogoutFailed] = useState(false);

  const hasMailbox = Boolean(session?.user && session.apps.includes("mailbox"));
  const hasKeys = Boolean(session?.user && session.apps.includes("keys"));
  const apps = [...(hasMailbox ? [mailbox] : []), ...(hasKeys ? [keys] : [])];

  async function signOut() {
    if (!session) {
      return;
    }

    try {
      await logout(session.csrf);
      setLogoutFailed(false);
      navigate("/");
      await refresh(true);
    } catch {
      setLogoutFailed(true);
    }
  }

  function renderWindow() {
    if (logoutFailed) {
      return <ErrorWindow message="Could not log off. Try again." onRetry={signOut} />;
    }

    if (error && !session) {
      return <ErrorWindow message="Could not reach Strawberry." onRetry={refresh} />;
    }

    if (!session) {
      return null;
    }

    if (!session.user) {
      return <Login csrf={session.csrf} refresh={refresh} />;
    }

    return (
      <WindowFrame title="Applications">
        <Pane>
          <Stack>
            <p>This window could not be found.</p>
            {hasMailbox && (
              <Button onClick={() => openFolder("inbox")}>Open Mailbox</Button>
            )}
          </Stack>
        </Pane>
      </WindowFrame>
    );
  }

  if (
    session?.user &&
    !logoutFailed &&
    (route.kind === "launcher" ||
      session.apps.includes(route.kind) ||
      (route.kind === "mailbox" && hasMailbox))
  ) {
    return (
      <SWRConfig key={session.user.id} value={privateCache}>
        <Applications
          session={session}
          userId={session.user.id}
          refresh={refresh}
          signOut={() => void signOut()}
        />
      </SWRConfig>
    );
  }

  return (
    <Desktop
      apps={apps}
      current={route.kind === "keys" || route.kind === "mailbox" ? route.kind : ""}
      onLaunch={(id) => (id === "keys" ? navigate("/keys") : openFolder("inbox"))}
      onLogOff={session?.user ? () => void signOut() : undefined}
    >
      {renderWindow()}
    </Desktop>
  );
}
