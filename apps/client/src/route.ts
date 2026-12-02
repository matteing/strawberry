import { useSyncExternalStore } from "react";

export type Folder = "inbox" | "sent";
export type MailboxRoute = {
  kind: "mailbox";
  folder: Folder;
  messageId: string | null;
};
type Route = MailboxRoute | { kind: "launcher" } | { kind: "missing" };

export function parseRoute(path: string): Route {
  if (path === "/") {
    return { kind: "launcher" };
  }

  const [, app, folder = "inbox", messageId, ...rest] = path
    .replace(/\/$/, "")
    .split("/");

  if (app !== "mailbox" || (folder !== "inbox" && folder !== "sent") || rest.length) {
    return { kind: "missing" };
  }

  return { kind: "mailbox", folder, messageId: messageId ?? null };
}

function subscribe(onChange: () => void) {
  window.addEventListener("popstate", onChange);

  return () => window.removeEventListener("popstate", onChange);
}

const pathname = () => window.location.pathname;

export function useRoute() {
  return parseRoute(useSyncExternalStore(subscribe, pathname));
}

export function navigate(path: string) {
  if (path === pathname()) {
    return;
  }

  history.pushState(null, "", path);
  window.dispatchEvent(new PopStateEvent("popstate"));
}

export function openFolder(folder: Folder) {
  navigate("/mailbox/" + folder);
}

export function openMessage(folder: Folder, id: string) {
  navigate("/mailbox/" + folder + "/" + encodeURIComponent(id));
}
