import { useId, type ReactNode } from "react";

export function WindowFrame({
  title,
  size = "application",
  children,
}: {
  title: string;
  size?: "application" | "compact";
  children: ReactNode;
}) {
  const id = useId();

  return (
    <section className="jam-window" data-size={size} aria-labelledby={id}>
      <h1 className="jam-title" id={id}>
        {title}
      </h1>
      {children}
    </section>
  );
}

export function Pane({ children }: { children: ReactNode }) {
  return <div className="jam-pane">{children}</div>;
}
