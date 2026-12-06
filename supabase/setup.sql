-- Waypoint — Learning Tracker
-- One-time setup script. Run this in your Supabase project's SQL Editor
-- (Project → SQL Editor → New query → paste this whole file → Run).
--
-- This creates all the tables, indexes, security policies, and helper
-- functions the app needs. Your data stays entirely inside this Supabase
-- project — the app never sends it anywhere else.
--
-- The whole script is idempotent: it is safe to re-run against a database
-- created by an earlier version of it, and it will migrate that database
-- forward in place without losing rows.

-- ---------------------------------------------------------------------
-- Extensions
-- ---------------------------------------------------------------------
create extension if not exists "pgcrypto";

-- ---------------------------------------------------------------------
-- Tables
-- ---------------------------------------------------------------------

create table if not exists public.tracks (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  name text not null,
  description text,
  color text,
  status text not null default 'active' check (status in ('active', 'paused', 'archived')),
  created_at timestamptz not null default now()
);

create table if not exists public.topics (
  id uuid primary key default gen_random_uuid(),
  track_id uuid not null references public.tracks (id) on delete cascade,
  title text not null,
  status text not null default 'not_started' check (status in ('not_started', 'in_progress', 'done')),
  sort_order integer not null default 0,
  created_at timestamptz not null default now()
);

create table if not exists public.tasks (
  id uuid primary key default gen_random_uuid(),
  topic_id uuid not null references public.topics (id) on delete cascade,
  title text not null,
  done boolean not null default false,
  priority text not null default 'none' check (priority in ('none', 'low', 'medium', 'high')),
  due_date date,
  completed_at timestamptz,
  recurrence text check (recurrence in ('daily', 'weekdays', 'weekly', 'monthly')),
  sort_order integer not null default 0,
  created_at timestamptz not null default now()
);

-- How well you know a topic (shaky / okay / solid). Safe to re-run.
alter table public.topics add column if not exists confidence text;
alter table public.topics drop constraint if exists topics_confidence_check;
alter table public.topics add constraint topics_confidence_check
  check (confidence is null or confidence in ('shaky', 'okay', 'solid'));

-- Repeating tasks. Safe to re-run: older databases gain the column in
-- place and every existing task simply doesn't repeat.
alter table public.tasks add column if not exists recurrence text;
alter table public.tasks drop constraint if exists tasks_recurrence_check;
alter table public.tasks add constraint tasks_recurrence_check
  check (recurrence is null or recurrence in ('daily', 'weekdays', 'weekly', 'monthly'));

-- The day a task was picked as one of that day's few. Safe to re-run:
-- existing tasks simply aren't picked for any day.
alter table public.tasks add column if not exists planned_on date;
create index if not exists tasks_user_planned_idx on public.tasks (user_id, planned_on) where planned_on is not null;

-- Safe to re-run against an existing database created before these
-- reminder-related columns were removed.
alter table public.tasks drop column if exists remind_me;
alter table public.tasks drop column if exists reminder_lead_days;

-- Free-form notes. A note with a task_id is that task's own page; deleting
-- the task keeps the note (task_id becomes null) so what you wrote down
-- is never lost along with a checklist item. `content` is HTML from the
-- note editor.
create table if not exists public.notes (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  task_id uuid references public.tasks (id) on delete set null,
  title text not null default '',
  content text not null default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- Flashcards, written into notes as "question :: answer" lines. Deleting a
-- note deletes the cards that came from it.
create table if not exists public.cards (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  note_id uuid references public.notes (id) on delete cascade,
  front text not null,
  back text not null,
  due date not null default current_date,
  interval_days integer not null default 0,
  ease real not null default 2.5,
  reps integer not null default 0,
  lapses integer not null default 0,
  last_reviewed_at timestamptz,
  created_at timestamptz not null default now()
);

-- Focus timer: minutes of focused time, optionally against a task. If the
-- task is deleted the time still counts, just against nothing.
create table if not exists public.focus_sessions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  task_id uuid references public.tasks (id) on delete set null,
  started_at timestamptz not null default now(),
  minutes integer not null check (minutes between 1 and 1440),
  created_at timestamptz not null default now()
);

-- Waypoints: the one line written when closing a day. Deleting a track
-- keeps its lines, tied to nothing.
create table if not exists public.waypoints (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  track_id uuid references public.tracks (id) on delete set null,
  day date not null default current_date,
  text text not null check (char_length(text) between 1 and 2000),
  created_at timestamptz not null default now()
);

create index if not exists waypoints_user_day_idx on public.waypoints (user_id, day desc);

create index if not exists focus_sessions_user_started_idx on public.focus_sessions (user_id, started_at desc);

create index if not exists cards_user_due_idx on public.cards (user_id, due);
create index if not exists cards_note_idx on public.cards (note_id);

create unique index if not exists notes_task_id_key on public.notes (task_id) where task_id is not null;
create index if not exists notes_user_updated_idx on public.notes (user_id, updated_at desc);

create or replace function public.notes_touch()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists notes_touch on public.notes;
create trigger notes_touch
  before update on public.notes
  for each row execute function public.notes_touch();

-- Removed: reminders and Web Push are no longer part of the app.
drop table if exists public.push_subscriptions;
drop table if exists public.reminder_prefs;

-- ---------------------------------------------------------------------
-- Attachments — images and audio clips embedded in a note's body.
--
-- Private bucket: every object lives under a path stamped with its
-- owner's user id, and the policies below only let you read, write and
-- delete under your own. The app hands an <img>/<audio> tag a signed URL
-- that expires after an hour, so a copied link stops working rather than
-- exposing the file forever. Re-running this script on a project created
-- when the bucket was public makes it private.
-- ---------------------------------------------------------------------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'attachments',
  'attachments',
  false,
  26214400, -- 25 MiB
  array[
    'image/png', 'image/jpeg', 'image/gif', 'image/webp', 'image/svg+xml',
    'audio/mpeg', 'audio/wav', 'audio/ogg', 'audio/mp4', 'audio/webm', 'audio/x-m4a'
  ]
)
on conflict (id) do update
  set public = excluded.public,
      file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

-- Per-account ceiling on attachments: 2,000 files and 1 GiB. Reads
-- storage.objects as its owner, so the count covers every file whatever
-- the caller's own policies allow; the range on name (rather than foldername) lets the (bucket_id, name)
-- index find just this person's files.
create or replace function public.attachment_quota_ok()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select count(*) < 2000 and coalesce(sum((o.metadata ->> 'size')::bigint), 0) < 1073741824
    from storage.objects o
   where o.bucket_id = 'attachments'
     and o.name collate "C" >= (select auth.uid())::text || '/'
     and o.name collate "C" <  (select auth.uid())::text || '0';
$$;

revoke execute on function public.attachment_quota_ok() from public, anon;
grant execute on function public.attachment_quota_ok() to authenticated;

drop policy if exists "attachments_owner_write" on storage.objects;
create policy "attachments_owner_write" on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'attachments'
    and (storage.foldername(name))[1] = (select auth.uid())::text
    and public.attachment_quota_ok()
  );

-- Signing a URL, listing a folder and removing a file all need SELECT,
-- so without this one a person couldn't view or clean up their own files.
drop policy if exists "attachments_owner_read" on storage.objects;
create policy "attachments_owner_read" on storage.objects
  for select to authenticated
  using (bucket_id = 'attachments' and (storage.foldername(name))[1] = (select auth.uid())::text);

drop policy if exists "attachments_owner_delete" on storage.objects;
create policy "attachments_owner_delete" on storage.objects
  for delete to authenticated
  using (bucket_id = 'attachments' and (storage.foldername(name))[1] = (select auth.uid())::text);

-- ---------------------------------------------------------------------
-- Denormalized ownership
--
-- topics and tasks each carry their owner's user_id. It is redundant with
-- topic -> track -> user_id, and it is what makes the app hold up with a
-- lot of rows:
--
--   * RLS becomes `auth.uid() = user_id` — a single indexed equality —
--     instead of a correlated EXISTS that joins two parent tables for
--     every candidate row. That subquery is what turns a "give me this
--     user's due tasks" query into a scan of everybody's tasks.
--   * Every "across all my tracks" query (Focus Now, per-track progress)
--     can be answered from one index on tasks rather than a three-table
--     join.
--
-- The column is never accepted from the client: the trigger below always
-- derives it from the parent row, so it cannot be spoofed or drift.
-- ---------------------------------------------------------------------

alter table public.topics add column if not exists user_id uuid references auth.users (id) on delete cascade;
alter table public.tasks  add column if not exists user_id uuid references auth.users (id) on delete cascade;

-- tasks also carry their track. Focus Now walks the user's *active*
-- tracks and takes the top few open tasks from each, so it never reads
-- rows belonging to a paused or archived track at all. Without this
-- column that filter lives two joins away, and archiving a large track
-- leaves the dashboard skipping over its rows on every query.
alter table public.tasks add column if not exists track_id uuid references public.tracks (id) on delete cascade;

-- Backfill anything created before the column existed. Batched by track so
-- a large existing database doesn't do it as one giant statement.
update public.topics tp
   set user_id = t.user_id
  from public.tracks t
 where t.id = tp.track_id
   and tp.user_id is distinct from t.user_id;

update public.tasks ts
   set user_id = tp.user_id,
       track_id = tp.track_id
  from public.topics tp
 where tp.id = ts.topic_id
   and (ts.user_id is distinct from tp.user_id or ts.track_id is distinct from tp.track_id);

create or replace function public.topics_set_owner()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  select t.user_id into new.user_id from public.tracks t where t.id = new.track_id;
  if new.user_id is null then
    raise exception 'track % does not exist', new.track_id;
  end if;
  -- Append to the end of the track when the caller didn't pick a position.
  if new.sort_order is null then
    select coalesce(max(sort_order), -1) + 1 into new.sort_order
      from public.topics where track_id = new.track_id;
  end if;
  return new;
end;
$$;

create or replace function public.tasks_set_owner()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  select tp.user_id, tp.track_id into new.user_id, new.track_id
    from public.topics tp where tp.id = new.topic_id;
  if new.user_id is null then
    raise exception 'topic % does not exist', new.topic_id;
  end if;
  if new.sort_order is null then
    select coalesce(max(sort_order), -1) + 1 into new.sort_order
      from public.tasks where topic_id = new.topic_id;
  end if;
  -- completed_at is derived from `done` rather than trusted from the
  -- client, so the two can never disagree.
  if new.done and new.completed_at is null then
    new.completed_at := now();
  elsif not new.done then
    new.completed_at := null;
  end if;
  return new;
end;
$$;

drop trigger if exists topics_set_owner on public.topics;
create trigger topics_set_owner
  before insert or update of track_id on public.topics
  for each row execute function public.topics_set_owner();

drop trigger if exists tasks_set_owner on public.tasks;
create trigger tasks_set_owner
  before insert or update of topic_id, done on public.tasks
  for each row execute function public.tasks_set_owner();

-- Moving a track to another owner (not something the app does, but the
-- data model shouldn't be able to end up inconsistent) re-stamps its
-- descendants.
create or replace function public.tracks_cascade_owner()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  update public.topics set user_id = new.user_id where track_id = new.id;
  update public.tasks set user_id = new.user_id where track_id = new.id;
  update public.topic_counts set user_id = new.user_id where track_id = new.id;
  return null;
end;
$$;

drop trigger if exists tracks_cascade_owner on public.tracks;
create trigger tracks_cascade_owner
  after update of user_id on public.tracks
  for each row when (old.user_id is distinct from new.user_id)
  execute function public.tracks_cascade_owner();

-- Moving a topic between tracks re-stamps its tasks.
create or replace function public.topics_cascade_track()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  update public.tasks set track_id = new.track_id, user_id = new.user_id
   where topic_id = new.id;
  update public.topic_counts set track_id = new.track_id, user_id = new.user_id
   where topic_id = new.id;
  return null;
end;
$$;

drop trigger if exists topics_cascade_track on public.topics;
create trigger topics_cascade_track
  after update of track_id, user_id on public.topics
  for each row when (old.track_id is distinct from new.track_id
                     or old.user_id is distinct from new.user_id)
  execute function public.topics_cascade_track();

alter table public.topics alter column user_id set not null;
alter table public.tasks  alter column user_id set not null;
alter table public.tasks  alter column track_id set not null;

-- sort_order is assigned by the triggers above when the client omits it,
-- so it must be nullable on the way in. It is never null on the way out.
alter table public.topics alter column sort_order drop default;
alter table public.tasks  alter column sort_order drop default;
alter table public.topics alter column sort_order drop not null;
alter table public.tasks  alter column sort_order drop not null;

-- ---------------------------------------------------------------------
-- Length limits
--
-- Generous ceilings, far beyond anything typed by hand, so one account
-- can't fill the database through the API. The app and the Markdown
-- import keep to the same numbers (src/lib/limits.ts).
-- ---------------------------------------------------------------------
do $$
declare
  c record;
begin
  for c in
    select * from (values
      ('tracks', 'tracks_name_length',        'char_length(name) <= 200'),
      ('tracks', 'tracks_description_length', 'description is null or char_length(description) <= 1000'),
      ('topics', 'topics_title_length',       'char_length(title) <= 500'),
      ('tasks',  'tasks_title_length',        'char_length(title) <= 1000'),
      ('notes',  'notes_title_length',        'char_length(title) <= 500'),
      ('notes',  'notes_content_length',      'char_length(content) <= 1000000'),
      ('cards',  'cards_front_length',        'char_length(front) <= 5000'),
      ('cards',  'cards_back_length',         'char_length(back) <= 5000')
    ) as v(tbl, name, expr)
  loop
    if not exists (select 1 from pg_constraint where conname = c.name) then
      -- not valid: enforced for every new write, without failing this
      -- script on a project that already holds a longer row.
      execute format('alter table public.%I add constraint %I check (%s) not valid', c.tbl, c.name, c.expr);
    end if;
  end loop;
end $$;

-- ---------------------------------------------------------------------
-- Indexes
--
-- Each one backs a specific query the app makes. The partial indexes
-- matter most: Focus Now only ever looks at unfinished tasks, which stays
-- a small slice even when the table is mostly completed history.
-- ---------------------------------------------------------------------

create index if not exists tracks_user_status_idx on public.tracks (user_id, status, created_at desc);
create index if not exists topics_track_sort_idx on public.topics (track_id, sort_order, created_at);
create index if not exists topics_user_id_idx on public.topics (user_id);
create index if not exists tasks_topic_sort_idx on public.tasks (topic_id, sort_order, created_at);

-- Focus Now / per-track progress: one index answers "this user's open
-- tasks", newest schema keeps `done` in the key so both halves of the
-- done/total count come from the same scan.
create index if not exists tasks_user_done_idx on public.tasks (user_id, done);
create index if not exists tasks_user_open_due_idx on public.tasks (user_id, due_date) where done = false;

-- Focus Now's priority tiers, each ordered by the column it ranks on so
-- the tier's LIMIT can stop the scan early instead of sorting everything.
-- Keyed by track, because the tiers are driven by the user's active
-- tracks: rows under an archived track are never visited.
create index if not exists tasks_track_open_due_idx on public.tasks (track_id, due_date) where done = false;
create index if not exists tasks_track_priority_idx on public.tasks (track_id, priority, created_at) where done = false;
create index if not exists tasks_track_created_idx on public.tasks (track_id, created_at) where done = false;

drop index if exists public.tasks_open_due_idx;
drop index if exists public.tasks_due_date_idx;
drop index if exists public.topics_track_id_idx;
drop index if exists public.tasks_topic_id_idx;
drop index if exists public.push_subscriptions_user_id_idx;

-- ---------------------------------------------------------------------
-- Row Level Security — every user can only ever see their own rows.
-- ---------------------------------------------------------------------

alter table public.tracks enable row level security;
alter table public.topics enable row level security;
alter table public.tasks enable row level security;
alter table public.notes enable row level security;
alter table public.cards enable row level security;
alter table public.focus_sessions enable row level security;
alter table public.waypoints enable row level security;

drop policy if exists "tracks_owner_all" on public.tracks;
create policy "tracks_owner_all" on public.tracks
  for all using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

-- topics/tasks are checked against their own user_id column, which the
-- triggers above derive from the parent. INSERT arrives with user_id
-- already stamped by the BEFORE trigger, so the WITH CHECK still proves
-- the caller owns the parent track.
drop policy if exists "topics_owner_all" on public.topics;
create policy "topics_owner_all" on public.topics
  for all using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

drop policy if exists "tasks_owner_all" on public.tasks;
create policy "tasks_owner_all" on public.tasks
  for all using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

drop policy if exists "notes_owner_all" on public.notes;
create policy "notes_owner_all" on public.notes
  for all using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

drop policy if exists "cards_owner_all" on public.cards;
create policy "cards_owner_all" on public.cards
  for all using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

drop policy if exists "focus_sessions_owner_all" on public.focus_sessions;
create policy "focus_sessions_owner_all" on public.focus_sessions
  for all using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

drop policy if exists "waypoints_owner_all" on public.waypoints;
create policy "waypoints_owner_all" on public.waypoints
  for all using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

-- ---------------------------------------------------------------------
-- Progress counters
--
-- The sidebar and the track header show "done / total" on every page.
-- Computing that with count(*) means reading every task row the user
-- owns each time — around a third of a second once an account holds a
-- million tasks, on a query that runs on every navigation.
--
-- So the counts are maintained instead of derived: one row per topic,
-- updated by statement-level triggers on tasks. The triggers use
-- transition tables, so a bulk insert of twenty thousand tasks costs one
-- grouped UPDATE rather than twenty thousand of them.
-- ---------------------------------------------------------------------

create table if not exists public.topic_counts (
  topic_id    uuid primary key references public.topics (id) on delete cascade,
  track_id    uuid not null references public.tracks (id) on delete cascade,
  user_id     uuid not null references auth.users (id) on delete cascade,
  done_count  integer not null default 0,
  total_count integer not null default 0
);

create index if not exists topic_counts_user_track_idx on public.topic_counts (user_id, track_id);

alter table public.topic_counts enable row level security;

-- Read-only to clients: the counters are derived data, maintained solely
-- by the triggers below.
drop policy if exists "topic_counts_owner_read" on public.topic_counts;
create policy "topic_counts_owner_read" on public.topic_counts
  for select using ((select auth.uid()) = user_id);

create or replace function public.topic_counts_apply(deltas jsonb)
returns void
language sql
volatile
security definer
set search_path = public
as $$
  insert into public.topic_counts (topic_id, track_id, user_id, done_count, total_count)
  select tp.id, tp.track_id, tp.user_id,
         (d ->> 'done')::integer, (d ->> 'total')::integer
    from jsonb_array_elements(deltas) d
    join public.topics tp on tp.id = (d ->> 'topic_id')::uuid
  on conflict (topic_id) do update
    set done_count  = greatest(0, public.topic_counts.done_count  + excluded.done_count),
        total_count = greatest(0, public.topic_counts.total_count + excluded.total_count);
$$;

create or replace function public.tasks_counts_insert()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  perform public.topic_counts_apply((
    select coalesce(jsonb_agg(jsonb_build_object(
             'topic_id', s.topic_id, 'done', s.d, 'total', s.t)), '[]'::jsonb)
      from (
        select topic_id,
               count(*) filter (where done) as d,
               count(*)                     as t
          from new_rows group by topic_id
      ) s
  ));
  return null;
end;
$$;

create or replace function public.tasks_counts_delete()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  perform public.topic_counts_apply((
    select coalesce(jsonb_agg(jsonb_build_object(
             'topic_id', s.topic_id, 'done', s.d, 'total', s.t)), '[]'::jsonb)
      from (
        select topic_id,
               -count(*) filter (where done) as d,
               -count(*)                     as t
          from old_rows group by topic_id
      ) s
  ));
  return null;
end;
$$;

-- An update can flip `done` and/or move a task to another topic, so it is
-- applied as a removal from the old topic and an addition to the new one.
create or replace function public.tasks_counts_update()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  perform public.topic_counts_apply((
    select coalesce(jsonb_agg(jsonb_build_object(
             'topic_id', topic_id, 'done', d, 'total', t)), '[]'::jsonb)
      from (
        select topic_id, sum(d) as d, sum(t) as t from (
          select o.topic_id,
                 case when o.done then -1 else 0 end as d,
                 -1 as t
            from old_rows o
          union all
          select n.topic_id,
                 case when n.done then 1 else 0 end as d,
                 1 as t
            from new_rows n
        ) x group by topic_id
      ) y
  ));
  return null;
end;
$$;

drop trigger if exists tasks_counts_insert on public.tasks;
create trigger tasks_counts_insert
  after insert on public.tasks
  referencing new table as new_rows
  for each statement execute function public.tasks_counts_insert();

drop trigger if exists tasks_counts_delete on public.tasks;
create trigger tasks_counts_delete
  after delete on public.tasks
  referencing old table as old_rows
  for each statement execute function public.tasks_counts_delete();

drop trigger if exists tasks_counts_update on public.tasks;
create trigger tasks_counts_update
  after update on public.tasks
  referencing old table as old_rows new table as new_rows
  for each statement execute function public.tasks_counts_update();

-- A topic starts life with a zero row so an empty topic still reports 0/0.
create or replace function public.topics_counts_insert()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.topic_counts (topic_id, track_id, user_id, done_count, total_count)
  values (new.id, new.track_id, new.user_id, 0, 0)
  on conflict (topic_id) do update
    set track_id = excluded.track_id, user_id = excluded.user_id;
  return null;
end;
$$;

drop trigger if exists topics_counts_insert on public.topics;
create trigger topics_counts_insert
  after insert or update of track_id, user_id on public.topics
  for each row execute function public.topics_counts_insert();

-- Backfill: rebuilds every counter from the tasks table. Runs once on a
-- database that predates this table, and is a no-op afterwards — it is
-- also the thing to run by hand if the counters are ever suspected of
-- having drifted.
create or replace function public.rebuild_topic_counts()
returns void
language sql
volatile
security definer
set search_path = public
as $$
  insert into public.topic_counts (topic_id, track_id, user_id, done_count, total_count)
  select tp.id, tp.track_id, tp.user_id,
         coalesce(c.done, 0), coalesce(c.total, 0)
    from public.topics tp
    left join (
      select topic_id,
             count(*) filter (where done) as done,
             count(*)                     as total
        from public.tasks group by topic_id
    ) c on c.topic_id = tp.id
  on conflict (topic_id) do update
    set track_id    = excluded.track_id,
        user_id     = excluded.user_id,
        done_count  = excluded.done_count,
        total_count = excluded.total_count;
$$;

do $$
begin
  if not exists (select 1 from public.topic_counts limit 1) then
    perform public.rebuild_topic_counts();
  end if;
end $$;

-- ---------------------------------------------------------------------
-- Aggregates
--
-- These read the maintained counters, so their cost scales with how many
-- topics a person has, not with how many tasks they have written.
-- ---------------------------------------------------------------------

-- Done/total per track, for the sidebar and the track header.
create or replace function public.track_progress()
returns table (track_id uuid, done bigint, total bigint)
language sql
stable
security invoker
set search_path = public
as $$
  select c.track_id, sum(c.done_count)::bigint, sum(c.total_count)::bigint
    from public.topic_counts c
   where c.user_id = (select auth.uid())
   group by c.track_id
  having sum(c.total_count) > 0;
$$;

-- Done/total per topic within one track, so a track page with hundreds of
-- collapsed topics is one request instead of one request per topic.
create or replace function public.topic_progress(p_track_id uuid)
returns table (topic_id uuid, done bigint, total bigint)
language sql
stable
security invoker
set search_path = public
as $$
  select c.topic_id, c.done_count::bigint, c.total_count::bigint
    from public.topic_counts c
   where c.user_id = (select auth.uid())
     and c.track_id = p_track_id;
$$;

-- ---------------------------------------------------------------------
-- Focus Now
--
-- The ranking is five tiers: overdue, due within two days, then high and
-- medium priority, then everything else. Expressing that as one ORDER BY
-- over a CASE forces Postgres to sort every open task the user has —
-- half a second once an account is large. Each tier is instead its own
-- index-ordered query with its own LIMIT, so the work is proportional to
-- how many rows get returned rather than how many exist.
-- ---------------------------------------------------------------------
-- The result gained a column (recurrence), and Postgres won't change a
-- function's return type in place, hence the drop.
drop function if exists public.focus_tasks(integer);
-- p_today is the caller's own calendar day. The database runs on UTC, so
-- without it "overdue" and "due soon" are a day off for anyone far from
-- UTC around midnight (00:00-05:30 in India). Older app versions don't
-- send it and get the server's day, as before.
create or replace function public.focus_tasks(p_limit integer default 50, p_today date default null)
returns table (
  id uuid,
  topic_id uuid,
  title text,
  done boolean,
  priority text,
  due_date date,
  completed_at timestamptz,
  recurrence text,
  sort_order integer,
  created_at timestamptz,
  topic_title text,
  track_id uuid,
  track_name text
)
language sql
stable
security invoker
set search_path = public
as $$
with
  args as (
    select greatest(1, least(coalesce(p_limit, 50), 200)) as lim,
           coalesce(p_today, current_date) as today
  ),
  -- The tiers are driven by the user's active tracks, so paused and
  -- archived ones are never opened. That is what keeps the cost tied to
  -- how much is on screen rather than to how much has been archived.
  live as (
    select t.id from public.tracks t
     where t.user_id = (select auth.uid()) and t.status = 'active'
  ),
  tier0 as ( -- overdue
    select x.* from live a cross join lateral (
      select ts.*, 0 as tier from public.tasks ts
       where ts.track_id = a.id and ts.done = false
         and ts.due_date < (select today from args)
       order by ts.due_date asc limit (select lim from args)
    ) x order by x.due_date asc limit (select lim from args)
  ),
  tier1 as ( -- due within two days
    select x.* from live a cross join lateral (
      select ts.*, 1 as tier from public.tasks ts
       where ts.track_id = a.id and ts.done = false
         and ts.due_date >= (select today from args) and ts.due_date <= (select today from args) + 2
       order by ts.due_date asc limit (select lim from args)
    ) x order by x.due_date asc limit (select lim from args)
  ),
  tier2 as ( -- high priority, nothing imminent
    select x.* from live a cross join lateral (
      select ts.*, 2 as tier from public.tasks ts
       where ts.track_id = a.id and ts.done = false
         and ts.priority = 'high'
         and (ts.due_date is null or ts.due_date > (select today from args) + 2)
       order by ts.created_at asc limit (select lim from args)
    ) x order by x.created_at asc limit (select lim from args)
  ),
  tier3 as ( -- medium priority
    select x.* from live a cross join lateral (
      select ts.*, 3 as tier from public.tasks ts
       where ts.track_id = a.id and ts.done = false
         and ts.priority = 'medium'
         and (ts.due_date is null or ts.due_date > (select today from args) + 2)
       order by ts.created_at asc limit (select lim from args)
    ) x order by x.created_at asc limit (select lim from args)
  ),
  tier4 as ( -- everything else
    select x.* from live a cross join lateral (
      select ts.*, 4 as tier from public.tasks ts
       where ts.track_id = a.id and ts.done = false
         and ts.priority not in ('high', 'medium')
         and (ts.due_date is null or ts.due_date > (select today from args) + 2)
       -- Topics in progress come first, so a track with a thousand
       -- tasks cannot crowd them out of the per-track limit.
       order by (select tp.status = 'in_progress' from public.topics tp where tp.id = ts.topic_id) desc,
                ts.created_at asc
       limit (select lim from args)
    ) x order by x.created_at asc limit (select lim from args)
  ),
  candidates as (
    select * from tier0 union all select * from tier1 union all
    select * from tier2 union all select * from tier3 union all select * from tier4
  )
select c.id, c.topic_id, c.title, c.done, c.priority, c.due_date,
       c.completed_at, c.recurrence, c.sort_order, c.created_at,
       tp.title as topic_title, c.track_id, t.name as track_name
  from candidates c
  join public.topics tp on tp.id = c.topic_id
  join public.tracks t  on t.id  = c.track_id
 order by c.tier, c.due_date asc nulls last,
          (tp.status <> 'in_progress'), tp.sort_order, c.sort_order, c.created_at asc
 limit (select lim from args);
$$;

-- ---------------------------------------------------------------------
-- Markdown import
--
-- One statement, one transaction. The old client-side loop issued a
-- request per topic, so a failure partway through a large import left a
-- half-written track behind and there was no way to tell how far it got.
-- ---------------------------------------------------------------------
create or replace function public.import_track(payload jsonb)
returns uuid
language plpgsql
volatile
security invoker
set search_path = public
as $$
declare
  v_uid        uuid := (select auth.uid());
  v_track_id   uuid;
  v_topic      jsonb;
  v_topic_id   uuid;
  v_topic_idx  integer := 0;
  v_task_count integer;
begin
  if v_uid is null then
    raise exception 'not authenticated';
  end if;

  v_task_count := (
    select count(*)
      from jsonb_array_elements(coalesce(payload -> 'topics', '[]'::jsonb)) tp,
           jsonb_array_elements(coalesce(tp -> 'tasks', '[]'::jsonb))
  );
  if v_task_count > 20000 then
    raise exception 'import too large: % tasks (limit 20000)', v_task_count;
  end if;

  if nullif(trim(coalesce(payload ->> 'trackName', '')), '') is null then
    raise exception 'import needs a track name';
  end if;

  insert into public.tracks (user_id, name, description)
  values (v_uid,
          trim(payload ->> 'trackName'),
          nullif(trim(coalesce(payload ->> 'description', '')), ''))
  returning id into v_track_id;

  for v_topic in select * from jsonb_array_elements(coalesce(payload -> 'topics', '[]'::jsonb))
  loop
    insert into public.topics (track_id, title, sort_order, status)
    values (
      v_track_id,
      v_topic ->> 'title',
      v_topic_idx,
      case
        when jsonb_array_length(coalesce(v_topic -> 'tasks', '[]'::jsonb)) > 0
         and not exists (
               select 1 from jsonb_array_elements(v_topic -> 'tasks') tk
                where coalesce((tk ->> 'done')::boolean, false) = false
             )
        then 'done' else 'not_started'
      end
    )
    returning id into v_topic_id;

    -- A task with details (the rest of a long line, sub-bullets) also gets
    -- its own note, which is where the task's page shows them.
    with new_tasks as (
      insert into public.tasks (topic_id, title, done, priority, due_date, recurrence, sort_order)
      select v_topic_id,
             tk ->> 'title',
             coalesce((tk ->> 'done')::boolean, false),
             coalesce(nullif(tk ->> 'priority', ''), 'none'),
             nullif(tk ->> 'dueDate', '')::date,
             nullif(tk ->> 'recurrence', ''),
             (ordinality - 1)::integer
        from jsonb_array_elements(coalesce(v_topic -> 'tasks', '[]'::jsonb)) with ordinality as t(tk, ordinality)
      returning id, sort_order
    )
    insert into public.notes (user_id, task_id, title, content)
    select v_uid, nt.id, src.title, src.details
      from new_tasks nt
      join (
        select tk ->> 'title' as title,
               nullif(tk ->> 'details', '') as details,
               (ordinality - 1)::integer as idx
          from jsonb_array_elements(coalesce(v_topic -> 'tasks', '[]'::jsonb)) with ordinality as t(tk, ordinality)
      ) src on src.idx = nt.sort_order
     where src.details is not null;

    v_topic_idx := v_topic_idx + 1;
  end loop;

  return v_track_id;
end;
$$;

-- ---------------------------------------------------------------------
-- Rate limits for the public Edge Functions
--
-- link-preview has to be callable without a session (guest and Drive
-- users have none), so it counts calls per caller IP here. Every function
-- instance shares this table, which an in-memory counter can't do. Only
-- the service role (the function itself) can call it.
-- ---------------------------------------------------------------------
create table if not exists public.rate_limits (
  key          text not null,
  window_start timestamptz not null,
  hits         integer not null default 0,
  primary key (key, window_start)
);

alter table public.rate_limits enable row level security;

-- True while `p_key` has made at most `p_max` calls in the current
-- window of `p_window_seconds`.
create or replace function public.rate_limit_hit(p_key text, p_max integer, p_window_seconds integer)
returns boolean
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_window timestamptz := to_timestamp(floor(extract(epoch from now()) / p_window_seconds) * p_window_seconds);
  v_hits   integer;
begin
  insert into public.rate_limits (key, window_start, hits)
  values (p_key, v_window, 1)
  on conflict (key, window_start) do update set hits = public.rate_limits.hits + 1
  returning hits into v_hits;
  -- Old windows are cleared now and then rather than on every call.
  if random() < 0.01 then
    delete from public.rate_limits where window_start < now() - interval '1 hour';
  end if;
  return v_hits <= p_max;
end;
$$;

revoke execute on function public.rate_limit_hit(text, integer, integer) from public, anon, authenticated;
grant execute on function public.rate_limit_hit(text, integer, integer) to service_role;

-- ---------------------------------------------------------------------
-- Deleting your account
--
-- Removes the signed-in person's auth user; every table above references
-- auth.users with on delete cascade, so all of their rows go with it. The
-- app removes their attachment files through the Storage API first,
-- since storage objects can't be deleted from SQL.
-- ---------------------------------------------------------------------
create or replace function public.delete_my_account()
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
begin
  if v_uid is null then
    raise exception 'not authenticated';
  end if;
  delete from auth.users where id = v_uid;
end;
$$;

revoke execute on function public.delete_my_account() from public, anon;
grant execute on function public.delete_my_account() to authenticated;

-- ---------------------------------------------------------------------
-- Internal functions are not part of the API
--
-- Everything in the public schema is reachable as /rest/v1/rpc/<name> by
-- default, and Postgres grants EXECUTE to everyone on a new function. The
-- trigger and counter-maintenance functions below are only ever run by
-- the database itself, as their owner, so nobody needs to call them — and
-- topic_counts_apply in particular would let a signed-in user adjust
-- another user's progress counters. Triggers don't need the caller to
-- hold EXECUTE, so revoking it changes nothing for the app.
--
-- The app's own entry points (track_progress, topic_progress,
-- focus_tasks, import_track, delete_my_account, attachment_quota_ok) are
-- left alone.
-- ---------------------------------------------------------------------
revoke execute on function
  public.topic_counts_apply(jsonb),
  public.rebuild_topic_counts(),
  public.tasks_counts_insert(),
  public.tasks_counts_update(),
  public.tasks_counts_delete(),
  public.topics_counts_insert(),
  public.tasks_set_owner(),
  public.topics_set_owner(),
  public.topics_cascade_track(),
  public.tracks_cascade_owner()
from public, anon, authenticated;

-- ---------------------------------------------------------------------
-- Done. Next: copy this project's URL and anon key (Project Settings →
-- API) into the app's "Connect your Supabase project" screen.
-- ---------------------------------------------------------------------
