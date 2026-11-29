-- Fantasy Fitness: workout routines
--
-- Each player picks a routine preset for their class during onboarding (the presets
-- live in the app, Models/RoutinePresets.swift) and can change any exercise, set, rep
-- or distance. The routine is saved here through `save_routine`, which checks it, and
-- `generate_quests` builds each daily quest from it:
--   * Days rotate in order from `cycle_start` (day 1 is the day the routine was picked).
--   * Every four weeks from `cycle_start` follow the deload cycle: weeks 1-3 as written,
--     week 4 is a deload (half the sets, 85% of any set weight, 60% of distance and time).
--   * A rest day is the usual "Rest at the Inn" quest (sleep 7+ hours).
-- Players without a routine (accounts from before this migration) keep the old
-- rotation of class quest templates until they pick one.
-- Safe to re-run.

-- ---------------------------------------------------------------------------
-- Cardio time objectives (the enum value is added in 20261128000000)
-- ---------------------------------------------------------------------------

create or replace function public.objective_progress(
  p_user uuid, o public.quest_objectives, p_from date, p_to date, p_since timestamptz
) returns numeric
language sql stable security definer set search_path = public as $$
  select case o.metric
    when 'lift' then (
      select count(*)::numeric
      from workout_sets s
      join workouts w on w.id = s.workout_id
      where w.user_id = p_user
        and w.completed_at is not null
        and w.workout_date between p_from and p_to
        and lower(trim(s.exercise)) = lower(trim(o.exercise))
        and s.reps >= coalesce(o.min_reps, 1)
        and s.weight_lb >= coalesce(o.min_weight_lb, 0))
    when 'workouts' then (
      select count(*)::numeric
      from workouts w
      where w.user_id = p_user and w.completed_at is not null and w.workout_date between p_from and p_to)
    when 'protein_days' then (
      select count(*)::numeric
      from (
        select m.eaten_on
        from meal_logs m
        where m.user_id = p_user and m.eaten_on between p_from and p_to
        group by m.eaten_on
        having sum(m.protein_g) >= (select protein_target_g from profiles where id = p_user)
      ) days)
    when 'sleep_nights' then (
      select count(*)::numeric
      from sleep_logs s
      where s.user_id = p_user and s.night_of between p_from and p_to and s.hours >= coalesce(o.min_hours, 7))
    when 'step_days' then (
      select count(*)::numeric
      from step_logs s
      where s.user_id = p_user and s.logged_on between p_from and p_to and s.steps >= 8000)
    when 'distance_km' then (
      select coalesce(sum(c.distance_km), 0)
      from cardio_logs c
      where c.user_id = p_user and c.logged_on between p_from and p_to)
    when 'cardio_minutes' then (
      select coalesce(sum(c.duration_min), 0)
      from cardio_logs c
      where c.user_id = p_user and c.logged_on between p_from and p_to)
    when 'weekly_quests' then (
      select count(*)::numeric
      from quests q
      where q.user_id = p_user and q.kind = 'weekly' and q.completed_at >= p_since)
    else 0
  end
$$;

-- ---------------------------------------------------------------------------
-- Table
-- ---------------------------------------------------------------------------

-- days: [{name, rest, exercises: [{type: lift|distance|duration, name, sets?, reps?, weight_lb?, km?, minutes?}]}]
create table if not exists public.routines (
  user_id uuid primary key references public.profiles (id) on delete cascade,
  preset_id text check (preset_id is null or char_length(preset_id) between 1 and 60),
  name text not null check (char_length(name) between 1 and 40),
  days jsonb not null,
  cycle_start date not null,
  updated_at timestamptz not null default now()
);

alter table public.routines enable row level security;

drop policy if exists "Read own routine" on public.routines;
create policy "Read own routine" on public.routines
  for select to authenticated using (user_id = auth.uid());

-- Written only through save_routine, which checks the routine.
revoke all on public.routines from anon, authenticated;
grant select on public.routines to authenticated;

-- ---------------------------------------------------------------------------
-- Checking a routine
-- ---------------------------------------------------------------------------

-- Reads a whole or decimal number from an exercise, or explains what's wrong.
create or replace function public.routine_number(
  e jsonb, p_key text, p_label text, p_min numeric, p_max numeric, p_whole boolean
) returns numeric
language plpgsql immutable as $$
declare
  v numeric;
begin
  if jsonb_typeof(e -> p_key) is distinct from 'number' then
    raise exception '% needs a % between % and %.', e ->> 'name', p_label, p_min, p_max;
  end if;
  v := (e ->> p_key)::numeric;
  if v < p_min or v > p_max or (p_whole and v <> floor(v)) then
    raise exception '% needs a % between % and %.', e ->> 'name', p_label, p_min, p_max;
  end if;
  return v;
end;
$$;

-- Raises an exception, worded for the player, if a routine can't be used.
-- The app mirrors these limits in RoutineRules (Models/Routine.swift); keep them equal.
create or replace function public.validate_routine_days(p_days jsonb) returns void
language plpgsql immutable as $$
declare
  d jsonb;
  e jsonb;
  v_day text;
  v_name text;
  v_type text;
  v_training integer := 0;
  v_sets numeric;
  v_km numeric;
  v_minutes numeric;
  v_distances integer;
  v_durations integer;
  v_lifts text[];
begin
  if jsonb_typeof(p_days) is distinct from 'array' then
    raise exception 'A routine needs between 1 and 14 days.';
  end if;
  if jsonb_array_length(p_days) not between 1 and 14 then
    raise exception 'A routine needs between 1 and 14 days.';
  end if;
  if octet_length(p_days::text) > 20000 then
    raise exception 'That routine is too long to save.';
  end if;

  for d in select value from jsonb_array_elements(p_days) loop
    if jsonb_typeof(d) <> 'object' then
      raise exception 'A routine day is missing its details.';
    end if;
    v_day := trim(coalesce(d ->> 'name', ''));
    if char_length(v_day) not between 1 and 40 then
      raise exception 'Every day needs a name of up to 40 characters.';
    end if;
    if coalesce(d ->> 'rest', 'false') = 'true' then
      continue;
    end if;

    v_training := v_training + 1;
    if jsonb_typeof(d -> 'exercises') is distinct from 'array' then
      raise exception '% needs between 1 and 12 exercises.', v_day;
    end if;
    if jsonb_array_length(d -> 'exercises') not between 1 and 12 then
      raise exception '% needs between 1 and 12 exercises.', v_day;
    end if;

    v_sets := 0; v_km := 0; v_minutes := 0; v_distances := 0; v_durations := 0; v_lifts := '{}';
    for e in select value from jsonb_array_elements(d -> 'exercises') loop
      v_name := trim(coalesce(e ->> 'name', ''));
      if char_length(v_name) not between 1 and 80 then
        raise exception 'Every exercise in % needs a name of up to 80 characters.', v_day;
      end if;
      v_type := e ->> 'type';
      if v_type = 'lift' then
        -- The same lift twice in a day would count the same sets twice.
        if lower(v_name) = any (v_lifts) then
          raise exception '% lists % twice. Combine them into one exercise.', v_day, v_name;
        end if;
        v_lifts := v_lifts || lower(v_name);
        v_sets := v_sets + public.routine_number(e, 'sets', 'number of sets', 1, 10, true);
        perform public.routine_number(e, 'reps', 'number of reps', 1, 100, true);
        if e ? 'weight_lb' then
          perform public.routine_number(e, 'weight_lb', 'weight in lb', 0, 2000, false);
        end if;
      elsif v_type = 'distance' then
        v_distances := v_distances + 1;
        v_km := public.routine_number(e, 'km', 'distance in km', 0.5, 100, false);
      elsif v_type = 'duration' then
        v_durations := v_durations + 1;
        v_minutes := public.routine_number(e, 'minutes', 'number of minutes', 5, 300, true);
      else
        raise exception '% has an exercise of an unknown kind.', v_day;
      end if;
    end loop;

    -- All of a day's cardio counts toward each cardio goal, so one of each is enough.
    if v_distances > 1 or v_durations > 1 then
      raise exception '% can have one distance goal and one time goal at most.', v_day;
    end if;
    -- A daily quest pays XP, so it has to be a real workout.
    if v_sets / 6.0 + v_km / 2.0 + v_minutes / 15.0 < 1 then
      raise exception '% is too light for a quest. Give it at least 6 sets, 2 km or 15 minutes of cardio.', v_day;
    end if;
  end loop;

  if v_training = 0 then
    raise exception 'A routine needs at least one workout day.';
  end if;
end;
$$;

-- ---------------------------------------------------------------------------
-- Building quests from a routine
-- ---------------------------------------------------------------------------

-- Posts today's daily quest from the player's routine. Returns false if they have no
-- routine (the caller falls back to the class templates).
create or replace function public.instantiate_routine_day(p_user uuid, p_today date) returns boolean
language plpgsql security definer set search_path = public as $$
declare
  r routines;
  v_offset integer;
  v_len integer;
  v_week integer;
  v_deload boolean;
  v_day jsonb;
  v_arc text;
  v_id uuid;
  v_has_lift boolean;
  v_has_cardio boolean;
  v_rewards text[];
begin
  select * into r from routines where user_id = p_user;
  if not found then
    return false;
  end if;

  v_offset := p_today - r.cycle_start;
  v_len := jsonb_array_length(r.days);
  v_day := r.days -> (((v_offset % v_len) + v_len) % v_len);
  -- Weeks 1-3 as written, week 4 a deload, repeating.
  v_week := ((floor(v_offset / 7.0)::integer % 4) + 4) % 4 + 1;
  v_deload := v_week = 4;
  v_arc := r.name || case when v_deload then ' · Deload week' else ' · Week ' || v_week || ' of 4' end;

  if coalesce(v_day ->> 'rest', 'false') = 'true' then
    insert into quests (user_id, kind, arc, title, rewards, xp_reward, reward_rarity, starts_on, ends_on)
    values (p_user, 'daily', v_arc, v_day ->> 'name', '{"+60 XP", "+ Vitality", "Well-Rested"}', 60, null,
            p_today, p_today)
    on conflict (user_id, kind, starts_on) do nothing
    returning id into v_id;
    if v_id is not null then
      insert into quest_objectives (quest_id, position, name, detail, metric, target, min_hours)
      values (v_id, 0, 'Sleep 7+ hours', 'Earns the Well-Rested buff', 'sleep_nights', 1, 7);
    end if;
    return true;
  end if;

  select bool_or(e ->> 'type' = 'lift'), bool_or(e ->> 'type' <> 'lift')
  into v_has_lift, v_has_cardio
  from jsonb_array_elements(v_day -> 'exercises') e;

  v_rewards := array['+120 XP']
    || case when v_has_lift then array['+ Strength'] else '{}'::text[] end
    || case when v_has_cardio then array['+ Endurance'] else '{}'::text[] end
    || array['Common chest'];

  insert into quests (user_id, kind, arc, title, rewards, xp_reward, reward_rarity, starts_on, ends_on)
  values (p_user, 'daily', v_arc, v_day ->> 'name', v_rewards, 120, 'common', p_today, p_today)
  on conflict (user_id, kind, starts_on) do nothing
  returning id into v_id;
  if v_id is null then
    return true;
  end if;

  insert into quest_objectives (quest_id, position, name, detail, metric, target, exercise, min_reps, min_weight_lb)
  select
    v_id,
    (x.ordinality - 1)::integer,
    x.name,
    case when v_deload then 'Deload · ' else '' end || case x.type
      when 'lift' then x.sets || ' sets × ' || x.reps || ' reps'
        || case when x.weight > 0 then ' @ ' || trim_scale(x.weight) || ' lb' else '' end
      when 'distance' then trim_scale(x.km) || ' km'
      else x.minutes || ' min'
    end,
    case x.type when 'lift' then 'lift' when 'distance' then 'distance_km' else 'cardio_minutes' end::objective_metric,
    case x.type when 'lift' then x.sets when 'distance' then x.km else x.minutes end,
    case when x.type = 'lift' then x.name end,
    case when x.type = 'lift' then x.reps end,
    case when x.type = 'lift' and x.weight > 0 then x.weight end
  from (
    select
      e.ordinality,
      trim(e.value ->> 'name') as name,
      e.value ->> 'type' as type,
      (e.value ->> 'reps')::integer as reps,
      case when v_deload then ceil((e.value ->> 'sets')::numeric / 2) else (e.value ->> 'sets')::numeric end::integer as sets,
      case when v_deload then floor(coalesce((e.value ->> 'weight_lb')::numeric, 0) * 0.85 / 5) * 5
           else coalesce((e.value ->> 'weight_lb')::numeric, 0) end as weight,
      case when v_deload then greatest(round((e.value ->> 'km')::numeric * 0.6, 1), 0.1)
           else (e.value ->> 'km')::numeric end as km,
      case when v_deload then greatest(round((e.value ->> 'minutes')::numeric * 0.6), 1)
           else (e.value ->> 'minutes')::numeric end::integer as minutes
    from jsonb_array_elements(v_day -> 'exercises') with ordinality as e(value, ordinality)
  ) x;

  return true;
end;
$$;

-- Scales a new weekly quest to what the routine plans, so a three-day routine isn't
-- asked for four workouts. Only ever lowers a target.
create or replace function public.fit_weekly_to_routine(p_user uuid, p_quest uuid) returns void
language plpgsql security definer set search_path = public as $$
declare
  r routines;
  v_len integer;
  v_workouts integer;
  v_km integer;
begin
  select * into r from routines where user_id = p_user;
  if not found or p_quest is null then
    return;
  end if;
  v_len := jsonb_array_length(r.days);

  -- Days with lifts are app workouts; runs come in as cardio.
  select greatest(1, floor(count(*) * 7.0 / v_len))::integer into v_workouts
  from jsonb_array_elements(r.days) d
  where coalesce(d ->> 'rest', 'false') <> 'true'
    and exists (select 1 from jsonb_array_elements(d -> 'exercises') e where e ->> 'type' = 'lift');

  -- Planned weekly distance, counting cardio time at about 6 minutes a km.
  select greatest(5, round(coalesce(sum(coalesce((e ->> 'km')::numeric, 0) + coalesce((e ->> 'minutes')::numeric, 0) / 6), 0)
                           * 7.0 / v_len))::integer
  into v_km
  from jsonb_array_elements(r.days) d, jsonb_array_elements(coalesce(d -> 'exercises', '[]')) e
  where coalesce(d ->> 'rest', 'false') <> 'true';

  update quest_objectives
  set target = v_workouts,
      name = 'Complete ' || v_workouts || case when v_workouts = 1 then ' workout' else ' workouts' end
  where quest_id = p_quest and metric = 'workouts' and target > v_workouts;

  update quest_objectives
  set target = v_km, name = 'Cover ' || v_km || ' km'
  where quest_id = p_quest and metric = 'distance_km' and target > v_km;
end;
$$;

-- ---------------------------------------------------------------------------
-- Daily quest generation now prefers the routine
-- ---------------------------------------------------------------------------

create or replace function public.generate_quests(p_today date) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_user uuid := auth.uid();
  v_class guild_class;
  v_week_start date := p_today - (extract(isodow from p_today)::integer - 1);  -- Monday
  v_count integer;
  v_weekly uuid;
  t quest_templates;
begin
  if v_user is null then
    raise exception 'Not signed in';
  end if;
  -- The app sends the player's local date. Allow for time zones but not a device
  -- clock that's been moved to farm new days.
  if p_today not between current_date - 1 and current_date + 1 then
    raise exception 'Your device date looks wrong. Set it to automatic and try again.';
  end if;

  -- Start of a new day: top Energy up to 4.
  update profiles
  set energy = least(max_energy, greatest(energy, 4)),
      last_energy_reset = p_today
  where id = v_user and (last_energy_reset is null or last_energy_reset < p_today);

  select guild_class into v_class from profiles where id = v_user and has_completed_onboarding;
  if v_class is null then
    return;
  end if;

  -- Daily: today's day of the player's routine, or else rotate through the class's
  -- daily templates (includes rest days).
  if not exists (select 1 from quests where user_id = v_user and kind = 'daily' and starts_on = p_today) then
    if not public.instantiate_routine_day(v_user, p_today) then
      select count(*) into v_count from quest_templates
      where kind = 'daily' and (guild_class is null or guild_class = v_class);
      if v_count > 0 then
        select * into t from quest_templates
        where kind = 'daily' and (guild_class is null or guild_class = v_class)
        order by sort_order, id
        offset ((p_today - date '2026-01-05') % v_count + v_count) % v_count
        limit 1;
        perform public.instantiate_quest(v_user, t, p_today, p_today);
      end if;
    end if;
  end if;

  if not exists (select 1 from quests where user_id = v_user and kind = 'weekly' and starts_on = v_week_start) then
    select * into t from quest_templates
    where kind = 'weekly' and (guild_class is null or guild_class = v_class)
    order by guild_class nulls last, sort_order, id
    limit 1;
    if found then
      v_weekly := public.instantiate_quest(v_user, t, v_week_start, v_week_start + 6);
      perform public.fit_weekly_to_routine(v_user, v_weekly);
    end if;
  end if;

  -- Story: the next arc the player hasn't finished, four weeks long.
  if not exists (
    select 1 from quests
    where user_id = v_user and kind = 'story' and completed_at is null and ends_on >= p_today
  ) then
    select * into t from quest_templates tt
    where tt.kind = 'story' and (tt.guild_class is null or tt.guild_class = v_class)
      and not exists (
        select 1 from quests q where q.user_id = v_user and q.template_id = tt.id and q.completed_at is not null)
    order by tt.sort_order, tt.id
    limit 1;
    if found then
      perform public.instantiate_quest(v_user, t, p_today, p_today + 27);
    end if;
  end if;

  perform public.refresh_quests(v_user);
end;
$$;

-- ---------------------------------------------------------------------------
-- Client RPC
-- ---------------------------------------------------------------------------

-- Saves the player's routine. Picking a different preset starts the cycle again at
-- week 1, day 1; editing the same routine keeps its place. Today's daily quest is
-- rebuilt from the new routine unless it's already complete.
create or replace function public.save_routine(
  p_preset_id text, p_name text, p_days jsonb, p_today date
) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_user uuid := auth.uid();
  v_name text := trim(coalesce(p_name, ''));
begin
  if v_user is null then
    raise exception 'Not signed in';
  end if;
  if p_today not between current_date - 1 and current_date + 1 then
    raise exception 'Your device date looks wrong. Set it to automatic and try again.';
  end if;
  if char_length(v_name) not between 1 and 40 then
    raise exception 'Give your routine a name of up to 40 characters.';
  end if;
  if p_preset_id is not null and char_length(p_preset_id) not between 1 and 60 then
    raise exception 'That routine preset isn''t recognised.';
  end if;
  perform public.validate_routine_days(p_days);

  insert into routines as r (user_id, preset_id, name, days, cycle_start, updated_at)
  values (v_user, p_preset_id, v_name, p_days, p_today, now())
  on conflict (user_id) do update
  set preset_id = excluded.preset_id,
      name = excluded.name,
      days = excluded.days,
      cycle_start = case when r.preset_id is distinct from excluded.preset_id
                         then excluded.cycle_start else r.cycle_start end,
      updated_at = now();

  if exists (select 1 from profiles where id = v_user and has_completed_onboarding) then
    delete from quests
    where user_id = v_user and kind = 'daily' and starts_on = p_today and completed_at is null;
    perform public.instantiate_routine_day(v_user, p_today);
    perform public.refresh_quests(v_user);
  end if;
end;
$$;

revoke execute on function public.routine_number(jsonb, text, text, numeric, numeric, boolean) from public, anon, authenticated;
revoke execute on function public.validate_routine_days(jsonb) from public, anon, authenticated;
revoke execute on function public.instantiate_routine_day(uuid, date) from public, anon, authenticated;
revoke execute on function public.fit_weekly_to_routine(uuid, uuid) from public, anon, authenticated;
revoke execute on function public.save_routine(text, text, jsonb, date) from public, anon;
grant execute on function public.save_routine(text, text, jsonb, date) to authenticated;
