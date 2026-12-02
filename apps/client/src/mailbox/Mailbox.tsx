import { PhraseSettings } from "../monitors/Settings";
import { useState } from "react";
import {
  Button,
  EmptyState,
  ListDetail,
  Pane,
  Stack,
  Tabs,
  WindowFrame,
} from "@strawberry/ui";
import { openFolder, openMessage, type MailboxRoute } from "../route";
import type { Message, MessagePage } from "./data";
import { MessageDetail } from "./MessageDetail";
import { useMailbox } from "./use-mailbox";

const folders = [
  { value: "inbox", label: "Inbox" },
  { value: "sent", label: "Sent" },
] as const;

type Props = {
  managePhrases: boolean;
  route: MailboxRoute;
  userId: string;
  csrf: string;
  refreshSession: (invalidate?: boolean) => Promise<void>;
};

type ContentsProps = Pick<Props, "route" | "csrf" | "refreshSession"> & {
  page?: MessagePage;
  message?: Message;
  onRead: () => void;
};

function FolderContents({
  route,
  csrf,
  page,
  message,
  onRead,
  refreshSession,
}: ContentsProps) {
  const entries = page?.data ?? [];

  if (!message && entries.length === 0) {
    return (
      <Pane>
        <EmptyState>
          {page ? "No messages in this folder." : "Opening folder…"}
        </EmptyState>
      </Pane>
    );
  }

  const inbox = route.folder === "inbox";
  const items = entries.map((entry) => ({
    id: entry.id,
    title: entry.phrase_text,
    preview: entry.read_at ? "Read" : "Unread",
  }));

  return (
    <ListDetail
      label={inbox ? "Received messages" : "Sent messages"}
      items={items}
      selected={route.messageId}
      onSelect={(id) => openMessage(route.folder, id)}
    >
      {message ? (
        <MessageDetail
          message={message}
          inbox={inbox}
          csrf={csrf}
          refreshSession={refreshSession}
          onRead={onRead}
        />
      ) : (
        <p>{route.messageId ? "Opening message…" : "Select a message."}</p>
      )}
    </ListDetail>
  );
}

export function Mailbox(props: Props) {
  const [settings, open] = useState(false);

  return (
    <WindowFrame
      title="Mailbox"
      sheet={settings ? <PhraseSettings close={() => open(false)} /> : null}
    >
      <FolderView key={props.route.folder} {...props} showSettings={() => open(true)} />
    </WindowFrame>
  );
}

function FolderView({
  route,
  userId,
  csrf,
  refreshSession,
  managePhrases,
  showSettings,
}: Props & { showSettings: () => void }) {
  const [cursor, setCursor] = useState<string | null>(null);
  const { page, message, error, reload } = useMailbox(
    route,
    cursor,
    userId,
    refreshSession,
  );
  const next = page?.next_cursor;

  function changePage(value: string | null) {
    setCursor(value);
    openFolder(route.folder);
  }

  return (
    <Tabs
      command={managePhrases ? { label: "Phrases…", run: showSettings } : undefined}
      label="Folders"
      options={folders}
      value={route.folder}
      onChange={openFolder}
    >
      {error ? (
        <Pane>
          <p role="alert">{error}</p>
          <Button onClick={reload}>Retry</Button>
        </Pane>
      ) : (
        <FolderContents
          route={route}
          page={page}
          message={message}
          csrf={csrf}
          refreshSession={refreshSession}
          onRead={reload}
        />
      )}
      {(cursor || next) && (
        <Pane>
          <Stack>
            {cursor && <Button onClick={() => changePage(null)}>Newest messages</Button>}
            {next && <Button onClick={() => changePage(next)}>Older messages</Button>}
          </Stack>
        </Pane>
      )}
    </Tabs>
  );
}
