"use client";

import { useState } from "react";
import { ChevronRight } from "lucide-react";
import type { Overview, Tab, TrendTotals } from "./types";
import { ACTIVITY_KINDS } from "./sections";
import { Empty, PageHead, RefreshButton, Select, When, num, rupees } from "./ui";
import s from "./admin.module.css";

type Metric = keyof TrendTotals;

const METRICS: { id: Metric; label: string; format: (n: number) => string }[] = [
  { id: "revenuePaise", label: "Revenue",       format: rupees },
  { id: "orders",       label: "Paid orders",   format: num },
  { id: "hires",        label: "Hire requests", format: num },
  { id: "users",        label: "New users",     format: num },
  { id: "posts",        label: "New posts",     format: num },
  { id: "messages",     label: "Messages",      format: num },
];

const day = (date: string, withWeekday = false) =>
  new Date(`${date}T00:00:00Z`).toLocaleDateString("en-IN", { day: "numeric", month: "short", timeZone: "UTC", ...(withWeekday && { weekday: "short" }) });

/** Round axis steps (1, 2, 5 × 10ⁿ), never below `unit`. */
function ticks(max: number, unit: number): number[] {
  const raw = Math.max(max / unit, 1) / 4;
  const pow = 10 ** Math.floor(Math.log10(raw));
  const step = Math.max(1, [1, 2, 5, 10].map(m => m * pow).find(v => v >= raw)!) * unit;
  const out = [0];
  while (out[out.length - 1] < max || out.length < 2) out.push(out[out.length - 1] + step);
  return out;
}

function DailyChart({ trend, metric }: { trend: Overview["trend"]; metric: (typeof METRICS)[number] }) {
  const [hover, setHover] = useState<number | null>(null);
  const values = trend.daily.map(d => d[metric.id]);
  const empty = values.every(v => v === 0);
  const axis = ticks(Math.max(...values), metric.id === "revenuePaise" ? 100 : 1);
  const top = axis[axis.length - 1];
  const every = Math.ceil(values.length / 6);
  const over = hover != null ? trend.daily[hover] : null;

  return (
    <figure className="px-5 pt-5 pb-3">
      <div className="flex" onPointerLeave={() => setHover(null)}>
        <div className="relative shrink-0 h-[220px] text-right text-[11px] tabular-nums" style={{ color: "var(--text-4)", minWidth: 28 }} aria-hidden>
          {/* Sets the axis width to its widest label */}
          <span className="invisible pr-3">{metric.format(top)}</span>
          {!empty && axis.map(t => <span key={t} className="absolute right-3 translate-y-1/2 leading-none" style={{ bottom: `${(t / top) * 100}%` }}>{metric.format(t)}</span>)}
        </div>
        <div className="relative flex-1 min-w-0">
          <div className="relative h-[220px]" aria-hidden>
            {(empty ? [0] : axis).map(t => <span key={t} className="absolute inset-x-0" style={{ bottom: `${(t / top) * 100}%`, borderTop: "1px solid var(--border)" }} />)}
            <div className="absolute inset-0 flex">
              {values.map((v, i) => (
                <div key={trend.daily[i].date} className={`${s.column} flex-1 min-w-0 flex items-end justify-center`} onPointerEnter={() => setHover(i)} onPointerDown={() => setHover(i)}>
                  <span className="block w-[calc(100%-2px)] max-w-6 rounded-t-sm"
                    style={{ height: `${(v / top) * 100}%`, minHeight: v ? 2 : 0, background: hover === i ? "var(--text-1)" : "color-mix(in srgb, var(--text-1) 52%, var(--bg))" }} />
                </div>
              ))}
            </div>
            {empty && <p className="absolute inset-0 grid place-items-center t-small pointer-events-none" style={{ color: "var(--text-4)" }}>No {metric.label.toLowerCase()} in the last {trend.days} days</p>}
            {over && hover != null && (
              <div className="absolute top-0 z-10 px-2.5 py-1.5 rounded-md text-xs whitespace-nowrap pointer-events-none"
                style={{
                  background: "var(--bg-raised)", border: "1px solid var(--border-card)", color: "var(--text-3)", boxShadow: "0 6px 16px var(--shadow)",
                  ...(hover < values.length / 2
                    ? { left: `calc(${((hover + 1) / values.length) * 100}% + 6px)` }
                    : { right: `calc(${(1 - hover / values.length) * 100}% + 6px)` }),
                }}>
                <b className="font-semibold tabular-nums" style={{ color: "var(--text-1)" }}>{metric.format(values[hover])}</b>
                <span className="block">{day(over.date, true)}</span>
              </div>
            )}
          </div>
          <div className="relative h-6 text-[11px]" style={{ color: "var(--text-4)" }} aria-hidden>
            {trend.daily.map((d, i) => i % every === 0 && (
              <span key={d.date} className="absolute top-2 whitespace-nowrap leading-none" style={{ left: `${(i / values.length) * 100}%` }}>{day(d.date)}</span>
            ))}
          </div>
        </div>
      </div>
      <table className="sr-only">
        <caption>{metric.label} per day, last {trend.days} days</caption>
        <tbody>{trend.daily.map((d, i) => <tr key={d.date}><th scope="row">{day(d.date)}</th><td>{metric.format(values[i])}</td></tr>)}</tbody>
      </table>
    </figure>
  );
}

function Panel({ title, action, children }: { title: string; action?: React.ReactNode; children: React.ReactNode }) {
  return (
    <section style={{ borderBottom: "1px solid var(--border)" }}>
      <div className="flex items-center justify-between gap-3 h-11 px-5">
        <h2 className="t-small font-semibold" style={{ color: "var(--text-1)" }}>{title}</h2>
        {action}
      </div>
      <div className="pb-2">{children}</div>
    </section>
  );
}

/** Label, share of the whole, count. */
function Breakdown({ rows }: { rows: [string, number][] }) {
  const total = rows.reduce((n, [, v]) => n + v, 0);
  return rows.map(([label, v]) => (
    <div key={label} className={s.listRow} style={{ minHeight: 30 }}>
      <span className="w-28 shrink-0">{label}</span>
      <span className="flex-1 h-1.5 rounded-full overflow-hidden" style={{ background: "var(--bg-subtle)" }} aria-hidden>
        <span className="block h-full rounded-full" style={{ width: `${total ? (v / total) * 100 : 0}%`, background: "var(--text-4)" }} />
      </span>
      <span className="w-10 text-right tabular-nums" style={{ color: "var(--text-1)" }}>{num(v)}</span>
    </div>
  ));
}

export default function OverviewSection({ data, error, loading, days, setDays, reload, go }: {
  data: Overview | null; error: string | null; loading: boolean; days: number;
  setDays: (d: number) => void; reload: () => void; go: (t: Tab) => void;
}) {
  const [metricId, setMetricId] = useState<Metric>("users");
  const [kind, setKind] = useState("");
  const metric = METRICS.find(m => m.id === metricId)!;
  const activity = data?.activity.filter(a => !kind || a.kind === kind) ?? [];

  const todo: [string, number, Tab][] = data ? [
    ["Paid orders to book with Shiprocket", data.orders.awaitingShipment, "orders"],
    ["Hire requests waiting for a reply", data.hires.pending, "hires"],
    ["Checkouts never paid", data.orders.unpaid, "orders"],
  ] : [];

  return (
    <section className="flex flex-col flex-1 min-h-0">
      <PageHead title="Overview">
        <Select label="Period" value={String(days)} onChange={v => setDays(Number(v))} options={[["7", "Last 7 days"], ["30", "Last 30 days"], ["90", "Last 90 days"]]} />
        <RefreshButton loading={loading} onClick={reload} />
      </PageHead>

      <div className={`${s.scroller} flex-1 min-h-0`} aria-busy={loading}>
        {error && <Empty text={error} />}
        {!data && !error && <Empty text="Loading…" />}
        {data && !error && (
          <>
            {/* Pick a number to chart it */}
            <div className="grid grid-cols-2 sm:grid-cols-3 xl:grid-cols-6" style={{ borderBottom: "1px solid var(--border)" }}>
              {METRICS.map(m => {
                const now = data.trend.daily.reduce((n, d) => n + d[m.id], 0);
                return (
                  <button key={m.id} className={s.metric} aria-pressed={m.id === metricId} onClick={() => setMetricId(m.id)}>
                    <span className="block text-xs" style={{ color: "var(--text-3)" }}>{m.label}</span>
                    <span className="block text-xl font-semibold mt-1 leading-tight" style={{ color: "var(--text-1)" }}>{m.format(now)}</span>
                    <span className="block text-xs mt-0.5 truncate" style={{ color: "var(--text-4)" }}>{m.format(data.trend.previous[m.id])} in previous {data.trend.days} days</span>
                  </button>
                );
              })}
            </div>

            <div className="grid xl:grid-cols-[minmax(0,1fr)_360px]">
              <div className="min-w-0 xl:border-r" style={{ borderColor: "var(--border)" }}>
                <div style={{ borderBottom: "1px solid var(--border)" }}><DailyChart trend={data.trend} metric={metric} /></div>

                <div className="flex items-center justify-between gap-3 h-12 px-5">
                  <h2 className="t-small font-semibold" style={{ color: "var(--text-1)" }}>Recent activity</h2>
                  <div className="flex items-center gap-2">
                  <Select label="Activity type" value={kind} onChange={setKind} options={[["", "All types"], ["order", "Orders"], ["hire", "Hire requests"], ["post", "Posts"], ["comment", "Comments"], ["story", "Stories"], ["signup", "Signups"]]} />
                  <button className={s.btn} onClick={() => go("activity")}>View all</button>
                  </div>
                </div>
                {activity.length === 0 ? <Empty text="No activity of this type recently." /> : (
                  <ul style={{ borderTop: "1px solid var(--border)" }}>
                    {activity.map(a => {
                      const body = (
                        <>
                          <span className="w-16 shrink-0 text-xs" style={{ color: "var(--text-4)" }}>{a.kind === "hire" ? "Hire" : ACTIVITY_KINDS[a.kind] ?? a.kind}</span>
                          <span className="flex-1 min-w-0 line-clamp-2 sm:line-clamp-1"><span className="font-medium" style={{ color: "var(--text-1)" }}>{a.who}</span> {a.text}</span>
                          <span className="shrink-0 text-xs tabular-nums" style={{ color: "var(--text-4)" }}><When at={a.at} /></span>
                        </>
                      );
                      return (
                        <li key={`${a.kind}-${a.id}`} style={{ borderBottom: "1px solid var(--border)" }}>
                          {a.link
                            ? <a href={a.link} target="_blank" rel="noopener noreferrer" className={s.listRow}>{body}</a>
                            : <button onClick={() => go(a.kind === "order" ? "orders" : "stories")} className={s.listRow}>{body}</button>}
                        </li>
                      );
                    })}
                  </ul>
                )}
              </div>

              <aside className="min-w-0 border-t xl:border-t-0" style={{ borderColor: "var(--border)" }}>
                <Panel title="Needs attention">
                  {todo.every(([, n]) => n === 0) && <p className={s.listRow}>Nothing is waiting on you.</p>}
                  {todo.filter(([, n]) => n > 0).map(([label, n, tab]) => (
                    <button key={label} className={s.listRow} onClick={() => go(tab)}>
                      <span className="flex-1">{label}</span>
                      <span className="tabular-nums font-medium" style={{ color: "var(--text-1)" }}>{num(n)}</span>
                      <ChevronRight size={14} style={{ color: "var(--text-5)" }} />
                    </button>
                  ))}
                </Panel>
                <Panel title="Orders, all time" action={<span className="text-xs" style={{ color: "var(--text-4)" }}>{rupees(data.orders.revenuePaise)} received</span>}>
                  <Breakdown rows={[["To book", data.orders.awaitingShipment], ["Processing", data.orders.processing], ["Shipped", data.orders.shipped], ["Delivered", data.orders.delivered]]} />
                </Panel>
                <Panel title="Hire requests, all time">
                  <Breakdown rows={[["Pending", data.hires.pending], ["Accepted", data.hires.accepted], ["Completed", data.hires.completed], ["Declined", data.hires.declined]]} />
                </Panel>
                <Panel title="Totals">
                  {([
                    ["Users", data.users.total, `${num(data.users.artists)} artists, ${num(data.users.clients)} clients`],
                    ["Posts", data.content.posts, `${num(data.content.galleryListings)} for sale`],
                    ["Comments", data.content.comments, `${num(data.content.commentsToday)} in 24 h`],
                    ["Conversations", data.messaging.conversations, `${num(data.messaging.messagesToday)} sent in 24 h`],
                    ["Live stories", data.content.activeStories, ""],
                  ] as const).map(([label, n, note]) => (
                    <div key={label} className={s.listRow} style={{ minHeight: 30 }}>
                      <span className="w-28 shrink-0">{label}</span>
                      <span className="flex-1 text-xs" style={{ color: "var(--text-4)" }}>{note}</span>
                      <span className="tabular-nums" style={{ color: "var(--text-1)" }}>{num(n)}</span>
                    </div>
                  ))}
                </Panel>
              </aside>
            </div>
          </>
        )}
      </div>
    </section>
  );
}
