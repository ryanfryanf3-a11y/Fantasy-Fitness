-- Community recipes. A player's recipes are private until they upload them; uploaded
-- recipes appear in every player's Community shelf. Ratings start blank on upload, only
-- other players can rate a shared recipe, and the shown rating is the average of theirs.
-- Safe to re-run.

-- When the recipe was first uploaded. Set once by share_recipe and never cleared, so
-- taking a recipe down and uploading it again keeps its ratings.
alter table public.recipes add column if not exists shared_at timestamptz;

-- New recipes are private.
alter table public.recipes alter column is_public set default false;

-- Player recipes made before uploading existed were public without the player choosing.
-- They become private until uploaded. Starter recipes (no author) stay public.
update public.recipes set is_public = false
where author_id is not null and shared_at is null and is_public;

-- Sharing goes through share_recipe, so shared_at and the ratings stay consistent.
revoke insert (is_public), update (is_public) on public.recipes from authenticated;

-- ---------------------------------------------------------------------------
-- Ratings: only on shared recipes, and never your own.
-- ---------------------------------------------------------------------------

drop policy if exists "Rate as yourself" on public.recipe_ratings;
drop policy if exists "Change own rating" on public.recipe_ratings;
drop policy if exists "Rate shared recipes by others" on public.recipe_ratings;
drop policy if exists "Change own rating of shared recipes" on public.recipe_ratings;

create policy "Rate shared recipes by others" on public.recipe_ratings for insert to authenticated
  with check (
    user_id = auth.uid()
    and exists (
      select 1 from public.recipes r
      where r.id = recipe_id and r.is_public and r.author_id is distinct from auth.uid()
    )
  );

create policy "Change own rating of shared recipes" on public.recipe_ratings for update to authenticated
  using (user_id = auth.uid())
  with check (
    user_id = auth.uid()
    and exists (
      select 1 from public.recipes r
      where r.id = recipe_id and r.is_public and r.author_id is distinct from auth.uid()
    )
  );

-- Ratings of a recipe you can't see stay hidden.
drop policy if exists "Ratings are readable" on public.recipe_ratings;
create policy "Ratings are readable" on public.recipe_ratings for select to authenticated
  using (exists (
    select 1 from public.recipes r where r.id = recipe_id and (r.is_public or r.author_id = auth.uid())
  ));

-- ---------------------------------------------------------------------------
-- Averages, plus the signed-in player's own rating
-- ---------------------------------------------------------------------------

-- Re-created because `r.*` was expanded when the view was first made, so it wouldn't
-- include shared_at. security_invoker keeps recipe RLS, so players see only shared
-- recipes and their own.
drop view if exists public.recipe_summaries;
create view public.recipe_summaries with (security_invoker = true) as
select
  r.*,
  coalesce(avg(rr.taste), 0)::float8 as avg_taste,
  coalesce(avg(rr.ease), 0)::float8 as avg_ease,
  coalesce(avg(rr.cost), 0)::float8 as avg_cost,
  count(rr.user_id)::integer as rating_count,
  (max(rr.taste) filter (where rr.user_id = auth.uid()))::integer as my_taste,
  (max(rr.ease) filter (where rr.user_id = auth.uid()))::integer as my_ease,
  (max(rr.cost) filter (where rr.user_id = auth.uid()))::integer as my_cost
from public.recipes r
left join public.recipe_ratings rr on rr.recipe_id = r.id
group by r.id;

revoke all on public.recipe_summaries from anon, authenticated;
grant select on public.recipe_summaries to authenticated;

-- ---------------------------------------------------------------------------
-- Uploading
-- ---------------------------------------------------------------------------

-- Uploads (p_shared = true) or takes down one of the player's own recipes. The first
-- upload clears any ratings left from before uploading existed, so it starts blank.
create or replace function public.share_recipe(p_recipe_id uuid, p_shared boolean)
returns void
language plpgsql security definer set search_path = public as $$
declare
  v_user uuid := auth.uid();
  v_first_upload boolean;
begin
  if v_user is null then
    raise exception 'Not signed in';
  end if;
  select shared_at is null into v_first_upload
  from recipes where id = p_recipe_id and author_id = v_user
  for update;
  if not found then
    raise exception 'You can only share your own recipes.';
  end if;

  if p_shared and v_first_upload then
    delete from recipe_ratings where recipe_id = p_recipe_id;
  end if;
  update recipes
  set is_public = p_shared,
      shared_at = case when p_shared then coalesce(shared_at, now()) else shared_at end
  where id = p_recipe_id;
end;
$$;

-- create_recipe gains p_share, so a recipe can be uploaded as it's saved. It defaults
-- to false, so builds that don't send it still work.
drop function if exists public.create_recipe(text, public.meal_type, integer, integer, jsonb);

create or replace function public.create_recipe(
  p_name text, p_meal_type public.meal_type, p_minutes integer, p_servings integer, p_ingredients jsonb,
  p_share boolean default false
) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  v_user uuid := auth.uid();
  v_id uuid;
begin
  if v_user is null then
    raise exception 'Not signed in';
  end if;
  if jsonb_typeof(p_ingredients) is distinct from 'array' then
    raise exception 'A recipe can have up to 40 ingredients.';
  end if;
  if jsonb_array_length(p_ingredients) > 40 then
    raise exception 'A recipe can have up to 40 ingredients.';
  end if;
  if exists (
    select 1 from jsonb_array_elements(p_ingredients) i
    where ((i ->> 'food_id') is null) <> ((i ->> 'grams') is null)
       or round((i ->> 'grams')::numeric, 1) not between 1 and 5000
  ) then
    raise exception 'Each counted ingredient needs between 1 and 5,000 g.';
  end if;
  if exists (
    select 1 from jsonb_array_elements(p_ingredients) i
    left join foods f on f.id = (i ->> 'food_id')::uuid and (f.source = 'usda' or f.created_by = v_user)
    where (i ->> 'food_id') is not null and f.id is null
  ) then
    raise exception 'One of those ingredients isn''t available. Remove it and save again.';
  end if;

  insert into recipes (author_id, name, meal_type, minutes, servings, is_public, shared_at)
  values (v_user, trim(left(trim(p_name), 80)), p_meal_type, p_minutes, p_servings,
          coalesce(p_share, false), case when p_share then now() end)
  returning id into v_id;

  insert into recipe_ingredients (recipe_id, position, name, amount, food_id, grams)
  select v_id, (i.ordinality - 1)::integer, trim(left(trim(i.value ->> 'name'), 80)),
         case
           when (i.value ->> 'grams') is not null
             then trim_scale(round((i.value ->> 'grams')::numeric, 1))::text || ' g'
           else coalesce(i.value ->> 'amount', '')
         end,
         (i.value ->> 'food_id')::uuid,
         round((i.value ->> 'grams')::numeric, 1)
  from jsonb_array_elements(p_ingredients) with ordinality as i(value, ordinality);

  update recipes r
  set calories = t.kcal, protein_g = t.protein, carbs_g = t.carbs, fat_g = t.fat
  from (
    select count(*) as linked,
           round(sum(f.kcal_100g * ri.grams / 100) / p_servings)::integer as kcal,
           round(sum(f.protein_100g * ri.grams / 100) / p_servings)::integer as protein,
           round(sum(f.carbs_100g * ri.grams / 100) / p_servings)::integer as carbs,
           round(sum(f.fat_100g * ri.grams / 100) / p_servings)::integer as fat
    from recipe_ingredients ri
    join foods f on f.id = ri.food_id
    where ri.recipe_id = v_id
  ) t
  where r.id = v_id and t.linked > 0;

  return v_id;
end;
$$;

revoke execute on function public.share_recipe(uuid, boolean) from public, anon;
revoke execute on function public.create_recipe(text, public.meal_type, integer, integer, jsonb, boolean)
  from public, anon;
grant execute on function public.share_recipe(uuid, boolean) to authenticated;
grant execute on function public.create_recipe(text, public.meal_type, integer, integer, jsonb, boolean)
  to authenticated;
