// Edge Function Supabase: kirim notifikasi WhatsApp/email saat status verifikasi peserta berubah.
// Deploy: supabase functions deploy kirim-notifikasi
// Rahasia (Dashboard Supabase -> Edge Functions -> Secrets):
//   SENT_API_KEY, SENT_PROJECT_ID      -> WhatsApp (https://sent.dm)
//   RESEND_API_KEY, NOTIF_EMAIL_FROM   -> Email (https://resend.com), contoh: "PORSENI MA 2027 <noreply@domainanda.id>"
// Tanpa rahasia tersebut fungsi tetap berjalan, mencatat log, dan mengembalikan sent = false.

import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, 'Content-Type': 'application/json' },
  });
}

function normalizeWa(raw: unknown): string {
  let digits = String(raw ?? '').replace(/\D/g, '');
  if (!digits) return '';
  if (digits.startsWith('0')) digits = '62' + digits.slice(1);
  else if (digits.startsWith('8')) digits = '62' + digits;
  if (!digits.startsWith('62')) return '';
  return digits.length >= 10 && digits.length <= 15 ? digits : '';
}

function buildMessage(p: any, status: string, catatan: string): string {
  const parts = [
    '*PORSENI MA BONDOWOSO 2027*',
    '',
    'Status verifikasi peserta:',
    `Nama: ${p.nama_lengkap || '-'}`,
    `NISN: ${p.nisn || '-'}`,
    `Kode: ${p.kode_pendaftaran || '-'}`,
    `Cabang: ${p.cabang_nama || '-'}`,
    '',
    `Status baru: *${status || '-'}*`,
  ];
  if (catatan) parts.push(`Catatan panitia: ${catatan}`);
  if (status === 'Perlu Perbaikan') parts.push('', 'Silakan perbaiki data/berkas lalu simpan ulang di portal.');
  if (status === 'Terverifikasi / Lolos') parts.push('', 'ID Card dan E-Piagam dapat dicetak dari dashboard madrasah.');
  parts.push('', '- Panitia PORSENI MA Kabupaten Bondowoso 2027');
  return parts.join('\n');
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders });
  if (req.method !== 'POST') return json({ error: 'Method not allowed' }, 405);

  try {
    const supabaseUrl = Deno.env.get('SUPABASE_URL') ?? '';
    const anonKey = Deno.env.get('SUPABASE_ANON_KEY') ?? '';
    const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '';
    const authHeader = req.headers.get('Authorization') ?? '';
    if (!supabaseUrl || !anonKey || !serviceKey) return json({ error: 'Konfigurasi Supabase belum lengkap.' }, 500);
    if (!authHeader) return json({ error: 'Unauthorized' }, 401);

    // 1. Pastikan pemanggil adalah admin atau koordinator yang sudah masuk.
    const userClient = createClient(supabaseUrl, anonKey, { global: { headers: { Authorization: authHeader } } });
    const { data: userRes, error: userErr } = await userClient.auth.getUser();
    if (userErr || !userRes?.user) return json({ error: 'Unauthorized' }, 401);
    const admin = createClient(supabaseUrl, serviceKey);
    const { data: caller } = await admin.from('madrasah_profiles').select('role').eq('id', userRes.user.id).maybeSingle();
    if (!caller || !['admin', 'koordinator'].includes(caller.role)) return json({ error: 'Forbidden' }, 403);

    // 2. Ambil data peserta dan kontak madrasah langsung dari database.
    const body = await req.json().catch(() => ({}));
    const pesertaId = String(body.peserta_id ?? '').trim();
    if (!pesertaId) return json({ error: 'peserta_id wajib diisi.' }, 400);

    const { data: peserta, error: pesertaErr } = await admin
      .from('peserta')
      .select('id, madrasah_id, nama_lengkap, nisn, kode_pendaftaran, cabang_nama, status, catatan_admin')
      .eq('id', pesertaId)
      .maybeSingle();
    if (pesertaErr || !peserta) return json({ error: 'Peserta tidak ditemukan.' }, 404);

    const { data: md } = await admin
      .from('madrasah_profiles')
      .select('nama_madrasah, no_wa, email')
      .eq('id', peserta.madrasah_id)
      .maybeSingle();

    const status = String(body.status ?? peserta.status ?? '').trim();
    const catatan = String(body.catatan ?? '').trim();
    const noWa = normalizeWa(md?.no_wa ?? '');
    const email = String(md?.email ?? '').trim();
    const message = String(body.pesan ?? '').trim() || buildMessage(peserta, status, catatan);

    const sent = { whatsapp: false, email: false };
    const errors: string[] = [];

    // 3. WhatsApp lewat Sent (https://sent.dm)
    const sentKey = Deno.env.get('SENT_API_KEY') ?? '';
    const sentProject = Deno.env.get('SENT_PROJECT_ID') ?? '';
    if (sentKey && sentProject && noWa) {
      try {
        const res = await fetch('https://api.sent.dm/v1/messages', {
          method: 'POST',
          headers: { Authorization: `Bearer ${sentKey}`, 'Content-Type': 'application/json' },
          body: JSON.stringify({
            project_id: sentProject,
            to: '+' + noWa,
            channel: 'whatsapp',
            body: message,
          }),
        });
        if (res.ok) sent.whatsapp = true;
        else errors.push('WhatsApp: ' + (await res.text()).slice(0, 200));
      } catch (e) {
        errors.push('WhatsApp: ' + String((e as Error)?.message || e));
      }
    }

    // 4. Email lewat Resend (https://resend.com)
    const resendKey = Deno.env.get('RESEND_API_KEY') ?? '';
    const fromEmail = Deno.env.get('NOTIF_EMAIL_FROM') || 'PORSENI MA 2027 <onboarding@resend.dev>';
    if (resendKey && email) {
      try {
        const res = await fetch('https://api.resend.com/emails', {
          method: 'POST',
          headers: { Authorization: `Bearer ${resendKey}`, 'Content-Type': 'application/json' },
          body: JSON.stringify({
            from: fromEmail,
            to: [email],
            subject: `Status Verifikasi Peserta PORSENI MA 2027: ${status}`,
            text: message.replace(/\*/g, ''),
          }),
        });
        if (res.ok) sent.email = true;
        else errors.push('Email: ' + (await res.text()).slice(0, 200));
      } catch (e) {
        errors.push('Email: ' + String((e as Error)?.message || e));
      }
    }

    const configured = Boolean((sentKey && sentProject) || resendKey);
    const anySent = sent.whatsapp || sent.email;
    const pengiriman = anySent
      ? (sent.whatsapp && sent.email ? 'terkirim' : 'sebagian')
      : (configured ? 'gagal' : 'tertunda');

    // 5. Catat riwayat pengiriman.
    try {
      await admin.from('notifikasi_log').insert({
        peserta_id: peserta.id,
        madrasah_id: peserta.madrasah_id || null,
        status_verifikasi: status,
        no_wa: noWa || null,
        email: email || null,
        pesan: message,
        pengiriman,
        keterangan: errors.join(' | ').slice(0, 500) || null,
      });
    } catch (_logErr) { /* log tidak wajib berhasil */ }

    let note = '';
    if (anySent) note = 'Notifikasi terkirim.';
    else if (!configured) note = 'Layanan WhatsApp/email belum diatur di Edge Function.';
    else if (!noWa && !email) note = 'Kontak WhatsApp dan email madrasah belum diisi.';
    else note = 'Layanan notifikasi menolak permintaan: ' + errors.join('; ');

    return json({ ok: true, sent, configured, message: note, errors });
  } catch (err) {
    return json({ error: String((err as Error)?.message || err) }, 500);
  }
});
