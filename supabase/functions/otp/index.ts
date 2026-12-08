import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
};

// Only the password-reset code is sent by SMS. New accounts are approved by
// the administration, so no signup code is sent.
const SMS_PURPOSE = 'password_reset';

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }

  try {
    const body = await req.json();
    const action = String(body.action ?? '');
    const phone = String(body.phone ?? '').trim();
    const purpose = String(body.purpose ?? SMS_PURPOSE);
    if (!phone) return json({ message: 'رقم الهاتف مطلوب' }, 422);

    const supabase = createClient(
      Deno.env.get('SUPABASE_URL')!,
      Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,
    );

    if (action === 'request') {
      // A new free account waits for the administration: no code is sent.
      if (purpose === 'signup') {
        return json({ message: 'تم استلام طلب التسجيل، ستراجعه الإدارة قريباً.' });
      }
      if (purpose !== SMS_PURPOSE) {
        return json({ message: 'نوع الرمز غير مدعوم.' }, 400);
      }

      const { data: user } = await supabase
        .from('users')
        .select('id, status')
        .eq('phone', phone)
        .maybeSingle();

      if (!user) return json({ message: 'رقم الهاتف غير مسجل.' }, 404);
      if (user.status !== 'active') {
        return json(
          { message: 'لا يمكن إرسال الرمز إلا للحسابات المقبولة من الإدارة.' },
          403,
        );
      }

      const code = `${Math.floor(100000 + Math.random() * 900000)}`;
      const expiresAt = new Date(Date.now() + 10 * 60 * 1000).toISOString();
      await supabase.from('otp_codes').upsert({
        phone,
        code,
        purpose: SMS_PURPOSE,
        requested_at: new Date().toISOString(),
        expires_at: expiresAt,
      });

      const validationKey = Deno.env.get('CHINGUISOFT_VALIDATION_KEY');
      const validationToken = Deno.env.get('CHINGUISOFT_VALIDATION_TOKEN');
      if (validationKey && validationToken) {
        const response = await fetch(
          `https://chinguisoft.com/api/sms/validation/${validationKey}`,
          {
            method: 'POST',
            headers: {
              'Validation-token': validationToken,
              'Content-Type': 'application/json',
            },
            body: JSON.stringify({
              phone,
              lang: body.lang ?? 'ar',
              code,
            }),
          },
        );

        if (!response.ok) {
          await supabase
            .from('otp_codes')
            .delete()
            .eq('phone', phone)
            .eq('purpose', SMS_PURPOSE);
          return json(
            { message: 'تعذر إرسال رمز التحقق. يرجى المحاولة لاحقًا.' },
            502,
          );
        }
      }

      return json({ message: 'تم إرسال رمز التحقق' });
    }

    if (action === 'verify') {
      if (purpose === 'signup') {
        // Nothing to verify: the administration approves the account.
        return json({ message: 'تم استلام طلب التسجيل' });
      }
      if (purpose !== SMS_PURPOSE) {
        return json({ message: 'نوع الرمز غير مدعوم.' }, 400);
      }

      const code = String(body.code ?? '').trim();
      const { data } = await supabase
        .from('otp_codes')
        .select()
        .eq('phone', phone)
        .eq('purpose', SMS_PURPOSE)
        .single();
      if (!data || data.code !== code || new Date(data.expires_at).getTime() < Date.now()) {
        return json({ message: 'رمز التحقق غير صالح' }, 422);
      }
      return json({ message: 'تم التحقق من الرمز' });
    }

    return json({ message: 'Action invalide' }, 400);
  } catch (error) {
    return json({ message: error instanceof Error ? error.message : 'Erreur' }, 500);
  }
});

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, 'Content-Type': 'application/json' },
  });
}
