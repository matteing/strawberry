import { useEffect, useState } from "react";
import {
  Button,
  EmptyState,
  ListDetail,
  Pane,
  Stack,
  Tabs,
  WindowFrame,
} from "@strawberry/ui";
import { base, mutation, request, RequestError, type Session } from "./api";

const folders = [
  { value: "inbox", label: "Inbox" },
  { value: "sent", label: "Sent" },
] as const;
type Message = {
  id: string;
  phrase_text: string;
  sent_at: string;
  read_at: string | null;
  sender_id: string;
  recipient_id: string;
};
type Page = { data: Message[]; next_cursor: string | null };
export function Mailbox({
  path,
  navigate,
  session,
  refreshSession,
}: {
  path: string;
  navigate: (path: string) => void;
  session: Session;
  refreshSession: () => Promise<void>;
}) {
  const [, , folderName, selected] = path.split("/");
  const folder = folderName === "sent" ? "sent" : "inbox";
  const [revision, setRevision] = useState(0);
  const [cursor, setCursor] = useState<{
    folder: string;
    value: string;
  } | null>(null);
  const pageCursor = cursor?.folder === folder ? cursor.value : "";
  const [page, setPage] = useState<{ key: string; page: Page } | null>(null);
  const [detail, setDetail] = useState<{
    key: string;
    message: Message;
  } | null>(null);
  const [error, setError] = useState("");
  const pageKey = folder + ":" + pageCursor;
  const current = page?.key === pageKey ? page.page : null;
  const message = detail?.key === path ? detail.message : null;

  useEffect(() => {
    const stream = new EventSource(base + "/mailbox/events", {
      withCredentials: true,
    });
    stream.addEventListener("refresh", () => setRevision((n) => n + 1));
    stream.onerror = () => {
      void refreshSession();
    };
    return () => stream.close();
  }, [refreshSession]);
  useEffect(() => {
    const controller = new AbortController();
    setError("");
    const query = new URLSearchParams({ folder });
    if (pageCursor) query.set("cursor", pageCursor);
    request<Page>("/mailbox/messages?" + query, { signal: controller.signal })
      .then((result) => {
        if (!controller.signal.aborted) setPage({ key: pageKey, page: result });
      })
      .catch(failed);
    function failed(err: unknown) {
      if (controller.signal.aborted) return;
      if (err instanceof RequestError && err.status === 401)
        void refreshSession();
      else setError("Could not open this folder.");
    }
    return () => controller.abort();
  }, [folder, pageCursor, pageKey, revision, refreshSession]);
  useEffect(() => {
    if (!selected) return;
    const controller = new AbortController();
    const url = "/mailbox/messages/" + encodeURIComponent(selected);
    async function open() {
      const item = await request<Message>(url, { signal: controller.signal });
      if (controller.signal.aborted) return;
      const owner = folder === "inbox" ? item.recipient_id : item.sender_id;
      if (owner !== session.user?.id) throw new Error("Wrong folder");
      setDetail({ key: path, message: item });
    }
    open().catch((err) => {
      if (controller.signal.aborted) return;
      if (err instanceof RequestError && err.status === 401)
        void refreshSession();
      else {
        setDetail(null);
        setError("Could not open this message.");
      }
    });
    return () => controller.abort();
  }, [selected, path, revision, folder, session.user?.id, refreshSession]);
  useEffect(() => {
    if (!message || message.read_at || folder !== "inbox") return;
    const controller = new AbortController();
    request<Pick<Message, "read_at">>(
      "/mailbox/messages/" + encodeURIComponent(message.id) + "/read",
      { ...mutation("PUT", session.csrf), signal: controller.signal },
    )
      .then((receipt) => {
        if (!controller.signal.aborted)
          setDetail({ key: path, message: { ...message, ...receipt } });
      })
      .catch((err) => {
        if (!controller.signal.aborted) {
          if (err instanceof RequestError && [401, 403].includes(err.status))
            void refreshSession();
          else setError("Could not save the read receipt.");
        }
      });
    return () => controller.abort();
  }, [message, folder, session.csrf, path, refreshSession]);
  return (
    <WindowFrame title="Mailbox">
      <Tabs
        label="Folders"
        options={folders}
        value={folder}
        onChange={(value) => {
          setCursor(null);
          navigate("/mailbox/" + value);
        }}
      >
        {error && (
          <Pane>
            <p role="alert">{error}</p>
            <Button onClick={() => setRevision((n) => n + 1)}>Retry</Button>
          </Pane>
        )}
        {current?.data.length || message ? (
          <ListDetail
            label={folder === "inbox" ? "Received messages" : "Sent messages"}
            items={(current?.data ?? []).map((m) => ({
              id: m.id,
              title: m.phrase_text,
              preview: m.read_at ? "Read" : "Unread",
              time: new Date(m.sent_at).toLocaleDateString(),
            }))}
            selected={selected ?? ""}
            onSelect={(id) => navigate("/mailbox/" + folder + "/" + id)}
          >
            {message ? (
              <Stack>
                <h2>{message.phrase_text}</h2>
                <p>{new Date(message.sent_at).toLocaleString()}</p>
                <p>{message.read_at ? "Read" : "Unread"}</p>
              </Stack>
            ) : (
              <p>{selected ? "Opening message…" : "Select a message."}</p>
            )}
          </ListDetail>
        ) : (
          <Pane>
            <EmptyState>
              {current ? "No messages in this folder." : "Opening folder…"}
            </EmptyState>
          </Pane>
        )}
        {(pageCursor || current?.next_cursor) && (
          <Pane>
            <Stack>
              {pageCursor && (
                <Button onClick={() => setCursor(null)}>Newest messages</Button>
              )}
              {current?.next_cursor && (
                <Button
                  onClick={() => {
                    setCursor({ folder, value: current.next_cursor! });
                    navigate("/mailbox/" + folder);
                  }}
                >
                  Older messages
                </Button>
              )}
            </Stack>
          </Pane>
        )}
      </Tabs>
    </WindowFrame>
  );
}
