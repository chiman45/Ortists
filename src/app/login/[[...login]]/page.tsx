"use client";

import { AuthenticateWithRedirectCallback, SignIn } from "@clerk/nextjs";
import { useUser } from "@clerk/nextjs";
import Link from "next/link";
import { usePathname, useRouter, useSearchParams } from "next/navigation";
import { Suspense, useEffect, useState } from "react";
import SignUpForm from "@/components/auth/SignUpForm";
import LoginTiles from "@/components/auth/LoginTiles";
import { AUTH } from "@/components/auth/authStyle";

// Clerk's sign-in, dressed to match our own fields (see authStyle.ts)
const APPEARANCE = {
  variables: {
    colorPrimary: AUTH.button,
    colorBackground: AUTH.bg,
    colorInputBackground: AUTH.fieldBg,
    colorInputText: AUTH.ink,
    colorText: AUTH.ink,
    colorTextSecondary: AUTH.muted,
    colorNeutral: AUTH.ink,
    colorDanger: AUTH.error,
    borderRadius: "10px",
    fontFamily: "inherit",
    fontSize: "15px",
  },
  elements: {
    rootBox: { width: "100%" },
    cardBox: { width: "100%", boxShadow: "none", border: "none" },
    card: { background: "transparent", boxShadow: "none", border: "none", width: "100%", padding: 0, gap: "20px" },
    // The page has its own heading and its own link to sign up
    header: { display: "none" },
    footerAction: { display: "none" },
    footer: { background: "transparent", marginTop: "4px" },
    socialButtonsBlockButton: {
      height: "48px", background: AUTH.fieldBg, border: `1px solid ${AUTH.line}`, color: AUTH.ink, boxShadow: "none",
    },
    socialButtonsBlockButtonText: { fontSize: "15px", fontWeight: 400 },
    dividerLine: { background: AUTH.line },
    dividerText: { color: AUTH.faint },
    formFieldLabel: { color: AUTH.muted, fontWeight: 400, fontSize: "13px" },
    formFieldInput: {
      minHeight: "48px", padding: "12px 16px", background: AUTH.fieldBg, border: `1px solid ${AUTH.line}`,
      color: AUTH.ink, boxShadow: "none", fontSize: "15px", "&::placeholder": { color: AUTH.faint },
    },
    formFieldAction: { color: AUTH.muted },
    formButtonPrimary: {
      height: "48px", background: AUTH.button, color: AUTH.buttonInk, fontWeight: 500, fontSize: "15px",
      boxShadow: "none", textTransform: "none",
    },
    identityPreviewEditButton: { color: AUTH.ink },
    otpCodeFieldInput: { border: `1px solid ${AUTH.line}`, color: AUTH.ink },
  },
};

// useSearchParams() (used below to read ?mode=signup) requires a Suspense
// boundary, or `next build` fails prerendering this page entirely.
export default function LoginPage() {
  return (
    <Suspense fallback={null}>
      <LoginPageInner />
    </Suspense>
  );
}

function LoginPageInner() {
  const { isLoaded, isSignedIn } = useUser();
  const router = useRouter();
  const pathname = usePathname();
  const searchParams = useSearchParams();
  const [mode, setMode] = useState<"signin" | "signup">(
    searchParams.get("mode") === "signup" ? "signup" : "signin"
  );

  // Already signed in → go straight to feed
  useEffect(() => {
    if (isLoaded && isSignedIn) router.replace("/feed");
  }, [isLoaded, isSignedIn, router]);

  // While Clerk loads or redirecting, show nothing
  if (!isLoaded || isSignedIn) return null;

  const signup = mode === "signup";

  return (
    <div className="flex" style={{ minHeight: "100dvh", background: AUTH.bg, color: AUTH.ink, overflowX: "clip" }}>

      {/* ── Left: the form ── */}
      <main className="flex flex-col w-full lg:w-[clamp(440px,34vw,620px)] lg:shrink-0 px-6 sm:px-10 py-8">
        <Link href="/" aria-label="Ortists home" className="self-center lg:self-start transition-opacity hover:opacity-80">
          {/* eslint-disable-next-line @next/next/no-img-element */}
          <img src="/login-image/ortists-badge.png" alt="Ortists" width={44} height={44} className="block w-11 h-11" />
        </Link>

        <div className="flex-1 flex flex-col justify-center w-full max-w-[360px] mx-auto py-10">
          <p className="t-label mb-3" style={{ color: AUTH.faint }}>{signup ? "(Join the gallery)" : "(Welcome back)"}</p>
          <h1 className="t-h2 mb-2" style={{ color: AUTH.ink }}>
            {signup ? <>Show your work on <span className="t-serif">Ortists</span></> : <>Log in to <span className="t-serif">Ortists</span></>}
          </h1>
          <p className="t-body mb-8" style={{ color: AUTH.muted }}>
            {signup
              ? "Post your art, sell originals and get hired by people who want work made by hand."
              : "Pick up where you left off: new work from artists you follow, your saves and your orders."}
          </p>

          {!signup ? (
            <SignIn path="/login" routing="path" forceRedirectUrl="/feed" appearance={APPEARANCE} />
          ) : pathname?.endsWith("/sso-callback") ? (
            // Returning from Google during sign-up (see SignUpForm.google)
            <AuthenticateWithRedirectCallback signUpForceRedirectUrl="/welcome" signInForceRedirectUrl="/feed" />
          ) : (
            // Email + phone + password on one form (Clerk's prebuilt <SignUp> has no phone field)
            <SignUpForm />
          )}

          <p className="text-[14px] mt-6 text-center" style={{ color: AUTH.muted }}>
            {signup ? "Already have an account?" : "New to Ortists?"}{" "}
            <button type="button" onClick={() => setMode(signup ? "signin" : "signup")}
              className="underline underline-offset-4 transition-opacity hover:opacity-70" style={{ color: AUTH.ink, textDecorationColor: AUTH.line }}>
              {signup ? "Log in" : "Create an account"}
            </button>
          </p>
        </div>
      </main>

      {/* ── Right: the art wall ── */}
      <aside className="hidden lg:block flex-1 sticky top-0 h-dvh">
        <LoginTiles />
      </aside>
    </div>
  );
}
