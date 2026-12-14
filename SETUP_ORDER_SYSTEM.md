# Sour Bag DZ order system setup

The storefront remains in `sour_bag_dz.html`; the Vercel root rewrite serves it at `/`. The separate `index.html` file was not changed. The admin dashboard is available at `/admin`.

## 1. Configure Supabase

1. Create a Supabase project and open its SQL Editor.
2. Run [`supabase/migrations/20261209220000_order_management.sql`](./supabase/migrations/20261209220000_order_management.sql) to create the order system.
3. Run [`supabase/migrations/20261210155700_service_role_table_access.sql`](./supabase/migrations/20261210155700_service_role_table_access.sql). It grants the server-side service role the read access needed by admin APIs and update access only for order notification fields.
4. Run [`supabase/migrations/20261211090000_update_wilaya_delivery_fees.sql`](./supabase/migrations/20261211090000_update_wilaya_delivery_fees.sql) to apply the current office and home fees, remove the 1 kg free-delivery offer, and disable El Meniaa.
5. Run [`supabase/migrations/20261211093000_update_candy_catalog.sql`](./supabase/migrations/20261211093000_update_candy_catalog.sql) for the earlier catalog transition; the current six-candy catalog is applied in step 9.
6. Run [`supabase/migrations/20261211114500_admin_status_payment_delete_metrics.sql`](./supabase/migrations/20261211114500_admin_status_payment_delete_metrics.sql) to enable independent COD paid state, inline status changes, completed-order deletion, and the live summary counters.
7. Run [`supabase/migrations/20261211121600_tipaza_university_free_delivery.sql`](./supabase/migrations/20261211121600_tipaza_university_free_delivery.sql) to add a free delivery choice for Tipaza University while retaining Tipaza's regular office and home fees.
8. Run [`supabase/migrations/20261211211600_set_candy_price_1500_per_kg.sql`](./supabase/migrations/20261211211600_set_candy_price_1500_per_kg.sql) to set all active candies to 150 DA per 100 g (1,500 DA/kg).
9. Run [`supabase/migrations/20261212140700_update_candy_products.sql`](./supabase/migrations/20261212140700_update_candy_products.sql) to set the final catalog: Rainbow Gummy Worms, Sour Watermelon Slices, Sugar-Coated Cola, Rainbow Sour Belts, Sugar-Coated Pink & White Jelly Domes, and Gummy Bears.
10. Run [`supabase/migrations/20261214150000_set_candy_price_950_per_kg_and_fractional_totals.sql`](./supabase/migrations/20261214150000_set_candy_price_950_per_kg_and_fractional_totals.sql) to set the active catalog to 95 DA per 100 g (950 DA/kg) and preserve half-dinar order totals (47.5 DA per 50 g).
11. Run [`supabase/migrations/20261214170000_set_per_candy_prices.sql`](./supabase/migrations/20261214170000_set_per_candy_prices.sql) to set Rainbow Sour Belts to 900 DA/kg and the other five candies to 1,500 DA/kg.
12. In Supabase Authentication, invite or create the administrator's account. Then add that authenticated user's ID to the allowlist:

   ```sql
   insert into public.admin_users (user_id)
   select id
   from auth.users
   where email = 'ADMIN_EMAIL_HERE'
   on conflict (user_id) do nothing;
   ```

   Replace the placeholder with the administrator's real email. Do not make public sign-up an admin mechanism.
13. Copy the project URL, anon/public key, and service-role key from Supabase project settings.
14. In **Authentication → URL Configuration**, set the **Site URL** to your production Vercel origin and add the exact admin URL to **Redirect URLs**. For the currently deployed project, that is `https://candystore-eight.vercel.app/admin` unless you have configured a different production domain. The admin password-reset form redirects back to `/admin`; request a fresh recovery email after updating this setting.

## 2. Configure Vercel environment variables

Set these variables for the Vercel project in **Settings → Environment Variables** (and locally in an untracked `.env` file when using Vercel CLI):

| Variable | Value | Exposure |
|---|---|---|
| `SUPABASE_URL` | Supabase project URL | Server |
| `SUPABASE_ANON_KEY` | Supabase anon/public key | Used by the browser for sign-in; not a secret |
| `SUPABASE_SERVICE_ROLE_KEY` | Supabase service-role key | Server only; never use a `NEXT_PUBLIC_` prefix or put this in HTML |
| `TELEGRAM_BOT_TOKEN` | Token issued by BotFather | Server only |
| `TELEGRAM_CHAT_ID` | Destination chat/group ID | Server only |

Use `.env.example` as the variable-name checklist. Do not fill it with actual credentials or commit `.env`.
Vercel Production and Preview deployments have separate environment-variable scopes. If you use a Preview URL, add the Supabase variables there too, including `SUPABASE_SERVICE_ROLE_KEY`; otherwise the admin APIs cannot load wilayas or orders. Use the production domain when managing live orders.

To receive Telegram alerts, create the bot with BotFather, start a conversation with it (or add it to the intended group), determine the destination chat ID, and enter the token and chat ID only in Vercel's server-side environment settings. Redeploy after changing environment variables. A missing Telegram configuration does not block saving orders; the customer and admin are explicitly told when Telegram delivery is not configured or fails.

## 3. Deploy

Create a Vercel project from this folder, configure the variables above, and deploy. The `api/` directory contains Vercel serverless functions; Vercel serves the existing storefront at `/` and the admin UI at `/admin`. The product images remain relative to the storefront in `Nouveau dossier/`.

For local API testing, use Vercel's local development server (`vercel dev`) with local environment variables. Opening the HTML file directly with `file://` cannot reach the serverless API.

## Security and data behavior

- Order prices and delivery fees are read and calculated in the database, not accepted from browser totals.
- Candy is priced at 950 DA/kg; the database stores one-decimal order and line totals so 50 g increments remain exactly 47.5 DA.
- Piece counts are approximate, calculated per item using the selected grams and catalog piece weight.
- The delivery-fee update migration stores separate office and home fees, charges the selected regular fee regardless of order weight, and marks El Meniaa inactive.
- Tipaza University is a separate free delivery method, available only when Wilaya 42 (Tipaza) is selected; standard Tipaza office/home fees are unchanged.
- Order creation is transactional and idempotent. The browser only shows success after the server returns the saved order.
- Admin API routes verify the Supabase access token and an explicit `admin_users` membership on every request.
- The storefront remains public, but it does not display admin or setup links. The `/admin` sign-in page remains reachable; only allowlisted administrators can access its data and actions.
- Telegram notifications are sent by the server using Vercel environment variables; the storefront does not contain Telegram credentials or WhatsApp setup.
- RLS is enabled. The service-role key is read only by server functions.
- CSV export is authenticated and protects cells from spreadsheet formula injection.
- A COD order is counted as completed revenue only after it is both `DELIVERED` and marked paid.

## Validation status

The order system requires both SQL migrations and the environment variables to be configured. Database creation, Supabase login, live Telegram delivery, and a real end-to-end order cannot be truthfully integration-tested before then. Do not use a real customer order as a test; verify Telegram with an internal test chat after configuration.
