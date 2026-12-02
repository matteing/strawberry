import { useEffect, useId, useRef } from "react";
import { Pane } from "./WindowFrame";
import { Button } from "./Button";
import { ActionRow } from "./Layout";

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
    const dialog = ref.current;

    if (!dialog) {
      return;
    }

    const opener = document.activeElement;
    dialog.showModal();
    dialog.querySelector("button")?.focus();

    return () => {
      dialog.close();

      if (opener instanceof HTMLElement && opener.isConnected) {
        opener.focus();
      }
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
