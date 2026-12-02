import type { ReactNode } from "react";

import { SplitView } from "./SplitView";

type Entry = { id: string; title: string; preview: string };

type ListProps = {
  label: string;
  items: readonly Entry[];
  selected: string | null;
  onSelect: (id: string) => void;
};

export function ItemList({ label, items, selected, onSelect }: ListProps) {
  return (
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
  );
}

export function ListDetail({ children, ...list }: ListProps & { children: ReactNode }) {
  return (
    <SplitView sidebar={<ItemList {...list} />}>
      <article className="jam-letter">{children}</article>
    </SplitView>
  );
}
