-- VANLUC MUSIC · Mensajería privada v1
-- Ejecutar una sola vez en Supabase SQL Editor.
create extension if not exists pgcrypto;

create table if not exists public.vanluc_conversations (
  id uuid primary key default gen_random_uuid(),
  created_by uuid not null references auth.users(id) on delete cascade,
  is_group boolean not null default false,
  title text,
  created_at timestamptz not null default now()
);

create table if not exists public.vanluc_conversation_members (
  conversation_id uuid not null references public.vanluc_conversations(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  joined_at timestamptz not null default now(),
  primary key (conversation_id, user_id)
);

create table if not exists public.vanluc_messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.vanluc_conversations(id) on delete cascade,
  sender_id uuid not null references auth.users(id) on delete cascade,
  body text not null check (char_length(body) between 1 and 2000),
  created_at timestamptz not null default now()
);

create index if not exists vanluc_members_user_idx on public.vanluc_conversation_members(user_id);
create index if not exists vanluc_messages_conversation_created_idx on public.vanluc_messages(conversation_id, created_at);

alter table public.vanluc_conversations enable row level security;
alter table public.vanluc_conversation_members enable row level security;
alter table public.vanluc_messages enable row level security;

drop policy if exists "Members can read their conversations" on public.vanluc_conversations;
create policy "Members can read their conversations"
on public.vanluc_conversations for select to authenticated
using (exists (
  select 1 from public.vanluc_conversation_members m
  where m.conversation_id = id and m.user_id = auth.uid()
));

drop policy if exists "Users can read own memberships" on public.vanluc_conversation_members;
create policy "Users can read own memberships"
on public.vanluc_conversation_members for select to authenticated
using (user_id = auth.uid());

drop policy if exists "Members can read messages" on public.vanluc_messages;
create policy "Members can read messages"
on public.vanluc_messages for select to authenticated
using (exists (
  select 1 from public.vanluc_conversation_members m
  where m.conversation_id = vanluc_messages.conversation_id and m.user_id = auth.uid()
));

drop policy if exists "Members can send their own messages" on public.vanluc_messages;
create policy "Members can send their own messages"
on public.vanluc_messages for insert to authenticated
with check (
  sender_id = auth.uid()
  and exists (
    select 1 from public.vanluc_conversation_members m
    where m.conversation_id = vanluc_messages.conversation_id and m.user_id = auth.uid()
  )
);

-- Búsqueda segura: solo expone nombre visible, nunca correo ni datos de acceso.
create or replace function public.vanluc_find_people(p_query text)
returns table(user_id uuid, display_name text)
language sql
stable
security definer
set search_path = public
as $$
  select p.user_id,
         coalesce(nullif(trim(p.display_name), ''), 'Usuario VANLUC') as display_name
  from public.profiles p
  where auth.uid() is not null
    and p.user_id <> auth.uid()
    and coalesce(trim(p.display_name), '') <> ''
    and length(trim(coalesce(p_query, ''))) >= 2
    and p.display_name ilike '%' || trim(p_query) || '%'
  order by p.display_name
  limit 20;
$$;

-- Crea una conversación directa y añade a ambos participantes de forma atómica.
create or replace function public.vanluc_start_direct_chat(p_target_user_id uuid)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_conversation_id uuid;
  v_existing uuid;
begin
  if auth.uid() is null then
    raise exception 'Debes iniciar sesión.';
  end if;
  if p_target_user_id is null or p_target_user_id = auth.uid() then
    raise exception 'Selecciona otra cuenta.';
  end if;
  if not exists (select 1 from auth.users where id = p_target_user_id) then
    raise exception 'No encontramos esa cuenta.';
  end if;

  select c.id into v_existing
  from public.vanluc_conversations c
  join public.vanluc_conversation_members a on a.conversation_id = c.id and a.user_id = auth.uid()
  join public.vanluc_conversation_members b on b.conversation_id = c.id and b.user_id = p_target_user_id
  where c.is_group = false
    and (select count(*) from public.vanluc_conversation_members x where x.conversation_id = c.id) = 2
  order by c.created_at desc
  limit 1;

  if v_existing is not null then
    return v_existing;
  end if;

  insert into public.vanluc_conversations(created_by, is_group)
  values (auth.uid(), false)
  returning id into v_conversation_id;

  insert into public.vanluc_conversation_members(conversation_id, user_id)
  values (v_conversation_id, auth.uid()), (v_conversation_id, p_target_user_id);

  return v_conversation_id;
end;
$$;

revoke all on function public.vanluc_find_people(text) from public;
grant execute on function public.vanluc_find_people(text) to authenticated;
revoke all on function public.vanluc_start_direct_chat(uuid) from public;
grant execute on function public.vanluc_start_direct_chat(uuid) to authenticated;

grant select on public.vanluc_conversations, public.vanluc_conversation_members, public.vanluc_messages to authenticated;
grant insert on public.vanluc_messages to authenticated;

-- Activar eventos Realtime para mensajes (si aún no están publicados).
do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'vanluc_messages'
  ) then
    alter publication supabase_realtime add table public.vanluc_messages;
  end if;
end $$;


-- Lista de chats: entrega solo el otro participante y la última vista previa.
create or replace function public.vanluc_list_my_conversations()
returns table(conversation_id uuid, other_user_id uuid, other_name text, last_message text, last_at timestamptz)
language sql
stable
security definer
set search_path = public
as $$
  select c.id,
         other_member.user_id,
         coalesce(nullif(trim(p.display_name), ''), 'Usuario VANLUC'),
         latest.body,
         coalesce(latest.created_at, c.created_at)
  from public.vanluc_conversations c
  join public.vanluc_conversation_members mine
    on mine.conversation_id = c.id and mine.user_id = auth.uid()
  join public.vanluc_conversation_members other_member
    on other_member.conversation_id = c.id and other_member.user_id <> auth.uid()
  left join public.profiles p on p.user_id = other_member.user_id
  left join lateral (
    select m.body, m.created_at
    from public.vanluc_messages m
    where m.conversation_id = c.id
    order by m.created_at desc
    limit 1
  ) latest on true
  where auth.uid() is not null
  order by coalesce(latest.created_at, c.created_at) desc;
$$;
revoke all on function public.vanluc_list_my_conversations() from public;
grant execute on function public.vanluc_list_my_conversations() to authenticated;
