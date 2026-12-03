import * as z from "zod/mini";
import { readJson, write } from "../api";

const key = z.object({
  id: z.string(),
  label: z.string(),
  prefix: z.string(),
  scopes: z.array(z.string()),
  expires_at: z.nullable(z.string()),
  revoked_at: z.nullable(z.string()),
  minecraft_server_id: z.nullable(z.string()),
});
const catalogue = z.object({
  keys: z.array(key),
  apps: z.array(
    z.object({ id: z.string(), name: z.string(), scopes: z.array(z.string()) }),
  ),
  metric_hosts: z.optional(
    z.array(z.object({ id: z.string(), namespace: z.string(), name: z.string() })),
  ),
  servers: z.array(z.object({ id: z.string(), name: z.string() })),
  commutes: z.array(z.object({ id: z.string(), label: z.string() })),
});
export type Catalogue = z.infer<typeof catalogue>;
export type DeviceKey = z.infer<typeof key>;

export async function loadKeys() {
  return catalogue.parse(await readJson("/keys"));
}

export async function issue(
  csrf: string,
  grant: {
    label: string;
    scopes: string[];
    lifetime: string;
    metric_host_id?: string;
    server_id: string | null;
    commute_ids: string[];
  },
) {
  const result = await write("/keys", "POST", csrf, grant);

  return z.object({ secret: z.string() }).parse(await result.json()).secret;
}

export function revoke(csrf: string, id: string) {
  return write("/keys/" + encodeURIComponent(id), "DELETE", csrf);
}
