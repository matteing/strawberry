import { useEffect } from "react";
import useSWRMutation from "swr/mutation";
import { Button, Stack, useWindowActive } from "@strawberry/ui";
import { RequestError } from "../api";
import { markRead, type Message } from "./data";

type Props = {
  message: Message;
  csrf: string;
  inbox: boolean;
  refreshSession: (invalidate?: boolean) => Promise<void>;
  onRead: () => void;
};

// A receipt belongs to a displayed detail. Fetching an inbox or preloading a URL is a read-only operation.
function ReadReceipt({
  id,
  csrf,
  onRead,
  refreshSession,
}: Pick<Props, "csrf" | "onRead" | "refreshSession"> & { id: string }) {
  const { trigger, error } = useSWRMutation(
    id,
    (messageId: string, { arg }: { arg?: AbortSignal }) => markRead(messageId, csrf, arg),
    {
      throwOnError: false,
      onSuccess: () => onRead(),
      onError: (error: unknown) => {
        if (error instanceof RequestError && [401, 403].includes(error.status)) {
          void refreshSession(error.status === 401);
        }
      },
    },
  );

  useEffect(() => {
    const controller = new AbortController();
    void trigger(controller.signal);

    return () => controller.abort();
  }, [id, trigger]);

  if (!error) {
    return null;
  }

  return (
    <>
      <p role="alert">Could not save the read receipt.</p>
      <Button onClick={() => void trigger()}>Retry</Button>
    </>
  );
}

export function MessageDetail({ message, inbox, ...receipt }: Props) {
  const active = useWindowActive();

  return (
    <Stack>
      <h2>{message.phrase_text}</h2>
      <p>{new Date(message.sent_at).toLocaleString()}</p>
      <p>{message.read_at ? "Read" : "Unread"}</p>
      {active && inbox && !message.read_at && (
        <ReadReceipt key={message.id} id={message.id} {...receipt} />
      )}
    </Stack>
  );
}
