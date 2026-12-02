import { useEffect, useRef } from "react";

import { Icon, type IconName } from "./Icon";

// A native disclosure keeps every command reachable with Tab.
export function Menu({
  label,
  commands,
  icon,
}: {
  label: string;
  icon?: IconName;
  commands: readonly { label: string; run: () => void }[];
}) {
  const menu = useRef<HTMLDetailsElement>(null);

  function close() {
    if (menu.current) {
      menu.current.open = false;
      menu.current.querySelector("summary")?.focus();
    }
  }

  useEffect(() => {
    function outside(e: PointerEvent) {
      if (menu.current && e.target instanceof Node && !menu.current.contains(e.target)) {
        menu.current.open = false;
      }
    }

    document.addEventListener("pointerdown", outside);

    return () => document.removeEventListener("pointerdown", outside);
  }, []);

  return (
    <details
      className="jam-menu"
      ref={menu}
      onBlur={(e) => {
        if (!e.currentTarget.contains(e.relatedTarget)) {
          e.currentTarget.open = false;
        }
      }}
      onKeyDown={(e) => {
        if (e.key === "Escape" && menu.current?.open) {
          e.preventDefault();
          close();
        }
      }}
    >
      <summary>
        {icon && <Icon name={icon} />}
        {label}
      </summary>
      <div>
        {commands.map((command) => (
          <button
            type="button"
            key={command.label}
            onClick={() => {
              close();
              command.run();
            }}
          >
            {command.label}
          </button>
        ))}
      </div>
    </details>
  );
}
