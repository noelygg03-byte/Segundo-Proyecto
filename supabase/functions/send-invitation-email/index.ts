const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers':
    'authorization, apikey, x-client-info, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};

type InvitationPayload = {
  email: string;
  festivalTitle: string;
  role: 'editor' | 'reader';
  invitationCode: string;
  invitationUrl?: string;
};

function jsonResponse(
  status: number,
  body: Record<string, unknown>,
): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, 'Content-Type': 'application/json' },
  });
}

function escapeHtml(value: string): string {
  return value
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&#039;');
}

function isValidEmail(email: string): boolean {
  return /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email);
}

function isValidHttpUrl(value: string): boolean {
  try {
    const url = new URL(value);
    return url.protocol === 'http:' || url.protocol === 'https:';
  } catch {
    return false;
  }
}

Deno.serve(async (request) => {
  if (request.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }
  if (request.method !== 'POST') {
    return jsonResponse(405, { success: false, error: 'Método no permitido.' });
  }

  const apiKey = Deno.env.get('RESEND_API_KEY');
  const from = Deno.env.get('RESEND_FROM');
  if (!apiKey || !from) {
    console.error('Resend configuration is incomplete.');
    return jsonResponse(503, {
      success: false,
      error: 'El servicio de correo no está configurado.',
    });
  }

  let payload: Partial<InvitationPayload>;
  try {
    const body: unknown = await request.json();
    if (typeof body !== 'object' || body === null || Array.isArray(body)) {
      return jsonResponse(400, {
        success: false,
        error: 'El cuerpo de la petición no es válido.',
      });
    }
    payload = body as Partial<InvitationPayload>;
  } catch {
    return jsonResponse(400, {
      success: false,
      error: 'El cuerpo de la petición no es un JSON válido.',
    });
  }

  const { email, festivalTitle, role, invitationCode, invitationUrl } = payload;
  if (!email || !festivalTitle || !role || !invitationCode) {
    return jsonResponse(400, {
      success: false,
      error: 'Faltan campos obligatorios.',
    });
  }
  if (!isValidEmail(email)) {
    return jsonResponse(400, {
      success: false,
      error: 'El correo electrónico no es válido.',
    });
  }
  if (role !== 'editor' && role !== 'reader') {
    return jsonResponse(400, {
      success: false,
      error: 'El rol debe ser editor o reader.',
    });
  }
  if (invitationUrl && !isValidHttpUrl(invitationUrl)) {
    return jsonResponse(400, {
      success: false,
      error: 'La URL de invitación no es válida.',
    });
  }

  const safeFestivalTitle = escapeHtml(festivalTitle);
  const safeRole = role === 'editor' ? 'Editora o editor' : 'Lectora o lector';
  const safeCode = escapeHtml(invitationCode);
  const safeInvitationUrl = invitationUrl ? escapeHtml(invitationUrl) : null;
  const action = safeInvitationUrl
    ? `
      <p style="margin: 28px 0;">
        <a href="${safeInvitationUrl}" style="background:#176b5b;color:#ffffff;padding:12px 20px;border-radius:8px;text-decoration:none;display:inline-block;font-weight:700;">
          Aceptar invitación
        </a>
      </p>`
    : '';

  const html = `
    <div style="font-family:Arial,sans-serif;line-height:1.6;color:#202520;max-width:600px;margin:0 auto;padding:24px;">
      <h1 style="color:#176b5b;">Invitación a Festival de Barrio</h1>
      <p>Has recibido una invitación para participar en el festival:</p>
      <p style="font-size:20px;font-weight:700;">${safeFestivalTitle}</p>
      <p><strong>Rol:</strong> ${safeRole}</p>
      <p><strong>Código de invitación:</strong></p>
      <p style="font-size:24px;letter-spacing:2px;font-weight:700;background:#f2f5f1;padding:12px 16px;border-radius:8px;display:inline-block;">${safeCode}</p>
      ${action}
      <p>Si no esperabas esta invitación, puedes ignorar este correo.</p>
    </div>`;

  try {
    const response = await fetch('https://api.resend.com/emails', {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${apiKey}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        from,
        to: [email],
        subject: `Invitación a ${festivalTitle}`,
        html,
      }),
    });

    const result: unknown = await response.json();
    if (!response.ok) {
      console.error('Resend rejected the email request.', {
        status: response.status,
        result,
      });
      return jsonResponse(502, {
        success: false,
        error: 'No se pudo enviar el correo de invitación.',
      });
    }

    const resendId =
      typeof result === 'object' && result !== null && 'id' in result
        ? (result as { id?: unknown }).id
        : undefined;
    return jsonResponse(200, {
      success: true,
      id: typeof resendId === 'string' ? resendId : null,
    });
  } catch (error) {
    console.error(
      'Could not reach Resend.',
      error instanceof Error ? error.message : 'Unknown error',
    );
    return jsonResponse(502, {
      success: false,
      error: 'No se pudo conectar con el servicio de correo.',
    });
  }
});
