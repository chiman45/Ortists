"use client";

import { useClerk } from "@clerk/nextjs";
import { Bookmark, Heart, MessageCircle, Sparkles, UserPlus, X } from "lucide-react";

interface Props {
  onClose: () => void;
}

const FEATURES = [
  { icon: <Heart size={14} />,        text: "Like and save artwork"          },
  { icon: <MessageCircle size={14} />, text: "Comment on posts"               },
  { icon: <UserPlus size={14} />,     text: "Follow your favourite artists"  },
  { icon: <Bookmark size={14} />,     text: "Build your inspiration board"   },
  { icon: <Sparkles size={14} />,     text: "Get discovered as an artist"    },
];

export default function AuthPromptModal({ onClose }: Props) {
  const { openSignIn, openSignUp } = useClerk();

  function handleSignIn() {
    onClose();
    openSignIn({ forceRedirectUrl: window.location.pathname + window.location.search });
  }

  function handleSignUp() {
    onClose();
    openSignUp({ forceRedirectUrl: window.location.pathname + window.location.search });
  }

  return (
    <div
      className="fixed inset-0 z-50 flex items-end sm:items-center justify-center p-4"
      style={{ background: "rgba(0,0,0,0.7)", backdropFilter: "blur(8px)" }}
      onClick={e => e.target === e.currentTarget && onClose()}
    >
      <div
        className="w-full max-w-sm rounded-3xl overflow-hidden"
        style={{
          background: "var(--bg-raised)",
          border: "1px solid var(--border-card)",
          boxShadow: "none",
        }}
      >
        {/* Close */}
        <div className="flex justify-end px-4 pt-4">
          <button
            onClick={onClose}
            className="w-8 h-8 rounded-full flex items-center justify-center transition-opacity hover:opacity-70"
            style={{ background: "var(--bg-subtle)", color: "var(--text-3)" }}
          >
            <X size={15} />
          </button>
        </div>

        {/* Logo + headline */}
        <div className="flex flex-col items-center px-6 pb-5 -mt-2">
          {/* eslint-disable-next-line @next/next/no-img-element */}
          <img
            src="/login-image/ortists-badge.png"
            alt="Ortists"
            className="w-14 h-14 object-contain mb-3"
            style={{ filter: "drop-shadow(0 0 12px var(--bg-muted))" }}
          />
          <h2 className="text-xl font-semibold text-center text-white mb-1">
            Join the creative community
          </h2>
          <p className="text-sm text-center" style={{ color: "var(--text-4)" }}>
            Sign in to interact with artists and their work
          </p>
        </div>

        {/* Feature list */}
        <div className="mx-5 mb-5 rounded-2xl px-4 py-3 flex flex-col gap-2.5"
          style={{ background: "var(--bg-subtle)", border: "1px solid var(--border-card)" }}>
          {FEATURES.map(f => (
            <div key={f.text} className="flex items-center gap-3">
              <span
                className="w-7 h-7 rounded-xl flex items-center justify-center shrink-0"
                style={{ background: "var(--bg-muted)", color: "var(--text-1)" }}
              >
                {f.icon}
              </span>
              <span className="text-sm" style={{ color: "var(--text-2)" }}>{f.text}</span>
            </div>
          ))}
        </div>

        {/* Buttons */}
        <div className="px-5 pb-6 flex flex-col gap-2.5">
          <button
            onClick={handleSignUp}
            className="w-full py-3.5 rounded-2xl text-sm font-semibold text-[var(--buy-text)] transition hover:opacity-90 active:scale-[0.98]"
            style={{
              background: "var(--buy-bg)",
              boxShadow: "none",
            }}
          >
            Create free account
          </button>
          <button
            onClick={handleSignIn}
            className="w-full py-3.5 rounded-2xl text-sm font-medium transition hover:opacity-80"
            style={{
              background: "var(--bg-subtle)",
              color: "var(--text-2)",
              border: "1px solid var(--border-card)",
            }}
          >
            Sign in
          </button>
        </div>
      </div>
    </div>
  );
}
