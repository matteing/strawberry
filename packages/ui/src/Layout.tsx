import type { ReactNode } from "react";

export function ActionRow({ children }: { children: ReactNode }) {
  return <div className="jam-actions">{children}</div>;
}
export function Toolbar({
  label,
  children,
}: {
  label: string;
  children: ReactNode;
}) {
  return (
    <div className="jam-toolbar" role="group" aria-label={label}>
      {children}
    </div>
  );
}
export function Stack({
  children,
  spacing = "section",
}: {
  children: ReactNode;
  spacing?: "controls" | "section";
}) {
  return (
    <div className="jam-stack" data-spacing={spacing}>
      {children}
    </div>
  );
}
export function EmptyState({ children }: { children: string }) {
  return <p className="jam-empty">{children}</p>;
}
