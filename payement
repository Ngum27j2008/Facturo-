
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS"
};

const prices: Record<string, number> = {
  starter: 2500,
  business: 7500,
  pro: 15000
};

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });

  try {
    const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
    const ANON_KEY = Deno.env.get("SUPABASE_ANON_KEY")!;
    const SERVICE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

    const authHeader = req.headers.get("Authorization");
    if (!authHeader) throw new Error("Connexion requise.");

    const userClient = createClient(SUPABASE_URL, ANON_KEY, {
      global: { headers: { Authorization: authHeader } }
    });
    const { data: { user }, error: userError } = await userClient.auth.getUser();
    if (userError || !user) throw new Error("Utilisateur non authentifié.");

    const admin = createClient(SUPABASE_URL, SERVICE_KEY);
    const { provider, phone, plan } = await req.json();

    if (!["mtn", "orange"].includes(provider)) throw new Error("Moyen de paiement invalide.");
    if (!prices[plan]) throw new Error("Abonnement invalide.");
    if (typeof phone !== "string" || !/^\+?[0-9]{9,15}$/.test(phone.replace(/\s/g, ""))) {
      throw new Error("Numéro de téléphone invalide.");
    }

    if (provider === "orange") {
      return new Response(JSON.stringify({
        error: "Orange Money n'est pas encore connecté à une API marchande. Aucun paiement n'a été demandé."
      }), { status: 503, headers: { ...cors, "Content-Type": "application/json" } });
    }

    const baseUrl = Deno.env.get("MTN_BASE_URL");
    const subscriptionKey = Deno.env.get("MTN_COLLECTION_SUBSCRIPTION_KEY");
    const targetEnvironment = Deno.env.get("MTN_TARGET_ENVIRONMENT");
    const userId = Deno.env.get("MTN_API_USER");
    const apiKey = Deno.env.get("MTN_API_KEY");

    if (!baseUrl || !subscriptionKey || !targetEnvironment || !userId || !apiKey) {
      throw new Error("Configuration MTN incomplète dans les secrets Supabase.");
    }

    const normalizedPhone = phone.replace(/\s/g, "").replace(/^\+/, "");
    const payerNumber = normalizedPhone.startsWith("237")
      ? normalizedPhone.slice(3)
      : normalizedPhone;

    const { data: payment, error: insertError } = await admin
      .from("payments")
      .insert({
        user_id: user.id,
        provider,
        phone: normalizedPhone,
        plan,
        amount: prices[plan],
        status: "pending"
      })
      .select()
      .single();

    if (insertError) throw insertError;

    const tokenResponse = await fetch(`${baseUrl}/collection/token/`, {
      method: "POST",
      headers: {
        "Ocp-Apim-Subscription-Key": subscriptionKey,
        "X-Target-Environment": targetEnvironment,
        "Authorization": "Basic " + btoa(`${userId}:${apiKey}`)
      }
    });

    if (!tokenResponse.ok) {
      await admin.from("payments").update({ status: "failed" }).eq("id", payment.id);
      throw new Error("Impossible d'obtenir le jeton MTN. Vérifie tes accès marchands.");
    }

    const tokenData = await tokenResponse.json();

    const requestResponse = await fetch(`${baseUrl}/collection/v1_0/requesttopay`, {
      method: "POST",
      headers: {
        "Authorization": `Bearer ${tokenData.access_token}`,
        "X-Reference-Id": payment.id,
        "X-Target-Environment": targetEnvironment,
        "Ocp-Apim-Subscription-Key": subscriptionKey,
        "Content-Type": "application/json",
        "X-Callback-Url": Deno.env.get("MTN_CALLBACK_URL") || ""
      },
      body: JSON.stringify({
        amount: String(prices[plan]),
        currency: "XAF",
        externalId: payment.id,
        payer: {
          partyIdType: "MSISDN",
          partyId: payerNumber
        },
        payerMessage: `Abonnement Facturo ${plan}`,
        payeeNote: "Paiement abonnement Facturo"
      })
    });

    if (requestResponse.status !== 202) {
      await admin.from("payments").update({ status: "failed" }).eq("id", payment.id);
      throw new Error("MTN a refusé la demande de paiement. Vérifie les paramètres du compte marchand.");
    }

    return new Response(JSON.stringify({
      payment_id: payment.id,
      status: "pending",
      message: "Demande MTN envoyée. Confirme le paiement sur ton téléphone."
    }), { headers: { ...cors, "Content-Type": "application/json" } });

  } catch (error) {
    return new Response(JSON.stringify({ error: error.message || "Erreur serveur." }), {
      status: 400,
      headers: { ...cors, "Content-Type": "application/json" }
    });
  }
});
