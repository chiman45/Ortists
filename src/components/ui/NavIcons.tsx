/**
 * Ortists navigation icons — one hand-tuned set, drawn on a 24px grid with a
 * 2px rounded stroke. They use currentColor, so they follow every theme.
 */

type IconProps = { size?: number; strokeWidth?: number; className?: string };

function Svg({ size = 24, strokeWidth = 2, className, children }: IconProps & { children: React.ReactNode }) {
  return (
    <svg
      width={size}
      height={size}
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      strokeWidth={strokeWidth}
      strokeLinecap="round"
      strokeLinejoin="round"
      className={className}
      aria-hidden="true"
    >
      {children}
    </svg>
  );
}

/** Feed — a house with a small smile */
export function FeedIcon(props: IconProps) {
  return (
    <Svg {...props}>
      <path d="M3.5 11.2a2 2 0 0 1 .72-1.54l6.5-5.4a2 2 0 0 1 2.56 0l6.5 5.4a2 2 0 0 1 .72 1.54v6.3a3 3 0 0 1-3 3h-11a3 3 0 0 1-3-3Z" />
      <path d="M9.6 15.2q2.4 1.7 4.8 0" />
    </Svg>
  );
}

/** Gallery (marketplace) — a shopfront with a scalloped awning */
export function GalleryIcon(props: IconProps) {
  return (
    <Svg {...props}>
      <path d="M3.5 8.9 5.86 4.53a2 2 0 0 1 1.76-1.03h8.76a2 2 0 0 1 1.76 1.03L20.5 8.9a2.83 2.83 0 0 1-5.67 0 2.83 2.83 0 0 1-5.66 0 2.83 2.83 0 0 1-5.67 0Z" />
      <path d="M5 11.4v6.1a3 3 0 0 0 3 3h8a3 3 0 0 0 3-3v-6.1" />
    </Svg>
  );
}

/** Profile — head and shoulders */
export function ProfileIcon(props: IconProps) {
  return (
    <Svg {...props}>
      <circle cx="12" cy="7.75" r="4.25" />
      <path d="M5.6 20.5h12.8a1.6 1.6 0 0 0 1.55-2C19.2 15.4 16 13.5 12 13.5s-7.2 1.9-7.95 5a1.6 1.6 0 0 0 1.55 2Z" />
    </Svg>
  );
}

/** Hiring — a briefcase with a clasp */
export function HiringIcon(props: IconProps) {
  return (
    <Svg {...props}>
      <rect x="3.5" y="7" width="17" height="13.5" rx="3" />
      <path d="M9 7V5.5A1.5 1.5 0 0 1 10.5 4h3A1.5 1.5 0 0 1 15 5.5V7" />
      <path d="M3.5 12.4q8.5 1.2 17 0" />
      <rect x="11" y="11.6" width="2" height="3.2" rx="1" fill="currentColor" stroke="none" />
    </Svg>
  );
}

/** Create — a plus in the same weight */
export function CreateIcon(props: IconProps) {
  return (
    <Svg {...props}>
      <path d="M12 5v14M5 12h14" />
    </Svg>
  );
}
