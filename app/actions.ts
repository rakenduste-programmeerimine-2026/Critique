"use server";

// Server actions. Contract: docs/PLAN.md, "Server actions". RLS limits every query to the signed-in user.
// The task and check-in rules are in Postgres (trigger tasks_rules, RPC toggle_checkin), so the web app
// and the Mac app give the same result. These actions only check the input.
import { revalidatePath } from "next/cache";
import { createClient } from "@/lib/supabase/server";
import { isDay } from "@/lib/stats";
import { STATUSES, type TaskStatus } from "@/lib/types";
import { hasEnvVars } from "@/lib/utils";

type Result = { error: string } | undefined;

const NO_USER = hasEnvVars ? "Please sign in." : "Demo mode: add the Supabase env vars to save changes.";

async function signedIn() {
  if (!hasEnvVars) return null;
  const supabase = await createClient();
  const { data } = await supabase.auth.getClaims();
  return data?.claims ? supabase : null;
}

// RLS hides other users' rows, so a foreign id looks the same as a missing one.
const NOT_FOUND = "Task not found.";
const isStatus = (s: unknown): s is TaskStatus => STATUSES.some((x) => x.value === s);
const done = () => revalidatePath("/protected", "layout"); // layout too, so the XP badge updates

export async function addHabit(formData: FormData): Promise<Result> {
  const supabase = await signedIn();
  if (!supabase) return { error: NO_USER };
  const name = String(formData.get("name") ?? "").trim();
  const emoji = String(formData.get("emoji") ?? "").trim() || null;
  if (name.length < 1 || name.length > 60) return { error: "Name must be 1–60 characters." };
  if (emoji && emoji.length > 16) return { error: "Emoji is too long." };
  const { error } = await supabase.from("habits").insert({ name, emoji });
  if (error) return { error: error.message };
  done();
}

export async function archiveHabit(id: string): Promise<Result> {
  const supabase = await signedIn();
  if (!supabase) return { error: NO_USER };
  const { error } = await supabase
    .from("habits")
    .update({ archived_at: new Date().toISOString() })
    .eq("id", String(id));
  if (error) return { error: error.message };
  done();
}

/** `timeZone` is the IANA name from the browser. The RPC uses it for "today" and rejects a future day. */
export async function toggleCheckin(habitId: string, day: string, timeZone: string): Promise<Result> {
  const supabase = await signedIn();
  if (!supabase) return { error: NO_USER };
  day = String(day);
  if (!isDay(day)) return { error: "Bad day." };
  const { error } = await supabase.rpc("toggle_checkin", {
    p_habit_id: String(habitId),
    p_day: day,
    p_tz: String(timeZone || "UTC"),
  });
  if (error) return { error: error.message };
  done();
}

export async function addTask(formData: FormData): Promise<Result> {
  const supabase = await signedIn();
  if (!supabase) return { error: NO_USER };
  const title = String(formData.get("title") ?? "").trim();
  const status = formData.get("status") ?? "todo";
  if (title.length < 1 || title.length > 200) return { error: "Title must be 1–200 characters." };
  if (!isStatus(status)) return { error: "Bad status." };
  // The trigger sets position (end of the status) and done_at.
  const { error } = await supabase.from("tasks").insert({ title, status });
  if (error) return { error: error.message };
  done();
}

export async function updateTask(
  id: string,
  patch: { title?: string; status?: TaskStatus; position?: number },
): Promise<Result> {
  const supabase = await signedIn();
  if (!supabase) return { error: NO_USER };
  const update: Record<string, unknown> = {};
  if (patch.title !== undefined) {
    const title = String(patch.title).trim();
    if (title.length < 1 || title.length > 200) return { error: "Title must be 1–200 characters." };
    update.title = title;
  }
  if (patch.position !== undefined) {
    if (!Number.isInteger(patch.position) || patch.position < 0) return { error: "Bad position." };
    update.position = patch.position;
  }
  if (patch.status !== undefined) {
    if (!isStatus(patch.status)) return { error: "Bad status." };
    update.status = patch.status; // The trigger sets done_at when the status changes.
  }
  if (!Object.keys(update).length) return;
  const { data, error } = await supabase.from("tasks").update(update).eq("id", String(id)).select("id");
  if (error) return { error: error.message };
  if (!data.length) return { error: NOT_FOUND };
  done();
}

export async function deleteTask(id: string): Promise<Result> {
  const supabase = await signedIn();
  if (!supabase) return { error: NO_USER };
  const { error } = await supabase.from("tasks").delete().eq("id", String(id));
  if (error) return { error: error.message };
  done();
}
