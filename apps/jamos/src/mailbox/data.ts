import * as z from "zod/mini";
import { readJson, write } from "../api";
import type { Folder } from "../route";

const message = z.object({
  id: z.string(),
  phrase_text: z.string(),
  sent_at: z.string(),
  read_at: z.nullable(z.string()),
  sender_id: z.string(),
  recipient_id: z.string(),
});
const page = z.object({
  data: z.array(message),
  next_cursor: z.nullable(z.string()),
});
const receipt = z.object({ read_at: z.string() });
export type Message = z.infer<typeof message>;
export type MessagePage = z.infer<typeof page>;
const messages = "/mailbox/messages";

export function folderUrl(folder: Folder, cursor: string | null) {
  const params = new URLSearchParams({ folder });
  if (cursor) params.set("cursor", cursor);
  return messages + "?" + params.toString();
}
export function messageUrl(id: string) {
  return messages + "/" + encodeURIComponent(id);
}
export async function loadPage(url: string) {
  return page.parse(await readJson(url));
}
export async function loadMessage(url: string) {
  return message.parse(await readJson(url));
}
export async function markRead(id: string, csrf: string, signal?: AbortSignal) {
  const response = await write(
    messageUrl(id) + "/read",
    "PUT",
    csrf,
    undefined,
    signal,
  );
  return receipt.parse(await response.json());
}
