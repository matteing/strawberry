import { Checkbox, Select, Stack } from "@strawberry/ui";
import type { Catalogue } from "./data";

export function needsServer(scopes: string[]) {
  return scopes.includes("minecraft:read") || scopes.includes("minecraft:write");
}

function toggle(values: string[], value: string, checked: boolean) {
  return checked ? [...values, value] : values.filter((item) => item !== value);
}

export function KeyPermissions({
  apps,
  scopes,
  setScopes,
}: {
  apps: Catalogue["apps"];
  scopes: string[];
  setScopes: (scopes: string[]) => void;
}) {
  return (
    <Stack spacing="controls">
      {" "}
      {apps.map((app) => (
        <fieldset key={app.id}>
          <legend>{app.name}</legend>
          <Stack spacing="controls">
            {app.scopes.map((scope) => (
              <Checkbox
                key={scope}
                label={scope}
                checked={scopes.includes(scope)}
                onChange={(checked) => setScopes(toggle(scopes, scope, checked))}
              />
            ))}
          </Stack>
        </fieldset>
      ))}
    </Stack>
  );
}

export function KeyConnections({
  catalogue,
  scopes,
  server,
  setServer,
  commutes,
  setCommutes,
}: {
  catalogue: Pick<Catalogue, "servers" | "commutes">;
  scopes: string[];
  server: string;
  setServer: (id: string) => void;
  commutes: string[];
  setCommutes: (ids: string[]) => void;
}) {
  return (
    <Stack spacing="controls">
      {" "}
      {needsServer(scopes) && (
        <Select
          label="Minecraft server"
          options={[
            { value: "", label: "Choose a server" },
            ...catalogue.servers.map((item) => ({
              value: item.id,
              label: item.name,
            })),
          ]}
          value={server}
          onChange={setServer}
        />
      )}
      {scopes.includes("muni:read") && (
        <fieldset>
          <legend>Commutes</legend>
          <Stack spacing="controls">
            {catalogue.commutes.length === 0 && <p>No commutes available.</p>}
            {catalogue.commutes.map((item) => (
              <Checkbox
                key={item.id}
                label={item.label}
                checked={commutes.includes(item.id)}
                onChange={(checked) => setCommutes(toggle(commutes, item.id, checked))}
              />
            ))}
          </Stack>
        </fieldset>
      )}
    </Stack>
  );
}
