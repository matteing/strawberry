import metro from "./assets/metro-strip.svg";
import world from "./assets/world-strip.svg";
import type { ReactNode } from "react";
import { Icon, type IconName } from "./Icon";

export function Instrument({
  icon,
  title,
  scene,
  children,
}: {
  icon: IconName;
  scene?: "metro" | "world";
  title: string;
  children: ReactNode;
}) {
  return (
    <section className="jam-instrument">
      <header>
        <Icon name={icon} />
        <h3>{title}</h3>
      </header>
      {scene && (
        <img
          className="jam-instrument-scene"
          src={scene === "metro" ? metro : world}
          alt=""
        />
      )}
      {children}
    </section>
  );
}

export function AlbumSleeve({
  src,
  album,
  artist,
}: {
  src?: string | null;
  album: string;
  artist: string;
}) {
  return (
    <figure className="jam-sleeve">
      {src ? <img src={src} alt={album + " artwork"} /> : <Icon name="record" />}
      <figcaption>
        <strong>{album}</strong>
        <span>{artist}</span>
      </figcaption>
    </figure>
  );
}

export function StripChart({
  values,
  label = "Completed jobs per minute",
  startLabel = "12 min ago",
  unit = "/min",
}: {
  values: (number | null)[];
  label?: string;
  startLabel?: string;
  unit?: string;
}) {
  const peak = Math.max(0, ...values.map((v) => v ?? 0));
  const scale = peak || 1;

  return (
    <figure className="jam-chart">
      <svg
        viewBox="0 0 240 60"
        preserveAspectRatio="none"
        role="img"
        aria-label={
          label + ", oldest first: " + values.map((v) => v ?? "no sample").join(", ")
        }
      >
        {[0, 1, 2, 3].map((n) => (
          <line key={n} x1="0" x2="240" y1={n * 19 + 1} y2={n * 19 + 1} />
        ))}
        {values.map((n, i) =>
          n === null ? null : (
            <rect
              key={i}
              x={i * 20 + 2}
              y={59 - (n / scale) * 54}
              width="16"
              height={(n / scale) * 54}
            />
          ),
        )}
      </svg>
      <figcaption>
        <span>{startLabel}</span>
        <span>
          Peak {peak.toLocaleString(undefined, { maximumFractionDigits: 3 })}
          {unit}
        </span>
        <span>Now</span>
      </figcaption>
    </figure>
  );
}
