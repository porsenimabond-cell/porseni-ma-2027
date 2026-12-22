-- =====================================================================
-- Fitur foto profil & ID Card Panitia/Admin dan Koordinator PORSENI MA 2027
-- Jalankan sekali di Supabase SQL Editor.
-- =====================================================================

-- 1. Kolom foto profil di profil akun (admin, koordinator, operator).
alter table public.madrasah_profiles
    add column if not exists foto_url text;

-- 2. Bucket foto profil official/panitia (publik agar bisa dipakai di ID Card).
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('foto-panitia', 'foto-panitia', true, 2097152,
        array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do update
    set public = true,
        file_size_limit = 2097152,
        allowed_mime_types = array['image/jpeg', 'image/png', 'image/webp'];

-- 3. Policy Storage: baca publik, unggah/ubah/hapus hanya folder milik sendiri.
drop policy if exists "foto_panitia_baca_publik" on storage.objects;
create policy "foto_panitia_baca_publik"
    on storage.objects for select
    to anon, authenticated
    using (bucket_id = 'foto-panitia');

drop policy if exists "foto_panitia_unggah_pemilik" on storage.objects;
create policy "foto_panitia_unggah_pemilik"
    on storage.objects for insert
    to authenticated
    with check (
        bucket_id = 'foto-panitia'
        and (storage.foldername(name))[1] = auth.uid()::text
    );

drop policy if exists "foto_panitia_ubah_pemilik" on storage.objects;
create policy "foto_panitia_ubah_pemilik"
    on storage.objects for update
    to authenticated
    using (
        bucket_id = 'foto-panitia'
        and (storage.foldername(name))[1] = auth.uid()::text
    )
    with check (
        bucket_id = 'foto-panitia'
        and (storage.foldername(name))[1] = auth.uid()::text
    );

drop policy if exists "foto_panitia_hapus_pemilik" on storage.objects;
create policy "foto_panitia_hapus_pemilik"
    on storage.objects for delete
    to authenticated
    using (
        bucket_id = 'foto-panitia'
        and (storage.foldername(name))[1] = auth.uid()::text
    );

-- 4. Pemeriksaan.
select column_name, data_type
from information_schema.columns
where table_schema = 'public'
  and table_name = 'madrasah_profiles'
  and column_name = 'foto_url';

select id, name, public
from storage.buckets
where id = 'foto-panitia';
