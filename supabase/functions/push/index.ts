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
    // A topic (e.g. "all") reaches every installed app, signed in or not.
    const topic = typeof body.topic === 'string' ? body.topic.trim() : '';
    const title = String(body.title ?? '');
    const text = String(body.body ?? '');
    // Optional extra data for the app (all values must be strings for FCM).
    const data: Record<string, string> = {};
    if (body.data && typeof body.data === 'object') {
      for (const [k, v] of Object.entries(body.data)) data[k] = String(v);
    }
    // {name} in the title or text becomes the student's first name.
    const personal = title.includes('{name}') || text.includes('{name}');
    if ((ids.length === 0 && !topic) || !title) {
      return Response.json({ sent: 0, failed: 0 });
    }
    const tagOf = (a: string, b: string) => {
      let h = 0;
      for (const c of a + '|' + b) h = (h * 31 + c.charCodeAt(0)) | 0;
      return 'eps' + (h >>> 0).toString(36);
    };
    const sa: ServiceAccount = JSON.parse(env('FIREBASE_SERVICE_ACCOUNT'));
    const iosConfig = env('FIREBASE_IOS_SERVICE_ACCOUNT');
    const ios: ServiceAccount | null = iosConfig ? JSON.parse(iosConfig) : null;
    const accounts = new Map<string, ServiceAccount>([[sa.project_id, sa]]);
    if (ios) accounts.set(ios.project_id, ios);
    const accesses = new Map<string, Promise<string>>();
    const accessFor = (account: ServiceAccount) => {
      let access = accesses.get(account.project_id);
      if (!access) {
        access = googleAccessToken(account);
        accesses.set(account.project_id, access);
      }
      return access;
    };
    const urlFor = (account: ServiceAccount) =>
      `https://fcm.googleapis.com/v1/projects/${account.project_id}/messages:send`;
    // One message for a device, a topic, or both; the same tag on Android
    // shows a message once even if a phone gets it both ways.
    const message = (target: Record<string, string>, t: string, b: string) => ({
      message: {
        ...target,
        notification: { title: t, body: b },
        ...(Object.keys(data).length ? { data } : {}),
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
          headers: { 'apns-priority': '10', 'apns-push-type': 'alert' },
          payload: { aps: { sound: 'default' } },
        },
      },
    });

    if (topic) {
      const plain = (v: string) => v.replaceAll('{name}', 'بطل').replace(/\s+([،,!؟?])/g, '$1');
      const results = await Promise.all([...accounts.values()].map(async (account) => {
        try {
          const access = await accessFor(account);
          const res = await fetch(urlFor(account), {
            method: 'POST',
            headers: { authorization: `Bearer ${access}`, 'content-type': 'application/json' },
            body: JSON.stringify(message({ topic }, plain(title), plain(text))),
          });
          return { project: account.project_id, sent: res.ok ? 1 : 0,
            error: res.ok ? '' : `${res.status} ${(await res.text()).slice(0, 300)}` };
        } catch {
          return { project: account.project_id, sent: 0, error: 'Firebase send failed' };
        }
      }));
      return Response.json({ topic, sent: results.reduce((n, r) => n + r.sent, 0),
        failed: results.filter(r => !r.sent).length, results });
    }

    const supabase = createClient(env('SUPABASE_URL'), env('SUPABASE_SERVICE_ROLE_KEY'));
    const { data: rows, error } = await supabase
      .from('users')
      .select('push_token, name, push_project_id')
      .in('id', ids)
      .neq('push_token', '');
    if (error) throw error;
    // One message per device, with that student's first name.
    const byToken = new Map<string, string>();
    const projectByToken = new Map<string, string>();
    for (const r of rows ?? []) {
      const t = String(r.push_token ?? '');
      if (t && !byToken.has(t)) {
        projectByToken.set(t, String(r.push_project_id || sa.project_id));
        byToken.set(t, String(r.name ?? '').trim().split(/\s+/)[0] ?? '');
      }
    }
    const tokens = [...byToken.keys()];
    if (tokens.length === 0) return Response.json({ sent: 0, failed: 0 });
    const fill = (v: string, name: string) =>
      personal ? v.replaceAll('{name}', name || 'بطل').replace(/\s+([،,!؟?])/g, '$1') : v;

    let sent = 0;
    let failed = 0;
    let firstError = '';
    const sendOne = async (token: string) => {
      const name = byToken.get(token) ?? '';
      const account = accounts.get(projectByToken.get(token) ?? sa.project_id);
      if (!account) {
        failed++;
        if (!firstError) firstError = 'Firebase project is not configured';
        return;
      }
      try {
        const access = await accessFor(account);
        const res = await fetch(urlFor(account), {
          method: 'POST',
          headers: {
            authorization: `Bearer ${access}`,
            'content-type': 'application/json',
          },
          body: JSON.stringify(message({ token }, fill(title, name), fill(text, name))),
        });
        if (res.ok) sent++;
        else {
          failed++;
          const detail = await res.text();
          if (!firstError) firstError = `${res.status} ${detail.slice(0, 300)}`;
          // The app was removed or reinstalled: forget this dead token.
          if (detail.includes('UNREGISTERED')) {
            await supabase.from('users').update({ push_token: '' }).eq('push_token', token);
          }
        }
      } catch {
        failed++;
        if (!firstError) firstError = 'Firebase send failed';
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
