type ButtonProps = {
  children: string;
  kind?: "standard" | "default" | "destructive";
  type?: "button" | "submit";
  disabled?: boolean;
  pending?: boolean;
  onClick?: () => void;
};

export function Button({
  children,
  kind = "standard",
  type = "button",
  disabled,
  pending,
  onClick,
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
      {children}
    </button>
  );
}
