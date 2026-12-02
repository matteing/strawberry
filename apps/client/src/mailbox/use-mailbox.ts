import { useCallback, useEffect } from "react";
import useSWR from "swr";

import { RequestError } from "../api";
import type { MailboxRoute } from "../route";
import {
  folderUrl,
  messageUrl,
  loadPage,
  loadMessage,
  type Message,
  type MessagePage,
} from "./data";
import { useMailboxEvents } from "./use-mailbox-events";

export function useMailbox(
  { folder, messageId }: MailboxRoute,
  cursor: string | null,
  userId: string,
  refreshSession: (invalidate?: boolean) => Promise<void>,
) {
  // The selected URL may point beyond the current page. Start both reads independently.
  const page = useSWR<MessagePage, Error>(folderUrl(folder, cursor), loadPage);
  const detail = useSWR<Message, Error>(
    messageId ? messageUrl(messageId) : null,
    loadMessage,
  );

  useMailboxEvents(refreshSession);

  const unauthorized = [page.error, detail.error].some(
    (error) => error instanceof RequestError && error.status === 401,
  );

  useEffect(() => {
    if (unauthorized) {
      void refreshSession(true);
    }
  }, [unauthorized, refreshSession]);

  const { mutate: reloadFolder } = page;
  const { mutate: reloadMessage } = detail;
  const reload = useCallback(() => {
    void Promise.all([reloadFolder(), reloadMessage()]);
  }, [reloadFolder, reloadMessage]);

  const owner = folder === "inbox" ? detail.data?.recipient_id : detail.data?.sender_id;
  let error: string | undefined;

  if (page.error) {
    error = "Could not open this folder.";
  } else if (detail.error || (detail.data && owner !== userId)) {
    error = "Could not open this message.";
  }

  return { page: page.data, message: detail.data, error, reload };
}
