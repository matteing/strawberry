import { useState } from "react";
import { WindowFrame, FormPanel, Button, Field } from "@strawberry/ui";

export function LoginExample({ enter }: { enter: () => void }) {
  const [name, setName] = useState("guest");
  const [password, setPassword] = useState("sample");
  const [attempted, setAttempted] = useState(false);

  return (
    <WindowFrame title="Welcome to JamOS" size="compact">
      <FormPanel
        illustration="keyring"
        instruction="Enter your user name to log on."
        onSubmit={() => {
          setAttempted(true);

          if (name.trim() && password) {
            enter();
          }
        }}
        action={
          <Button kind="default" type="submit">
            Log on
          </Button>
        }
      >
        <Field
          label="User name"
          value={name}
          onChange={setName}
          autoComplete="off"
          error={attempted && !name.trim() ? "Enter a user name." : undefined}
        />
        <Field
          label="Password"
          type="password"
          value={password}
          onChange={setPassword}
          autoComplete="off"
          error={attempted && !password ? "Enter a password." : undefined}
        />
      </FormPanel>
    </WindowFrame>
  );
}
