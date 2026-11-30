-- Rank exam grading: records pass/fail attempts, grants exam XP + gear,
-- filters cleared exams from unlocked_exams(), and promotes rank once all
-- exams for the next tier are passed. Safe to re-run.

alter table public.exam_attempts
  add column if not exists passed boolean not null default false;

-- Return only the next-rank exams the player has not passed yet.
create or replace function public.unlocked_exams() returns setof public.rank_exams
language sql stable security definer set search_path = public as $$
  select e.*
  from rank_exams e
  join profiles p on p.id = auth.uid()
  where e.rank = (
    select r from unnest(enum_range(null::guild_rank)) as r where r > p.rank order by r limit 1
  )
  and not exists (
    select 1
    from exam_attempts ea
    where ea.user_id = auth.uid()
      and ea.exam_id = e.id
      and ea.passed = true
  )
  order by e.id
$$;

-- Grades a completed exam workout and promotes the player when all exams
-- for the next rank tier have been passed.
create or replace function public.grade_exam_workout(p_workout_id uuid) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_user uuid := auth.uid();
  v_profile profiles;
  v_next_rank public.guild_rank;
  v_exam rank_exams;
  v_best_weight numeric;
  v_target_weight numeric;
  v_passed boolean;
  v_bonus_xp integer;
  v_rarity public.rarity;
  v_all_cleared boolean;
begin
  if exists (select 1 from exam_attempts where workout_id = p_workout_id) then
    return;
  end if;

  select * into v_profile from profiles where id = v_user for update;
  if not found then
    return;
  end if;

  select r into v_next_rank
  from unnest(enum_range(null::guild_rank)) as r
  where r > v_profile.rank
  order by r
  limit 1;

  if v_next_rank is null then
    return;
  end if;

  -- Match the unpassed exam for the next rank whose lift was performed in this workout.
  select e.* into v_exam
  from rank_exams e
  where e.rank = v_next_rank
    and not exists (
      select 1 from exam_attempts ea
      where ea.user_id = v_user and ea.exam_id = e.id and ea.passed = true
    )
    and exists (
      select 1 from workout_sets ws
      where ws.workout_id = p_workout_id
        and lower(trim(ws.exercise)) = lower(trim(e.lift))
    )
  order by e.id
  limit 1;

  if not found then
    return;
  end if;

  select max(ws.weight_lb) into v_best_weight
  from workout_sets ws
  where ws.workout_id = p_workout_id
    and lower(trim(ws.exercise)) = lower(trim(v_exam.lift))
    and ws.reps >= 1;

  if v_profile.bodyweight_lb is not null and v_best_weight is not null then
    v_target_weight := round(v_profile.bodyweight_lb * v_exam.bodyweight_multiple);
    v_passed := (v_best_weight >= v_target_weight);
  else
    v_passed := false;
  end if;

  insert into exam_attempts (user_id, exam_id, workout_id, result_weight_lb, passed)
  values (v_user, v_exam.id, p_workout_id, coalesce(v_best_weight, 0), v_passed);

  if v_passed then
    v_bonus_xp := case v_next_rank
      when 'E' then 150
      when 'D' then 200
      when 'C' then 250
      when 'B' then 300
      when 'A' then 400
      when 'S' then 500
      else 150
    end;

    v_rarity := case
      when v_next_rank in ('C', 'B', 'A', 'S') then 'epic'::public.rarity
      else 'rare'::public.rarity
    end;

    update profiles set xp = xp + v_bonus_xp where id = v_user;
    perform public.grant_random_item(v_user, v_rarity, 'exam');

    -- Promote rank only once every exam in the next rank tier is passed.
    select not exists (
      select 1
      from rank_exams re
      where re.rank = v_next_rank
        and not exists (
          select 1 from exam_attempts ea
          where ea.user_id = v_user and ea.exam_id = re.id and ea.passed = true
        )
    ) into v_all_cleared;

    if v_all_cleared then
      update profiles set rank = v_next_rank where id = v_user;
    end if;
  end if;
end;
$$;

revoke execute on function public.grade_exam_workout(uuid) from public, anon, authenticated;

-- Update complete_workout to grade exam workouts automatically.
create or replace function public.complete_workout(p_workout_id uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  v_user uuid := auth.uid();
  v_is_exam boolean;
  v_sets integer;
  v_volume numeric;
  v_xp integer;
  v_bodyweight numeric;
  v_best_ratio numeric;
begin
  update workouts set completed_at = now()
  where id = p_workout_id and user_id = v_user and completed_at is null
  returning is_exam into v_is_exam;
  if not found then
    raise exception 'Workout not found or already completed';
  end if;

  select count(*), coalesce(sum(weight_lb * reps), 0) into v_sets, v_volume
  from workout_sets where workout_id = p_workout_id;
  v_xp := least(10 * v_sets + floor(v_volume / 500)::integer, 300);

  select bodyweight_lb into v_bodyweight from profiles where id = v_user;
  if v_bodyweight is not null then
    select max(weight_lb * (1 + reps / 30.0)) / v_bodyweight into v_best_ratio
    from workout_sets where workout_id = p_workout_id and weight_lb > 0;
    if v_best_ratio is not null then
      update stats
      set strength = greatest(strength, round(v_best_ratio * 40)::integer), updated_at = now()
      where user_id = v_user;
    end if;
  end if;

  update profiles set xp = xp + v_xp, energy = least(max_energy, energy + 1) where id = v_user;

  if v_is_exam then
    perform public.grade_exam_workout(p_workout_id);
  end if;

  perform public.refresh_quests(v_user);

  return jsonb_build_object('xp_gained', v_xp, 'sets', v_sets);
end;
$$;

-- Include 'exam' loot items alongside 'quest' loot items in submit_workout's return payload.
create or replace function public.submit_workout(
  p_id uuid,
  p_workout_date date,
  p_started_at timestamptz,
  p_is_exam boolean,
  p_sets jsonb,
  p_quest_id uuid default null
) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  v_user uuid := auth.uid();
  v_workout workouts;
  v_xp_before integer;
  v_xp_after integer;
  v_items text[];
  v_set_count integer;
begin
  if v_user is null then
    raise exception 'Not signed in';
  end if;
  perform public.assert_recent_date(p_workout_date);
  if jsonb_typeof(p_sets) <> 'array' or jsonb_array_length(p_sets) not between 1 and 500 then
    raise exception 'A workout needs between 1 and 500 sets';
  end if;

  insert into workouts (id, user_id, quest_id, workout_date, started_at, is_exam)
  values (p_id, v_user, p_quest_id, p_workout_date, least(p_started_at, now()), p_is_exam)
  on conflict (id) do nothing;

  select * into v_workout from workouts where id = p_id and user_id = v_user for update;
  if not found then
    raise exception 'Workout not found';
  end if;

  if v_workout.completed_at is not null then
    select count(*) into v_set_count from workout_sets where workout_id = p_id;
    return jsonb_build_object(
      'xp_gained', coalesce(v_workout.xp_gained, 0),
      'sets', v_set_count,
      'item_ids', to_jsonb(v_workout.loot_item_ids)
    );
  end if;

  insert into workout_sets (id, workout_id, exercise, weight_lb, reps, performed_at)
  select (s->>'id')::uuid, p_id, s->>'exercise', (s->>'weight_lb')::numeric, (s->>'reps')::integer,
         least((s->>'performed_at')::timestamptz, now())
  from jsonb_array_elements(p_sets) s
  on conflict (id) do nothing;

  select xp into v_xp_before from profiles where id = v_user;
  perform public.complete_workout(p_id);
  select xp into v_xp_after from profiles where id = v_user;

  select coalesce(array_agg(item_id), '{}') into v_items
  from inventory
  where user_id = v_user and source in ('quest', 'exam') and acquired_at = now();

  update workouts set xp_gained = v_xp_after - v_xp_before, loot_item_ids = v_items where id = p_id;

  select count(*) into v_set_count from workout_sets where workout_id = p_id;
  return jsonb_build_object(
    'xp_gained', v_xp_after - v_xp_before,
    'sets', v_set_count,
    'item_ids', to_jsonb(v_items)
  );
end;
$$;