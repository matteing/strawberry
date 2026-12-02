import { Stack, Table } from "@strawberry/ui";

export function Guidelines() {
  return (
    <Stack>
      <h2>Interface guidelines</h2>
      <p>
        Use one title per window. Keep the action beside the thing it changes. Give
        supporting text a job: explain an action, its consequence, or the next step.
      </p>
      <a href="?study=layouts">Open layout samples</a>
      <Table
        caption="Spacing"
        columns={["Use", "Distance"]}
        rows={[
          { id: "label", cells: ["Label to control", "4 px"] },
          { id: "controls", cells: ["Related controls", "8 px"] },
          { id: "sections", cells: ["Form sections", "16 px"] },
          { id: "pane", cells: ["App content inset", "24 px"] },
        ]}
      />
      <p>
        Reserve the ink outline for the default action. Name destructive actions and focus
        Cancel when confirmation opens.
      </p>
    </Stack>
  );
}
