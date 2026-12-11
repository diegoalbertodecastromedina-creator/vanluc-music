-- VANLUC CLOUD IDENTITY v1
-- Creates a public profile row automatically for every new Supabase Auth user.
-- Backfills existing accounts without overwriting existing profile names.
-- Safe to run more than once; does not delete accounts, messages, or media.

do $$
begin
  if to_regclass('public.profiles') is null then
    raise exception 'No existe public.profiles. Verifica primero la tabla de perfiles de VANLUC.';
  end if;
  if not exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='profiles' and column_name='user_id'
  ) or not exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='profiles' and column_name='display_name'
  ) then
    raise exception 'public.profiles debe tener las columnas user_id y display_name.';
  end if;
end $$;

create or replace function public.vanluc_create_profile_for_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_display_name text;
begin
  v_display_name :=
    coalesce(
      nullif(trim(new.raw_user_meta_data ->> 'full_name'), ''),
      nullif(trim(split_part(coalesce(new.email, ''), '@', 1)), ''),
      'Usuario VANLUC'
    );

  insert into public.profiles (user_id, display_name)
  values (new.id, v_display_name)
  on conflict (user_id) do nothing;

  return new;
end;
$$;

drop trigger if exists vanluc_create_profile_after_signup on auth.users;

create trigger vanluc_create_profile_after_signup
after insert on auth.users
for each row
execute function public.vanluc_create_profile_for_new_user();

-- Backfill accounts that already exist in Auth but have no profile row.
insert into public.profiles (user_id, display_name)
select
  u.id,
  coalesce(
    nullif(trim(u.raw_user_meta_data ->> 'full_name'), ''),
    nullif(trim(split_part(coalesce(u.email, ''), '@', 1)), ''),
    'Usuario VANLUC'
  )
from auth.users u
on conflict (user_id) do nothing;

notify pgrst, 'reload schema';
