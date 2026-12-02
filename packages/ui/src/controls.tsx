import { useId, type ReactNode } from "react";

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

type FieldProps = {
  label: string;
  value: string;
  onChange: (value: string) => void;
  type?: "text" | "password";
  autoComplete?: string;
  required?: boolean;
  disabled?: boolean;
  error?: string;
};

export function Field({
  label,
  value,
  onChange,
  type = "text",
  autoComplete,
  required,
  disabled,
  error,
}: FieldProps) {
  const id = useId();
  return (
    <div className="jam-field">
      <label htmlFor={id}>{label}</label>
      <input
        id={id}
        type={type}
        value={value}
        onChange={(e) => onChange(e.target.value)}
        autoComplete={autoComplete}
        required={required}
        disabled={disabled}
        aria-invalid={error ? true : undefined}
        aria-describedby={error ? id + "-error" : undefined}
      />
      {error && (
        <span id={id + "-error"} className="jam-error">
          {error}
        </span>
      )}
    </div>
  );
}

export type Choice<T extends string = string> = { value: T; label: string };
type ChoiceProps<T extends string> = {
  label: string;
  options: readonly Choice<T>[];
  value: T;
  onChange: (value: T) => void;
};

export function Select<T extends string>({
  label,
  options,
  value,
  onChange,
}: ChoiceProps<T>) {
  const id = useId();
  return (
    <div className="jam-field">
      <label htmlFor={id}>{label}</label>
      <select
        id={id}
        value={value}
        onChange={(e) => {
          const option = options[e.target.selectedIndex];
          if (option) onChange(option.value);
        }}
      >
        {options.map((o) => (
          <option key={o.value} value={o.value}>
            {o.label}
          </option>
        ))}
      </select>
    </div>
  );
}

export function Checkbox({
  label,
  checked,
  onChange,
}: {
  label: string;
  checked: boolean;
  onChange: (checked: boolean) => void;
}) {
  return (
    <label className="jam-checkbox">
      <input
        type="checkbox"
        checked={checked}
        onChange={(e) => onChange(e.target.checked)}
      />
      {label}
    </label>
  );
}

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

export function Table({
  caption,
  columns,
  rows,
}: {
  caption: string;
  columns: readonly string[];
  rows: readonly { id: string; cells: readonly ReactNode[] }[];
}) {
  return (
    <div className="jam-table-scroll">
      <table className="jam-table">
        <caption>{caption}</caption>
        <thead>
          <tr>
            {columns.map((c) => (
              <th key={c} scope="col">
                {c}
              </th>
            ))}
          </tr>
        </thead>
        <tbody>
          {rows.map((r) => (
            <tr key={r.id}>
              {r.cells.map((c, i) => (
                <td key={i}>{c}</td>
              ))}
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}
