-- Everything the Mac widget and the menu-bar app show, in one call. Issue #23.
-- XP, level and streak rules are the same as lib/stats.ts: habitXp, taskXp, level, currentStreak.
-- "Today" uses the time zone of the user (p_tz), not UTC.
-- The function runs with the rights of the caller, so RLS limits every query to the caller's rows.

create or replace function public.today_summary(p_tz text default 'UTC')
returns jsonb
language sql
stable
security invoker
set search_path = ''
as $$
  with today as (
    -- An unknown time zone name raises an error here.
    select (now() at time zone p_tz)::date as d
  ),
  -- Consecutive days of one habit get the same grp (gaps and islands).
  runs as (
    select c.habit_id, c.day,
           c.day - (row_number() over (partition by c.habit_id order by c.day))::int as grp
    from public.checkins c
  ),
  -- run_day: 1 for the first day of a run, 2 for the second, and so on.
  ranked as (
    select r.habit_id, r.grp, r.day,
           row_number() over (partition by r.habit_id, r.grp order by r.day) as run_day
    from runs r
  ),
  -- All check-ins count, also those of archived habits, same as the web level badge.
  xp as (
    select (
      coalesce((select sum(case when k.run_day >= 3 then 15 else 10 end) from ranked k), 0)
      + 5 * (select count(*) from public.tasks t where t.status = 'done')
    )::bigint as total
  ),
  -- start_xp and next_xp: the XP where this level starts and where the next level starts.
  lvl as (
    select v.total, v.level,
           100 * (v.level - 1) * (v.level - 1) as start_xp,
           100 * v.level * v.level as next_xp
    from (select x.total, floor(sqrt(x.total / 100.0))::int + 1 as level from xp x) v
  ),
  -- The run that holds today, or yesterday if today is not done. Days after today do not count.
  streaks as (
    select r.habit_id, count(*)::int as streak
    from runs r, today
    where r.day <= today.d
      and r.grp = (
        select r2.grp from runs r2
        where r2.habit_id = r.habit_id and r2.day in (today.d, today.d - 1)
        order by r2.day desc
        limit 1
      )
    group by r.habit_id
  )
  select jsonb_build_object(
    'xp', l.total,
    'level', l.level,
    'progress', (l.total - l.start_xp)::float8 / (l.next_xp - l.start_xp),
    'habits', coalesce((
      select jsonb_agg(jsonb_build_object(
               'id', h.id,
               'name', h.name,
               'emoji', h.emoji,
               'done_today', exists (select 1 from public.checkins c where c.habit_id = h.id and c.day = today.d),
               'streak', coalesce(s.streak, 0)
             ) order by h.created_at)
      from public.habits h
      left join streaks s on s.habit_id = h.id
      where h.archived_at is null
    ), '[]'::jsonb),
    'tasks', coalesce((
      select jsonb_agg(jsonb_build_object(
               'id', t.id, 'title', t.title, 'status', t.status, 'position', t.position
             ) order by t.status = 'todo', t.position)
      from (
        select t.* from public.tasks t
        where t.status in ('todo', 'in_progress')
        order by t.status = 'todo', t.position
        limit 20
      ) t
    ), '[]'::jsonb)
  )
  from lvl l, today
$$;

revoke execute on function public.today_summary(text) from public, anon;
grant execute on function public.today_summary(text) to authenticated;
