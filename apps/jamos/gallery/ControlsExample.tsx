import { useState } from "react";
import {
  Stack,
  Select,
  Field,
  Checkbox,
  Toolbar,
  Button,
  Menu,
} from "@strawberry/ui";

const states = [
  { value: "ready", label: "Ready" },
  { value: "pending", label: "Pending" },
  { value: "disabled", label: "Disabled" },
  { value: "error", label: "Validation error" },
] as const;
export function ControlsExample() {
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
