import { useId, useRef, type ReactNode } from "react";
import { Button } from "./Button";
import type { Choice } from "./Fields";

function nextTab(key: string, index: number, count: number) {
  switch (key) {
    case "Home":
      return 0;
    case "End":
      return count - 1;
    case "ArrowLeft":
      return (index + count - 1) % count;
    case "ArrowRight":
      return (index + 1) % count;
  }
}

export function Tabs<T extends string>({
  label,
  options,
  value,
  onChange,
  children,
  command,
}: {
  label: string;
  options: readonly Choice<T>[];
  value: T;
  onChange: (value: T) => void;
  children: ReactNode;
  command?: { opens?: "wizard"; label: string; run: () => void };
}) {
  const id = useId();
  const list = useRef<HTMLDivElement>(null);

  return (
    <>
      <div className="jam-tab-strip">
        <div className="jam-tabs" role="tablist" ref={list} aria-label={label}>
          {options.map((option, index) => (
            <button
              type="button"
              key={option.value}
              role="tab"
              id={id + option.value}
              aria-controls={id + "-panel"}
              tabIndex={option.value === value ? 0 : -1}
              aria-selected={option.value === value}
              onClick={() => onChange(option.value)}
              onKeyDown={(e) => {
                const next = nextTab(e.key, index, options.length);

                if (next === undefined) {
                  return;
                }

                const nextOption = options[next];

                if (!nextOption) {
                  return;
                }

                e.preventDefault();
                onChange(nextOption.value);
                list.current?.querySelectorAll("button")[next]?.focus();
              }}
            >
              {option.label}
            </button>
          ))}
        </div>
        {command && (
          <Button opens={command.opens} onClick={command.run}>
            {command.label}
          </Button>
        )}
      </div>
      <div id={id + "-panel"} role="tabpanel" tabIndex={0} aria-labelledby={id + value}>
        {children}
      </div>
    </>
  );
}
