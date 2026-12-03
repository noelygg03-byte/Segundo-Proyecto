import { createClient } from 'npm:@supabase/supabase-js@2';
import Stripe from 'npm:stripe@23.2.0';

type ContributionReservation = {
  id: string;
  amount_cents: number;
  status: string;
  checkout_session_id: string | null;
  checkout_url: string | null;
  expires_at: string;
};

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers':
    'authorization, apikey, x-client-info, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};

function respond(status: number, body: Record<string, unknown>) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, 'Content-Type': 'application/json' },
  });
}

function isReservation(value: unknown): value is ContributionReservation {
  if (typeof value !== 'object' || value === null) return false;
  const row = value as Record<string, unknown>;
  return (
    typeof row.id === 'string' &&
    typeof row.amount_cents === 'number' &&
    typeof row.status === 'string' &&
    typeof row.expires_at === 'string' &&
    (row.checkout_session_id === null ||
      typeof row.checkout_session_id === 'string') &&
    (row.checkout_url === null || typeof row.checkout_url === 'string')
  );
}

function identifierSuffix(contributionId: string): string {
  return contributionId
    .replaceAll('-', '')
    .slice(0, 8)
    .split('')
    .map((character) =>
      String.fromCharCode(97 + (Number.parseInt(character, 16) % 26))
    )
    .join('');
}

Deno.serve(async (request) => {
  if (request.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }
  if (request.method !== 'POST') {
    return respond(405, { error: 'Método no permitido.' });
  }

  const supabaseUrl = Deno.env.get('SUPABASE_URL');
  const supabaseAnonKey = Deno.env.get('SUPABASE_ANON_KEY');
  const supabaseServiceRoleKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  const stripeSecretKey = Deno.env.get('STRIPE_SECRET_KEY');
  const successUrl = Deno.env.get('STRIPE_SUCCESS_URL');
  const cancelUrl = Deno.env.get('STRIPE_CANCEL_URL');
  if (
    !supabaseUrl ||
    !supabaseAnonKey ||
    !supabaseServiceRoleKey ||
    !stripeSecretKey ||
    !successUrl ||
    !cancelUrl ||
    !successUrl.includes('{CHECKOUT_SESSION_ID}')
  ) {
    console.error('Stripe checkout configuration is incomplete.');
    return respond(503, { error: 'El servicio de pago no está configurado.' });
  }

  const authorization = request.headers.get('Authorization');
  const token = authorization?.match(/^Bearer\s+(.+)$/i)?.[1];
  if (!token) return respond(401, { error: 'Se requiere iniciar sesión.' });

  let editionId: string;
  let expenseId: string;
  try {
    const body: unknown = await request.json();
    if (
      typeof body !== 'object' ||
      body === null ||
      typeof (body as Record<string, unknown>).edition_id !== 'string' ||
      typeof (body as Record<string, unknown>).expense_id !== 'string'
    ) {
      return respond(400, { error: 'La edición indicada no es válida.' });
    }
    editionId = (body as Record<string, string>).edition_id;
    expenseId = (body as Record<string, string>).expense_id;
    if (
      !/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(
        editionId,
      )
      || !/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(
        expenseId,
      )
    ) {
      return respond(400, { error: 'La edición indicada no es válida.' });
    }
  } catch {
    return respond(400, { error: 'La solicitud no es válida.' });
  }

  const authClient = createClient(supabaseUrl, supabaseAnonKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const {
    data: { user },
    error: authError,
  } = await authClient.auth.getUser(token);
  if (authError || !user) {
    return respond(401, { error: 'La sesión no es válida.' });
  }

  const admin = createClient(supabaseUrl, supabaseServiceRoleKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const stripe = new Stripe(stripeSecretKey, {
    apiVersion: '2026-11-18.endive',
    httpClient: Stripe.createFetchHttpClient(),
  });

  const { data: existingContributions, error: existingContributionError } =
    await admin
      .from('edition_contributions')
      .select(
        'id, edition_id, expense_id, user_id, amount_cents, status, checkout_session_id, checkout_url, expires_at',
      )
      .eq('edition_id', editionId)
      .eq('expense_id', expenseId)
      .eq('user_id', user.id)
      .in('status', ['pending', 'expired'])
      .order('created_at', { ascending: false });
  if (existingContributionError) {
    console.error('Could not load an existing festival contribution.');
    return respond(500, { error: 'No se pudo comprobar la aportaciÃ³n existente.' });
  }

  const candidateContributions = existingContributions ?? [];

  for (const existingContribution of candidateContributions) {
    if (!existingContribution.checkout_session_id) continue;
    try {
      const existingSession = await stripe.checkout.sessions.retrieve(
        existingContribution.checkout_session_id,
      );
      const metadataMatches =
        existingSession.metadata?.contribution_id === existingContribution.id &&
        existingSession.metadata?.edition_id === editionId &&
        existingSession.metadata?.expense_id === expenseId &&
        existingSession.metadata?.user_id === user.id;
      const sessionMatchesContribution =
        metadataMatches &&
        existingSession.mode === 'payment' &&
        existingSession.currency === 'eur' &&
        existingSession.amount_total === Number(existingContribution.amount_cents);

      if (
        sessionMatchesContribution &&
        existingSession.status === 'complete' &&
        existingSession.payment_status === 'paid'
      ) {
        const paymentIntentId =
          typeof existingSession.payment_intent === 'string'
            ? existingSession.payment_intent
            : existingSession.payment_intent?.id ?? null;
        const { data: reconciled, error: reconcileError } = await admin
          .from('edition_contributions')
          .update({
            status: 'paid',
            payment_intent_id: paymentIntentId,
            paid_at: new Date().toISOString(),
          })
          .eq('id', existingContribution.id)
          .in('status', ['pending', 'expired'])
          .select('id');
        if (reconcileError || !reconciled || reconciled.length !== 1) {
          console.error('Could not reconcile a paid festival contribution.', {
            contribution_id: existingContribution.id,
            contribution_status: existingContribution.status,
            checkout_session_id: existingContribution.checkout_session_id,
            session_id: existingSession.id,
            session_amount_total: existingSession.amount_total,
            session_currency: existingSession.currency,
            session_payment_status: existingSession.payment_status,
          });
          return respond(500, { error: 'No se pudo reconciliar la aportaciÃ³n.' });
        }
        return respond(200, {
          url: existingSession.url ?? existingContribution.checkout_url,
          contribution_id: existingContribution.id,
          already_paid: true,
        });
      }
    } catch (error) {
      console.error('Could not retrieve the existing Checkout Session.', {
        contribution_id: existingContribution.id,
        checkout_session_id: existingContribution.checkout_session_id,
        error: error instanceof Error ? error.message : 'Unknown error',
      });
    }
  }

  for (const existingContribution of candidateContributions) {
    if (
      existingContribution.status !== 'pending' ||
      !existingContribution.checkout_session_id ||
      new Date(existingContribution.expires_at).getTime() <= Date.now()
    ) {
      continue;
    }
    try {
      const existingSession = await stripe.checkout.sessions.retrieve(
        existingContribution.checkout_session_id,
      );
      const sessionMatchesContribution =
        existingSession.metadata?.contribution_id === existingContribution.id &&
        existingSession.metadata?.edition_id === editionId &&
        existingSession.metadata?.expense_id === expenseId &&
        existingSession.metadata?.user_id === user.id &&
        existingSession.mode === 'payment' &&
        existingSession.currency === 'eur' &&
        existingSession.amount_total === Number(existingContribution.amount_cents);
      if (
        sessionMatchesContribution &&
        existingSession.status === 'open' &&
        existingSession.url
      ) {
        return respond(200, {
          url: existingSession.url,
          contribution_id: existingContribution.id,
        });
      }
    } catch (error) {
      console.error('Could not retrieve the existing Checkout Session.', {
        contribution_id: existingContribution.id,
        checkout_session_id: existingContribution.checkout_session_id,
        error: error instanceof Error ? error.message : 'Unknown error',
      });
    }
  }

  const { data: reservationData, error: reservationError } = await admin.rpc(
    'begin_edition_contribution',
    {
      p_edition_id: editionId,
      p_expense_id: expenseId,
      p_user_id: user.id,
    },
  );
  if (reservationError) {
    if (reservationError.code === 'P0001') {
      return respond(409, {
        error: 'No hay una aportación pendiente o la edición no está disponible.',
      });
    }
    console.error('Could not reserve a festival contribution.');
    return respond(500, { error: 'No se pudo iniciar el pago.' });
  }
  if (!isReservation(reservationData)) {
    console.error('The contribution reservation response was invalid.');
    return respond(500, { error: 'No se pudo iniciar el pago.' });
  }
  const reservation = reservationData;
  if (
    !Number.isSafeInteger(reservation.amount_cents) ||
    reservation.amount_cents <= 0 ||
    reservation.amount_cents > 99999999
  ) {
    console.error('The contribution amount is outside supported limits.');
    return respond(409, { error: 'El importe no se puede cobrar con Stripe.' });
  }

  try {
    if (reservation.checkout_session_id) {
      const existing = await stripe.checkout.sessions.retrieve(
        reservation.checkout_session_id,
      );
      if (existing.status === 'open' && existing.url) {
        return respond(200, {
          url: existing.url,
          contribution_id: reservation.id,
        });
      }
      if (existing.status === 'complete') {
        return respond(409, {
          error: 'El pago está pendiente de confirmación. Actualiza el balance.',
        });
      }
      const { error: expireError } = await admin
        .from('edition_contributions')
        .update({ status: 'expired' })
        .eq('id', reservation.id)
        .eq('status', 'pending');
      if (expireError) throw new Error('Could not expire checkout session.');
      return respond(409, {
        error: 'El enlace de pago ha caducado. Actualiza el balance e inténtalo de nuevo.',
      });
    }

    const session = await stripe.checkout.sessions.create(
      {
        mode: 'payment',
        line_items: [
          {
            price_data: {
              currency: 'eur',
              product_data: { name: 'Aportación al fondo del festival' },
              unit_amount: reservation.amount_cents,
            },
            quantity: 1,
          },
        ],
        client_reference_id: reservation.id,
        metadata: {
          contribution_id: reservation.id,
          edition_id: editionId,
          expense_id: expenseId,
          user_id: user.id,
        },
        payment_intent_data: {
          metadata: {
            contribution_id: reservation.id,
            edition_id: editionId,
            expense_id: expenseId,
            user_id: user.id,
          },
        },
        success_url: successUrl,
        cancel_url: cancelUrl,
        expires_at: Math.floor(new Date(reservation.expires_at).getTime() / 1000),
        integration_identifier: `festival_fund_${identifierSuffix(reservation.id)}`,
      },
      { idempotencyKey: `festival-contribution-${reservation.id}` },
    );

    if (!session.url) {
      throw new Error('Stripe did not return a Checkout URL.');
    }
    const { error: updateError } = await admin
      .from('edition_contributions')
      .update({
        checkout_session_id: session.id,
        checkout_url: session.url,
      })
      .eq('id', reservation.id)
      .eq('status', 'pending');
    if (updateError) throw new Error('Could not save Checkout session.');

    return respond(200, { url: session.url, contribution_id: reservation.id });
  } catch (error) {
    console.error(
      'Could not create or retrieve a Stripe Checkout Session.',
      error instanceof Error ? error.message : 'Unknown error',
    );
    return respond(502, { error: 'No se pudo iniciar el pago.' });
  }
});
