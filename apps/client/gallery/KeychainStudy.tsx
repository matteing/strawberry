import { useState } from "react";
import "./keychain-study.css";
import { KeyConnections, KeyPermissions, needsServer } from "../src/keys/KeyPermissions";
import {
  ActionRow,
  Wizard,
  Button,
  WindowDesktop,
  Dialog,
  Field,
  EmptyState,
  Icon,
  ListDetail,
  Pane,
  Properties,
  Select,
  Stack,
  Tabs,
  Toolbar,
  WindowFrame,
} from "@strawberry/ui";

const grants = [
  { app: "Mailbox", access: "Read and send messages", binding: "" },
  { app: "Music", access: "Read playback and history", binding: "" },
  { app: "Minecraft", access: "Read server state", binding: "Orchard server" },
  { app: "Muni", access: "Read arrivals", binding: "Home to work" },
];
const sampleApps = [
  { id: "mailbox", name: "Mailbox", scopes: ["mailbox:read", "mailbox:write"] },
  {
    id: "music",
    name: "Music",
    scopes: ["music:read", "music:write", "music:public:read"],
  },
  {
    id: "minecraft",
    name: "Minecraft",
    scopes: ["minecraft:list", "minecraft:read", "minecraft:write"],
  },
  { id: "muni", name: "Muni", scopes: ["muni:read"] },
];
const connections = {
  servers: [
    { id: "orchard", name: "Orchard server" },
    { id: "garden", name: "Garden server" },
  ],
  commutes: [
    { id: "outbound", label: "Home to work" },
    { id: "return", label: "Work to home" },
  ],
};
const initial = [
  {
    name: "Kitchen display",
    apps: ["Mailbox", "Music"],
    prefix: "kitchen",
    revoked: false,
  },
  { name: "Bedside radio", apps: ["Music"], prefix: "radio", revoked: false },
  { name: "Server monitor", apps: ["Minecraft"], prefix: "orchard", revoked: false },
  { name: "Hallway board", apps: ["Muni"], prefix: "commute", revoked: false },
  { name: "Desk button", apps: ["Mailbox"], prefix: "desk", revoked: true },
];
const designs = [
  { id: "inspector", label: "Device inspector", icon: "key" },
  { id: "properties", label: "App properties", icon: "kit" },
] as const;
const roles = [
  { value: "admin", label: "Admin sample" },
  { value: "reader", label: "Reader sample" },
] as const;
const keyStates = [
  { value: "active", label: "Active" },
  { value: "revoked", label: "Revoked" },
] as const;
const pages = [
  { value: "general", label: "General" },
  { value: "access", label: "Access" },
] as const;

type Device = (typeof initial)[number] & {
  scopes?: string[];
  server?: string;
  commutes?: string[];
};

type Design = (typeof designs)[number]["id"];

function Identity({ device }: { device: Device }) {
  return (
    <Toolbar label="Selected device">
      <Icon name="key" />
      <h2>{device.name}</h2>
    </Toolbar>
  );
}

function General({ device }: { device: Device }) {
  return (
    <Properties
      items={[
        { label: "Status", value: device.revoked ? "Revoked" : "Active" },
        { label: "Expires", value: "After 90 days" },
        { label: "Key prefix", value: <code>demo_{device.prefix}…</code> },
      ]}
    />
  );
}

function PermissionList({ device }: { device: Device }) {
  return <Properties items={accessDetails(device)} />;
}

function accessDetails(device: Pick<Device, "apps" | "scopes" | "commutes" | "server">) {
  if (!device.scopes) {
    return grants
      .filter((g) => device.apps.includes(g.app))
      .map((g) => ({
        label: g.app,
        value: [g.access, g.binding].filter(Boolean).join(" · "),
      }));
  }

  return sampleApps
    .filter((app) => device.apps.includes(app.name))
    .map((app) => {
      const permissions = app.scopes.filter((scope) => device.scopes?.includes(scope));
      const resources: string[] = [];

      if (app.id === "minecraft" && device.server) {
        resources.push(
          ...connections.servers.filter((s) => s.id === device.server).map((s) => s.name),
        );
      }

      if (app.id === "muni") {
        resources.push(
          ...connections.commutes
            .filter((c) => device.commutes?.includes(c.id))
            .map((c) => c.label),
        );
      }

      return { label: app.name, value: [...permissions, ...resources].join(" · ") };
    });
}

type Role = "admin" | "reader";
type CompleteKey = (device: Device) => void;

function KeyWizard({
  role,
  complete,
  cancel,
}: {
  role: Role;
  complete: CompleteKey;
  cancel: () => void;
}) {
  const [name, setName] = useState("");
  const [scopes, setScopes] = useState<string[]>([]);
  const [server, setServer] = useState("");
  const [commutes, setCommutes] = useState<string[]>([]);
  const [issued, setIssued] = useState<Device | null>(null);
  const available =
    role === "admin" ? sampleApps : sampleApps.filter((app) => app.id === "mailbox");
  const bound = needsServer(scopes);
  const muni = scopes.includes("muni:read");
  const grant = {
    apps: available
      .filter((app) => app.scopes.some((scope) => scopes.includes(scope)))
      .map((app) => app.name),
    scopes,
    server: bound ? server : undefined,
    commutes: muni ? commutes : [],
  };

  function create() {
    const device = {
      name: name.trim(),
      ...grant,
      prefix: "sample" + crypto.randomUUID().slice(0, 8),
      revoked: false,
    };
    complete(device);
    setIssued(device);
  }

  return (
    <Wizard
      title="New key wizard"
      result={
        issued
          ? {
              title: "Your new key",
              content: (
                <Stack>
                  <p>Copy the sample key for {issued.name} before finishing.</p>
                  <code>demo_{issued.prefix}_example_only</code>
                </Stack>
              ),
              onDone: cancel,
            }
          : undefined
      }
      finishLabel="Create sample key"
      onFinish={create}
      onCancel={cancel}
      steps={[
        {
          id: "device",
          label: "Device",
          title: "Name the device",
          valid: Boolean(name.trim()),
          content: <Field label="Device name" value={name} onChange={setName} />,
        },
        {
          id: "access",
          label: "App access",
          title: "Choose app access",
          valid: scopes.length > 0,
          content: (
            <KeyPermissions apps={available} scopes={scopes} setScopes={setScopes} />
          ),
        },
        ...(bound || muni
          ? [
              {
                id: "bindings",
                label: "Connections",
                title: "Choose connections",
                valid: (!bound || server !== "") && (!muni || commutes.length > 0),
                content: (
                  <KeyConnections
                    catalogue={connections}
                    scopes={scopes}
                    server={server}
                    setServer={setServer}
                    commutes={commutes}
                    setCommutes={setCommutes}
                  />
                ),
              },
            ]
          : []),
        {
          id: "review",
          label: "Review",
          title: "Review device access",
          content: (
            <Properties
              items={[
                { label: "Device", value: name.trim() },
                { label: "Expires", value: "After 90 days" },
                ...accessDetails(grant),
              ]}
            />
          ),
        },
      ]}
    />
  );
}

function StudyWindow({
  design,
  role,
  openWizard,
}: {
  design: Design;
  role: Role;
  openWizard: (complete: CompleteKey) => void;
}) {
  const [devices, setDevices] = useState<Device[]>(() =>
    role === "admin"
      ? initial
      : initial
          .filter((d) => d.apps.includes("Mailbox"))
          .map((d) => ({ ...d, apps: ["Mailbox"] })),
  );
  const [app, setApp] = useState("Mailbox");
  const [selected, setSelected] = useState(0);
  const [tab, setTab] = useState<"general" | "access">("general");
  const [keyState, setKeyState] = useState<"active" | "revoked">("active");
  const [confirm, setConfirm] = useState(false);
  const available = role === "admin" ? grants : grants.slice(0, 1);
  const options = available.map((g) => ({ value: g.app, label: g.app }));
  const matches = devices
    .map((d, i) => ({ d, i }))
    .filter(({ d }) =>
      design === "inspector"
        ? d.revoked === (keyState === "revoked")
        : d.apps.includes(app),
    );
  const index = matches.find((row) => row.i === selected)?.i ?? matches[0]?.i;
  const device = devices[index ?? -1];

  function revoke() {
    setDevices(devices.map((d, i) => (i === index ? { ...d, revoked: true } : d)));
    setSelected(index ?? 0);
    setKeyState("revoked");
    setConfirm(false);
  }

  const newKey = {
    label: "New key…",
    opens: "wizard" as const,
    run: () =>
      openWizard((device) => {
        setDevices((current) => [...current, device]);
        setSelected(devices.length);
        setKeyState("active");
        setApp(device.apps[0] ?? "Mailbox");
      }),
  };
  const revokeCommand = device && !device.revoked && (
    <ActionRow>
      <Button onClick={() => setConfirm(true)}>Revoke key…</Button>
    </ActionRow>
  );

  return (
    <WindowFrame title="Keychain" size={design === "inspector" ? "wide" : "application"}>
      {design === "inspector" ? (
        <Tabs
          command={newKey}
          label="Key status"
          options={keyStates}
          value={keyState}
          onChange={setKeyState}
        >
          {device ? (
            <ListDetail
              label="Devices"
              selected={String(index)}
              onSelect={(id) => setSelected(Number(id))}
              items={matches.map(({ d, i }) => ({
                id: String(i),
                title: d.name,
                preview: d.apps.join(" · "),
              }))}
            >
              <Identity device={device} />
              <General device={device} />
              <h3>App access</h3>
              <PermissionList device={device} />
              {revokeCommand}
            </ListDetail>
          ) : (
            <Pane>
              <Stack>
                <EmptyState>
                  {keyState === "active" ? "No active keys." : "No revoked keys."}
                </EmptyState>
                {revokeCommand}
              </Stack>
            </Pane>
          )}
        </Tabs>
      ) : (
        <>
          <Pane>
            <Stack spacing="controls">
              <Toolbar label="App and device">
                <Select label="App" options={options} value={app} onChange={setApp} />
                {matches.length > 0 && (
                  <Select
                    label="Device"
                    value={String(index)}
                    options={matches.map(({ d, i }) => ({
                      label: d.name,
                      value: String(i),
                    }))}
                    onChange={(id) => setSelected(Number(id))}
                  />
                )}
              </Toolbar>
            </Stack>
          </Pane>
          <Tabs
            command={newKey}
            label="Device properties"
            options={pages}
            value={tab}
            onChange={setTab}
          >
            <Pane>
              <Stack>
                {device ? (
                  <>
                    <Identity device={device} />
                    {tab === "general" ? (
                      <General device={device} />
                    ) : (
                      <PermissionList device={device} />
                    )}
                  </>
                ) : (
                  <EmptyState>No keys for this app.</EmptyState>
                )}
                {revokeCommand}
              </Stack>
            </Pane>
          </Tabs>
        </>
      )}
      {confirm && device && (
        <Dialog
          title={"Revoke " + device.name + "?"}
          message="This sample device will lose access to all its apps."
          confirmLabel="Revoke key"
          onCancel={() => setConfirm(false)}
          onConfirm={revoke}
        />
      )}
    </WindowFrame>
  );
}

const filterStyles = [
  { value: "folders", label: "Folder tabs" },
  { value: "underline", label: "Underlined labels" },
  { value: "segmented", label: "Segments" },
] as const;

export function KeychainStudy() {
  const [design, setDesign] = useState<Design | "wizard" | null>(() =>
    new URLSearchParams(location.search).get("design") === "properties"
      ? "properties"
      : "inspector",
  );
  const [role, setRole] = useState<"admin" | "reader">("admin");

  const [task, setTask] = useState<{
    owner: Design;
    complete: CompleteKey;
    opener: Element | null;
  } | null>(null);

  function dismissWizard() {
    if (!task) {
      return;
    }

    setDesign(task.owner);
    setTask(null);
    const opener = task.opener;

    if (opener instanceof HTMLElement) {
      requestAnimationFrame(() => opener.focus());
    }
  }

  const [filterStyle, setFilterStyle] = useState(() => {
    const requested = new URLSearchParams(location.search).get("filters");

    return filterStyles.find((style) => style.value === requested)?.value ?? "folders";
  });

  return (
    <div data-filter-study={filterStyle}>
      <WindowDesktop
        apps={[
          ...designs.map((d) => ({
            ...d,
            content: (
              <StudyWindow
                key={role}
                role={role}
                design={d.id}
                openWizard={(complete) => {
                  if (!task) {
                    setTask({ owner: d.id, complete, opener: document.activeElement });
                  }

                  setDesign("wizard");
                }}
              />
            ),
          })),
          ...(task
            ? [
                {
                  id: "wizard" as const,
                  label: "New key wizard",
                  icon: "wand" as const,
                  content: (
                    <KeyWizard
                      role={role}
                      complete={task.complete}
                      cancel={dismissWizard}
                    />
                  ),
                },
              ]
            : []),
        ]}
        current={design}
        onActivate={setDesign}
        accessory={
          <Toolbar label="Design review">
            <Select
              label="Filter style"
              options={filterStyles}
              value={filterStyle}
              onChange={setFilterStyle}
            />
            <Select
              label="Preview account"
              options={roles}
              value={role}
              onChange={(value) => {
                if (task) {
                  dismissWizard();
                }

                setRole(value);
              }}
            />
          </Toolbar>
        }
      />
    </div>
  );
}
