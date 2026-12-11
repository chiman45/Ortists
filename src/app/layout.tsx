import type { Metadata } from "next";
import { Archivo, Newsreader } from "next/font/google";
import "./globals.css";
import { ThemeProvider } from "@/contexts/ThemeContext";
import ProfileSync from "@/components/layout/ProfileSync";
import PhoneGate from "@/components/layout/PhoneGate";
import { ClerkProvider } from "@clerk/nextjs";
import { Toaster } from "sonner";

// Archivo: one grotesk for everything. Its width axis gives the expanded
// museum-label caps (font-stretch) without loading a second family.
const archivo = Archivo({ subsets: ["latin"], display: "swap", axes: ["wdth"], variable: "--font-sans" });
// Newsreader: the one serif. Light upright for the landing title, light italic
// for one phrase in a display headline. Its optical-size axis keeps it fine at huge sizes.
const serif = Newsreader({ subsets: ["latin"], style: ["normal", "italic"], axes: ["opsz"], display: "swap", preload: false, variable: "--font-serif" });

export const metadata: Metadata = {
  title: "Ortists — Art & Artists Community",
  description: "A social platform for artists to share their art, sell their work and get hired",
  icons: {
    icon: "/login-image/ortists-badge.png",
    shortcut: "/login-image/ortists-badge.png",
    apple: "/login-image/ortists-badge.png",
  },
};

export default function RootLayout({
  children,
}: Readonly<{
  children: React.ReactNode;
}>) {
  return (
    <ClerkProvider>
      <html lang="en" className={`h-full antialiased ${archivo.variable} ${serif.variable}`}>
        <body className={`${archivo.className} min-h-full`}>
          <ThemeProvider>
            <ProfileSync />
            <PhoneGate />
            {children}
            <Toaster richColors position="top-right" closeButton />
          </ThemeProvider>
        </body>
      </html>
    </ClerkProvider>
  );
}
