import { useState } from "react";
import { Toolbar, Select, WindowDesktop } from "@strawberry/ui";
import {
  monitorApps,
  MonitorWindow,
  type App,
  type Source,
} from "../src/monitors/Monitors";

export function AppStudy() {
  const [open, setOpen] = useState<App | null>(
    () =>
      monitorApps.find((a) => a.id === new URLSearchParams(location.search).get("app"))
        ?.id ?? "music",
  );
  const [source, setSource] = useState<Source>("sample");

  return (
    <WindowDesktop
      current={open}
      onActivate={setOpen}
      accessory={
        <Toolbar label="Design review">
          <Select
            label="Data"
            value={source}
            onChange={setSource}
            options={[
              { value: "sample", label: "Sample snapshot" },
              { value: "server", label: "Connected Strawberry" },
            ]}
          />
        </Toolbar>
      }
      apps={monitorApps.map(({ id, label, icon }) => ({
        id,
        label,
        icon,
        content: <MonitorWindow id={id} source={source} />,
      }))}
    />
  );
}
