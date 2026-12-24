/**
 * One look for every auth field and button, shared by the Clerk sign-in form
 * (via its appearance prop) and our own sign-up form. The login page is always
 * the warm dark room, whatever theme is saved.
 */
export const AUTH = {
  bg: "#161513",
  ink: "#F2ECE2",
  muted: "rgba(242,236,226,0.58)",
  faint: "rgba(242,236,226,0.38)",
  line: "rgba(242,236,226,0.14)",
  fieldBg: "rgba(242,236,226,0.04)",
  button: "#EFE9DE",
  buttonInk: "#161513",
  error: "#F0A08A",
} as const;

/** Text input: 48px tall, control radius. */
export const fieldClass =
  "w-full h-12 px-4 rounded-[var(--radius-ui)] text-[15px] outline-none transition-colors " +
  "focus:border-[rgba(242,236,226,0.42)] placeholder:text-[rgba(242,236,226,0.38)]";
export const fieldStyle = { background: AUTH.fieldBg, border: `1px solid ${AUTH.line}`, color: AUTH.ink } as const;

/** The one primary action on the form. */
export const primaryClass =
  "w-full h-12 rounded-[var(--radius-ui)] text-[15px] font-medium inline-flex items-center justify-center gap-2 " +
  "transition-opacity hover:opacity-90 disabled:opacity-50";
export const primaryStyle = { background: AUTH.button, color: AUTH.buttonInk } as const;

/** Quiet secondary button (Google). */
export const quietClass =
  "w-full h-12 rounded-[var(--radius-ui)] text-[15px] inline-flex items-center justify-center gap-2 " +
  "transition-colors hover:bg-[rgba(242,236,226,0.08)] disabled:opacity-50";
export const quietStyle = { background: AUTH.fieldBg, border: `1px solid ${AUTH.line}`, color: AUTH.ink } as const;
