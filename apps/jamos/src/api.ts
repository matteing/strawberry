export const apiBase = import.meta.env.DEV
  ? "/admin/api"
  : "https://jam.matteing.com/admin/api";

export class RequestError extends Error {
  constructor(readonly status: number) {
    super("Strawberry returned HTTP " + status);
  }
}

async function send(path: string, init?: RequestInit) {
  const response = await fetch(apiBase + path, {
    ...init,
    credentials: "include",
    cache: "no-store",
  });

  if (!response.ok) {
    throw new RequestError(response.status);
  }

  return response;
}

export async function readJson(path: string): Promise<unknown> {
  return (await send(path)).json() as Promise<unknown>;
}

export function write(
  path: string,
  method: "POST" | "PUT" | "DELETE",
  csrf: string,
  body?: object,
  signal?: AbortSignal,
) {
  const headers = new Headers({ "x-csrf-token": csrf });

  if (body) {
    headers.set("content-type", "application/json");
  }

  return send(path, { method, headers, signal, body: body && JSON.stringify(body) });
}
