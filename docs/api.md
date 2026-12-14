# API and database

Flutter calls PostgREST RPCs using an Auth JWT. Pass a named `p_action` and a JSON object `p_args`. The read surface returns an object or an `items` array. Domain failures are displayed by the client. Handoff verification returns an `error` field for an invalid attempt so the attempt write commits.

| RPC | Actions and authorization |
| --- | --- |
| `fb_read` | `me`, `partners`, `mine`, `discover`, `saved`, `detail`, `impact`, `achievements`, `notifications`, `chat`, `messages`, and admin lists. The server filters each result by role and participant. |
| `fb_write` | `setup`, `profile`, `organization`, `publish`, `request`, `accept`, `reject`, `assign`, `start`, `issue_pickup`, `verify_pickup`, `transit`, `issue_delivery`, `verify_delivery`, `complete`, `cancel`, `sharing`, `position`, and ancillary chat, moderation, preference, and saved-list actions. |
| `fb_housekeeping`, `fb_push_batch`, `fb_push_retry`, `fb_prepare_deletion` | Service role only. See Edge Functions and the operations migrations. |

Discovery accepts `q`, `category`, `diet`, `verified`, `lat`, `lng`, `km`, `minimum`, `hours`, `sort` (recent, distance, urgency, match), and `offset`. Each page has up to 20 rows with deterministic ordering. `detail` and lifecycle commands take donation `id`. Publishing also takes food, handoff, handling, photos and safety fields. Publishing and sending a message use a stable client UUID for idempotent retries. A request includes `quantity`. A verification attempt includes `code`.

Chat reads and writes use conversation `id`. `messages` takes an optional `offset`. The fixed membership is checked before reading or posting. Photos are placed in private buckets. The uploader and authorized participants can request short-lived signed URLs if allowed by Storage policy.

Realtime publishes only a recipient UUID, a lightweight event type and a timestamp. Clients refetch through the same authenticated RPC. Expired listings are filtered at read time and housekeeping materializes the expired state.

## ER diagram

```mermaid
erDiagram
  AUTH_USERS ||--|| PROFILES : maps_to
  PROFILES ||--o| ORGANIZATIONS : owns
  ORGANIZATIONS ||--o{ ORGANIZATION_VERIFICATIONS : submits
  PROFILES ||--o{ FOOD_DONATIONS : donates
  PROFILES ||--o{ FOOD_DONATIONS : receives
  FOOD_DONATIONS ||--o{ DONATION_IMAGES : lists
  FOOD_DONATIONS ||--o{ DONATION_REQUESTS : receives
  PROFILES ||--o{ DONATION_REQUESTS : requests
  FOOD_DONATIONS ||--o| VOLUNTEER_ASSIGNMENTS : assigns
  PROFILES ||--o{ VOLUNTEER_ASSIGNMENTS : accepts
  VOLUNTEER_ASSIGNMENTS ||--o{ DELIVERY_TRACKING : records
  FOOD_DONATIONS ||--o{ DONATION_STATUS_HISTORY : records
  FOOD_DONATIONS ||--o{ VERIFICATION_CODES : verifies
  FOOD_DONATIONS ||--o{ CONVERSATIONS : opens
  CONVERSATIONS ||--o{ CONVERSATION_MEMBERS : authorizes
  PROFILES ||--o{ CONVERSATION_MEMBERS : joins
  CONVERSATIONS ||--o{ MESSAGES : contains
  PROFILES ||--o{ NOTIFICATIONS : receives
  PROFILES ||--o{ DEVICE_TOKENS : registers
  PROFILES ||--o{ FOOD_SAFETY_REPORTS : files
  FOOD_DONATIONS ||--o{ FOOD_SAFETY_REPORTS : concerns
  PROFILES ||--o{ REVIEWS : submits
  PROFILES ||--o{ USER_ACHIEVEMENTS : earns
  ACHIEVEMENTS ||--o{ USER_ACHIEVEMENTS : defines
  PROFILES ||--o{ SAVED_DONATIONS : saves
  PROFILES ||--o{ AUDIT_LOGS : acts
  PROFILES ||--o{ APP_EVENTS : receives
```

## Matching and estimates

The receiver needs a verified organization, a location, demand in kilograms, and enough registered capacity for the lot. Ranking uses active listings within 30 km and with more than 20 minutes left. Eligible donations honor the receiver's category and dietary settings. Scores are summed across the normalized components below.

| Weight | Normalized component |
| --- | --- |
| 30% | 1 − distance / 30 km |
| 25% | 1 − clamp((minutes left − 20) / 360, 0, 1) |
| 20% | smaller of quantity and demand divided by the larger |
| 15% | quantity / capacity |
| 10% | 1 when a recently updated volunteer in the same area has no active assignment, otherwise 0 |

Distances in discovery are approximate. Matching addresses logistical fit and the app cannot determine whether food is safe. Impact counts completed records. Serving estimates use a donor-entered count or one per 0.45 kg. Weight totals include weight-based listings. The environmental indicator uses an illustrative factor of 2.5 kg CO₂e per measured kg and is labeled as a scenario estimate.
