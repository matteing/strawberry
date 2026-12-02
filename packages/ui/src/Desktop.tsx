import { useEffect, useState, type ReactNode } from "react";
import { Icon, type IconName } from "./Icon";

import { Menu } from "./Menu";

function DesktopClock() {
  const [now, setNow] = useState(() => new Date());

  useEffect(() => {
    const timer = window.setInterval(() => setNow(new Date()), 30_000);

    return () => window.clearInterval(timer);
  }, []);

  return (
    <time>{now.toLocaleTimeString([], { hour: "2-digit", minute: "2-digit" })}</time>
  );
}

export function Desktop<T extends string>({
  children,
  apps,
  current,
  onLaunch,
  onLogOff,
  clock,
}: {
  children: ReactNode;
  apps: readonly { id: T; label: string; icon: IconName }[];
  current: T;
  onLaunch: (app: T) => void;
  clock?: string;
  onLogOff?: () => void;
}) {
  return (
    <div className="jam-desktop">
      <header className="jam-top">
        {onLogOff ? (
          <Menu
            label="JamOS"
            icon="berry"
            commands={[{ label: "Log off", run: onLogOff }]}
          />
        ) : (
          <b>
            <Icon name="berry" />
            JamOS
          </b>
        )}
        {clock === undefined ? <DesktopClock /> : <time>{clock}</time>}
      </header>
      <main className="jam-stage">{children}</main>
      {apps.length > 0 && (
        <nav className="jam-shelf" aria-label="Applications">
          {apps.map((app) => (
            <button
              type="button"
              key={app.id}
              data-app={app.id}
              aria-current={current === app.id ? true : undefined}
              onClick={() => onLaunch(app.id)}
            >
              <Icon name={app.icon} />
              {app.label}
            </button>
          ))}
        </nav>
      )}
    </div>
  );
}
