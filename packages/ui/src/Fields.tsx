import { useId } from "react";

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

          if (option) {
            onChange(option.value);
          }
        }}
      >
        {options.map((option) => (
          <option key={option.value} value={option.value}>
            {option.label}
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

export function FileField({
  label,
  accept,
  onChange,
}: {
  label: string;
  accept: string;
  onChange: (file: File | null) => void;
}) {
  const id = useId();

  return (
    <div className="jam-field">
      <label htmlFor={id}>{label}</label>
      <input
        id={id}
        type="file"
        accept={accept}
        required
        onChange={(event) => onChange(event.currentTarget.files?.[0] ?? null)}
      />
    </div>
  );
}
