import { useId, useLayoutEffect, useRef, type ReactNode } from "react";

export function Sheet({
  title,
  children,
  onCancel,
}: {
  title: string;
  children: ReactNode;
  onCancel?: () => void;
}) {
  const panel = useRef<HTMLDivElement>(null);
  const id = useId();

  useLayoutEffect(() => {
    const el = panel.current;

    if (el && !el.closest("[inert], [hidden]")) {
      (
        el.querySelector<HTMLElement>(
          'input:not([type="hidden"]):enabled, textarea:enabled, select:enabled, button:enabled, a[href]',
        ) ?? el
      ).focus();
    }
  }, [title]);

  return (
    <div
      ref={panel}
      className="jam-sheet"
      role="dialog"
      aria-labelledby={id}
      tabIndex={-1}
      onKeyDown={(event) => {
        if (event.key === "Escape" && !event.defaultPrevented && onCancel) {
          event.preventDefault();
          event.stopPropagation();
          onCancel();
        }
      }}
    >
      <h2 id={id}>{title}</h2>
      {children}
    </div>
  );
}
