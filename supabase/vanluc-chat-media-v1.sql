-- VANLUC CHAT MEDIA v1
-- Ejecutar en cinco bloques, en orden, desde Supabase SQL Editor.
-- Los archivos quedan en un bucket PRIVADO; solo miembros de la conversación pueden leerlos.

-- ==================== BLOQUE 1/5 ====================
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'vanluc-chat-media',
  'vanluc-chat-media',
  false,
  26214400,
  array[
    'audio/mpeg','audio/mp4','audio/aac','audio/ogg','audio/webm','audio/wav','audio/x-wav',
    'image/jpeg','image/png','image/webp','image/gif','image/heic',
    'video/mp4','video/webm','video/quicktime','video/3gpp'
  ]::text[]
)
on conflict (id) do update
set public = false,
    file_size_limit = 26214400,
    allowed_mime_types = excluded.allowed_mime_types;

-- ==================== BLOQUE 2/5 ====================
drop policy if exists "VANLUC chat media upload by conversation member" on storage.objects;
create policy "VANLUC chat media upload by conversation member"
on storage.objects
for insert
to authenticated
with check (
  bucket_id = 'vanluc-chat-media'
  and (storage.foldername(name))[1] = auth.uid()::text
  and exists (
    select 1 from public.vanluc_conversation_members m
    where m.conversation_id = (storage.foldername(name))[2]::uuid
      and m.user_id = auth.uid()
  )
);

-- ==================== BLOQUE 3/5 ====================
drop policy if exists "VANLUC chat media read by conversation member" on storage.objects;
create policy "VANLUC chat media read by conversation member"
on storage.objects
for select
to authenticated
using (
  bucket_id = 'vanluc-chat-media'
  and exists (
    select 1 from public.vanluc_conversation_members m
    where m.conversation_id = (storage.foldername(name))[2]::uuid
      and m.user_id = auth.uid()
  )
);

-- ==================== BLOQUE 4/5 ====================
drop policy if exists "VANLUC chat media delete by owner" on storage.objects;
create policy "VANLUC chat media delete by owner"
on storage.objects
for delete
to authenticated
using (
  bucket_id = 'vanluc-chat-media'
  and (storage.foldername(name))[1] = auth.uid()::text
);

-- ==================== BLOQUE 5/5 ====================
select id, name, public, file_size_limit
from storage.buckets
where id = 'vanluc-chat-media';
