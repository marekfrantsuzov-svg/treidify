"use client";

import { useEffect, useRef, useState } from "react";

const M = "/media";
type State = "idle" | "loading" | "playing";

/** Full HD (60 fps) on wide screens with a good connection, 720p otherwise (phones, Save-Data, slow networks). */
function pickSource() {
  const conn = (navigator as Navigator & { connection?: { saveData?: boolean; effectiveType?: string } }).connection;
  const constrained = conn?.saveData || (conn?.effectiveType !== undefined && conn.effectiveType !== "4g");
  const wide = window.matchMedia("(min-width: 900px)").matches && window.devicePixelRatio * window.innerWidth >= 1400;
  return wide && !constrained ? `${M}/treidify-film-1080p.mp4` : `${M}/treidify-film-720p.mp4`;
}

/**
 * Homepage film (#film), click to play. Until the visitor presses play, only Marek's approved thumbnail (untouched,
 * 16:9, AVIF with WebP and JPEG fallbacks) and a glass play button are shown, and the video is not downloaded at all.
 * On click the thumbnail stays up while the video buffers, then cross-fades into the playing film with native controls.
 * Phones get the `inline` copy inside the hero (between the headline and the lead); tablets and desktops get the block
 * under the hero. CSS shows exactly one of the two, and a hidden copy downloads nothing (lazy poster, no video).
 */
export function PromoFilm({ inline = false }: { inline?: boolean }) {
  const [state, setState] = useState<State>("idle");
  const [src, setSrc] = useState<string | null>(null);
  const video = useRef<HTMLVideoElement>(null);

  useEffect(() => {
    const v = video.current;
    if (!src || !v) return;
    // A click is a user gesture, so playing with sound is allowed; if a browser still refuses, show the native controls.
    v.play().catch(() => setState("playing"));
  }, [src]);

  function start() {
    if (state !== "idle") return;
    setState("loading");
    setSrc(pickSource());
  }

  return (
    <section id={inline ? undefined : "film"} className={inline ? "pf-root pf-inline" : "pf-root pf-block"} aria-label="Treidify film">
      <div className="pf-stage">
        <div className="pf-frame" data-state={state}>
          {src && (
            <video
              ref={video}
              src={src}
              className="pf-video"
              controls={state === "playing"}
              playsInline
              preload="auto"
              onPlaying={() => setState("playing")}
              onError={() => setState("playing")}
              aria-label="Treidify: everything in one platform"
            />
          )}

          <picture className="pf-poster">
            <source type="image/avif" srcSet={`${M}/treidify-film-poster-960.avif 960w, ${M}/treidify-film-poster.avif 1672w`} sizes="(min-width: 768px) min(1040px, 92vw), 92vw" />
            <source type="image/webp" srcSet={`${M}/treidify-film-poster-960.webp 960w, ${M}/treidify-film-poster.webp 1672w`} sizes="(min-width: 768px) min(1040px, 92vw), 92vw" />
            <img src={`${M}/treidify-film-poster.jpg`} width={1672} height={941} alt="Treidify. Your Trading Intelligence." decoding="async" loading="lazy" />
          </picture>

          {state !== "playing" && (
            <button
              type="button"
              className="pf-play"
              onClick={start}
              aria-label={state === "loading" ? "Loading the Treidify film" : "Play the Treidify film"}
              aria-busy={state === "loading" || undefined}
            >
              <span className="pf-btn">
                <span className="pf-halo" aria-hidden />
                <span className="pf-disc" aria-hidden />
                {state === "loading" ? (
                  <span className="pf-spin" aria-hidden />
                ) : (
                  <svg className="pf-icon" viewBox="0 0 24 24" aria-hidden>
                    <path d="M7 4.8v14.4c0 .8.9 1.3 1.6.9l11.3-7.2c.6-.4.6-1.3 0-1.7L8.6 3.9C7.9 3.5 7 4 7 4.8Z" />
                  </svg>
                )}
              </span>
            </button>
          )}
        </div>
      </div>
    </section>
  );
}
