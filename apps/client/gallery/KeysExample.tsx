import { useState, useRef, useEffect } from "react";
import { Stack, EmptyState, ActionRow, Button, Table, Dialog } from "@strawberry/ui";

export function KeysExample() {
  const [confirm, setConfirm] = useState(false);
  const [revoked, setRevoked] = useState(false);
  const status = useRef<HTMLParagraphElement>(null);

  useEffect(() => {
    if (revoked) {
      status.current?.focus();
    }
  }, [revoked]);

  return (
    <Stack>
      {revoked ? (
        <>
          <p role="status" tabIndex={-1} ref={status}>
            Desk display key revoked.
          </p>
          <EmptyState>No active device keys.</EmptyState>
          <ActionRow>
            <Button onClick={() => setRevoked(false)}>Restore example</Button>
          </ActionRow>
        </>
      ) : (
        <Table
          caption="Device keys"
          columns={["Device", "Access", "Action"]}
          rows={[
            {
              id: "desk",
              cells: [
                "Desk display",
                "Mailbox",
                <Button onClick={() => setConfirm(true)}>Revoke key…</Button>,
              ],
            },
          ]}
        />
      )}
      {confirm && (
        <Dialog
          title="Revoke Desk display?"
          message="This device will lose access to Mailbox."
          confirmLabel="Revoke key"
          onCancel={() => setConfirm(false)}
          onConfirm={() => {
            setConfirm(false);
            setRevoked(true);
          }}
        />
      )}
    </Stack>
  );
}
