-- =====================================================================
-- KUERI PEMERIKSAAN KUOTA PER NOMOR & TRIGGER
-- PORSENI MA KABUPATEN BONDOWOSO 2027
-- Jalankan di Supabase Dashboard -> SQL Editor.
-- Semua kueri hanya membaca data, tidak mengubah apa pun.
-- Jalankan satu per satu; SQL Editor hanya menampilkan hasil terakhir.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. Cek tabel dan trigger.
--    Hasil benar: tabel_kuota_ada = true, trigger_aktif = true.
-- ---------------------------------------------------------------------
select
    to_regclass('public.kuota_lomba') is not null as tabel_kuota_ada,
    exists (
        select 1
        from pg_trigger
        where tgrelid = 'public.peserta'::regclass
          and tgname = 'cegah_peserta_melebihi_kuota'
          and tgenabled = 'O'
    ) as trigger_aktif;

-- ---------------------------------------------------------------------
-- 1b. Ringkasan jumlah kuota.
--     Hasil benar: jumlah_kuota = 32, kuota_4 = 28, kuota_ganda_8 = 4,
--     kuota_tim = 4, kuota_bersama = 7.
-- ---------------------------------------------------------------------
select
    count(*) as jumlah_kuota,
    count(*) filter (where kuota = 4) as kuota_4,
    count(*) filter (where nomor = 'Ganda' and kuota = 8) as kuota_ganda_8,
    count(*) filter (where unit = 'tim') as kuota_tim,
    count(*) filter (where jenis_kelamin = 'Semua') as kuota_bersama
from public.kuota_lomba;

-- ---------------------------------------------------------------------
-- 2. Daftar kuota tiap nomor dan jumlah terisi.
--    Hasil benar: 32 baris. Kuota 4 untuk semua nomor, kecuali Ganda
--    (Bulu Tangkis & Tenis Meja) = 8 peserta (4 pasang).
--    Status "Penuh" berarti pendaftaran baru ke nomor itu ditolak.
-- ---------------------------------------------------------------------
select
    k.cabang_id,
    k.nomor,
    k.jenis_kelamin,
    k.unit,
    k.kuota,
    case
        when k.unit = 'tim' then (
            select count(*)
            from (
                select distinct p.madrasah_id,
                       case when k.jenis_kelamin = 'Semua' then p.jenis_kelamin else '' end as gender_kunci
                from public.peserta p
                where p.cabang_id = k.cabang_id
                  and to_jsonb(p.nomor_lomba) @> to_jsonb(k.nomor)
                  and (k.jenis_kelamin = 'Semua' or p.jenis_kelamin = k.jenis_kelamin)
            ) s
        )
        else (
            select count(*)
            from public.peserta p
            where p.cabang_id = k.cabang_id
              and to_jsonb(p.nomor_lomba) @> to_jsonb(k.nomor)
              and (k.jenis_kelamin = 'Semua' or p.jenis_kelamin = k.jenis_kelamin)
        )
    end as terisi
from public.kuota_lomba k
order by k.cabang_id, k.nomor, k.jenis_kelamin;

-- ---------------------------------------------------------------------
-- 3. Trigger kuota pada tabel peserta.
--    Hasil benar: satu baris, tgname = cegah_peserta_melebihi_kuota,
--    tgenabled = O (aktif), dan definisi BEFORE INSERT OR UPDATE.
-- ---------------------------------------------------------------------
select
    t.tgname,
    t.tgenabled,
    pg_get_triggerdef(t.oid) as definisi
from pg_trigger t
where t.tgrelid = 'public.peserta'::regclass
  and t.tgname = 'cegah_peserta_melebihi_kuota';

-- ---------------------------------------------------------------------
-- 4. Fungsi trigger.
--    Hasil benar: satu baris, security_definer = true.
-- ---------------------------------------------------------------------
select
    p.proname,
    p.prosecdef as security_definer
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public'
  and p.proname = 'cegah_peserta_melebihi_kuota';
