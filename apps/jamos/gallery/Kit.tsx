import { useState } from "react";
import { WindowFrame, Tabs, Pane } from "@strawberry/ui";
import { ControlsExample } from "./ControlsExample";
import { KeysExample } from "./KeysExample";
import { Guidelines } from "./Guidelines";

const pages = [
  { value: "controls", label: "Controls" },
  { value: "keys", label: "API Keys" },
  { value: "guidelines", label: "Guidelines" },
] as const;
const specimens = {
  controls: ControlsExample,
  keys: KeysExample,
  guidelines: Guidelines,
};
export function Kit() {
  const [page, setPage] = useState<(typeof pages)[number]["value"]>("controls");
  const Specimen = specimens[page];
  return (
    <WindowFrame title="Strawberry UI Kit">
      <Tabs
        label="Interface specimens"
        options={pages}
        value={page}
        onChange={setPage}
      >
        <Pane>
          <Specimen />
        </Pane>
      </Tabs>
    </WindowFrame>
  );
}
