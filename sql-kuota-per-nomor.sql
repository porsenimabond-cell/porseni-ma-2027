-- =====================================================================
-- KUOTA PER NOMOR LOMBA & GENDER
-- PORSENI MA KABUPATEN BONDOWOSO 2027
-- Salin seluruh isi berkas ini ke Supabase Dashboard -> SQL Editor -> Run.
-- Aman dijalankan berulang kali. Menggantikan aturan kuota 4 per cabang.
--
-- Aturan:
--   - Nomor perorangan/tunggal punya kuota Putra dan Putri masing-masing 4.
--   - Bulu Tangkis Ganda dan Tenis Meja Ganda: 4 pasang Putra dan 4 pasang
--     Putri, dihitung 8 peserta per gender (2 peserta = 1 pasang).
--   - 7 nomor Seni berbagi kuota 4 untuk Putra & Putri (jenis_kelamin 'Semua').
--   - Bola Voli (Putra/Putri), Futsal (Putra), dan Fahmil dihitung per
--     tim/regu, yaitu jumlah madrasah berbeda (Fahmil: madrasah + gender).
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. Tabel kuota per nomor dan gender.
-- ---------------------------------------------------------------------
create table if not exists public.kuota_lomba (
    cabang_id text not null,
    nomor text not null,
    jenis_kelamin text not null default 'Semua'
        check (jenis_kelamin in ('Putra', 'Putri', 'Semua')),
    kuota integer check (kuota is null or kuota >= 0),
    unit text not null default 'peserta'
        check (unit in ('peserta', 'tim')),
    updated_at timestamptz default now(),
    primary key (cabang_id, nomor, jenis_kelamin)
);

alter table public.kuota_lomba enable row level security;

drop policy if exists "kuota_lomba_baca_semua" on public.kuota_lomba;
create policy "kuota_lomba_baca_semua" on public.kuota_lomba
    for select using (true);

drop policy if exists "kuota_lomba_admin_kelola" on public.kuota_lomba;
create policy "kuota_lomba_admin_kelola" on public.kuota_lomba
    for all to authenticated
    using (exists (select 1 from public.madrasah_profiles p where p.id = auth.uid() and p.role = 'admin'))
    with check (exists (select 1 from public.madrasah_profiles p where p.id = auth.uid() and p.role = 'admin'));

-- ---------------------------------------------------------------------
-- 2. Isi kuota sesuai aturan (32 baris: 28 baris kuota 4, 4 baris Ganda kuota 8).
-- ---------------------------------------------------------------------
insert into public.kuota_lomba (cabang_id, nomor, jenis_kelamin, kuota, unit, updated_at)
values
    -- I. OLAHRAGA
    ('atletik', 'Lari 100 m', 'Putra', 4, 'peserta', now()),
    ('atletik', 'Lari 100 m', 'Putri', 4, 'peserta', now()),
    ('atletik', 'Lari 400 m', 'Putra', 4, 'peserta', now()),
    ('atletik', 'Lari 400 m', 'Putri', 4, 'peserta', now()),
    ('atletik', 'Lari 5.000 m', 'Putra', 4, 'peserta', now()),
    ('atletik', 'Lari 5.000 m', 'Putri', 4, 'peserta', now()),
    ('bulutangkis', 'Tunggal', 'Putra', 4, 'peserta', now()),
    ('bulutangkis', 'Tunggal', 'Putri', 4, 'peserta', now()),
    ('bulutangkis', 'Ganda', 'Putra', 8, 'peserta', now()),
    ('bulutangkis', 'Ganda', 'Putri', 8, 'peserta', now()),
    ('tenismeja', 'Tunggal', 'Putra', 4, 'peserta', now()),
    ('tenismeja', 'Tunggal', 'Putri', 4, 'peserta', now()),
    ('tenismeja', 'Ganda', 'Putra', 8, 'peserta', now()),
    ('tenismeja', 'Ganda', 'Putri', 8, 'peserta', now()),
    ('catur', 'Perorangan', 'Putra', 4, 'peserta', now()),
    ('catur', 'Perorangan', 'Putri', 4, 'peserta', now()),
    ('pencaksilat', 'Seni Tunggal', 'Putra', 4, 'peserta', now()),
    ('pencaksilat', 'Seni Tunggal', 'Putri', 4, 'peserta', now()),
    ('bolavoli', 'Beregu', 'Putra', 4, 'tim', now()),
    ('bolavoli', 'Beregu', 'Putri', 4, 'tim', now()),
    ('futsal', 'Beregu Putra', 'Putra', 4, 'tim', now()),
    -- II. SENI
    ('mtq', 'Tilawah Perorangan', 'Putra', 4, 'peserta', now()),
    ('mtq', 'Tilawah Perorangan', 'Putri', 4, 'peserta', now()),
    ('fahmil', 'Beregu (3 Orang)', 'Semua', 4, 'tim', now()),
    ('tahfidz', 'Hafalan Perorangan', 'Semua', 4, 'peserta', now()),
    ('kaligrafi', 'Kaligrafi Hiasan Mushaf / Kontemporer', 'Semua', 4, 'peserta', now()),
    ('desaingrafis', 'Desain Poster Islami', 'Semua', 4, 'peserta', now()),
    ('pidato_en', 'Pidato Bahasa Inggris', 'Semua', 4, 'peserta', now()),
    ('pidato_ar', 'Pidato Bahasa Arab', 'Semua', 4, 'peserta', now()),
    ('puisi_quran', 'Cipta & Baca Puisi', 'Semua', 4, 'peserta', now()),
    ('popsinger', 'Solo Vokal Islami', 'Putra', 4, 'peserta', now()),
    ('popsinger', 'Solo Vokal Islami', 'Putri', 4, 'peserta', now())
on conflict (cabang_id, nomor, jenis_kelamin) do update
    set kuota = excluded.kuota,
        unit = excluded.unit,
        updated_at = now();

-- ---------------------------------------------------------------------
-- 3. Trigger penjaga kuota di database.
--    Setiap nomor pada nomor_lomba peserta diperiksa satu per satu.
--    - Peserta: hitung baris peserta yang cocok dengan nomor + gender.
--      Bila kuota baris kuota_lomba 'Semua', Putra dan Putri dihitung bersama.
--    - Tim: hitung tim/regu berbeda (madrasah + gender untuk 'Semua').
--      Menambah anggota ke tim madrasah yang sama tetap boleh saat penuh.
--    - Edit data peserta tanpa mengubah cabang, nomor, dan gender selalu boleh.
--    - Kuota NULL berarti tanpa batas.
-- ---------------------------------------------------------------------
create or replace function public.cegah_peserta_melebihi_kuota()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
    v_nomor text;
    v_kuota integer;
    v_unit text;
    v_gender text;
    v_exclude text;
    v_terisi integer;
    v_team_ada boolean;
    v_nama text;
begin
    if tg_op = 'UPDATE' then
        if new.cabang_id is not distinct from old.cabang_id
           and to_jsonb(new.nomor_lomba) = to_jsonb(old.nomor_lomba)
           and new.jenis_kelamin is not distinct from old.jenis_kelamin then
            return new;
        end if;
        v_exclude := old.id::text;
    end if;

    for v_nomor in
        select jsonb_array_elements_text(to_jsonb(new.nomor_lomba))
    loop
        v_kuota := null;
        v_unit := null;
        v_gender := null;

        -- Kunci baris kuota agar dua pendaftaran bersamaan tidak lolos bersama.
        select k.kuota, k.unit, k.jenis_kelamin
          into v_kuota, v_unit, v_gender
        from public.kuota_lomba k
        where k.cabang_id = new.cabang_id
          and k.nomor = v_nomor
          and k.jenis_kelamin in (new.jenis_kelamin, 'Semua')
        order by case when k.jenis_kelamin = new.jenis_kelamin then 0 else 1 end
        limit 1
        for update;

        continue when not found;
        continue when v_kuota is null;

        if v_unit = 'tim' then
            -- Tim madrasah ini sudah ada di nomor tersebut?
            select exists (
                select 1
                from public.peserta p
                where p.cabang_id = new.cabang_id
                  and to_jsonb(p.nomor_lomba) @> to_jsonb(v_nomor)
                  and (v_gender = 'Semua' or p.jenis_kelamin = v_gender)
                  and (v_exclude is null or p.id::text <> v_exclude)
                  and p.madrasah_id = new.madrasah_id
                  and (v_gender <> 'Semua' or p.jenis_kelamin = new.jenis_kelamin)
            ) into v_team_ada;

            if not v_team_ada then
                select count(*) into v_terisi
                from (
                    select distinct p.madrasah_id,
                           case when v_gender = 'Semua' then p.jenis_kelamin else '' end as gender_kunci
                    from public.peserta p
                    where p.cabang_id = new.cabang_id
                      and to_jsonb(p.nomor_lomba) @> to_jsonb(v_nomor)
                      and (v_gender = 'Semua' or p.jenis_kelamin = v_gender)
                      and (v_exclude is null or p.id::text <> v_exclude)
                ) s;

                if v_terisi >= v_kuota then
                    v_nama := coalesce(nullif(trim(new.cabang_nama), ''), new.cabang_id);
                    raise exception 'Kuota % % sudah penuh (% / % tim). Pendaftaran tim baru ditolak.',
                        v_nama, v_nomor, v_terisi, v_kuota
                        using errcode = 'check_violation';
                end if;
            end if;
        else
            select count(*) into v_terisi
            from public.peserta p
            where p.cabang_id = new.cabang_id
              and to_jsonb(p.nomor_lomba) @> to_jsonb(v_nomor)
              and (v_gender = 'Semua' or p.jenis_kelamin = v_gender)
              and (v_exclude is null or p.id::text <> v_exclude);

            if v_terisi >= v_kuota then
                v_nama := coalesce(nullif(trim(new.cabang_nama), ''), new.cabang_id);
                raise exception 'Kuota % % sudah penuh (% / % peserta). Pendaftaran peserta baru ditolak.',
                    v_nama, v_nomor, v_terisi, v_kuota
                    using errcode = 'check_violation';
            end if;
        end if;
    end loop;

    return new;
end;
$$;

drop trigger if exists cegah_peserta_melebihi_kuota on public.peserta;
create trigger cegah_peserta_melebihi_kuota
    before insert or update on public.peserta
    for each row execute function public.cegah_peserta_melebihi_kuota();

-- ---------------------------------------------------------------------
-- 4. Pemeriksaan: hasil benar = jumlah_kuota 32, kuota_4 28,
--    kuota_ganda_8 4, kuota_tim 4, kuota_bersama 7.
-- ---------------------------------------------------------------------
select
    count(*) as jumlah_kuota,
    count(*) filter (where kuota = 4) as kuota_4,
    count(*) filter (where nomor = 'Ganda' and kuota = 8) as kuota_ganda_8,
    count(*) filter (where unit = 'tim') as kuota_tim,
    count(*) filter (where jenis_kelamin = 'Semua') as kuota_bersama
from public.kuota_lomba;
