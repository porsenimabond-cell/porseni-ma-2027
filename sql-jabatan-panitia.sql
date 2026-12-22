-- =====================================================================
-- Kolom jabatan untuk akun Panitia/Admin dan Koordinator/Official
-- PORSENI MA Kab. Bondowoso 2027.
-- Jalankan sekali di Supabase SQL Editor sebelum memakai tombol
-- "Edit Profil" dan kolom Jabatan pada form tambah akun.
-- =====================================================================

-- 1. Kolom jabatan di profil akun (admin, koordinator, operator).
--    Boleh kosong: bila kosong, portal memakai jabatan otomatis dari
--    daftar SK atau format "Official Cabang <kategori> • <cabang>".
alter table public.madrasah_profiles
    add column if not exists jabatan text;

comment on column public.madrasah_profiles.jabatan is
    'Jabatan panitia/koordinator/official sesuai SK PORSENI 2027. Tampil di pita ID Card.';

-- 2. Pemeriksaan: pastikan kolom sudah ada.
select column_name, data_type
from information_schema.columns
where table_schema = 'public'
  and table_name = 'madrasah_profiles'
  and column_name = 'jabatan';

-- 3. Pemeriksaan: hak akses tetap aman (anon hanya baca kolom aman,
--    pengguna login boleh update barisnya sendiri, admin boleh semua).
select grantee, privilege_type
from information_schema.role_table_grants
where table_schema = 'public'
  and table_name = 'madrasah_profiles'
  and grantee in ('anon', 'authenticated')
order by grantee, privilege_type;
