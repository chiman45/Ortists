function getInitials(name: string): string {
  return name
    .replace(/[._@]/g, " ")
    .split(" ")
    .filter(Boolean)
    .map(w => w[0])
    .join("")
    .slice(0, 2)
    .toUpperCase();
}

interface AvatarProps {
  name: string;
  src?: string | null;
  size?: number;
  className?: string;
}

/** A person's photo, or their initials on a quiet neutral circle when there is none */
export default function Avatar({ name, src, size = 40, className = "" }: AvatarProps) {
  const fontSize = Math.round(size * 0.38);

  if (src) {
    return (
      // eslint-disable-next-line @next/next/no-img-element
      <img
        src={src}
        alt={name}
        className={`rounded-full object-cover shrink-0 ${className}`}
        style={{ width: size, height: size, background: "var(--bg-muted)" }}
      />
    );
  }

  return (
    <div
      role="img"
      aria-label={name}
      className={`rounded-full flex items-center justify-center shrink-0 font-medium select-none ${className}`}
      style={{ width: size, height: size, background: "var(--bg-muted)", color: "var(--text-2)", fontSize }}
    >
      {getInitials(name)}
    </div>
  );
}
