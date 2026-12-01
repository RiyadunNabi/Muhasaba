-- Development seed data for Muhasaba.
-- Inserts a starter tag tree for the OLDEST user in auth.users.
-- Run in the SQL editor after you have signed in to the app at least once.
-- Safe to re-run: does nothing if that user already has tags.

do $$
declare
  uid       uuid;
  eating    uuid;
  study     uuid;
  coding    uuid;
  prayer    uuid;
begin
  select id into uid from auth.users order by created_at limit 1;
  if uid is null then
    raise notice 'No users yet: sign in once, then re-run seed.sql';
    return;
  end if;

  if exists (select 1 from muhasaba.tags where user_id = uid) then
    raise notice 'User % already has tags; skipping seed', uid;
    return;
  end if;

  insert into muhasaba.tags (user_id, name, color, icon)
    values (uid, 'Eating', '#F59E0B', 'restaurant') returning id into eating;
  insert into muhasaba.tags (user_id, name, color, icon)
    values (uid, 'Study', '#3B82F6', 'school') returning id into study;
  insert into muhasaba.tags (user_id, name, color, icon)
    values (uid, 'Prayer', '#10B981', 'mosque') returning id into prayer;

  insert into muhasaba.tags (user_id, name, color, icon) values
    (uid, 'Sleeping', '#6366F1', 'bedtime'),
    (uid, 'Power Nap', '#8B5CF6', 'nap'),
    (uid, 'Exercise', '#F97316', 'fitness'),
    (uid, 'Work', '#14B8A6', 'work'),
    (uid, 'Quran', '#10B981', 'book'),
    (uid, 'Family', '#EC4899', 'people'),
    (uid, 'Break', '#06B6D4', 'break'),
    (uid, 'Commute', '#64748B', 'commute'),
    (uid, 'Personal Care', '#84CC16', 'health');

  insert into muhasaba.tags (user_id, parent_id, name, color, icon)
    values (uid, study, 'Coding', '#6366F1', 'code') returning id into coding;
  insert into muhasaba.tags (user_id, parent_id, name, color, icon) values
    (uid, study, 'Reading', '#06B6D4', 'book'),
    (uid, study, 'Classes', '#3B82F6', 'school');
  insert into muhasaba.tags (user_id, parent_id, name, color)
    values (uid, coding, 'Algorithms', '#8B5CF6');

  insert into muhasaba.tags (user_id, parent_id, name, color)
  select uid, prayer, p.name, '#10B981'
    from unnest(array['Fajr', 'Dhuhr', 'Asr', 'Maghrib', 'Isha']) as p(name);

  insert into muhasaba.tags (user_id, parent_id, name, color)
  select uid, eating, m.name, '#F59E0B'
    from unnest(array['Breakfast', 'Lunch', 'Dinner']) as m(name);

  insert into muhasaba.prayer_settings
    (user_id, fajr_time, dhuhr_time, asr_time, maghrib_time, isha_time)
  values (uid, '05:00', '13:00', '16:30', '17:30', '19:00')
  on conflict (user_id) do nothing;
end;
$$;
