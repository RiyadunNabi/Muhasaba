-- =============================================================================
-- Muhasaba: initial schema
--
-- All objects live in the `muhasaba` schema of a shared Supabase project.
-- After applying, add `muhasaba` to: Dashboard → Project Settings → API →
-- "Exposed schemas" (Data API settings), otherwise PostgREST returns 406/PGRST106.
--
-- Conventions
--   * user_id columns reference auth.users(id) directly and default to auth.uid().
--   * Every table has a UNIQUE (id, user_id) key so child rows can use composite
--     foreign keys (child_id, user_id). This makes it impossible for a row to
--     point at another user's data, even if RLS were misconfigured.
--   * Every table has updated_at, maintained by a trigger.
--   * RLS on every table: user_id = auth.uid().
-- =============================================================================

create schema if not exists muhasaba;

grant usage on schema muhasaba to authenticated, service_role;

-- -----------------------------------------------------------------------------
-- Helpers
-- -----------------------------------------------------------------------------

create or replace function muhasaba.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

-- -----------------------------------------------------------------------------
-- profiles (row is created by the app on first login)
-- -----------------------------------------------------------------------------

create table muhasaba.profiles (
  id                 uuid primary key default auth.uid()
                       references auth.users (id) on delete cascade,
  display_name       text,
  timezone           text not null default 'UTC',
  preferred_day_view text not null default 'list',
  created_at         timestamptz not null default now(),
  updated_at         timestamptz not null default now()
);

-- -----------------------------------------------------------------------------
-- tags (self-referencing: parent_id null = top-level tag, arbitrary depth)
-- -----------------------------------------------------------------------------

create table muhasaba.tags (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null default auth.uid()
                references auth.users (id) on delete cascade,
  parent_id   uuid,
  name        text not null check (char_length(btrim(name)) between 1 and 60),
  color       text check (color ~ '^#[0-9A-Fa-f]{6}$'),
  icon        text,
  is_archived boolean not null default false,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  constraint tags_id_user_key unique (id, user_id),
  constraint tags_parent_not_self check (parent_id is null or parent_id <> id),
  constraint tags_parent_fk foreign key (parent_id, user_id)
    references muhasaba.tags (id, user_id) on delete cascade
);

create index tags_user_idx on muhasaba.tags (user_id);
create index tags_parent_idx on muhasaba.tags (parent_id);

-- Prevent cycles (A → B → A) when a tag is re-parented.
create or replace function muhasaba.tags_prevent_cycle()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.parent_id is null then
    return new;
  end if;

  if exists (
    with recursive ancestors as (
      select t.id, t.parent_id
        from muhasaba.tags t
       where t.id = new.parent_id
      union all
      select t.id, t.parent_id
        from muhasaba.tags t
        join ancestors a on t.id = a.parent_id
    )
    select 1 from ancestors where id = new.id
  ) then
    raise exception 'A tag cannot be moved under one of its own sub-tags'
      using errcode = 'check_violation';
  end if;

  return new;
end;
$$;

create trigger tags_prevent_cycle
  before insert or update of parent_id on muhasaba.tags
  for each row execute function muhasaba.tags_prevent_cycle();

-- -----------------------------------------------------------------------------
-- card_templates
-- -----------------------------------------------------------------------------

create table muhasaba.card_templates (
  id            uuid primary key default gen_random_uuid(),
  user_id       uuid not null default auth.uid()
                  references auth.users (id) on delete cascade,
  tag_id        uuid not null,
  title         text not null check (char_length(btrim(title)) between 1 and 120),
  default_start time,
  default_end   time,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  constraint card_templates_id_user_key unique (id, user_id),
  constraint card_templates_tag_fk foreign key (tag_id, user_id)
    references muhasaba.tags (id, user_id)
);

create index card_templates_user_idx on muhasaba.card_templates (user_id);
create index card_templates_tag_idx on muhasaba.card_templates (tag_id);

-- -----------------------------------------------------------------------------
-- cards
-- tag_id points at the most specific tag chosen (a top-level tag or a sub-tag);
-- the top-level tag is derived by walking parent_id.
-- -----------------------------------------------------------------------------

create table muhasaba.cards (
  id           uuid primary key default gen_random_uuid(),
  user_id      uuid not null default auth.uid()
                 references auth.users (id) on delete cascade,
  tag_id       uuid not null,
  template_id  uuid,
  card_date    date not null,
  title        text not null check (char_length(btrim(title)) between 1 and 120),
  start_time   time,
  end_time     time,
  status       text not null default 'pending'
                 check (status in ('pending', 'done', 'skipped')),
  note         text,
  completed_at timestamptz,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  constraint cards_id_user_key unique (id, user_id),
  constraint cards_tag_fk foreign key (tag_id, user_id)
    references muhasaba.tags (id, user_id),
  constraint cards_template_fk foreign key (template_id, user_id)
    references muhasaba.card_templates (id, user_id)
    on delete set null (template_id)
);

create index cards_user_date_idx on muhasaba.cards (user_id, card_date);
create index cards_tag_idx on muhasaba.cards (tag_id);
create index cards_template_idx on muhasaba.cards (template_id);

-- Keep completed_at consistent with status.
create or replace function muhasaba.cards_sync_completed_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.status = 'done' then
    if tg_op = 'INSERT' or old.status is distinct from 'done' or new.completed_at is null then
      new.completed_at := coalesce(new.completed_at, now());
    end if;
  else
    new.completed_at := null;
  end if;
  return new;
end;
$$;

create trigger cards_sync_completed_at
  before insert or update of status, completed_at on muhasaba.cards
  for each row execute function muhasaba.cards_sync_completed_at();

-- -----------------------------------------------------------------------------
-- prayer_settings (one row per user)
-- -----------------------------------------------------------------------------

create table muhasaba.prayer_settings (
  user_id              uuid primary key default auth.uid()
                         references auth.users (id) on delete cascade,
  mode                 text not null default 'manual'
                         check (mode in ('manual', 'auto')),
  fajr_time            time,
  dhuhr_time           time,
  asr_time             time,
  maghrib_time         time,
  isha_time            time,
  default_duration_min int not null default 20
                         check (default_duration_min between 1 and 240),
  latitude             numeric check (latitude between -90 and 90),
  longitude            numeric check (longitude between -180 and 180),
  calc_method          text,
  created_at           timestamptz not null default now(),
  updated_at           timestamptz not null default now()
);

-- -----------------------------------------------------------------------------
-- habits + habit_streaks
-- -----------------------------------------------------------------------------

create table muhasaba.habits (
  id               uuid primary key default gen_random_uuid(),
  user_id          uuid not null default auth.uid()
                     references auth.users (id) on delete cascade,
  name             text not null check (char_length(btrim(name)) between 1 and 80),
  current_start_at timestamptz not null default now(),
  is_archived      boolean not null default false,
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now(),
  constraint habits_id_user_key unique (id, user_id)
);

create index habits_user_idx on muhasaba.habits (user_id);

create table muhasaba.habit_streaks (
  id         uuid primary key default gen_random_uuid(),
  habit_id   uuid not null,
  user_id    uuid not null default auth.uid()
               references auth.users (id) on delete cascade,
  started_at timestamptz not null,
  ended_at   timestamptz not null,
  note       text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint habit_streaks_id_user_key unique (id, user_id),
  constraint habit_streaks_range check (ended_at >= started_at),
  constraint habit_streaks_habit_fk foreign key (habit_id, user_id)
    references muhasaba.habits (id, user_id) on delete cascade
);

create index habit_streaks_habit_idx on muhasaba.habit_streaks (habit_id);
create index habit_streaks_user_idx on muhasaba.habit_streaks (user_id);

-- -----------------------------------------------------------------------------
-- updated_at triggers
-- -----------------------------------------------------------------------------

create trigger profiles_set_updated_at before update on muhasaba.profiles
  for each row execute function muhasaba.set_updated_at();
create trigger tags_set_updated_at before update on muhasaba.tags
  for each row execute function muhasaba.set_updated_at();
create trigger card_templates_set_updated_at before update on muhasaba.card_templates
  for each row execute function muhasaba.set_updated_at();
create trigger cards_set_updated_at before update on muhasaba.cards
  for each row execute function muhasaba.set_updated_at();
create trigger prayer_settings_set_updated_at before update on muhasaba.prayer_settings
  for each row execute function muhasaba.set_updated_at();
create trigger habits_set_updated_at before update on muhasaba.habits
  for each row execute function muhasaba.set_updated_at();
create trigger habit_streaks_set_updated_at before update on muhasaba.habit_streaks
  for each row execute function muhasaba.set_updated_at();

-- -----------------------------------------------------------------------------
-- Row Level Security
-- -----------------------------------------------------------------------------

alter table muhasaba.profiles        enable row level security;
alter table muhasaba.tags            enable row level security;
alter table muhasaba.card_templates  enable row level security;
alter table muhasaba.cards           enable row level security;
alter table muhasaba.prayer_settings enable row level security;
alter table muhasaba.habits          enable row level security;
alter table muhasaba.habit_streaks   enable row level security;

create policy profiles_owner on muhasaba.profiles
  for all to authenticated
  using (id = (select auth.uid()))
  with check (id = (select auth.uid()));

create policy tags_owner on muhasaba.tags
  for all to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

create policy card_templates_owner on muhasaba.card_templates
  for all to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

create policy cards_owner on muhasaba.cards
  for all to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

create policy prayer_settings_owner on muhasaba.prayer_settings
  for all to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

create policy habits_owner on muhasaba.habits
  for all to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

create policy habit_streaks_owner on muhasaba.habit_streaks
  for all to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

-- -----------------------------------------------------------------------------
-- Privileges (anon gets nothing: every table requires a logged-in user)
-- -----------------------------------------------------------------------------

grant select, insert, update, delete on all tables in schema muhasaba to authenticated;
grant all on all tables in schema muhasaba to service_role;
grant execute on all functions in schema muhasaba to authenticated, service_role;

alter default privileges in schema muhasaba
  grant select, insert, update, delete on tables to authenticated;
alter default privileges in schema muhasaba
  grant all on tables to service_role;
