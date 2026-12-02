export const base = import.meta.env.DEV
  ? "/admin/api"
  : "https://jam.matteing.com/admin/api";

export type Session = {
  user: { id: string; username: string; role: string } | null;
  apps: string[];
  csrf: string;
  expires_at: string | null;
};

export class RequestError extends Error {
  constructor(readonly status: number) {
    super(
      status === 401
        ? "Please log on again."
        : status === 429
          ? "Too many attempts. Try again shortly."
          : "Strawberry could not complete the request.",
    );
  }
}

export async function request<T>(
  path: string,
  init: RequestInit = {},
): Promise<T> {
  const response = await fetch(base + path, {
    ...init,
    credentials: "include",
    cache: "no-store",
  });
  if (!response.ok) throw new RequestError(response.status);
  return response.status === 204 ? (undefined as T) : response.json();
}

export function mutation(
  method: string,
  csrf: string,
  body?: object,
): RequestInit {
  return {
    method,
    headers: {
      "x-csrf-token": csrf,
      ...(body && { "content-type": "application/json" }),
    },
    body: body && JSON.stringify(body),
  };
}
