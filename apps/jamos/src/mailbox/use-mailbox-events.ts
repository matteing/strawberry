import { useEffect } from "react";
import { useSWRConfig } from "swr";
import { apiBase } from "../api";

export function useMailboxEvents(refreshSession: () => Promise<void>) {
  const { mutate } = useSWRConfig();
  useEffect(() => {
    const stream = new EventSource(apiBase + "/mailbox/events", {
      withCredentials: true,
    });
    // Phoenix emits refresh on reconnect too. Revalidate the mounted folder and detail together.
    stream.addEventListener(
      "refresh",
      () =>
        void mutate(
          (key) =>
            typeof key === "string" && key.startsWith("/mailbox/messages"),
        ),
    );
    stream.onerror = () => void refreshSession();
    return () => stream.close();
  }, [mutate, refreshSession]);
}
