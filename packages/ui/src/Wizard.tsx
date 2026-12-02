import { useLayoutEffect, useRef, useState, type ReactNode } from "react";
import { Button } from "./Button";

import { WindowFrame } from "./WindowFrame";

type Step = {
  id: string;
  label: string;
  title: string;
  content: ReactNode;
  valid?: boolean;
};

export function Wizard({
  title,
  result,
  steps,
  finishLabel,
  onFinish,
  onCancel,
}: {
  title: string;
  result?: { title: string; content: ReactNode; onDone: () => void };
  steps: readonly [Step, ...Step[]];
  finishLabel: string;
  onFinish: () => void;
  onCancel: () => void;
}) {
  const [id, setId] = useState(steps[0].id);
  const index = Math.max(
    0,
    steps.findIndex((step) => step.id === id),
  );
  const step = steps[index] ?? steps[0];
  const previous = steps[index - 1];
  const next = steps[index + 1];
  const nextLabel = next ? "Next" : finishLabel;
  const heading = useRef<HTMLHeadingElement>(null);
  const pageId = result ? "result" : step.id;

  useLayoutEffect(() => {
    heading.current?.focus();
  }, [pageId]);

  return (
    <WindowFrame title={title} size="wide">
      <form
        className="jam-wizard"
        onKeyDown={(event) => {
          if (event.key === "Escape" && !event.defaultPrevented && !result) {
            event.preventDefault();
            onCancel();
          }
        }}
        onSubmit={(event) => {
          event.preventDefault();

          if (result) {
            result.onDone();

            return;
          }

          if (step.valid === false) {
            return;
          }

          if (next) {
            setId(next.id);
          } else {
            onFinish();
          }
        }}
      >
        <ol className="jam-wizard-stages" aria-label="Wizard stages">
          {steps.map((item, i) => (
            <li
              key={item.id}
              aria-current={!result && i === index ? "step" : undefined}
              data-complete={Boolean(result) || i < index}
            >
              <span aria-hidden="true">{result || i < index ? "✓" : i + 1}</span>
              {item.label}
            </li>
          ))}
        </ol>
        <div className="jam-wizard-page" key={pageId}>
          <h2 ref={heading} tabIndex={-1}>
            {result?.title ?? step.title}
          </h2>
          {result?.content ?? step.content}
        </div>
        <div className="jam-wizard-actions">
          {!result && (
            <>
              <Button onClick={onCancel}>Cancel</Button>
              <Button
                disabled={!previous}
                onClick={() => {
                  if (previous) {
                    setId(previous.id);
                  }
                }}
              >
                Back
              </Button>
            </>
          )}
          <Button kind="default" type="submit" disabled={!result && step.valid === false}>
            {result ? "Done" : nextLabel}
          </Button>
        </div>
      </form>
    </WindowFrame>
  );
}
