import type { ReactNode } from "react";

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
