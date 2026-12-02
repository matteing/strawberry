import { useState } from "react";
import { WindowFrame, Tabs, ListDetail, Icon } from "@strawberry/ui";

const folders = [
  { value: "inbox", label: "Inbox" },
  { value: "sent", label: "Sent" },
] as const;
const messages = {
  inbox: [
    {
      id: "coffee",
      title: "Kitchen",
      preview: "Coffee’s ready.",
      time: "09:41",
    },
    {
      id: "window",
      title: "Desk",
      preview: "Look out the window. The light is so good right now.",
      time: "08:52",
    },
    {
      id: "home",
      title: "Kitchen",
      preview: "Made it home.",
      time: "Yesterday",
    },
  ],
  sent: [{ id: "away", title: "Desk", preview: "On my way!", time: "09:12" }],
};
export function MailboxExample() {
  const [folder, setFolder] = useState<keyof typeof messages>("inbox");
  const [selection, setSelection] = useState({ inbox: "coffee", sent: "away" });
  const rows = messages[folder];
  const message = rows.find((item) => item.id === selection[folder]);
  if (!message)
    throw new Error("Select a message from the current specimen folder.");
  return (
    <WindowFrame title="Mailbox">
      <Tabs
        label="Folders"
        options={folders}
        value={folder}
        onChange={setFolder}
      >
        <ListDetail
          label={folder === "inbox" ? "Received messages" : "Sent messages"}
          items={rows}
          selected={message.id}
          onSelect={(id) =>
            setSelection((previous) => ({ ...previous, [folder]: id }))
          }
        >
          <Icon name="mail" />
          <h2>{message.title}</h2>
          <span>
            {folder === "inbox" ? "Received" : "Sent"} · {message.time}
          </span>
          <p>{message.preview}</p>
        </ListDetail>
      </Tabs>
    </WindowFrame>
  );
}
