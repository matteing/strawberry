import { useCallback, useEffect } from "react";
import useSWR from "swr";
import * as z from "zod/mini";

import { readJson, write } from "../api";

const account = z.object({
  id: z.string(),
  username: z.string(),
  role: z.string(),
});

const session = z.object({
  user: z.nullable(account),
  csrf: z.string(),
  apps: z.array(z.string()),
  expires_at: z.nullable(z.string()),
});

export type Session = z.infer<typeof session>;

export function login(csrf: string, username: string, password: string) {
  return write("/session", "POST", csrf, { username, password });
}

export function logout(csrf: string) {
  return write("/session", "DELETE", csrf);
}

async function loadSession() {
  return session.parse(await readJson("/session"));
}

export function useSession() {
  const { data, error, mutate } = useSWR<Session, Error>("/session", loadSession, {
    shouldRetryOnError: false,
  });

  const refresh = useCallback(async () => {
    await mutate();
  }, [mutate]);

  const deadline = data?.expires_at;

  useEffect(() => {
    if (!deadline) {
      return;
    }

    // Unmount private windows at the deadline, even while the network is offline.
    const timer = window.setTimeout(
      () => {
        void mutate(undefined, { revalidate: true });
      },
      Math.max(0, Date.parse(deadline) - Date.now()),
    );

    return () => window.clearTimeout(timer);
  }, [deadline, mutate]);

  return { session: data, error, refresh };
}
