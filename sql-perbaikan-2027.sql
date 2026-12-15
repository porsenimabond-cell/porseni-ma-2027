-- =====================================================================
-- SQL PERBAIKAN PORTAL PORSENI MA KABUPATEN BONDOWOSO 2027
-- Jalankan di Supabase Dashboard -> SQL Editor (satu kali, aman diulang).
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. Batas akhir pendaftaran (pengaturan portal)
--    Dipakai oleh form Pendaftaran Akun & Pendaftaran Peserta baru.
-- ---------------------------------------------------------------------
alter table public.pengaturan_portal
    add column if not exists reg_deadline timestamptz;

comment on column public.pengaturan_portal.reg_deadline is
    'Batas akhir pendaftaran. Setelah waktu ini pendaftaran ditutup otomatis. NULL = tanpa batas.';

-- ---------------------------------------------------------------------
-- 2. Profil madrasah otomatis saat pengguna baru mendaftar (dengan
--    verifikasi email aktif). Semua isian diambil dari metadata signUp.
--    Role SELALU dipaksa "operator" agar tidak bisa dipalsukan.
-- ---------------------------------------------------------------------
create or replace function public.handle_new_madrasah_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
    meta jsonb := coalesce(new.raw_user_meta_data, '{}'::jsonb);
    v_nsm text := nullif(trim(meta->>'nsm'), '');
begin
    -- Hanya akun pendaftaran madrasah (punya NSM di metadata).
    if v_nsm is null or v_nsm !~ '^[0-9]{12}$' then
        return new;
    end if;

    insert into public.madrasah_profiles (
        id, nsm, npsn, nama_madrasah, kecamatan, alamat,
        nama_kepala, nama_operator, no_wa, email, role
    )
    values (
        new.id,
        v_nsm,
        nullif(trim(meta->>'npsn'), ''),
        coalesce(nullif(trim(meta->>'nama_madrasah'), ''), 'Madrasah Baru'),
        coalesce(nullif(trim(meta->>'kecamatan'), ''), 'Bondowoso'),
        nullif(trim(meta->>'alamat'), ''),
        nullif(trim(meta->>'nama_kepala'), ''),
        nullif(trim(meta->>'nama_operator'), ''),
        nullif(trim(meta->>'no_wa'), ''),
        new.email,
        'operator'
    )
    on conflict (id) do nothing;

    return new;
end;
$$;

drop trigger if exists on_auth_user_created_madrasah on auth.users;
create trigger on_auth_user_created_madrasah
    after insert on auth.users
    for each row execute function public.handle_new_madrasah_user();

-- ---------------------------------------------------------------------
-- 3. Kunci edit data peserta setelah diverifikasi (penjaga di database).
--    Operator madrasah tidak bisa mengubah/menghapus peserta berstatus
--    "Terverifikasi / Lolos". Admin tetap boleh mengubah.
-- ---------------------------------------------------------------------
alter table public.peserta enable row level security;

drop policy if exists "operator_update_peserta_belum_verifikasi" on public.peserta;
create policy "operator_update_peserta_belum_verifikasi"
    on public.peserta for update
    to authenticated
    using (
        madrasah_id = auth.uid()
        and coalesce(status, '') <> 'Terverifikasi / Lolos'
    )
    with check (madrasah_id = auth.uid());

drop policy if exists "operator_delete_peserta_belum_verifikasi" on public.peserta;
create policy "operator_delete_peserta_belum_verifikasi"
    on public.peserta for delete
    to authenticated
    using (
        madrasah_id = auth.uid()
        and coalesce(status, '') <> 'Terverifikasi / Lolos'
    );

-- ---------------------------------------------------------------------
-- 4. (Dihapus) Kuota per cabang lama tidak dipakai lagi.
--    Kuota sekarang per nomor & gender pada tabel kuota_lomba (bagian 9).
--    Tabel kuota_cabang lama (bila ada) dibiarkan apa adanya; jangan
--    dipakai oleh portal maupun trigger.
-- ---------------------------------------------------------------------


-- ---------------------------------------------------------------------
-- 5. Penyimpanan berkas sensitif (berkas peserta A-G dan Surat Tugas B-2).
--    Bucket PRIVAT. Berkas hanya bisa dibaca lewat signed URL (berlaku
--    sementara). Pemilik folder (<user_id>/...), admin, dan koordinator
--    boleh membaca. Galeri & logo tetap publik di tempat lain.
--    Di aplikasi: berkas peserta disimpan di dokumen[].path dan Surat
--    Tugas di madrasah_profiles.keabsahan_url (berisi path, bukan URL).
--    Data lama yang masih berisi URL Cloudinary tetap bisa dibuka.
-- ---------------------------------------------------------------------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('berkas-peserta', 'berkas-peserta', false, 1048576,
        array['application/pdf', 'image/jpeg', 'image/png'])
on conflict (id) do update
    set public = false,
        file_size_limit = 1048576,
        allowed_mime_types = array['application/pdf', 'image/jpeg', 'image/png'];

drop policy if exists "berkas_peserta_unggah_pemilik" on storage.objects;
create policy "berkas_peserta_unggah_pemilik"
    on storage.objects for insert
    to authenticated
    with check (
        bucket_id = 'berkas-peserta'
        and (storage.foldername(name))[1] = auth.uid()::text
    );

drop policy if exists "berkas_peserta_baca_pemilik_atau_admin" on storage.objects;
create policy "berkas_peserta_baca_pemilik_atau_admin" on storage.objects
    for select
    to authenticated
    using (
        bucket_id = 'berkas-peserta'
        and (
            (storage.foldername(name))[1] = auth.uid()::text
            or exists (select 1 from public.madrasah_profiles p where p.id = auth.uid() and p.role in ('admin', 'koordinator'))
        )
    );

drop policy if exists "berkas_peserta_hapus_pemilik_atau_admin" on storage.objects;
create policy "berkas_peserta_hapus_pemilik_atau_admin"
    on storage.objects for delete
    to authenticated
    using (
        bucket_id = 'berkas-peserta'
        and (
            (storage.foldername(name))[1] = auth.uid()::text
            or exists (select 1 from public.madrasah_profiles p where p.id = auth.uid() and p.role = 'admin')
        )
    );

-- ---------------------------------------------------------------------
-- 6. Catatan pengaturan Supabase (bukan SQL, lakukan di Dashboard):
--    Authentication -> Sign In / Providers -> Email:
--      - Aktifkan "Confirm email" agar alamat email terbukti.
--      - Atur "Site URL" dan Redirect URLs ke alamat portal.
--    Trigger no. 2 di atas membuat profil otomatis setelah email
--    dikonfirmasi, sehingga alur pendaftaran tetap berjalan.
-- ---------------------------------------------------------------------

-- ---------------------------------------------------------------------
-- 7. Riwayat & antrean notifikasi WhatsApp/email status verifikasi.
--    Diisi oleh Edge Function `kirim-notifikasi` (service role) atau
--    oleh portal bila fungsi belum diatur (status "tertunda").
-- ---------------------------------------------------------------------
create table if not exists public.notifikasi_log (
    id bigint generated by default as identity primary key,
    peserta_id uuid,
    madrasah_id uuid,
    status_verifikasi text,
    no_wa text,
    email text,
    pesan text,
    pengiriman text not null default 'tertunda',
    keterangan text,
    created_at timestamptz not null default now()
);
alter table public.notifikasi_log enable row level security;

drop policy if exists "notifikasi_log_admin_baca" on public.notifikasi_log;
create policy "notifikasi_log_admin_baca" on public.notifikasi_log
    for select to authenticated
    using (exists (select 1 from public.madrasah_profiles p where p.id = auth.uid() and p.role = 'admin'));

drop policy if exists "notifikasi_log_admin_tambah" on public.notifikasi_log;
create policy "notifikasi_log_admin_tambah" on public.notifikasi_log
    for insert to authenticated
    with check (exists (select 1 from public.madrasah_profiles p where p.id = auth.uid() and p.role = 'admin'));

-- ---------------------------------------------------------------------
-- 8. Notifikasi WhatsApp/email (langkah di luar SQL):
--    a. Unggah folder supabase/functions/kirim-notifikasi ke proyek
--       Supabase (atau: supabase functions deploy kirim-notifikasi).
--    b. Isi Secrets Edge Function:
--       - SENT_API_KEY dan SENT_PROJECT_ID  (WhatsApp, https://sent.dm)
--       - RESEND_API_KEY dan NOTIF_EMAIL_FROM (Email, https://resend.com)
--    c. Selama secrets belum diisi, status verifikasi tetap tersimpan
--       dan notifikasi dicatat sebagai "tertunda" di notifikasi_log.
-- ---------------------------------------------------------------------

-- ---------------------------------------------------------------------
-- 9. Kuota per nomor lomba & gender, serta trigger penjaga kuota.
--    Menggantikan aturan kuota 4 per cabang. Tabel kuota_cabang lama
--    tidak dipakai lagi.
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
-- 2. Isi kuota sesuai aturan (32 baris: 28 baris kuota 4, 4 baris Ganda
--    kuota 8 = 4 pasang per gender, 2 peserta per pasang).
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
-- 10. Pemeriksaan kuota: hasil benar = jumlah_kuota 32, kuota_4 28,
--     kuota_ganda_8 4, kuota_tim 4, kuota_bersama 7.
-- ---------------------------------------------------------------------
select
    count(*) as jumlah_kuota,
    count(*) filter (where kuota = 4) as kuota_4,
    count(*) filter (where nomor = 'Ganda' and kuota = 8) as kuota_ganda_8,
    count(*) filter (where unit = 'tim') as kuota_tim,
    count(*) filter (where jenis_kelamin = 'Semua') as kuota_bersama
from public.kuota_lomba;

-- ---------------------------------------------------------------------
-- 11. Privasi profil madrasah: batasi akses anon agar kontak pribadi
--     (kepala, operator, WhatsApp, email, berkas) tidak terbaca publik.
--     Hanya kolom aman (id, nsm, nama_madrasah, kecamatan, role) yang
--     boleh dibaca oleh anon. Pengguna terautentikasi tetap bisa membaca
--     profilnya sendiri; admin tetap bisa membaca semua.
-- ---------------------------------------------------------------------
revoke select (npsn, alamat, nama_kepala, nama_operator, no_wa, email, keabsahan_url, keabsahan_name, updated_at)
    on public.madrasah_profiles from anon;

grant select (id, nsm, nama_madrasah, kecamatan, role)
    on public.madrasah_profiles to anon;

-- Aktifkan RLS (bila belum) dan kebijakan akses.
alter table public.madrasah_profiles enable row level security;

drop policy if exists "madrasah_profiles_anon_baca_terbatas" on public.madrasah_profiles;
create policy "madrasah_profiles_anon_baca_terbatas"
    on public.madrasah_profiles for select to anon
    using (true);

drop policy if exists "madrasah_profiles_auth_baca" on public.madrasah_profiles;
create policy "madrasah_profiles_auth_baca"
    on public.madrasah_profiles for select to authenticated
    using (id = auth.uid() or exists (select 1 from public.madrasah_profiles p where p.id = auth.uid() and p.role = 'admin'));

drop policy if exists "madrasah_profiles_auth_ubah_milik" on public.madrasah_profiles;
create policy "madrasah_profiles_auth_ubah_milik"
    on public.madrasah_profiles for update to authenticated
    using (id = auth.uid() or exists (select 1 from public.madrasah_profiles p where p.id = auth.uid() and p.role = 'admin'))
    with check (id = auth.uid() or exists (select 1 from public.madrasah_profiles p where p.id = auth.uid() and p.role = 'admin'));

drop policy if exists "madrasah_profiles_auth_tambah_milik" on public.madrasah_profiles;
create policy "madrasah_profiles_auth_tambah_milik"
    on public.madrasah_profiles for insert to authenticated
    with check (id = auth.uid());

drop policy if exists "madrasah_profiles_admin_hapus" on public.madrasah_profiles;
create policy "madrasah_profiles_admin_hapus"
    on public.madrasah_profiles for delete to authenticated
    using (exists (select 1 from public.madrasah_profiles p where p.id = auth.uid() and p.role = 'admin'));

-- Lookup email dari NSM untuk login / lupa kata sandi (tanpa membuka
-- tabel penuh). Aman dipanggil oleh anon.
create or replace function public.get_email_by_nsm(p_nsm text)
returns text
language sql
security definer
set search_path = public
as $$
    select email from public.madrasah_profiles where nsm = p_nsm limit 1;
$$;

grant execute on function public.get_email_by_nsm(text) to anon, authenticated;

-- ---------------------------------------------------------------------
-- 12. Ringkasan kuota global (tidak terbatas RLS peserta).
--     Portal memakai fungsi ini agar angka terisi benar untuk operator.
-- ---------------------------------------------------------------------
create or replace function public.kuota_peserta_ringkas()
returns table (
    id uuid,
    madrasah_id uuid,
    cabang_id text,
    jenis_kelamin text,
    nomor_lomba jsonb
)
language sql
security definer
set search_path = public
as $$
    select p.id, p.madrasah_id, p.cabang_id, p.jenis_kelamin,
           to_jsonb(p.nomor_lomba) as nomor_lomba
    from public.peserta p;
$$;

grant execute on function public.kuota_peserta_ringkas() to authenticated;
