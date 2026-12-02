import type { ReactNode } from "react";
import { Icon, type IconName } from "./Icon";
import { ActionRow } from "./Layout";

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
