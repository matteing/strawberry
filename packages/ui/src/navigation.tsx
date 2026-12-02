import { useEffect, useId, useRef, type ReactNode } from "react";
import type { Choice } from "./controls";

export function Tabs<T extends string>({
  label,
  options,
  value,
  onChange,
  children,
}: {
  label: string;
  options: readonly Choice<T>[];
  value: T;
  onChange: (value: T) => void;
  children: ReactNode;
}) {
  const id = useId();
  const list = useRef<HTMLDivElement>(null);
  return (
    <>
      <div className="jam-tabs" role="tablist" ref={list} aria-label={label}>
        {options.map((o, i) => (
          <button
            type="button"
            key={o.value}
            role="tab"
            id={id + o.value}
            aria-controls={id + "-panel"}
            tabIndex={o.value === value ? 0 : -1}
            aria-selected={o.value === value}
            onClick={() => onChange(o.value)}
            onKeyDown={(e) => {
              const positions: Record<string, number> = {
                ArrowRight: (i + 1) % options.length,
                ArrowLeft: (i + options.length - 1) % options.length,
                Home: 0,
                End: options.length - 1,
              };
              const next = positions[e.key];
              if (next === undefined) return;
              e.preventDefault();
              onChange(options[next].value);
              list.current?.querySelectorAll("button")[next]?.focus();
            }}
          >
            {o.label}
          </button>
        ))}
      </div>
      <div
        id={id + "-panel"}
        role="tabpanel"
        tabIndex={0}
        aria-labelledby={id + value}
      >
        {children}
      </div>
    </>
  );
}

// A native disclosure keeps every command reachable with Tab.
export function Menu({
  label,
  commands,
}: {
  label: string;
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
      if (
        menu.current &&
        e.target instanceof Node &&
        !menu.current.contains(e.target)
      )
        menu.current.open = false;
    }
    document.addEventListener("pointerdown", outside);
    return () => document.removeEventListener("pointerdown", outside);
  }, []);
  return (
    <details
      className="jam-menu"
      ref={menu}
      onBlur={(e) => {
        if (!e.currentTarget.contains(e.relatedTarget))
          e.currentTarget.open = false;
      }}
      onKeyDown={(e) => {
        if (e.key === "Escape" && menu.current?.open) {
          e.preventDefault();
          close();
        }
      }}
    >
      <summary>{label}</summary>
      <div>
        {commands.map((c) => (
          <button
            type="button"
            key={c.label}
            onClick={() => {
              close();
              c.run();
            }}
          >
            {c.label}
          </button>
        ))}
      </div>
    </details>
  );
}

type Entry = { id: string; title: string; preview: string };
export function ListDetail({
  label,
  items,
  selected,
  onSelect,
  children,
}: {
  label: string;
  items: readonly Entry[];
  selected: string | null;
  onSelect: (id: string) => void;
  children: ReactNode;
}) {
  return (
    <div className="jam-split">
      <nav className="jam-list" aria-label={label}>
        {items.map((item) => (
          <button
            type="button"
            key={item.id}
            aria-current={item.id === selected ? true : undefined}
            onClick={() => onSelect(item.id)}
          >
            <strong>{item.title}</strong>
            <span>{item.preview}</span>
          </button>
        ))}
      </nav>
      <article className="jam-letter">{children}</article>
    </div>
  );
}
