-- =====================================================================
-- SQL TAMBAHAN — BAGAN & GALERI (jalankan setelah sql-perbaikan-keamanan.sql)
-- Aman diulang. Memperbaiki skema tabel bagan_lomba (kolom kunci) dan
-- membuat bucket galeri-porseni bila belum ada.
-- =====================================================================

-- 1. Samakan skema bagan_lomba dengan aplikasi.
do $$
declare v_pk text;
begin
  if not exists (
    select 1 from information_schema.tables
    where table_schema = 'public' and table_name = 'bagan_lomba'
  ) then
    create table public.bagan_lomba (
      kunci text primary key,
      data jsonb not null,
      updated_at timestamptz not null default now(),
      updated_by uuid
    );
  else
    alter table public.bagan_lomba add column if not exists kunci text;
    alter table public.bagan_lomba add column if not exists data jsonb;
    alter table public.bagan_lomba add column if not exists updated_at timestamptz default now();
    alter table public.bagan_lomba add column if not exists updated_by uuid;

    if exists (
      select 1 from information_schema.columns
      where table_schema = 'public' and table_name = 'bagan_lomba' and column_name = 'cabang_id'
    ) then
      update public.bagan_lomba
         set kunci = coalesce(kunci,
               cabang_id || '__' || coalesce(nomor, '') || '__' || coalesce(jenis_kelamin, ''))
       where kunci is null;
    end if;

    begin alter table public.bagan_lomba alter column cabang_id drop not null; exception when others then null; end;
    begin alter table public.bagan_lomba alter column nomor drop not null; exception when others then null; end;
    begin alter table public.bagan_lomba alter column jenis_kelamin drop not null; exception when others then null; end;
    begin alter table public.bagan_lomba alter column data set not null; exception when others then null; end;
    begin alter table public.bagan_lomba alter column kunci set not null; exception when others then null; end;

    select conname into v_pk
      from pg_constraint
     where conrelid = 'public.bagan_lomba'::regclass and contype = 'p';
    if v_pk is not null then
      execute format('alter table public.bagan_lomba drop constraint %I', v_pk);
    end if;
    if not exists (
      select 1 from pg_constraint
      where conrelid = 'public.bagan_lomba'::regclass and contype = 'p'
    ) then
      alter table public.bagan_lomba add primary key (kunci);
    end if;
  end if;
end
$$;

alter table public.bagan_lomba enable row level security;

drop policy if exists "bagan_baca_semua" on public.bagan_lomba;
create policy "bagan_baca_semua"
  on public.bagan_lomba for select to anon, authenticated
  using (true);

drop policy if exists "bagan_kelola_panitia" on public.bagan_lomba;
create policy "bagan_kelola_panitia"
  on public.bagan_lomba for all to authenticated
  using (exists (select 1 from public.madrasah_profiles p where p.id = auth.uid() and p.role in ('admin', 'koordinator')))
  with check (exists (select 1 from public.madrasah_profiles p where p.id = auth.uid() and p.role in ('admin', 'koordinator')));

-- 2. Bucket galeri publik.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('galeri-porseni', 'galeri-porseni', true, 10485760,
        array['image/jpeg', 'image/png', 'image/webp', 'video/mp4'])
on conflict (id) do update
  set public = true,
      file_size_limit = 10485760,
      allowed_mime_types = array['image/jpeg', 'image/png', 'image/webp', 'video/mp4'];

drop policy if exists "galeri_baca_publik" on storage.objects;
create policy "galeri_baca_publik" on storage.objects
  for select using (bucket_id = 'galeri-porseni');

drop policy if exists "galeri_unggah_panitia" on storage.objects;
create policy "galeri_unggah_panitia" on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'galeri-porseni'
    and exists (select 1 from public.madrasah_profiles p where p.id = auth.uid() and p.role in ('admin', 'koordinator'))
  );

drop policy if exists "galeri_ubah_panitia" on storage.objects;
create policy "galeri_ubah_panitia" on storage.objects
  for update to authenticated
  using (
    bucket_id = 'galeri-porseni'
    and exists (select 1 from public.madrasah_profiles p where p.id = auth.uid() and p.role in ('admin', 'koordinator'))
  );

drop policy if exists "galeri_hapus_panitia" on storage.objects;
create policy "galeri_hapus_panitia" on storage.objects
  for delete to authenticated
  using (
    bucket_id = 'galeri-porseni'
    and exists (select 1 from public.madrasah_profiles p where p.id = auth.uid() and p.role in ('admin', 'koordinator'))
  );

-- 3. Pemeriksaan.
select 'bagan_lomba' as tabel, count(*) as jumlah_baris from public.bagan_lomba;
select column_name, data_type
from information_schema.columns
where table_schema = 'public' and table_name = 'bagan_lomba'
order by ordinal_position;
