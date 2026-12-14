# Optional sustainability assistant

FoodBridge sends a fixed educational prompt to Gemini only after a signed-in,
non-anonymous Supabase user chooses a topic. No user-entered text, images, addresses,
contact details, user IDs, or donation data are sent to Gemini. The assistant
never makes food safety decisions or changes a donation. Demo mode cannot use it.

## Setup (not performed automatically)

1. Apply the sustainability quota migration to the intended Supabase project.
2. Configure two **Edge Function secrets**: `GEMINI_API_KEY` and
   `GEMINI_SUSTAINABILITY_MODEL` (a supported Gemini text model ID available to
   your Google account). Never put these in Dart defines, app assets, or Git.
3. Deploy the `sustainability` function and test with a signed-in account.
   If your gateway JWT mode does not accept the project's session tokens,
   configure the gateway appropriately; the function itself verifies each
   token against Supabase Auth before granting access.
4. Confirm the Google plan and provider quota before enabling the feature.
   This integration does not enable billing and does not promise free usage.
   The database allows up to five provider attempts per user and 100 per project
   per UTC day. Failed attempts after quota reservation also count.

Gemini request format: <https://ai.google.dev/api/generate-content>.
