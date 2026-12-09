"use client";

import { useOptimistic, useState, useSyncExternalStore, useTransition } from "react";
import { Archive } from "lucide-react";
import { archiveHabit, toggleCheckin } from "@/app/actions";
import { completion, currentStreak, daysInMonth, habitXp } from "@/lib/stats";
import type { Checkin, Habit } from "@/lib/types";
import { cn } from "@/lib/utils";

type Props = {
  habits: Pick<Habit, "id" | "name" | "emoji">[];
  checkins: Checkin[];
  month: string;
  today: string;
};

const same = (a: Checkin, b: Checkin) => a.habit_id === b.habit_id && a.day === b.day;
const fmt = new Intl.DateTimeFormat("en", { month: "short", day: "numeric", timeZone: "UTC" });
const weekday = new Intl.DateTimeFormat("en", { weekday: "narrow", timeZone: "UTC" });
// Edge case: a browser with no time zone sends UTC.
const timeZone = () => Intl.DateTimeFormat().resolvedOptions().timeZone || "UTC";
// "YYYY-MM-DD" in the time zone of the browser, the same day the RPC toggle_checkin uses.
const localToday = () => new Intl.DateTimeFormat("en-CA", { timeZone: timeZone() }).format(new Date());
const noSubscribe = () => () => {};

export function HabitGrid({ habits, checkins, month, today: serverToday }: Props) {
  // The server renders with its UTC day. After hydration the grid uses the day of the browser.
  const today = useSyncExternalStore(noSubscribe, localToday, () => serverToday);
  const [optimistic, toggle] = useOptimistic(checkins, (state, c: Checkin) =>
    state.some((x) => same(x, c)) ? state.filter((x) => !same(x, c)) : [...state, c],
  );
  const [, startTransition] = useTransition();
  const [error, setError] = useState("");

  const days = Array.from(
    { length: daysInMonth(month) },
    (_, i) => `${month}-${String(i + 1).padStart(2, "0")}`,
  );

  function onToggle(c: Checkin) {
    startTransition(async () => {
      toggle(c);
      setError((await toggleCheckin(c.habit_id, c.day, timeZone()))?.error ?? "");
    });
  }

  function onArchive(id: string, name: string) {
    if (!confirm(`Archive "${name}"? It leaves the grid, but its XP stays.`)) return;
    startTransition(async () => setError((await archiveHabit(id))?.error ?? ""));
  }

  if (!habits.length)
    return (
      <div className="rounded-2xl border border-dashed p-10 text-center text-muted-foreground">
        <p className="text-2xl" aria-hidden>🌱</p>
        <p className="mt-2">No habits yet. Add your first one above.</p>
      </div>
    );

  return (
    <div className="space-y-2">
      {error && <p role="alert" className="text-sm text-destructive">{error}</p>}
      <div className="overflow-x-auto rounded-2xl border bg-card/80 shadow-sm">
        <table className="w-full border-collapse text-sm">
          <thead>
            <tr className="text-xs text-muted-foreground">
              <th scope="col" className="sticky left-0 z-10 bg-card px-4 py-3 text-left font-medium">Habit</th>
              {days.map((d) => (
                <th
                  key={d}
                  scope="col"
                  aria-current={d === today ? "date" : undefined}
                  className="w-6 px-0.5 py-2 text-center font-normal tabular-nums"
                >
                  <span className="block text-[10px] opacity-60">{weekday.format(new Date(d))}</span>
                  <span className={cn("mx-auto flex size-5 items-center justify-center rounded-full", d === today && "bg-primary font-bold text-primary-foreground")}>
                    {Number(d.slice(8))}
                  </span>
                </th>
              ))}
              <th scope="col" className="px-2 font-medium" title="Completion this month">%</th>
              <th scope="col" className="px-2 font-medium" title="Current streak"><span aria-label="Streak">🔥</span></th>
              <th scope="col" className="px-2 font-medium" title="XP"><span aria-label="XP">⭐</span></th>
              <th scope="col"><span className="sr-only">Actions</span></th>
            </tr>
          </thead>
          <tbody>
            {habits.map((h) => {
              const done = optimistic.filter((c) => c.habit_id === h.id).map((c) => c.day);
              const doneSet = new Set(done);
              const streak = currentStreak(done, today);
              const label = `${h.emoji ? h.emoji + " " : ""}${h.name}`;
              return (
                <tr key={h.id} className="group border-t transition-colors hover:bg-muted/30">
                  <th scope="row" className="sticky left-0 z-10 bg-card px-4 py-3 text-left font-medium whitespace-nowrap max-w-48 truncate">
                    {label}
                  </th>
                  {days.map((d) => {
                    const on = doneSet.has(d);
                    return (
                      <td key={d} className={cn("px-0.5 text-center", d === today && "bg-primary/5")}>
                        <button
                          type="button"
                          disabled={d > today}
                          aria-pressed={on}
                          aria-label={`${h.name}, ${fmt.format(new Date(d))}`}
                          onClick={() => onToggle({ habit_id: h.id, day: d })}
                          className={cn(
                            "size-4 rounded-full transition hover:scale-125 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring disabled:cursor-not-allowed disabled:opacity-30",
                            on ? "bg-primary shadow-glow" : "bg-muted hover:bg-muted-foreground/40",
                          )}
                        />
                      </td>
                    );
                  })}
                  <td className="px-2 text-center tabular-nums text-muted-foreground">{completion(done, month, today)}%</td>
                  <td className={cn("px-2 text-center font-medium tabular-nums", streak > 0 ? "text-orange-400" : "text-muted-foreground")}>
                    {streak}
                  </td>
                  <td className="px-2 text-center font-medium tabular-nums text-amber-300">{habitXp(done)}</td>
                  <td className="px-2">
                    <button
                      type="button"
                      onClick={() => onArchive(h.id, h.name)}
                      aria-label={`Archive ${h.name}`}
                      className="rounded p-1 text-muted-foreground [@media(hover:hover)]:opacity-0 transition-opacity hover:text-foreground group-hover:opacity-100 focus-visible:opacity-100 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring"
                    >
                      <Archive className="size-4" />
                    </button>
                  </td>
                </tr>
              );
            })}
          </tbody>
        </table>
      </div>
    </div>
  );
}
