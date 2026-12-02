import { Icon } from "./Icon";

type ButtonProps = {
  children: string;
  kind?: "standard" | "default" | "destructive";
  type?: "button" | "submit";
  disabled?: boolean;
  pending?: boolean;
  opens?: "wizard";
  onClick?: () => void;
};

export function Button({
  children,
  kind = "standard",
  type = "button",
  disabled,
  pending,
  onClick,
  opens,
}: ButtonProps) {
  return (
    <button
      className="jam-button"
      data-kind={kind}
      type={type}
      disabled={disabled || pending}
      aria-busy={pending || undefined}
      onClick={onClick}
    >
      {opens === "wizard" && <Icon name="wand" />}
      {children}
    </button>
  );
}
