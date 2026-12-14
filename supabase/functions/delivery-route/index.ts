import { createClient } from "npm:@supabase/supabase-js@2.89.0";

Deno.serve(async (request) => {
  if (request.method !== "POST") return new Response("Method not allowed", { status: 405 });
  const authorization = request.headers.get("authorization");
  if (!authorization?.match(/^Bearer [^ ]+$/i)) return new Response("Unauthorized", { status: 401 });

  try {
    const { id } = await request.json();
    if (typeof id !== "string" || !/^[\da-f-]{36}$/i.test(id)) {
      return new Response("Invalid donation", { status: 400 });
    }
    const client = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_ANON_KEY")!, {
      global: { headers: { authorization } },
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data, error } = await client.rpc("fb_read", { p_action: "detail", p_args: { id } });
    if (error || !(data?.is_donor || data?.is_receiver || data?.is_volunteer) ||
        !["accepted", "assigned", "pickup", "picked", "transit", "delivered"].includes(data.stage)) {
      return new Response("Unavailable", { status: 403 });
    }
    const pickup = data;
    const dropoff = data.dropoff;
    const key = Deno.env.get("GOOGLE_ROUTES_SERVER_KEY");
    if (!key || ![pickup.lat, pickup.lng, dropoff?.lat, dropoff?.lng].every(Number.isFinite)) {
      return Response.json({ route: null });
    }
    const response = await fetch("https://routes.googleapis.com/directions/v2:computeRoutes", {
      method: "POST",
      headers: {
        "content-type": "application/json",
        "x-goog-api-key": key,
        "x-goog-fieldmask": "routes.distanceMeters,routes.duration,routes.polyline.encodedPolyline",
      },
      signal: AbortSignal.timeout(8000),
      body: JSON.stringify({
        origin: { location: { latLng: { latitude: pickup.lat, longitude: pickup.lng } } },
        destination: { location: { latLng: { latitude: dropoff.lat, longitude: dropoff.lng } } },
        travelMode: "DRIVE",
        routingPreference: "TRAFFIC_AWARE",
      }),
    });
    if (!response.ok) return new Response("Route unavailable", { status: 502 });
    const result = await response.json();
    return Response.json({ route: result.routes?.[0] ?? null }, { headers: { "cache-control": "private, no-store" } });
  } catch {
    return new Response("Route unavailable", { status: 502 });
  }
});
