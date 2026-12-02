import { createContext, useContext, useState, type ReactNode } from "react";
import { Desktop } from "./Desktop";
import type { IconName } from "./Icon";

type Command = {
  active: boolean;
  slot: number;
  raise: () => void;
  minimize: () => void;
};

export const WindowCommands = createContext<Command | null>(null);

export function useWindowActive() {
  return useContext(WindowCommands)?.active ?? true;
}

export function WindowDesktop<T extends string>({
  apps,
  current,
  onActivate,
  onLogOff,
  accessory,
}: {
  apps: readonly {
    id: T;
    label: string;
    icon: IconName;
    content: ReactNode;
  }[];
  current: T | null;
  onActivate: (id: T | null) => void;
  onLogOff?: () => void;
  accessory?: ReactNode;
}) {
  const [open, setOpen] = useState<{ id: T; hidden: boolean }[]>([]);
  const [previous, setPrevious] = useState<T | null | undefined>(undefined);

  if (previous !== current) {
    setPrevious(current);

    if (current) {
      const other = open.filter((w) => w.id !== current);
      setOpen([...other, { id: current, hidden: false }]);
    } else {
      setOpen(open.map((w) => ({ ...w, hidden: true })));
    }
  }

  function minimize(id: T) {
    const list = open.map((w) => (w.id === id ? { ...w, hidden: true } : w));
    setOpen(list);
    const next =
      list.filter((w) => !w.hidden && apps.some((a) => a.id === w.id)).at(-1)?.id ?? null;
    onActivate(next);
    requestAnimationFrame(() => {
      const button = Array.from(
        document.querySelectorAll<HTMLButtonElement>(".jam-shelf button"),
      ).find((b) => b.dataset.app === (next ?? id));
      button?.focus();
    });
  }

  return (
    <Desktop
      apps={apps}
      current={current ?? ""}
      onLaunch={(id) => {
        if (id) {
          onActivate(id);
        }
      }}
      onLogOff={onLogOff}
    >
      {accessory && <div className="jam-workspace-accessory">{accessory}</div>}
      <div className="jam-workspace">
        {apps.map((app, slot) => {
          const index = open.findIndex((w) => w.id === app.id);
          const w = open[index];

          if (!w) {
            return null;
          }

          const raise = () => onActivate(w.id);

          return (
            <WindowCommands.Provider
              key={w.id}
              value={{
                active: current === w.id,
                slot: slot % 5,
                raise,
                minimize: () => minimize(w.id),
              }}
            >
              <div className="jam-layer" hidden={w.hidden} style={{ zIndex: index + 1 }}>
                {app.content}
              </div>
            </WindowCommands.Provider>
          );
        })}
      </div>
    </Desktop>
  );
}
