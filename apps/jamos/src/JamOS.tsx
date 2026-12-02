import { useState } from "react";
import { SWRConfig } from "swr";

import { Button, Desktop, Pane, Stack, WindowFrame } from "@strawberry/ui";

import { useRoute, navigate, openFolder } from "./route";
import { Login } from "./session/Login";
import { logout, useSession } from "./session/session";
import { Mailbox } from "./mailbox/Mailbox";

const mailbox = { id: "mailbox", label: "Mailbox", icon: "mail" } as const;
const logoff = { id: "logout", label: "Log off", icon: "key" } as const;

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

export function JamOS() {
  const { session, error, refresh } = useSession();
  const route = useRoute();
  const [logoutFailed, setLogoutFailed] = useState(false);

  const hasMailbox = Boolean(session?.user && session.apps.includes("mailbox"));
  const apps = [];

  if (hasMailbox) {
    apps.push(mailbox);
  }

  if (session?.user) {
    apps.push(logoff);
  }

  async function signOut() {
    if (!session) {
      return;
    }

    try {
      await logout(session.csrf);
      setLogoutFailed(false);
      navigate("/");
      await refresh();
    } catch {
      setLogoutFailed(true);
    }
  }

  function renderWindow() {
    if (logoutFailed) {
      return <ErrorWindow message="Could not log off. Try again." onRetry={signOut} />;
    }

    if (error) {
      return <ErrorWindow message="Could not reach Strawberry." onRetry={refresh} />;
    }

    if (!session) {
      return null;
    }

    if (!session.user) {
      return <Login csrf={session.csrf} refresh={refresh} />;
    }

    if (hasMailbox && route.kind === "mailbox") {
      return (
        <SWRConfig key={session.user.id} value={privateCache}>
          <Mailbox
            key={route.folder}
            route={route}
            userId={session.user.id}
            csrf={session.csrf}
            refreshSession={refresh}
          />
        </SWRConfig>
      );
    }

    return (
      <WindowFrame title="Applications">
        <Pane>
          <Stack>
            {route.kind !== "launcher" && <p>This window could not be found.</p>}
            {hasMailbox && (
              <Button onClick={() => openFolder("inbox")}>Open Mailbox</Button>
            )}
          </Stack>
        </Pane>
      </WindowFrame>
    );
  }

  return (
    <Desktop
      apps={apps}
      current={route.kind === "mailbox" ? "mailbox" : ""}
      onLaunch={(id) => {
        if (id === "logout") {
          void signOut();
        } else {
          openFolder("inbox");
        }
      }}
    >
      {renderWindow()}
    </Desktop>
  );
}
