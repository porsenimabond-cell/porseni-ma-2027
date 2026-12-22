-- =====================================================================
-- Akses Menu per Akun Panitia/Admin dan Koordinator/Official
-- PORSENI MA Kab. Bondowoso 2027.
-- Jalankan sekali di Supabase SQL Editor agar admin bisa mencentang
-- menu yang boleh dipakai tiap akun (tombol Edit di daftar akun).
-- =====================================================================

-- 1. Kolom akses menu di profil akun.
--    NULL / kosong  = semua menu untuk peran itu (bawaan, aman untuk akun lama).
--    Array teks     = hanya menu dengan kunci yang tercantum yang boleh tampil.
--    Contoh: '["absensi","nilai"]' untuk koordinator.
alter table public.madrasah_profiles
    add column if not exists menu_akses jsonb;

comment on column public.madrasah_profiles.menu_akses is
    'Daftar kunci menu yang boleh dipakai akun (null = semua menu sesuai peran). Diatur admin lewat Edit akun.';

-- 2. Pastikan bentuk data selalu array teks atau null.
do $$
begin
    if not exists (
        select 1 from pg_constraint
        where conname = 'madrasah_profiles_menu_akses_check'
    ) then
        alter table public.madrasah_profiles
            add constraint madrasah_profiles_menu_akses_check
            check (menu_akses is null or jsonb_typeof(menu_akses) = 'array');
    end if;
end $$;

-- 3. Hanya admin yang boleh mengubah menu_akses (mencegah akun mengubah
--    aksesnya sendiri lewat API). Perubahan lain pada profil tetap jalan.
create or replace function public.jaga_akses_menu()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
    if new.menu_akses is distinct from old.menu_akses then
        if auth.uid() is not null and not exists (
            select 1 from public.madrasah_profiles p
            where p.id = auth.uid() and p.role = 'admin'
        ) then
            raise exception 'Hanya admin yang dapat mengubah akses menu.';
        end if;
    end if;
    return new;
end;
$$;

drop trigger if exists trg_jaga_akses_menu on public.madrasah_profiles;
create trigger trg_jaga_akses_menu
    before update on public.madrasah_profiles
    for each row execute function public.jaga_akses_menu();

-- 4. Pemeriksaan: pastikan kolom dan trigger sudah ada.
select column_name, data_type
from information_schema.columns
where table_schema = 'public'
  and table_name = 'madrasah_profiles'
  and column_name = 'menu_akses';

select trigger_name, event_manipulation
from information_schema.triggers
where event_object_schema = 'public'
  and event_object_table = 'madrasah_profiles'
  and trigger_name = 'trg_jaga_akses_menu';
