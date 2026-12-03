import { createClient } from 'npm:@supabase/supabase-js@2';
import Stripe from 'npm:stripe@23.2.0';

const supabaseUrl = Deno.env.get('SUPABASE_URL');
const supabaseServiceRoleKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
const stripeSecretKey = Deno.env.get('STRIPE_SECRET_KEY');
const stripeWebhookSecret = Deno.env.get('STRIPE_WEBHOOK_SECRET');

Deno.serve(async (request) => {
  if (request.method !== 'POST') {
    return new Response('Method not allowed', { status: 405 });
  }
  if (
    !supabaseUrl ||
    !supabaseServiceRoleKey ||
    !stripeSecretKey ||
    !stripeWebhookSecret
  ) {
    console.error('Stripe webhook configuration is incomplete.');
    return new Response('Webhook configuration is incomplete.', {
      status: 503,
    });
  }

  const signature = request.headers.get('stripe-signature');
  if (!signature) return new Response('Missing Stripe signature.', { status: 400 });

  const stripe = new Stripe(stripeSecretKey, {
    apiVersion: '2026-11-18.endive',
    httpClient: Stripe.createFetchHttpClient(),
  });

  let event: Stripe.Event;
  try {
    event = await stripe.webhooks.constructEventAsync(
      await request.text(),
      signature,
      stripeWebhookSecret,
      undefined,
      Stripe.createSubtleCryptoProvider(),
    );
  } catch (error) {
    console.error(
      'Stripe webhook signature verification failed.',
      error instanceof Error ? error.message : 'Unknown error',
    );
    return new Response('Invalid Stripe signature.', { status: 400 });
  }

  const handledEvents = new Set([
    'checkout.session.completed',
    'checkout.session.async_payment_succeeded',
    'checkout.session.async_payment_failed',
    'checkout.session.expired',
  ]);
  if (!handledEvents.has(event.type)) return new Response('Ignored.', { status: 200 });

  const session = event.data.object as Stripe.Checkout.Session;
  const contributionId = session.metadata?.contribution_id;
  if (!contributionId) return new Response('Ignored.', { status: 200 });
  if (session.mode !== 'payment') {
    return new Response('Unexpected Checkout mode.', { status: 400 });
  }

  const admin = createClient(supabaseUrl, supabaseServiceRoleKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: contribution, error: lookupError } = await admin
    .from('edition_contributions')
    .select(
      'id, edition_id, expense_id, user_id, amount_cents, status, checkout_session_id',
    )
    .eq('id', contributionId)
    .maybeSingle();
  if (lookupError) {
    console.error('Could not load the festival contribution for a webhook.');
    return new Response('Could not load contribution.', { status: 500 });
  }
  if (!contribution) return new Response('Contribution not found.', { status: 200 });
  if (
    contribution.checkout_session_id !== session.id ||
    contribution.edition_id !== session.metadata?.edition_id ||
    contribution.expense_id !== session.metadata?.expense_id ||
    contribution.user_id !== session.metadata?.user_id ||
    Number(contribution.amount_cents) !== session.amount_total ||
    session.currency !== 'eur'
  ) {
    console.error('Stripe Checkout session did not match its contribution record.');
    return new Response('Checkout session does not match contribution.', {
      status: 400,
    });
  }
  let nextStatus: 'paid' | 'failed' | 'expired' | null = null;
  if (
    event.type === 'checkout.session.completed' ||
    event.type === 'checkout.session.async_payment_succeeded'
  ) {
    if (session.payment_status === 'paid') nextStatus = 'paid';
  } else if (event.type === 'checkout.session.async_payment_failed') {
    nextStatus = 'failed';
  } else if (event.type === 'checkout.session.expired') {
    nextStatus = 'expired';
  }
  if (!nextStatus) return new Response('Payment is not final.', { status: 200 });
  const canReconcileExpiredPaid =
    contribution.status === 'expired' && nextStatus === 'paid';
  if (contribution.status !== 'pending' && !canReconcileExpiredPaid) {
    return new Response('Already processed.', { status: 200 });
  }

  const paymentIntentId =
    typeof session.payment_intent === 'string'
      ? session.payment_intent
      : session.payment_intent?.id ?? null;
  const { data: updatedContribution, error: updateError } = await admin
    .from('edition_contributions')
    .update({
      status: nextStatus,
      payment_intent_id: paymentIntentId,
      paid_at: nextStatus === 'paid' ? new Date().toISOString() : null,
    })
    .eq('id', contribution.id)
    .eq('status', contribution.status)
    .select('id');
  if (updateError) {
    console.error('Could not update contribution from Stripe webhook.');
    return new Response('Could not update contribution.', { status: 500 });
  }
  if (!updatedContribution || updatedContribution.length !== 1) {
    console.error('Stripe webhook update affected an unexpected number of rows.', {
      contribution_id: contribution.id,
      contribution_status: contribution.status,
      contribution_checkout_session_id: contribution.checkout_session_id,
      session_id: session.id,
      session_amount_total: session.amount_total,
      session_currency: session.currency,
      session_payment_status: session.payment_status,
      next_status: nextStatus,
      updated_row_count: updatedContribution?.length ?? 0,
    });
    return new Response('Could not update contribution.', { status: 500 });
  }

  return new Response('Processed.', { status: 200 });
});
