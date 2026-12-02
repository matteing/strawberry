import { useEffect, useId, useRef, type ReactNode } from "react";
import { ActionRow, Button } from "./controls";
import berry from "./assets/berry.svg";
import key from "./assets/key.svg";
import keyring from "./assets/keyring.svg";
import mail from "./assets/mail.svg";
import kit from "./assets/kit.svg";

const images = { berry, key, keyring, mail, kit };
export type IconName = keyof typeof images;
export function Icon({ name }: { name: IconName }) {
  return (
    <img className="jam-icon" src={images[name]} alt="" draggable={false} />
  );
}

export function Desktop<T extends string>({
  children,
  apps,
  current,
  onLaunch,
  clock,
}: {
  children: ReactNode;
  apps: readonly { id: T; label: string; icon: IconName }[];
  current: T;
  onLaunch: (app: T) => void;
  clock: string;
}) {
  return (
    <div className="jam-desktop">
      <header className="jam-top">
        <b>
          <Icon name="berry" />
          JamOS
        </b>
        <time>{clock}</time>
      </header>
      <main className="jam-stage">{children}</main>
      <nav className="jam-shelf" aria-label="Applications">
        {apps.map((app) => (
          <button
            type="button"
            key={app.id}
            aria-current={current === app.id ? true : undefined}
            onClick={() => onLaunch(app.id)}
          >
            <Icon name={app.icon} />
            {app.label}
          </button>
        ))}
      </nav>
    </div>
  );
}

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

export function FormPanel({
  illustration,
  instruction,
  onSubmit,
  children,
  action,
}: {
  illustration: IconName;
  instruction: string;
  onSubmit: () => void;
  children: ReactNode;
  action: ReactNode;
}) {
  return (
    <form
      className="jam-form"
      onSubmit={(e) => {
        e.preventDefault();
        onSubmit();
      }}
    >
      <div className="jam-illustration">
        <Icon name={illustration} />
      </div>
      <div className="jam-form-body">
        <p>{instruction}</p>
        <div className="jam-form-fields">{children}</div>
        <ActionRow>{action}</ActionRow>
      </div>
    </form>
  );
}

export function Dialog({
  title,
  message,
  confirmLabel,
  onCancel,
  onConfirm,
}: {
  title: string;
  message: string;
  confirmLabel: string;
  onCancel: () => void;
  onConfirm: () => void;
}) {
  const ref = useRef<HTMLDialogElement>(null);
  const id = useId();
  useEffect(() => {
    const dialog = ref.current!;
    const opener = document.activeElement;
    dialog.showModal();
    dialog.querySelector("button")?.focus();
    return () => {
      dialog.close();
      if (opener instanceof HTMLElement && opener.isConnected) opener.focus();
    };
  }, []);
  return (
    <dialog
      ref={ref}
      className="jam-dialog"
      aria-labelledby={id}
      aria-describedby={id + "-message"}
      onCancel={(e) => {
        e.preventDefault();
        onCancel();
      }}
    >
      <h2 className="jam-title" id={id}>
        {title}
      </h2>
      <Pane>
        <p id={id + "-message"}>{message}</p>
        <ActionRow>
          <Button onClick={onCancel}>Cancel</Button>
          <Button kind="destructive" onClick={onConfirm}>
            {confirmLabel}
          </Button>
        </ActionRow>
      </Pane>
    </dialog>
  );
}
