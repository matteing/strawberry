import { z } from "zod";
import coast from "../../gallery/assets/coast-postcard.svg";

const track = z.object({
  name: z.string(),
  artist: z.string().nullish(),
  album: z.string().nullish(),
  artwork_url: z.string().nullish(),
});
const leg = z.object({
  route: z.string(),
  direction: z.string(),
  stop: z.string(),
  status: z.string(),
  arrivals: z.array(z.object({ predicted_at: z.string() })),
});
const server = z.object({
  id: z.string(),
  name: z.string(),
  status: z.string(),
  received_at: z.string().nullable(),
  stats: z
    .object({
      online: z.number(),
      capacity: z.number(),
      tps: z.number(),
      world_time: z.number(),
    })
    .nullable(),
});
const job = z.object({
  id: z.string(),
  worker: z.string(),
  queue: z.string(),
  state: z.string(),
  attempt: z.number(),
  at: z.string(),
});
export const music = z.object({
  status: z.string(),
  current: track.nullable(),
  recent: z.array(track),
});
export const muni = z.object({
  boards: z.array(z.object({ label: z.string(), legs: z.array(leg) })),
});
export const minecraft = z.object({ servers: z.array(server) });
export const tasks = z.object({
  jobs: z.array(job),
  queues: z.array(z.object({ queue: z.string(), state: z.string(), count: z.number() })),
  minutes: z.array(z.number()).length(12),
});
export const sampleTime = Date.UTC(2026, 6, 1, 19, 30);
const at = (min: number) => new Date(sampleTime + min * 60000).toISOString();
const first = {
  name: "Last Ferry",
  album: "Coastal Afternoons",
  artist: "Strawberry FM",
  artwork_url: coast,
};
export const samples = {
  music: {
    status: "healthy",
    current: first,
    recent: [
      first,
      {
        name: "Night Service",
        album: "After the Last Train",
        artist: "The Switchboards",
      },
    ],
  },
  muni: {
    boards: [
      {
        label: "To work",
        legs: [
          {
            route: "N Judah",
            direction: "Caltrain",
            stop: "Judah & 9th Ave",
            status: "live",
            arrivals: [{ predicted_at: at(4) }, { predicted_at: at(13) }],
          },
        ],
      },
      {
        label: "To home",
        legs: [
          {
            route: "N Judah",
            direction: "Ocean Beach",
            stop: "4th & King",
            status: "live",
            arrivals: [{ predicted_at: at(2) }, { predicted_at: at(11) }],
          },
        ],
      },
    ],
  },
  minecraft: {
    servers: [
      {
        id: "orchard",
        name: "Orchard",
        status: "live",
        received_at: at(0),
        stats: { online: 6, capacity: 20, tps: 19.9, world_time: 7600 },
      },
      {
        id: "greenhouse",
        name: "Greenhouse",
        status: "waiting",
        received_at: null,
        stats: null,
      },
    ],
  },
  tasks: {
    jobs: [
      {
        id: "128",
        worker: "Strawberry.Music.PollAccount",
        queue: "music",
        state: "executing",
        attempt: 1,
        at: at(0),
      },
      {
        id: "127",
        worker: "Strawberry.Music.RepairPolls",
        queue: "maintenance",
        state: "completed",
        attempt: 1,
        at: at(-1),
      },
      {
        id: "126",
        worker: "Strawberry.Music.PollAccount",
        queue: "music",
        state: "retryable",
        attempt: 2,
        at: at(-2),
      },
    ],
    queues: [
      { queue: "music", state: "executing", count: 1 },
      { queue: "music", state: "retryable", count: 1 },
      { queue: "maintenance", state: "completed", count: 8 },
    ],
    minutes: [1, 3, 0, 2, 5, 2, 1, 4, 3, 1, 2, 1],
  },
};
