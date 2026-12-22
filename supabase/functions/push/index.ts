// Sends push notifications through Firebase Cloud Messaging (HTTP v1).
// Called only by other server functions, with the shared secret PUSH_SECRET.
//
// Secrets: SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY (provided by Supabase),
// PUSH_SECRET (any long random text), and FIREBASE_SERVICE_ACCOUNT (the JSON of
// the Firebase service account, as one line).
import { SignJWT, importPKCS8 } from 'npm:jose@5';
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

const env = (name: string) => (Deno.env.get(name) ?? '').trim();

type ServiceAccount = { client_email: string; private_key: string; project_id: string };

async function googleAccessToken(sa: ServiceAccount): Promise<string> {
  const key = await importPKCS8(sa.private_key, 'RS256');
  const now = Math.floor(Date.now() / 1000);
  const assertion = await new SignJWT({
    scope: 'https://www.googleapis.com/auth/firebase.messaging',
  })
    .setProtectedHeader({ alg: 'RS256' })
    .setIssuer(sa.client_email)
    .setAudience('https://oauth2.googleapis.com/token')
    .setIssuedAt(now)
    .setExpirationTime(now + 3600)
    .sign(key);
  const res = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'content-type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion,
    }),
  });
  const json = await res.json();
  if (!res.ok) throw new Error('google token: ' + JSON.stringify(json));
  return json.access_token as string;
}

Deno.serve(async (req) => {
  if (req.method !== 'POST') return new Response('method not allowed', { status: 405 });
  const secret = env('PUSH_SECRET');
  if (!secret || req.headers.get('x-push-secret') !== secret) {
    return new Response('forbidden', { status: 403 });
  }
  try {
    const body = await req.json();
    const ids: string[] = Array.isArray(body.user_ids) ? body.user_ids : [];
    const title = String(body.title ?? '');
    const text = String(body.body ?? '');
    // Optional extra data for the app (all values must be strings for FCM).
    const data: Record<string, string> = {};
    if (body.data && typeof body.data === 'object') {
      for (const [k, v] of Object.entries(body.data)) data[k] = String(v);
    }
    // {name} in the title or text becomes the student's first name.
    const personal = title.includes('{name}') || text.includes('{name}');
    if (ids.length === 0 || !title) {
      return Response.json({ sent: 0, failed: 0 });
    }

    const supabase = createClient(env('SUPABASE_URL'), env('SUPABASE_SERVICE_ROLE_KEY'));
    const { data: rows, error } = await supabase
      .from('users')
      .select('push_token, name')
      .in('id', ids)
      .neq('push_token', '');
    if (error) throw error;
    // One message per device, with that student's first name.
    const byToken = new Map<string, string>();
    for (const r of rows ?? []) {
      const t = String(r.push_token ?? '');
      if (t && !byToken.has(t)) {
        byToken.set(t, String(r.name ?? '').trim().split(/\s+/)[0] ?? '');
      }
    }
    const tokens = [...byToken.keys()];
    if (tokens.length === 0) return Response.json({ sent: 0, failed: 0 });
    const tagOf = (a: string, b: string) => {
      let h = 0;
      for (const c of a + '|' + b) h = (h * 31 + c.charCodeAt(0)) | 0;
      return 'eps' + (h >>> 0).toString(36);
    };
    const fill = (v: string, name: string) =>
      personal ? v.replaceAll('{name}', name || 'بطل').replace(/\s+([،,!؟?])/g, '$1') : v;

    const sa: ServiceAccount = JSON.parse(env('FIREBASE_SERVICE_ACCOUNT'));
    const access = await googleAccessToken(sa);
    const url = `https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`;

    let sent = 0;
    let failed = 0;
    let firstError = '';
    const sendOne = async (token: string) => {
      const name = byToken.get(token) ?? '';
      const res = await fetch(url, {
        method: 'POST',
        headers: {
          authorization: `Bearer ${access}`,
          'content-type': 'application/json',
        },
        body: JSON.stringify({
          message: {
            token,
            notification: { title: fill(title, name), body: fill(text, name) },
            ...(Object.keys(data).length ? { data } : {}),
            // The app's high-importance channel, so the message drops down
            // at the top of the screen (heads-up) with sound. The tag keeps
            // one copy if the same message arrives twice.
            android: {
              priority: 'high',
              notification: {
                channel_id: 'epsilon_notifications',
                notification_priority: 'PRIORITY_HIGH',
                default_sound: true,
                tag: data.tag || tagOf(title, text),
              },
            },
            apns: {
              headers: { 'apns-priority': '10' },
              payload: { aps: { sound: 'default' } },
            },
          },
        }),
      });
      if (res.ok) sent++;
      else {
        failed++;
        if (!firstError) firstError = `${res.status} ${(await res.text()).slice(0, 300)}`;
      }
    };
    // 25 at a time: fast enough to finish well within the caller's wait.
    for (let i = 0; i < tokens.length; i += 25) {
      await Promise.all(tokens.slice(i, i + 25).map(sendOne));
    }
    return Response.json({ sent, failed, project: sa.project_id, ...(firstError ? { error: firstError } : {}) });
  } catch (e) {
    return new Response(`push failed: ${e}`, { status: 500 });
  }
});
