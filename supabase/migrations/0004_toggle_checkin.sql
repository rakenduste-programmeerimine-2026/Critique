-- Check in a habit, or remove the check-in, for the signed-in user. Issue #22.
-- Returns true when the day is now done, false when the function deleted the check-in.
-- "Today" uses the time zone of the user (p_tz), not UTC.
-- The function runs with the rights of the caller, so RLS applies to every query.

create or replace function public.toggle_checkin(p_habit_id uuid, p_day date, p_tz text default 'UTC')
returns boolean
language plpgsql
security invoker
set search_path = ''
as $$
begin
  -- An unknown time zone name raises an error here.
  if p_day > (now() at time zone p_tz)::date then
    raise exception 'You can''t check in a future day.';
  end if;

  -- RLS hides the habits of other users, so this also stops a check-in on them.
  if not exists (select 1 from public.habits h where h.id = p_habit_id) then
    raise exception 'Habit not found.';
  end if;

  delete from public.checkins c where c.habit_id = p_habit_id and c.day = p_day;
  if found then
    return false;
  end if;

  -- on conflict: a parallel toggle that already inserted the row is not an error.
  insert into public.checkins (habit_id, day) values (p_habit_id, p_day)
  on conflict (habit_id, day) do nothing;
  return true;
end;
$$;

revoke execute on function public.toggle_checkin(uuid, date, text) from public, anon;
grant execute on function public.toggle_checkin(uuid, date, text) to authenticated;
