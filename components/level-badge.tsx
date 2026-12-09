import { createClient } from "@/lib/supabase/server";
import { habitXp, level, taskXp } from "@/lib/stats";
import { demoCheckins, demoDoneCount } from "@/lib/demo";
import { hasEnvVars } from "@/lib/utils";
import { connection } from "next/server";

type Level = { xp: number; level: number; progress: number };

// Demo mode calculates with lib/stats.ts. With a database, the RPC today_summary has the same rules,
// so the web app and the Mac app show the same level.
async function load(): Promise<Level | null> {
  if (!hasEnvVars) {
    await connection(); // demo data depends on today's date, so render per request
    const today = new Date().toISOString().slice(0, 10);
    const byHabit = Map.groupBy(demoCheckins(today), (c) => c.habit_id);
    const xp = [...byHabit.values()].reduce(
      (sum, cs) => sum + habitXp(cs.map((c) => c.day)),
      taskXp(demoDoneCount),
    );
    return { xp, ...level(xp) };
  }
  const supabase = await createClient();
  // XP and level do not depend on the time zone, so the default (UTC) is fine here.
  const { data, error } = await supabase.rpc("today_summary");
  return error ? null : (data as Level);
}

export async function LevelBadge() {
  const data = await load();
  if (!data) return null;
  const { xp, level: lvl, progress } = data;
  const pct = Math.round(progress * 100);

  return (
    <div className="flex items-center gap-2 text-xs">
      <span className="rounded-md bg-primary px-2 py-0.5 font-bold text-primary-foreground shadow-glow">
        Lv {lvl}
      </span>
      <div
        role="progressbar"
        aria-label={`Level ${lvl} progress`}
        aria-valuenow={pct}
        aria-valuemin={0}
        aria-valuemax={100}
        className="hidden h-2 w-24 overflow-hidden rounded-full bg-muted sm:block"
      >
        <div className="h-full rounded-full bg-gradient-to-r from-primary/60 to-primary" style={{ width: `${pct}%` }} />
      </div>
      <span className="tabular-nums text-muted-foreground">{xp} XP</span>
    </div>
  );
}
