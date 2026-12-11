-- VANLUC SOCIAL CONTACTS v1
-- Ejecutar completo en Supabase SQL Editor. No modifica ni elimina mensajes ni archivos existentes.

create table if not exists public.vanluc_handles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  handle text not null unique,
  updated_at timestamptz not null default now(),
  constraint vanluc_handles_format check (handle ~ '^[a-z0-9_]{3,20}$')
);

create table if not exists public.vanluc_contacts (
  user_id uuid not null references auth.users(id) on delete cascade,
  contact_user_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, contact_user_id),
  constraint vanluc_contacts_not_self check (user_id <> contact_user_id)
);

create table if not exists public.vanluc_contact_requests (
  id uuid primary key default gen_random_uuid(),
  sender_id uuid not null references auth.users(id) on delete cascade,
  recipient_id uuid not null references auth.users(id) on delete cascade,
  status text not null default 'pending' check (status in ('pending','accepted','rejected','cancelled')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint vanluc_contact_requests_not_self check (sender_id <> recipient_id)
);

create unique index if not exists vanluc_contact_requests_one_pending_pair
on public.vanluc_contact_requests(sender_id, recipient_id) where status = 'pending';
create index if not exists vanluc_contact_requests_recipient_pending
on public.vanluc_contact_requests(recipient_id, created_at desc) where status = 'pending';

alter table public.vanluc_handles enable row level security;
alter table public.vanluc_contacts enable row level security;
alter table public.vanluc_contact_requests enable row level security;

drop policy if exists "VANLUC users can read their contacts" on public.vanluc_contacts;
create policy "VANLUC users can read their contacts"
on public.vanluc_contacts for select to authenticated using (user_id = auth.uid());

drop policy if exists "VANLUC users can read requests addressed to them or sent by them" on public.vanluc_contact_requests;
create policy "VANLUC users can read requests addressed to them or sent by them"
on public.vanluc_contact_requests for select to authenticated
using (sender_id = auth.uid() or recipient_id = auth.uid());

-- Los identificadores se crean o cambian únicamente mediante esta función.
create or replace function public.vanluc_set_handle(p_handle text)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare v_handle text;
begin
  if auth.uid() is null then raise exception 'Inicia sesión para crear tu identificador.'; end if;
  v_handle := lower(regexp_replace(trim(coalesce(p_handle,'')), '^@', ''));
  if v_handle !~ '^[a-z0-9_]{3,20}$' then
    raise exception 'Usa de 3 a 20 caracteres: letras sin tilde, números o guion bajo.';
  end if;
  begin
    insert into public.vanluc_handles(user_id,handle,updated_at)
    values(auth.uid(),v_handle,now())
    on conflict(user_id) do update set handle=excluded.handle, updated_at=now();
  exception when unique_violation then
    raise exception 'Ese identificador ya está ocupado. Prueba con otro.';
  end;
  return v_handle;
end;
$$;

create or replace function public.vanluc_get_my_handle()
returns text
language sql
stable
security definer
set search_path = public
as $$
  select h.handle from public.vanluc_handles h where h.user_id = auth.uid();
$$;

-- La búsqueda solo devuelve nombre público e identificador VANLUC; jamás correo o teléfono.
drop function if exists public.vanluc_find_people(text);
create function public.vanluc_find_people(p_query text)
returns table(user_id uuid, display_name text, handle text, relationship_status text)
language sql
stable
security definer
set search_path = public
as $$
  select p.user_id,
         coalesce(nullif(trim(p.display_name), ''), 'Usuario VANLUC') as display_name,
         h.handle,
         case
           when exists (select 1 from public.vanluc_contacts c where c.user_id=auth.uid() and c.contact_user_id=p.user_id) then 'contact'
           when exists (select 1 from public.vanluc_contact_requests r where r.sender_id=auth.uid() and r.recipient_id=p.user_id and r.status='pending') then 'outgoing_pending'
           when exists (select 1 from public.vanluc_contact_requests r where r.sender_id=p.user_id and r.recipient_id=auth.uid() and r.status='pending') then 'incoming_pending'
           else 'none'
         end
  from public.profiles p
  left join public.vanluc_handles h on h.user_id=p.user_id
  where auth.uid() is not null
    and p.user_id <> auth.uid()
    and length(trim(coalesce(p_query,''))) >= 2
    and (
      p.display_name ilike '%' || trim(p_query) || '%'
      or h.handle = lower(regexp_replace(trim(p_query), '^@', ''))
    )
  order by p.display_name
  limit 20;
$$;

create or replace function public.vanluc_send_contact_request(p_target_user_id uuid)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare v_id uuid;
begin
  if auth.uid() is null then raise exception 'Inicia sesión para continuar.'; end if;
  if p_target_user_id is null or p_target_user_id=auth.uid() then raise exception 'No puedes agregarte a ti mismo.'; end if;
  if not exists(select 1 from auth.users where id=p_target_user_id) then raise exception 'No encontramos esa cuenta.'; end if;
  if exists(select 1 from public.vanluc_contacts where user_id=auth.uid() and contact_user_id=p_target_user_id) then
    raise exception 'Esta persona ya está en tus contactos.';
  end if;
  if exists(select 1 from public.vanluc_contact_requests where sender_id=p_target_user_id and recipient_id=auth.uid() and status='pending') then
    raise exception 'Esta persona ya te envió una solicitud. Revísala en Solicitudes recibidas.';
  end if;
  insert into public.vanluc_contact_requests(sender_id,recipient_id)
  values(auth.uid(),p_target_user_id) returning id into v_id;
  return v_id;
exception when unique_violation then
  raise exception 'Ya enviaste una solicitud a esta persona.';
end;
$$;

create or replace function public.vanluc_list_contact_requests()
returns table(request_id uuid, sender_id uuid, sender_name text, sender_handle text, requested_at timestamptz)
language sql
stable
security definer
set search_path = public
as $$
  select r.id,r.sender_id,
         coalesce(nullif(trim(p.display_name),''),'Usuario VANLUC'),
         h.handle,r.created_at
  from public.vanluc_contact_requests r
  left join public.profiles p on p.user_id=r.sender_id
  left join public.vanluc_handles h on h.user_id=r.sender_id
  where r.recipient_id=auth.uid() and r.status='pending'
  order by r.created_at desc;
$$;

create or replace function public.vanluc_respond_contact_request(p_request_id uuid, p_accept boolean)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare v_sender uuid;
begin
  if auth.uid() is null then raise exception 'Inicia sesión para continuar.'; end if;
  select sender_id into v_sender
  from public.vanluc_contact_requests
  where id=p_request_id and recipient_id=auth.uid() and status='pending'
  for update;
  if v_sender is null then raise exception 'La solicitud ya no está disponible.'; end if;
  update public.vanluc_contact_requests
  set status=case when p_accept then 'accepted' else 'rejected' end, updated_at=now()
  where id=p_request_id;
  if p_accept then
    insert into public.vanluc_contacts(user_id,contact_user_id)
    values(auth.uid(),v_sender),(v_sender,auth.uid())
    on conflict do nothing;
  end if;
  return true;
end;
$$;

create or replace function public.vanluc_list_my_contacts()
returns table(contact_user_id uuid, display_name text, handle text)
language sql
stable
security definer
set search_path = public
as $$
  select c.contact_user_id,
         coalesce(nullif(trim(p.display_name),''),'Usuario VANLUC'),
         h.handle
  from public.vanluc_contacts c
  left join public.profiles p on p.user_id=c.contact_user_id
  left join public.vanluc_handles h on h.user_id=c.contact_user_id
  where c.user_id=auth.uid()
  order by p.display_name;
$$;

-- Conversaciones directas que ya existían se conservan como contactos heredados,
-- para no bloquear chats ni archivos previos. Las nuevas requieren aceptación.
insert into public.vanluc_contacts(user_id,contact_user_id)
select a.user_id,b.user_id
from public.vanluc_conversations c
join public.vanluc_conversation_members a on a.conversation_id=c.id
join public.vanluc_conversation_members b on b.conversation_id=c.id and b.user_id<>a.user_id
where c.is_group=false
  and (select count(*) from public.vanluc_conversation_members x where x.conversation_id=c.id)=2
on conflict do nothing;

create or replace function public.vanluc_start_direct_chat(p_target_user_id uuid)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare v_conversation_id uuid; v_existing uuid;
begin
  if auth.uid() is null then raise exception 'Debes iniciar sesión.'; end if;
  if p_target_user_id is null or p_target_user_id=auth.uid() then raise exception 'Selecciona otra cuenta.'; end if;
  if not exists(select 1 from public.vanluc_contacts where user_id=auth.uid() and contact_user_id=p_target_user_id)
     or not exists(select 1 from public.vanluc_contacts where user_id=p_target_user_id and contact_user_id=auth.uid()) then
    raise exception 'Primero deben aceptar la solicitud de contacto.';
  end if;
  select c.id into v_existing
  from public.vanluc_conversations c
  join public.vanluc_conversation_members a on a.conversation_id=c.id and a.user_id=auth.uid()
  join public.vanluc_conversation_members b on b.conversation_id=c.id and b.user_id=p_target_user_id
  where c.is_group=false
    and (select count(*) from public.vanluc_conversation_members x where x.conversation_id=c.id)=2
  order by c.created_at desc limit 1;
  if v_existing is not null then return v_existing; end if;
  insert into public.vanluc_conversations(created_by,is_group) values(auth.uid(),false) returning id into v_conversation_id;
  insert into public.vanluc_conversation_members(conversation_id,user_id)
  values(v_conversation_id,auth.uid()),(v_conversation_id,p_target_user_id);
  return v_conversation_id;
end;
$$;

-- Solo contactos aceptados pueden leer o enviar mensajes en chats directos.
drop policy if exists "Members can read messages" on public.vanluc_messages;
create policy "Members can read messages"
on public.vanluc_messages for select to authenticated
using (
  exists(select 1 from public.vanluc_conversation_members m where m.conversation_id=vanluc_messages.conversation_id and m.user_id=auth.uid())
  and exists(
    select 1 from public.vanluc_conversation_members a
    join public.vanluc_conversation_members b on b.conversation_id=a.conversation_id and b.user_id<>a.user_id
    join public.vanluc_contacts c1 on c1.user_id=a.user_id and c1.contact_user_id=b.user_id
    join public.vanluc_contacts c2 on c2.user_id=b.user_id and c2.contact_user_id=a.user_id
    where a.conversation_id=vanluc_messages.conversation_id
      and (select count(*) from public.vanluc_conversation_members x where x.conversation_id=a.conversation_id)=2
  )
);
drop policy if exists "Members can send their own messages" on public.vanluc_messages;
create policy "Members can send their own messages"
on public.vanluc_messages for insert to authenticated
with check (
  sender_id=auth.uid()
  and exists(select 1 from public.vanluc_conversation_members m where m.conversation_id=vanluc_messages.conversation_id and m.user_id=auth.uid())
  and exists(
    select 1 from public.vanluc_conversation_members a
    join public.vanluc_conversation_members b on b.conversation_id=a.conversation_id and b.user_id<>a.user_id
    join public.vanluc_contacts c1 on c1.user_id=a.user_id and c1.contact_user_id=b.user_id
    join public.vanluc_contacts c2 on c2.user_id=b.user_id and c2.contact_user_id=a.user_id
    where a.conversation_id=vanluc_messages.conversation_id
      and (select count(*) from public.vanluc_conversation_members x where x.conversation_id=a.conversation_id)=2
  )
);

revoke all on function public.vanluc_set_handle(text) from public;
revoke all on function public.vanluc_get_my_handle() from public;
revoke all on function public.vanluc_find_people(text) from public;
revoke all on function public.vanluc_send_contact_request(uuid) from public;
revoke all on function public.vanluc_list_contact_requests() from public;
revoke all on function public.vanluc_respond_contact_request(uuid,boolean) from public;
revoke all on function public.vanluc_list_my_contacts() from public;
revoke all on function public.vanluc_start_direct_chat(uuid) from public;
grant execute on function public.vanluc_set_handle(text), public.vanluc_get_my_handle(),
  public.vanluc_find_people(text), public.vanluc_send_contact_request(uuid),
  public.vanluc_list_contact_requests(), public.vanluc_respond_contact_request(uuid,boolean),
  public.vanluc_list_my_contacts(), public.vanluc_start_direct_chat(uuid) to authenticated;

-- Realtime para que las solicitudes nuevas puedan actualizarse al entrar en la sección.
do $$
begin
  if not exists(select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='vanluc_contact_requests') then
    alter publication supabase_realtime add table public.vanluc_contact_requests;
  end if;
end $$;
