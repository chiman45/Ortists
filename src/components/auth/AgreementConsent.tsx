"use client";

import { Check, ExternalLink, FileText, ShieldCheck } from "lucide-react";
import {
  AGREEMENTS, AGREEMENT_ROUTES, ARTIST_ACKNOWLEDGEMENTS, REQUIRED_AGREEMENTS,
} from "@/lib/agreements";

export type SignupRole = "artist" | "client";

/**
 * Sign-up consent, shown as steps: one agreement at a time, in order. Each
 * shows its full text (artists also see the 10 acknowledgement points from
 * Artist Agreement §18 on that step); accepting it reveals the next.
 */
export default function AgreementConsent({
  role, accepted, onChange,
}: {
  role: SignupRole;
  accepted: Record<string, boolean>;
  onChange: (next: Record<string, boolean>) => void;
}) {
  const docs = REQUIRED_AGREEMENTS[role];
  const done = docs.filter(k => accepted[k]).length;
  const complete = done === docs.length;
  // Shown one at a time, in order: the first document not yet accepted
  const current = docs.find(k => !accepted[k]) ?? null;

  return (
    <div
      className="relative overflow-hidden rounded-2xl"
      style={{
        background: "var(--bg-muted)",
        border: "1px solid var(--border-card)",
        boxShadow: "none",
      }}
    >
      {/* soft glow */}
      <div aria-hidden className="pointer-events-none absolute -top-16 -right-16 w-48 h-48 rounded-full"
        style={{ background: "var(--bg-muted)" }} />

      {/* Header — logo + title + progress */}
      <div className="relative flex items-center gap-3 px-4 pt-4 pb-3">
        {/* eslint-disable-next-line @next/next/no-img-element */}
        <img
          src="/login-image/ortists-badge.png"
          alt="ORTISTS"
          className="w-11 h-11 object-contain shrink-0"
          style={{ filter: "drop-shadow(0 0 10px var(--bg-muted))" }}
        />
        <div className="flex-1 min-w-0">
          <p className="text-[10px] font-semibold" style={{ color: "var(--text-1)" }}>
            ORTISTS {role === "artist" ? "Artist" : "Client"} Agreement
          </p>
          <p className="text-[13px] font-medium text-white leading-tight mt-0.5">
            {role === "artist" ? "Before you start creating with us" : "Before you start hiring & buying"}
          </p>
        </div>
        <div
          className="shrink-0 flex items-center gap-1 px-2.5 py-1 rounded-full text-[11px] font-semibold transition-colors"
          style={{
            background: complete ? "rgba(16,185,129,0.15)" : "var(--bg-subtle)",
            border: `1px solid ${complete ? "rgba(16,185,129,0.4)" : "var(--border-card)"}`,
            color: complete ? "var(--positive)" : "var(--text-3)",
          }}
        >
          {complete ? <ShieldCheck size={12} /> : null}
          {done}/{docs.length}
        </div>
      </div>

      {/* progress bar */}
      <div className="relative mx-4 h-1 rounded-full overflow-hidden" style={{ background: "var(--bg-muted)" }}>
        <div className="h-full rounded-full transition duration-500"
          style={{ width: `${(done / docs.length) * 100}%`, background: complete ? "var(--positive)" : "var(--buy-bg)" }} />
      </div>

      <div className="relative flex flex-col gap-3 p-4">
        {/* Already accepted — collapsed, tap to read again */}
        {docs.filter(k => accepted[k]).map(key => (
          <div key={key} className="flex items-center gap-2.5 px-3 py-2 rounded-xl"
            style={{ background: "rgba(16,185,129,0.08)", border: "1px solid rgba(16,185,129,0.3)" }}>
            <span className="shrink-0 w-5 h-5 rounded-full flex items-center justify-center" style={{ background: "var(--positive)" }}>
              <Check size={12} color="#fff" strokeWidth={3} />
            </span>
            <span className="flex-1 min-w-0 text-[12.5px] font-medium text-white truncate">{AGREEMENTS[key].title}</span>
            <span className="text-[11px] font-medium" style={{ color: "var(--positive)" }}>Accepted</span>
            <a href={AGREEMENT_ROUTES[key]} target="_blank" rel="noopener noreferrer" title="Open full document"
              className="shrink-0 transition-opacity hover:opacity-70" style={{ color: "var(--text-4)" }}>
              <ExternalLink size={13} />
            </a>
          </div>
        ))}

        {/* Current step — one agreement at a time */}
        {current && (() => {
          const doc = AGREEMENTS[current];
          const step = docs.indexOf(current) + 1;
          return (
            <div key={current} className="rounded-xl"
              style={{ background: "rgba(0,0,0,0.28)", border: "1px solid var(--border-card)" }}>
              <div className="flex items-center gap-3 px-3.5 pt-3.5 pb-3">
                <div className="w-9 h-9 shrink-0 rounded-lg flex items-center justify-center" style={{ background: "var(--bg-muted)" }}>
                  <FileText size={16} style={{ color: "var(--text-1)" }} />
                </div>
                <div className="flex-1 min-w-0">
                  <p className="text-[10px] font-semibold" style={{ color: "var(--text-1)" }}>
                    Step {step} of {docs.length}
                  </p>
                  <p className="text-[14px] font-semibold text-white leading-tight">{doc.title}</p>
                </div>
                <a href={AGREEMENT_ROUTES[current]} target="_blank" rel="noopener noreferrer" title="Open full document"
                  className="shrink-0 w-7 h-7 rounded-lg flex items-center justify-center transition-opacity hover:opacity-70"
                  style={{ background: "var(--bg-card)", color: "var(--text-3)" }}>
                  <ExternalLink size={13} />
                </a>
              </div>

              {/* Artist Agreement step: the 10 acknowledgement points */}
              {role === "artist" && current === "artistAgreement" && (
                <div className="mx-3.5 mb-3 rounded-lg p-3" style={{ background: "var(--bg-subtle)", border: "1px solid var(--border-card)" }}>
                  <p className="text-[12px] font-semibold mb-2.5" style={{ color: "var(--text-2)" }}>
                    By joining as an artist, you confirm that:
                  </p>
                  <ol className="grid gap-2">
                    {ARTIST_ACKNOWLEDGEMENTS.map((p, i) => (
                      <li key={p} className="flex items-start gap-2.5">
                        <span className="shrink-0 w-5 h-5 rounded-md flex items-center justify-center text-[10px] font-semibold"
                          style={{ background: "var(--buy-bg)", color: "var(--buy-text)" }}>
                          {i + 1}
                        </span>
                        <span className="text-[12px] leading-snug pt-0.5" style={{ color: "var(--text-3)" }}>{p}</span>
                      </li>
                    ))}
                  </ol>
                </div>
              )}

              {/* Full document text */}
              <div className="mx-3.5 max-h-60 overflow-y-auto rounded-lg p-3.5 flex flex-col gap-3"
                style={{ background: "rgba(0,0,0,0.3)", border: "1px solid rgba(255,255,255,0.05)", scrollbarWidth: "thin" }}>
                {doc.sections.map(s => (
                  <div key={s.title}>
                    <p className="text-[12px] font-semibold mb-1" style={{ color: "var(--text-1)" }}>{s.title}</p>
                    <p className="text-[11.5px] leading-relaxed whitespace-pre-line" style={{ color: "var(--text-3)" }}>{s.content}</p>
                  </div>
                ))}
              </div>

              <div className="p-3.5">
                <button
                  type="button"
                  onClick={() => onChange({ ...accepted, [current]: true })}
                  className="w-full py-2.5 rounded-xl text-[13px] font-semibold text-[var(--buy-text)] flex items-center justify-center gap-2 transition hover:opacity-90 active:scale-[0.99]"
                  style={{ background: "var(--buy-bg)", boxShadow: "none" }}
                >
                  <Check size={15} strokeWidth={3} />
                  I have read and agree
                </button>
              </div>
            </div>
          );
        })()}

        {complete && (
          <p className="flex items-center justify-center gap-1.5 text-[12px] font-medium py-1" style={{ color: "var(--positive)" }}>
            <ShieldCheck size={14} /> All agreements accepted
          </p>
        )}
      </div>
    </div>
  );
}

export const allAccepted = (role: SignupRole, accepted: Record<string, boolean>) =>
  REQUIRED_AGREEMENTS[role].every(k => accepted[k]);
