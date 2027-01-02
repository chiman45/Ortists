"use client";

import { Fragment, useEffect, useState } from "react";
import { toast } from "sonner";
import { ChevronDown, ChevronRight } from "lucide-react";
import type { PayoutState, RevenueLine } from "@/lib/revenue";
import type { Revenue, RevenueArtist } from "./types";
import { Empty, Lead, PageHead, RefreshButton, Status, When, act, api, num, rupees, type Confirm, type Tone } from "./ui";
import s from "./admin.module.css";

const STATE: Record<PayoutState, { label: string; tone: Tone }> = {
  due:     { label: "Due now",              tone: "warn" },
  waiting: { label: "After delivery",       tone: "neutral" },
  paid:    { label: "Paid",                 tone: "good" },
  recover: { label: "Refunded, recover it", tone: "bad" },
};

const money = (paise: number, strong = false) =>
  <span style={{ color: paise && strong ? "var(--text-1)" : paise ? undefined : "var(--text-5)", fontWeight: paise && strong ? 600 : undefined }}>{rupees(paise)}</span>;
const plural = (n: number, word: string) => `${num(n)} ${word}${n === 1 ? "" : "s"}`;

export default function RevenueSection({ confirm, changed }: { confirm: Confirm; changed: () => void }) {
  const [data, setData] = useState<Revenue | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [nonce, setNonce] = useState(0);
  const [done, setDone] = useState(-1);
  const [open, setOpen] = useState<Set<string>>(new Set());

  useEffect(() => {
    let cancelled = false;
    api<Revenue>("revenue")
      .then(d => { if (!cancelled) { setData(d); setError(null); } })
      .catch(e => { if (!cancelled) setError(e instanceof Error ? e.message : "Could not load."); })
      .finally(() => { if (!cancelled) setDone(nonce); });
    return () => { cancelled = true; };
  }, [nonce]);

  const reload = () => setNonce(n => n + 1);
  const finish = (msg: string) => { toast.success(msg); reload(); changed(); };
  const toggle = (key: string) => setOpen(prev => {
    const next = new Set(prev);
    if (!next.delete(key)) next.add(key);
    return next;
  });

  const payAll = (a: RevenueArtist) => {
    const due = a.lines.filter(l => l.state === "due");
    confirm({
      title: `Record ${rupees(a.duePaise)} paid to ${a.name}?`,
      body: `Covers ${plural(due.length, "delivered order")}. Send the money by bank transfer or UPI first: this only records it and does not move any money.`,
      confirmLabel: "Record payout", withReason: true, reasonLabel: "Bank or UPI reference (optional, kept with the payout)",
      run: async ref => {
        await act("payouts", a.id!, { action: "pay", value: due.map(l => l.id).join(","), reason: ref });
        finish(`Payout to ${a.name} recorded`);
      },
    });
  };
  const undo = (a: RevenueArtist, { id, title, artistPaise: paise, state }: RevenueLine) => confirm(state === "recover" ? {
    title: `Mark ${rupees(paise)} recovered from ${a.name}?`,
    body: `The buyer of “${title}” was refunded after the artist was paid. Use this once the artist has returned the money. No money moves.`,
    confirmLabel: "Mark recovered",
    run: async () => { await act("payouts", a.id!, { action: "undo", value: id }); finish("Marked as recovered"); },
  } : {
    title: "Undo this payout record?",
    body: `${rupees(paise)} for “${title}” goes back to unpaid. Use this only if it was recorded by mistake. No money moves.`,
    confirmLabel: "Undo payout", danger: true,
    run: async () => { await act("payouts", a.id!, { action: "undo", value: id }); finish("Payout record removed"); },
  });

  const t = data?.totals;
  const figures: [string, number, string][] = t ? [
    ["Received from buyers", t.receivedPaise, plural(t.orders, "paid order")],
    ["Artists' share", t.artistPaise, "The price each artist set"],
    ["Ortists fee", t.feePaise, "30% on top of artist price"],
    ["Delivery charges", t.shippingPaise, "Collected for the courier"],
    ["Paid to artists", t.paidPaise, t.recoverPaise ? `${rupees(t.recoverPaise)} to recover` : "Recorded payouts"],
    ["Due to artists now", t.duePaise, `${rupees(t.waitingPaise)} more after delivery`],
  ] : [];

  return (
    <section className="flex flex-col flex-1 min-h-0">
      <PageHead title="Revenue" hint="Money received from buyers, and what each artist is owed. An artist's share is due once the order is delivered.">
        <RefreshButton loading={done !== nonce} onClick={reload} />
      </PageHead>

      <div className={`${s.scroller} flex-1 min-h-0`} aria-busy={done !== nonce}>
        {error ? <Empty text={error} /> : !data ? <Empty text="Loading…" /> : (
          <>
            {data.missing && (
              <p role="status" className="px-5 py-2.5 t-small" style={{ background: "var(--bg-subtle)", borderBottom: "1px solid var(--border)", color: "var(--text-2)" }}>
                Payouts can&apos;t be recorded yet. Run supabase/migrations/023_artist_payouts.sql in the Supabase SQL editor first.
              </p>
            )}
            <dl className="grid grid-cols-2 sm:grid-cols-3 xl:grid-cols-6" style={{ borderBottom: "1px solid var(--border)" }}>
              {figures.map(([label, paise, note]) => (
                <div key={label} className="px-5 py-3.5 min-w-0">
                  <dt className="text-xs" style={{ color: "var(--text-3)" }}>{label}</dt>
                  <dd className="text-xl font-semibold mt-1 leading-tight" style={{ color: "var(--text-1)" }}>{rupees(paise)}</dd>
                  <dd className="text-xs mt-0.5" style={{ color: "var(--text-4)" }}>{note}</dd>
                </div>
              ))}
            </dl>

            {data.artists.length === 0 ? <Empty text="No paid orders yet. When a buyer pays, the artist and their share appear here." /> : (
              <table className={s.table}>
                <thead><tr>
                  <th scope="col">Artist</th>
                  <th scope="col" className={s.num}>Paid orders</th>
                  <th scope="col" className={s.num}>Received</th>
                  <th scope="col" className={s.num}>Ortists fee</th>
                  <th scope="col" className={s.num}>Artist share</th>
                  <th scope="col" className={s.num}>Paid out</th>
                  <th scope="col" className={s.num}>After delivery</th>
                  <th scope="col" className={s.num}>Due now</th>
                  <th scope="col" className={s.menuCell}><span className="sr-only">Actions</span></th>
                </tr></thead>
                <tbody>
                  {data.artists.map(a => {
                    const key = a.id ?? "none";
                    const isOpen = open.has(key);
                    return (
                      <Fragment key={key}>
                        <tr>
                          <td>
                            <div className="flex items-center gap-2">
                              <button onClick={() => toggle(key)} className="p-1 -ml-1.5 shrink-0" aria-expanded={isOpen} aria-label={`Orders of ${a.name}`}>
                                {isOpen ? <ChevronDown size={15} /> : <ChevronRight size={15} />}
                              </button>
                              <Lead image={a.avatar} round title={a.name} href={a.username ? `/u/${encodeURIComponent(a.username)}` : null} sub={a.username ? `@${a.username}` : undefined} />
                            </div>
                          </td>
                          <td className={s.num}>{num(a.orders)}</td>
                          <td className={s.num}>{money(a.receivedPaise)}</td>
                          <td className={s.num}>{money(a.feePaise)}</td>
                          <td className={s.num}>{money(a.artistPaise, true)}</td>
                          <td className={s.num}>{money(a.paidPaise)}</td>
                          <td className={s.num}>{money(a.waitingPaise)}</td>
                          <td className={s.num}>{money(a.duePaise, true)}</td>
                          <td className={s.menuCell}>
                            {a.duePaise > 0 && a.id && <button className={s.btn} disabled={data.missing} onClick={() => payAll(a)}>Record payout</button>}
                          </td>
                        </tr>
                        {isOpen && (
                          <tr className={s.subRow}>
                            <td colSpan={9}>
                              <table className={s.table}>
                                <thead><tr>
                                  <th scope="col">Artwork</th><th scope="col">Ordered</th><th scope="col">Order status</th>
                                  <th scope="col" className={s.num}>Buyer paid</th><th scope="col" className={s.num}>Delivery</th>
                                  <th scope="col" className={s.num}>Ortists fee</th><th scope="col" className={s.num}>Artist share</th>
                                  <th scope="col">Payout</th><th scope="col"><span className="sr-only">Actions</span></th>
                                </tr></thead>
                                <tbody>
                                  {a.lines.map(l => (
                                    <tr key={l.id}>
                                      <td><Lead image={l.image} title={l.title} /></td>
                                      <td><When at={l.at} /></td>
                                      <td className="capitalize">{l.status}</td>
                                      <td className={s.num}>{money(l.receivedPaise)}</td>
                                      <td className={s.num}>{money(l.shippingPaise)}</td>
                                      <td className={s.num}>{money(l.feePaise)}</td>
                                      <td className={s.num}>{money(l.artistPaise, true)}</td>
                                      <td>
                                        <Status tone={STATE[l.state].tone}>{STATE[l.state].label}</Status>
                                        {l.paidAt && <span className="block text-xs" style={{ color: "var(--text-4)" }}><When at={l.paidAt} />{l.reference ? `, ref ${l.reference}` : ""}</span>}
                                      </td>
                                      <td className={s.num}>{l.paidAt && a.id && <button className={s.btn} onClick={() => undo(a, l)}>{l.state === "recover" ? "Mark recovered" : "Undo"}</button>}</td>
                                    </tr>
                                  ))}
                                </tbody>
                              </table>
                            </td>
                          </tr>
                        )}
                      </Fragment>
                    );
                  })}
                </tbody>
              </table>
            )}
          </>
        )}
      </div>
    </section>
  );
}
