# EV Road Trip Planner

A phone-friendly charging planner for a 2024 U.S. Mercedes-Benz EQB 300 4MATIC. It answers one question: **where should we charge next, and can we still reach a backup if that charger is full or broken?**

Stack: Rails 8 API with PostgreSQL in the root folder, React with Vite in `frontend/`. Live data comes from free services only: OpenRouteService for routing and AFDC (U.S. Department of Energy) for chargers. No Google APIs.

## Setup

Requirements: Ruby 3.4, Node 20+, and PostgreSQL running locally.

```bash
bundle install
bin/rails db:prepare
(cd frontend && npm install)
cp .env.example .env        # optional: add keys (see below)
```

**Development** (Rails on :3000, Vite with hot reload on :5173):

```bash
bin/dev                     # then open http://localhost:5173 (or http://<your-LAN-IP>:5173 on a phone)
```

**Single server** (build the frontend into `public/` so Rails serves everything):

```bash
(cd frontend && npm run build) && bin/rails server   # http://localhost:3000
```

**Tests:** `bin/rails test`

Browser location (the "Use my location" and "Refresh from our location" buttons) only works on `localhost` or over HTTPS. On a phone over a LAN IP, use the typed-location box in live mode or the simulate slider in demo mode.

## API keys

All keys stay on the server. The browser only receives the plan results.

| Variable | Needed for | Notes |
|---|---|---|
| `ORS_API_KEY` | Live mode | Free OpenRouteService key from https://account.heigit.org/ (the API now lives at `api.heigit.org`; `api.openrouteservice.org` was shut down in November 2026). Used for the route, typed places and the next-stop → backup distance check. A trip uses about 3 requests to start and 1–2 per refresh. |
| `AFDC_API_KEY` | Recommended | Free U.S. DOE Alternative Fuels Data Center key from https://developer.nlr.gov/signup/ (the host moved from developer.nrel.gov). Without it the app uses the shared, rate-limited `DEMO_KEY`. |
| `ANTHROPIC_API_KEY` | Optional | Turns on "Ask about our next stop". Paid per use. The planner works without it. |
| `DEMO_MODE=1` | Optional | Opens the app in demo mode even when keys are set. |

**Without any keys, the app runs in demo mode.** Demo mode uses a fixed NYC → Orlando route and **fictional** stations. The stations cover every availability state, plus a sparse stretch in South Carolina for testing the backup logic.

## How it plans

1. **Route:** OpenRouteService directions (`driving-car`), with typed places looked up through its geocoder (U.S. only). The route and its stations are saved on a `Trip` row so refreshes don't repeat the station search.
2. **Stations:** the AFDC `nearby-route` endpoint: DC fast chargers within 2 mi of the route and J1772 Level 2 chargers within 1 mi, with network, connectors, kW, port counts, access, hours, payment and pricing.
   - A site with both DC and Level 2 ports appears once.
   - NACS-only sites are dropped.
3. **Battery:** battery used = miles driven ÷ working highway range × 100. The range defaults to 175 mi and can be edited (the EPA full-battery reference is 205 mi). Every battery figure is labelled as an estimate.
4. **Next stop:** must arrive with at least the 20% reserve. The planner prefers stops reached with 20–50% left. Within that window, stops are ranked by:
   - added driving minutes
   - number of compatible ports
   - charging speed, counted only up to the car's 100 kW cap
   - live availability, when a source reports it (the free live sources don't, so this is "unknown" in live mode)
5. **Backup check:** drive from here to the next stop, assume **zero** charge is gained there, then drive on to the backup. The backup must arrive with at least the backup floor (default 20%). A different site (more than 250 m away) is preferred.
   - If a stop has no reachable backup, the planner tries **earlier** stops and says why it skipped the others.
   - If no stop has a backup, the app says so plainly.
   - In live mode, the stop-to-backup leg is re-measured as real driving distance with the OpenRouteService matrix.
6. **Availability** is shown as one of: available when checked, all compatible ports occupied, reported out of service, or availability unknown. Each shows its source timestamp. A station's overall status (open, temporarily unavailable) is shown separately. **Live mode has no real-time port data**: AFDC is a directory, not a live feed, so every station shows "availability unknown". Check the network's app (Electrify America, EVgo, ChargePoint…) before committing to a stop.
7. **Unknowns:** hours, access, payment and wait time show as "Unknown" when no source lists them. Hours and pricing text from operators is quoted exactly as listed.

**AI box (optional):** Claude (`claude-opus-5-5`) turns the request into structured preferences, such as restroom, card or contactless payment, minimum kW, maximum detour and networks.
- **Rails applies those preferences inside the planner.** Reachability, connector compatibility, the backup check and all station facts stay in Ruby.
- A second call explains the result using only the facts Rails supplies, and lists which preferences couldn't be verified.

## Known limits

- **No live port availability** in live mode (see above). This is the main trade-off for not using Google.
- Live mode was checked with real keys on 2026-12-03 (NYC → Orlando: 1,095 mi route, 108 compatible DC sites, measured backup leg, typed location lookup).
- Some Tesla Superchargers appear as CCS1-compatible because AFDC lists CCS1 connectors there (Magic Dock or V4 stalls). Confirm in the Tesla app before relying on one.
- Detours to stations are straight-line estimates (AFDC's distance from the route × 1.3 for roads). The next-stop → backup leg is measured.
- Drive times don't include traffic.
- PlugShare links aren't generated, because there's no reliable station ID to link to. Operator links appear when AFDC lists a valid one.
- The **Directions** button opens a Google Maps link on the phone. That's a free link, not a paid API; it's set in `Geo.directions_url` if you'd rather use Apple Maps.
- Weather, speed and elevation are only modeled through the working-range setting.
