import { StrictMode, useEffect, useRef, useState } from "react";
import { createRoot } from "react-dom/client";
import {
  ActionRow,
  Button,
  Checkbox,
  Desktop,
  Dialog,
  EmptyState,
  Field,
  FormPanel,
  Icon,
  ListDetail,
  Menu,
  Pane,
  Select,
  Stack,
  Table,
  Tabs,
  Toolbar,
  WindowFrame,
} from "@strawberry/ui";
import "@strawberry/ui/theme.css";

const apps = [
  { id: "login", label: "Log on", icon: "key" },
  { id: "mailbox", label: "Mailbox", icon: "mail" },
  { id: "kit", label: "UI Kit", icon: "kit" },
] as const;
type AppId = (typeof apps)[number]["id"];

function Login({ enter }: { enter: () => void }) {
  const [name, setName] = useState("guest");
  const [password, setPassword] = useState("sample");
  const [attempted, setAttempted] = useState(false);
  return (
    <WindowFrame title="Welcome to JamOS" size="compact">
      <FormPanel
        illustration="keyring"
        instruction="Enter your user name to log on."
        onSubmit={() => {
          setAttempted(true);
          if (name.trim() && password) enter();
        }}
        action={
          <Button kind="default" type="submit">
            Log on
          </Button>
        }
      >
        <Field
          label="User name"
          value={name}
          onChange={setName}
          autoComplete="off"
          error={attempted && !name.trim() ? "Enter a user name." : undefined}
        />
        <Field
          label="Password"
          type="password"
          value={password}
          onChange={setPassword}
          autoComplete="off"
          error={attempted && !password ? "Enter a password." : undefined}
        />
      </FormPanel>
    </WindowFrame>
  );
}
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
function Mailbox() {
  const [folder, setFolder] = useState<keyof typeof messages>("inbox");
  const [selection, setSelection] = useState({ inbox: "coffee", sent: "away" });
  const rows = messages[folder];
  const message = rows.find((m) => m.id === selection[folder])!;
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
          onSelect={(id) => setSelection({ ...selection, [folder]: id })}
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
const pages = [
  { value: "controls", label: "Controls" },
  { value: "keys", label: "API Keys" },
  { value: "guidelines", label: "Guidelines" },
] as const;
const states = [
  { value: "ready", label: "Ready" },
  { value: "pending", label: "Pending" },
  { value: "disabled", label: "Disabled" },
  { value: "error", label: "Validation error" },
] as const;
function Controls() {
  const [device, setDevice] = useState("Desk display");
  const [state, setState] = useState<(typeof states)[number]["value"]>("ready");
  const [enabled, setEnabled] = useState(true);
  const [notice, setNotice] = useState("");
  function reset() {
    setDevice("Desk display");
    setEnabled(true);
    setState("ready");
    setNotice("");
  }
  return (
    <Stack>
      <h2>Control cabinet</h2>
      <Select
        label="Control state"
        value={state}
        options={states}
        onChange={(s) => {
          setState(s);
          setNotice("");
        }}
      />
      <Field
        label="Device name"
        value={device}
        onChange={setDevice}
        disabled={state === "disabled" || state === "pending"}
        error={state === "error" ? "Choose a unique device name." : undefined}
      />
      <Checkbox
        label="Allow mailbox reads"
        checked={enabled}
        onChange={setEnabled}
      />
      <Toolbar label="Device actions">
        <Button
          kind="default"
          disabled={state === "disabled" || state === "error" || !device.trim()}
          pending={state === "pending"}
          onClick={() => setNotice("Saved " + device + ".")}
        >
          {state === "pending" ? "Saving…" : "Save"}
        </Button>
        <Button onClick={reset}>Reset</Button>
        <Menu
          label="Examples"
          commands={[
            {
              label: "Long device name",
              run: () => setDevice("Kitchen display on the upstairs landing"),
            },
            { label: "Clear name", run: () => setDevice("") },
          ]}
        />
      </Toolbar>
      <div role="status">{notice}</div>
    </Stack>
  );
}
function Keys() {
  const [confirm, setConfirm] = useState(false);
  const [revoked, setRevoked] = useState(false);
  const status = useRef<HTMLParagraphElement>(null);
  useEffect(() => {
    if (revoked) status.current?.focus();
  }, [revoked]);
  return (
    <Stack>
      {revoked ? (
        <>
          <p role="status" tabIndex={-1} ref={status}>
            Desk display key revoked.
          </p>
          <EmptyState>No active device keys.</EmptyState>
          <ActionRow>
            <Button onClick={() => setRevoked(false)}>Restore example</Button>
          </ActionRow>
        </>
      ) : (
        <Table
          caption="Device keys"
          columns={["Device", "Access", "Action"]}
          rows={[
            {
              id: "desk",
              cells: [
                "Desk display",
                "Mailbox",
                <Button onClick={() => setConfirm(true)}>Revoke key…</Button>,
              ],
            },
          ]}
        />
      )}
      {confirm && (
        <Dialog
          title="Revoke Desk display?"
          message="This device will lose access to Mailbox."
          confirmLabel="Revoke key"
          onCancel={() => setConfirm(false)}
          onConfirm={() => {
            setConfirm(false);
            setRevoked(true);
          }}
        />
      )}
    </Stack>
  );
}
function Kit() {
  const [page, setPage] = useState<(typeof pages)[number]["value"]>("controls");
  return (
    <WindowFrame title="Strawberry UI Kit">
      <Tabs
        label="Interface specimens"
        options={pages}
        value={page}
        onChange={setPage}
      >
        <Pane>
          {page === "controls" ? (
            <Controls />
          ) : page === "keys" ? (
            <Keys />
          ) : (
            <Stack>
              <h2>Interface guidelines</h2>
              <p>
                Use one title per window. Keep the action beside the thing it
                changes. Give supporting text a job: explain an action, its
                consequence, or the next step.
              </p>
              <Table
                caption="Spacing"
                columns={["Use", "Distance"]}
                rows={[
                  { id: "label", cells: ["Label to control", "4 px"] },
                  { id: "controls", cells: ["Related controls", "8 px"] },
                  { id: "sections", cells: ["Form sections", "16 px"] },
                  { id: "pane", cells: ["App content inset", "24 px"] },
                ]}
              />
              <p>
                Reserve the ink outline for the default action. Name destructive
                actions and focus Cancel when confirmation opens.
              </p>
            </Stack>
          )}
        </Pane>
      </Tabs>
    </WindowFrame>
  );
}
function Gallery() {
  const [app, setApp] = useState<AppId>("login");
  const [now, setNow] = useState(() => new Date());
  useEffect(() => {
    const clock = window.setInterval(() => setNow(new Date()), 30000);
    return () => clearInterval(clock);
  }, []);
  return (
    <Desktop
      apps={apps}
      current={app}
      onLaunch={setApp}
      clock={now.toLocaleTimeString([], { hour: "2-digit", minute: "2-digit" })}
    >
      {app === "login" ? (
        <Login enter={() => setApp("mailbox")} />
      ) : app === "mailbox" ? (
        <Mailbox />
      ) : (
        <Kit />
      )}
    </Desktop>
  );
}
createRoot(document.getElementById("root")!).render(
  <StrictMode>
    <Gallery />
  </StrictMode>,
);
