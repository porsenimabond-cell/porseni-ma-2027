-- SUDAH DIGANTIKAN oleh sql-kuota-per-nomor.sql.
-- Berkas ini hanya untuk kuota 4 per cabang dan tidak dipakai lagi
-- oleh portal maupun trigger. Gunakan sql-kuota-per-nomor.sql.

-- =====================================================================
-- KUOTA 4 PESERTA UNTUK SETIAP CABANG LOMBA
-- PORSENI MA KABUPATEN BONDOWOSO 2027
-- Salin seluruh isi berkas ini ke Supabase Dashboard -> SQL Editor -> Run.
-- Aman dijalankan berulang kali. Semua cabang akan bernilai 4 peserta.
-- =====================================================================

-- 1. Tabel kuota cabang (sama dengan bagian 4 pada sql-perbaikan-2027.sql).
create table if not exists public.kuota_cabang (
    cabang_id text primary key,
    kuota integer check (kuota is null or kuota >= 0),
    updated_at timestamptz default now()
);
alter table public.kuota_cabang enable row level security;

drop policy if exists "kuota_cabang_baca_semua" on public.kuota_cabang;
create policy "kuota_cabang_baca_semua" on public.kuota_cabang
    for select using (true);

drop policy if exists "kuota_cabang_admin_kelola" on public.kuota_cabang;
create policy "kuota_cabang_admin_kelola" on public.kuota_cabang
    for all to authenticated
    using (exists (select 1 from public.madrasah_profiles p where p.id = auth.uid() and p.role = 'admin'))
    with check (exists (select 1 from public.madrasah_profiles p where p.id = auth.uid() and p.role = 'admin'));

-- 2. Isi kuota 4 untuk 16 cabang lomba.
insert into public.kuota_cabang (cabang_id, kuota, updated_at)
values
    ('atletik', 4, now()),
    ('bulutangkis', 4, now()),
    ('tenismeja', 4, now()),
    ('catur', 4, now()),
    ('pencaksilat', 4, now()),
    ('bolavoli', 4, now()),
    ('futsal', 4, now()),
    ('mtq', 4, now()),
    ('fahmil', 4, now()),
    ('tahfidz', 4, now()),
    ('kaligrafi', 4, now()),
    ('desaingrafis', 4, now()),
    ('pidato_en', 4, now()),
    ('pidato_ar', 4, now()),
    ('puisi_quran', 4, now()),
    ('popsinger', 4, now())
on conflict (cabang_id) do update
    set kuota = excluded.kuota,
        updated_at = now();

-- 3. Pemeriksaan: hasil yang benar = 16 baris, semuanya kuota 4.
select cabang_id, kuota
from public.kuota_cabang
order by cabang_id;
