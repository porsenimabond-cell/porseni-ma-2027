-- =====================================================================
-- UJI TRIGGER KUOTA (cegah_peserta_melebihi_kuota)
-- PORSENI MA KABUPATEN BONDOWOSO 2027
-- Jalankan di Supabase SQL Editor. Semua perubahan dibatalkan (ROLLBACK)
-- sehingga data produksi tidak berubah. Hasil yang benar: setiap uji
-- "penuh" memunculkan error check_violation; uji "di bawah batas"
-- berhasil (tanpa error).
-- =====================================================================

begin;

-- Madrasah uji (dummy)
insert into public.madrasah_profiles (id, nsm, npsn, nama_madrasah, kecamatan, alamat, nama_kepala, nama_operator, no_wa, email, role)
values
    ('11111111-1111-1111-1111-111111111111', '123456789012', '12345678', 'Madrasah Uji A', 'Bondowoso', 'Jl. Uji A', 'Kepala A', 'Operator A', '081234567890', 'uji-a@example.com', 'operator'),
    ('22222222-2222-2222-2222-222222222222', '223456789012', '22345678', 'Madrasah Uji B', 'Bondowoso', 'Jl. Uji B', 'Kepala B', 'Operator B', '081234567891', 'uji-b@example.com', 'operator'),
    ('33333333-3333-3333-3333-333333333333', '323456789012', '32345678', 'Madrasah Uji C', 'Bondowoso', 'Jl. Uji C', 'Kepala C', 'Operator C', '081234567892', 'uji-c@example.com', 'operator'),
    ('44444444-4444-4444-4444-444444444444', '423456789012', '42345678', 'Madrasah Uji D', 'Bondowoso', 'Jl. Uji D', 'Kepala D', 'Operator D', '081234567893', 'uji-d@example.com', 'operator')
on conflict (id) do nothing;

-- helper: insert peserta minimal lengkap
-- Uji 1: peserta biasa (kuota 4) Lari 100 m Putra
do $$
declare i int; v_md uuid[] := array['11111111-1111-1111-1111-111111111111'::uuid,'22222222-2222-2222-2222-222222222222'::uuid,'33333333-3333-3333-3333-333333333333'::uuid,'44444444-4444-4444-4444-444444444444'::uuid];
begin
    for i in 1..4 loop
        insert into public.peserta (madrasah_id, kode_pendaftaran, nama_lengkap, nisn, jenis_kelamin, kelas, kategori, cabang_id, cabang_nama, nomor_lomba, status)
        values (v_md[i], 'UJI-1-' || i, 'Peserta Uji ' || i, '9999000' || i, 'Putra', 'X', 'Putra', 'atletik', 'Atletik', '["Lari 100 m"]', 'Menunggu Verifikasi');
    end loop;
    raise notice 'Uji 1a OK: 4 peserta Lari 100 m berhasil';
exception when others then
    raise exception 'Uji 1a GAGAL: %', SQLERRM;
end $$;

do $$
begin
    insert into public.peserta (madrasah_id, kode_pendaftaran, nama_lengkap, nisn, jenis_kelamin, kelas, kategori, cabang_id, cabang_nama, nomor_lomba, status)
    values ('11111111-1111-1111-1111-111111111111'::uuid, 'UJI-1-5', 'Peserta Uji 5', '99990005', 'Putra', 'X', 'Putra', 'atletik', 'Atletik', '["Lari 100 m"]', 'Menunggu Verifikasi');
    raise exception 'Uji 1b GAGAL: peserta ke-5 lolos, seharusnya ditolak';
exception when check_violation then
    raise notice 'Uji 1b OK: peserta ke-5 ditolak (check_violation)';
end $$;

-- Uji 2: Ganda kuota 8
do $$
declare i int;
begin
    for i in 1..8 loop
        insert into public.peserta (madrasah_id, kode_pendaftaran, nama_lengkap, nisn, jenis_kelamin, kelas, kategori, cabang_id, cabang_nama, nomor_lomba, status)
        values ('11111111-1111-1111-1111-111111111111'::uuid, 'UJI-2-' || i, 'Peserta Ganda ' || i, '9999100' || i, 'Putra', 'X', 'Putra', 'bulutangkis', 'Bulu Tangkis', '["Ganda"]', 'Menunggu Verifikasi');
    end loop;
    raise notice 'Uji 2a OK: 8 peserta Ganda berhasil';
exception when others then
    raise exception 'Uji 2a GAGAL: %', SQLERRM;
end $$;

do $$
begin
    insert into public.peserta (madrasah_id, kode_pendaftaran, nama_lengkap, nisn, jenis_kelamin, kelas, kategori, cabang_id, cabang_nama, nomor_lomba, status)
    values ('11111111-1111-1111-1111-111111111111'::uuid, 'UJI-2-9', 'Peserta Ganda 9', '99991009', 'Putra', 'X', 'Putra', 'bulutangkis', 'Bulu Tangkis', '["Ganda"]', 'Menunggu Verifikasi');
    raise exception 'Uji 2b GAGAL: peserta ke-9 lolos, seharusnya ditolak';
exception when check_violation then
    raise notice 'Uji 2b OK: peserta ke-9 ditolak (check_violation)';
end $$;

-- Uji 3: Fahmil tim (kuota 4)
do $$
declare i int; v_md uuid[] := array['11111111-1111-1111-1111-111111111111'::uuid,'22222222-2222-2222-2222-222222222222'::uuid,'33333333-3333-3333-3333-333333333333'::uuid,'44444444-4444-4444-4444-444444444444'::uuid];
begin
    for i in 1..4 loop
        insert into public.peserta (madrasah_id, kode_pendaftaran, nama_lengkap, nisn, jenis_kelamin, kelas, kategori, cabang_id, cabang_nama, nomor_lomba, status)
        values (v_md[i], 'UJI-3-' || i, 'Peserta Fahmil ' || i, '9999200' || i, 'Putra', 'X', 'Putra', 'fahmil', 'Fahmil', '["Beregu (3 Orang)"]', 'Menunggu Verifikasi');
    end loop;
    raise notice 'Uji 3a OK: 4 tim Fahmil berhasil';
exception when others then
    raise exception 'Uji 3a GAGAL: %', SQLERRM;
end $$;

-- anggota tambahan ke tim yang sudah ada tetap boleh
do $$
begin
    insert into public.peserta (madrasah_id, kode_pendaftaran, nama_lengkap, nisn, jenis_kelamin, kelas, kategori, cabang_id, cabang_nama, nomor_lomba, status)
    values ('11111111-1111-1111-1111-111111111111'::uuid, 'UJI-3-5', 'Peserta Fahmil 5', '99992005', 'Putra', 'X', 'Putra', 'fahmil', 'Fahmil', '["Beregu (3 Orang)"]', 'Menunggu Verifikasi');
    raise notice 'Uji 3b OK: anggota tambahan ke tim penuh tetap boleh';
exception when others then
    raise exception 'Uji 3b GAGAL: %', SQLERRM;
end $$;

do $$
begin
    insert into public.peserta (madrasah_id, kode_pendaftaran, nama_lengkap, nisn, jenis_kelamin, kelas, kategori, cabang_id, cabang_nama, nomor_lomba, status)
    values ('22222222-2222-2222-2222-222222222222'::uuid, 'UJI-3-6', 'Peserta Fahmil 6', '99992006', 'Putra', 'X', 'Putra', 'fahmil', 'Fahmil', '["Beregu (3 Orang)"]', 'Menunggu Verifikasi');
    raise exception 'Uji 3c GAGAL: tim ke-5 lolos, seharusnya ditolak';
exception when check_violation then
    raise notice 'Uji 3c OK: tim ke-5 ditolak (check_violation)';
end $$;

-- Uji 4: kuota bersama 'Semua' (Tahfidz) — Putra dan Putri berbagi kuota 4.
do $$
begin
    insert into public.peserta (madrasah_id, kode_pendaftaran, nama_lengkap, nisn, jenis_kelamin, kelas, kategori, cabang_id, cabang_nama, nomor_lomba, status) values
        ('11111111-1111-1111-1111-111111111111'::uuid, 'UJI-4-1', 'Peserta Tahfidz 1', '99993001', 'Putra', 'X', 'Putra', 'tahfidz', 'Tahfidz', '["Hafalan Perorangan"]', 'Menunggu Verifikasi'),
        ('11111111-1111-1111-1111-111111111111'::uuid, 'UJI-4-2', 'Peserta Tahfidz 2', '99993002', 'Putri', 'X', 'Putri', 'tahfidz', 'Tahfidz', '["Hafalan Perorangan"]', 'Menunggu Verifikasi'),
        ('22222222-2222-2222-2222-222222222222'::uuid, 'UJI-4-3', 'Peserta Tahfidz 3', '99993003', 'Putra', 'X', 'Putra', 'tahfidz', 'Tahfidz', '["Hafalan Perorangan"]', 'Menunggu Verifikasi'),
        ('22222222-2222-2222-2222-222222222222'::uuid, 'UJI-4-4', 'Peserta Tahfidz 4', '99993004', 'Putri', 'X', 'Putri', 'tahfidz', 'Tahfidz', '["Hafalan Perorangan"]', 'Menunggu Verifikasi');
    raise notice 'Uji 4a OK: 4 peserta Tahfidz (2 Putra + 2 Putri) berhasil';
exception when others then
    raise exception 'Uji 4a GAGAL: %', SQLERRM;
end $$;

do $$
begin
    insert into public.peserta (madrasah_id, kode_pendaftaran, nama_lengkap, nisn, jenis_kelamin, kelas, kategori, cabang_id, cabang_nama, nomor_lomba, status)
    values ('11111111-1111-1111-1111-111111111111'::uuid, 'UJI-4-5', 'Peserta Tahfidz 5', '99993005', 'Putra', 'X', 'Putra', 'tahfidz', 'Tahfidz', '["Hafalan Perorangan"]', 'Menunggu Verifikasi');
    raise exception 'Uji 4b GAGAL: peserta ke-5 lolos, seharusnya ditolak';
exception when check_violation then
    raise notice 'Uji 4b OK: peserta ke-5 ditolak (check_violation)';
end $$;

rollback;
