import { useEffect, useRef, useState, type ReactNode } from "react";

export function SplitView({
  sidebar,
  children,
}: {
  sidebar: ReactNode;
  children: ReactNode;
}) {
  return (
    <div className="jam-split">
      <div className="jam-sidebar">{sidebar}</div>
      <div className="jam-content-pane">{children}</div>
    </div>
  );
}

export function PreviewCard({ title, children }: { title: string; children: ReactNode }) {
  return (
    <section className="jam-preview-card" aria-label={title}>
      <h3>{title}</h3>
      {children}
    </section>
  );
}

type CoverProps = {
  src: string;
  alt: string;
  focus?: "left" | "center" | "right";
};

function PixelCover({ src, alt, focus }: CoverProps) {
  const canvas = useRef<HTMLCanvasElement>(null);
  const [ready, setReady] = useState(false);

  useEffect(() => {
    const image = new Image();
    image.onload = () => {
      const surface = canvas.current;
      const context = surface?.getContext("2d");

      if (!surface || !context || !image.naturalWidth || !image.naturalHeight) {
        return;
      }

      const scale = Math.min(
        1,
        144 / Math.min(image.naturalWidth, image.naturalHeight),
        512 / Math.max(image.naturalWidth, image.naturalHeight),
      );
      surface.width = Math.max(1, Math.round(image.naturalWidth * scale));
      surface.height = Math.max(1, Math.round(image.naturalHeight * scale));
      context.drawImage(image, 0, 0, surface.width, surface.height);
      setReady(true);
    };
    image.src = src;

    return () => {
      image.onload = null;
    };
  }, [src]);

  return (
    <>
      {!ready && <img className="jam-cover" src={src} alt={alt} data-focus={focus} />}
      <canvas
        ref={canvas}
        className="jam-cover jam-pixel-cover"
        role="img"
        aria-label={alt}
        aria-hidden={!ready}
        data-ready={ready}
        data-focus={focus}
      />
    </>
  );
}

export function CoverImage({
  src,
  alt,
  focus = "center",
  pixelated = false,
}: CoverProps & { pixelated?: boolean }) {
  if (pixelated) {
    return <PixelCover key={src} src={src} alt={alt} focus={focus} />;
  }

  return <img className="jam-cover" src={src} alt={alt} data-focus={focus} />;
}
