import { z } from "zod";
import { apiBase, readJson } from "../api";

const path = "/music/connection";
const settings = z.object({
  status: z.string(),
  verified_at: z.string().nullable(),
  last_success_at: z.string().nullable(),
  encryption_ready: z.boolean(),
  has_key: z.boolean(),
  team_id: z.string().nullable(),
  key_id: z.string().nullable(),
  csrf: z.string(),
});
export type Settings = z.infer<typeof settings>;

export async function getSettings() {
  return settings.parse(await readJson(path));
}

export class ConnectionError extends Error {
  constructor(
    message: string,
    readonly status: number,
  ) {
    super(message);
  }
}

export async function postConnection(action: string, csrf: string, body: object) {
  const response = await fetch(apiBase + path + "/" + action, {
    method: "POST",
    credentials: "include",
    cache: "no-store",
    headers: { "Content-Type": "application/json", "X-CSRF-Token": csrf },
    body: JSON.stringify(body),
  });

  if (!response.ok) {
    const message = z
      .object({ error: z.string() })
      .safeParse(await response.json().catch(() => null));
    throw new ConnectionError(
      message.success
        ? message.data.error
        : "The connection request failed. Check your session and try again.",
      response.status,
    );
  }

  return response;
}

type TokenListener = (event: { userToken?: string }) => void;

type Player = {
  authorize(): Promise<string>;
  unauthorize(): Promise<void>;
  addEventListener(name: "userTokenDidChange", listener: TokenListener): void;
  removeEventListener(name: "userTokenDidChange", listener: TokenListener): void;
};

export async function authorize(player: Player) {
  let issued: string | undefined;
  const remember: TokenListener = ({ userToken }) => {
    if (typeof userToken === "string" && userToken.trim()) {
      issued = userToken.trim();
    }
  };

  player.addEventListener("userTokenDidChange", remember);

  try {
    return await player.authorize();
  } catch (error) {
    const message = error instanceof Error ? error.message : error;

    if (message === "Storefront Country Code error.") {
      // MusicKit checks the storefront after issuing a grant. Strawberry independently
      // verifies that grant with Apple's listening-history endpoint before saving it.
      if (issued) {
        return issued;
      }

      throw new Error(
        "Apple could not verify your storefront. Continue with Apple to try again.",
        { cause: error },
      );
    }

    if (error instanceof Error && error.name === "NotAllowedError") {
      throw new Error("Allow pop-ups for JamOS, then continue with Apple.", {
        cause: error,
      });
    }

    throw new Error("Apple did not grant access. Continue with Apple to try again.", {
      cause: error,
    });
  } finally {
    player.removeEventListener("userTokenDidChange", remember);
  }
}

type Kit = {
  configure(options: {
    developerToken: string;
    app: { name: string; build: string };
  }): Promise<unknown>;
  getInstance(): Player;
};

declare global {
  interface Window {
    MusicKit?: Kit;
  }
}
let loading: Promise<Kit> | undefined;

function loadKit() {
  if (window.MusicKit) {
    return Promise.resolve(window.MusicKit);
  }

  loading ??= new Promise<Kit>((resolve, reject) => {
    const script = document.createElement("script");

    function finish() {
      clearTimeout(timer);
      document.removeEventListener("musickitloaded", finish);
      script.onerror = null;

      if (window.MusicKit) {
        resolve(window.MusicKit);
      } else {
        script.remove();
        loading = undefined;
        reject(new Error("Apple Music could not load. Try again."));
      }
    }

    const timer = window.setTimeout(finish, 15000);
    document.addEventListener("musickitloaded", finish, { once: true });
    script.onerror = finish;
    script.src = "https://js-cdn.music.apple.com/musickit/v3/musickit.js";
    document.head.append(script);
  });

  return loading;
}

export async function prepare(csrf: string) {
  const kit = await loadKit();
  const started = performance.now();
  const response = await postConnection("begin", csrf, {});
  const attempt = z
    .object({
      nonce: z.string(),
      developer_token: z.string(),
      expires_in: z.number().positive(),
    })
    .parse(await response.json());
  await kit.configure({
    developerToken: attempt.developer_token,
    app: { name: "Strawberry", build: "0.3.0" },
  });

  return {
    player: kit.getInstance(),
    nonce: attempt.nonce,
    expires: started + attempt.expires_in * 1000,
  };
}
