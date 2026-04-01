<div align="center">

# TennisReserve

![Demo](demo.gif)


### Luxury tennis court reservation system

![Elixir](https://img.shields.io/badge/Elixir-1.18-4B275F?style=flat-square&logo=elixir&logoColor=white)
![Phoenix](https://img.shields.io/badge/Phoenix-1.8-FD4F00?style=flat-square)
![LiveView](https://img.shields.io/badge/LiveView-Realtime-FD4F00?style=flat-square)
![SurrealDB](https://img.shields.io/badge/SurrealDB-Database-FF00A0?style=flat-square)

[Live Demo](https://tennis-reserve-lime.vercel.app)

</div>

---

Luxury tennis court reservation system with real-time booking, an admin dashboard, and email confirmations.

**Stack:** Phoenix 1.8 · LiveView · Tailwind v4 · SurrealDB · Resend

## Features

- Real-time court booking interface (LiveView)
- Admin dashboard with authentication for managing reservations
- Pluggable storage — in-memory by default, SurrealDB for production
- Email confirmations via Resend on successful bookings
- Playwright E2E test suite

## Architecture

```
lib/
├── tennis_reserve/
│   ├── bookings.ex            # Core booking logic
│   ├── email.ex               # Resend integration
│   └── storage/
│       ├── storage.ex          # Storage behaviour
│       ├── in_memory.ex        # Default (dev/test)
│       └── surreal.ex          # SurrealDB (production)
└── tennis_reserve_web/
    ├── router.ex               # /client, /admin routes
    ├── live/
    │   ├── client/booking_live.ex   # Client reservation UI
    │   └── admin/booking_live.ex    # Admin management UI
    └── plugs/admin_auth.ex     # Auth middleware
```

**Routes:**

- `/client` — guest-facing booking form
- `/admin/login` — admin login
- `/admin/bookings` — admin dashboard (authenticated)

## Quick Start

```bash
mix deps.get
mix assets.setup
mix assets.build
```

Set environment variables:

```bash
export ADMIN_EMAIL="admin@resort.com"
export ADMIN_PASSWORD="change-me"
export RESEND_API_KEY="your-resend-key"
export RESEND_FROM="Reservations <reservations@yourdomain.com>"
```

Start the server:

```bash
mix phx.server
```

Open `http://localhost:4000/client` or `http://localhost:4000/admin/login`.

## SurrealDB (optional, production)

By default storage is in-memory. To switch to SurrealDB, set these env vars and the app picks it up automatically via `config/runtime.exs`:

```bash
export SURREAL_URL="https://your-surreal-cloud-endpoint"
export SURREAL_NS="tennis"
export SURREAL_DB="reservations"
export SURREAL_USER="your-user"
export SURREAL_PASS="your-pass"
```

## Development

```bash
# Compile, format, and test in one go
mix precommit

# Run Playwright E2E tests (requires Node deps)
bun install
npx playwright install
npx playwright test
```
