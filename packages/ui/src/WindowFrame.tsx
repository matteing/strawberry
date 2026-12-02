import {
  useContext,
  useId,
  useLayoutEffect,
  useRef,
  useState,
  type ReactNode,
  type ReactElement,
  type KeyboardEvent,
  type PointerEvent,
} from "react";
import { WindowCommands } from "./WindowDesktop";

const profiles = {
  compact: { width: 360, min: 320, ratio: 4 / 3 },
  application: { width: 576, min: 420, ratio: 4 / 3 },
  wide: { width: 720, min: 560, ratio: 3 / 2 },
};

type Props = {
  title: string;
  size?: keyof typeof profiles;
  children: ReactNode;
  sheet?: ReactElement | null;
};

type Point = { x: number; y: number };
const clamp = (n: number, max: number) => Math.max(0, Math.min(n, max));

export function WindowFrame({ title, size = "application", children, sheet }: Props) {
  const commands = useContext(WindowCommands);
  const id = useId();
  const frame = useRef<HTMLElement>(null);
  const [bounds, setBounds] = useState({ width: 0, height: 0 });
  const [position, setPosition] = useState<Point | null>(null);
  const [width, setWidth] = useState<number | null>(null);
  const gesture = useRef<{
    start: Point;
    origin: Point;
    width: number;
    resize: boolean;
    pointer: number;
  } | null>(null);
  const managed = Boolean(commands);
  const opener = useRef<HTMLElement | null>(null);
  const hadSheet = useRef(false);
  const hasSheet = Boolean(sheet);

  useLayoutEffect(() => {
    if (hadSheet.current && !hasSheet && frame.current?.dataset.active === "true") {
      opener.current?.focus();
    }

    hadSheet.current = hasSheet;
  }, [hasSheet]);

  useLayoutEffect(() => {
    const area = frame.current?.parentElement;

    if (!area || !managed) {
      return;
    }

    function measure() {
      if (area && area.clientWidth && area.clientHeight) {
        setBounds({ width: area.clientWidth, height: area.clientHeight });
      }
    }

    measure();
    const observer = new ResizeObserver(measure);
    observer.observe(area);

    return () => observer.disconnect();
  }, [managed]);

  const active = commands?.active ?? true;
  const body = (
    <>
      <div
        className="jam-window-body"
        onFocusCapture={(e) => {
          opener.current = e.target;
        }}
        inert={!active || hasSheet}
        aria-hidden={!active || hasSheet || undefined}
      >
        {children}
      </div>
      {sheet && (
        <div className="jam-sheet-layer" inert={!active}>
          {sheet}
        </div>
      )}
    </>
  );

  if (!commands) {
    return (
      <section
        ref={frame}
        className="jam-window"
        data-active={active}
        data-size={size}
        aria-labelledby={id}
      >
        <h1 className="jam-title" id={id}>
          {title}
        </h1>
        {body}
      </section>
    );
  }

  const profile = profiles[size];
  const cascade = commands.slot * 18;
  const min = Math.min(bounds.width, profile.min, bounds.height * profile.ratio);
  const w = Math.min(width ?? profile.width, bounds.width, bounds.height * profile.ratio);
  const height = w / profile.ratio;
  const maxX = bounds.width - w;
  const x = clamp(position?.x ?? maxX / 2 + cascade, maxX);
  const maxY = bounds.height - height;
  const y = clamp(position?.y ?? maxY / 2 + cascade, maxY);

  function resize(value: number) {
    const max = Math.min(bounds.width - x, (bounds.height - y) * profile.ratio);
    setWidth(Math.min(max, Math.max(min, value)));
    setPosition({ x, y });
  }

  function begin(event: PointerEvent<HTMLButtonElement>, resizing: boolean) {
    if (event.button !== 0 || !event.isPrimary) {
      return;
    }

    event.currentTarget.setPointerCapture(event.pointerId);
    gesture.current = {
      start: { x: event.clientX, y: event.clientY },
      origin: { x, y },
      width: w,
      resize: resizing,
      pointer: event.pointerId,
    };
  }

  function move(event: PointerEvent<HTMLButtonElement>) {
    const g = gesture.current;

    if (!g || g.pointer !== event.pointerId) {
      return;
    }

    const dx = event.clientX - g.start.x;
    const dy = event.clientY - g.start.y;

    if (g.resize) {
      resize(g.width + (dx + dy / profile.ratio) / (1 + 1 / profile.ratio ** 2));
    } else {
      setPosition({
        x: clamp(g.origin.x + dx, bounds.width - w),
        y: clamp(g.origin.y + dy, maxY),
      });
    }
  }

  function keyboard(event: KeyboardEvent<HTMLButtonElement>, resizing: boolean) {
    const step = event.shiftKey ? 32 : 8;
    const delta: Record<string, Point> = {
      ArrowRight: { x: step, y: 0 },
      ArrowLeft: { x: -step, y: 0 },
      ArrowDown: { x: 0, y: step },
      ArrowUp: { x: 0, y: -step },
    };
    const d = delta[event.key];

    if (!d) {
      return;
    }

    event.preventDefault();

    if (resizing) {
      resize(w + d.x + d.y * profile.ratio);
    } else {
      setPosition({
        x: clamp(x + d.x, bounds.width - w),
        y: clamp(y + d.y, maxY),
      });
    }
  }

  return (
    <section
      ref={frame}
      className="jam-window jam-managed"
      data-size={size}
      data-active={commands.active}
      aria-labelledby={id}
      onPointerDownCapture={commands.raise}
      onFocusCapture={commands.raise}
      style={{
        left: x,
        top: y,
        width: w,
        height,
      }}
    >
      <header className="jam-chrome">
        <button
          type="button"
          className="jam-minimize"
          aria-label={"Minimize " + title}
          title={"Minimize " + title}
          onClick={commands.minimize}
        />
        <h1 aria-label={title}>
          <button
            type="button"
            className="jam-title jam-drag"
            aria-label={"Move " + title}
            title="Drag or use arrow keys to move"
            onPointerDown={(e) => begin(e, false)}
            onPointerMove={move}
            onLostPointerCapture={() => {
              gesture.current = null;
            }}
            onKeyDown={(e) => keyboard(e, false)}
          >
            <span id={id}>{title}</span>
          </button>
        </h1>
      </header>
      {body}
      {!commands.active && (
        <button
          type="button"
          className="jam-raise"
          aria-label={"Activate " + title}
          onClick={commands.raise}
        />
      )}
      <button
        type="button"
        className="jam-grow"
        aria-label={"Resize " + title}
        title="Drag or use arrow keys to resize"
        onPointerDown={(e) => begin(e, true)}
        onPointerMove={move}
        onLostPointerCapture={() => {
          gesture.current = null;
        }}
        onKeyDown={(e) => keyboard(e, true)}
      />
    </section>
  );
}

export function Pane({ children }: { children: ReactNode }) {
  return <div className="jam-pane">{children}</div>;
}
