import { useState } from "react";
import { Desktop } from "@strawberry/ui";
import { Kit } from "./Kit";
import { LoginExample } from "./LoginExample";
import { MailboxExample } from "./MailboxExample";

const apps = [
  { id: "login", label: "Log on", icon: "key" },
  { id: "mailbox", label: "Mailbox", icon: "mail" },
  { id: "kit", label: "UI Kit", icon: "kit" },
] as const;
type AppId = (typeof apps)[number]["id"];

export function Gallery() {
  const [app, setApp] = useState<AppId>("login");

  return (
    <Desktop apps={apps} current={app} onLaunch={setApp}>
      {app === "login" && <LoginExample enter={() => setApp("mailbox")} />}
      {app === "mailbox" && <MailboxExample />}
      {app === "kit" && <Kit />}
    </Desktop>
  );
}
