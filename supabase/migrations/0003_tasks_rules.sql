-- Task rules in the database, so every client (web app, Mac app, plain REST) gets the same result. Issue #21.
-- On insert: position = end of the status, done_at = now() only for a done task.
-- On update: done_at follows a status change, and does not change otherwise.
-- The function runs with the rights of the caller, so RLS also limits the max(position) lookup.

create or replace function public.tasks_rules() returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_op = 'INSERT' then
    select coalesce(max(t.position) + 1, 0) into new.position
    from public.tasks t
    where t.user_id = new.user_id and t.status = new.status;
  end if;

  if tg_op = 'INSERT' or new.status is distinct from old.status then
    new.done_at := case when new.status = 'done' then now() end;
  else
    new.done_at := old.done_at;
  end if;
  return new;
end;
$$;

create or replace trigger tasks_rules
  before insert or update on public.tasks
  for each row execute function public.tasks_rules();
