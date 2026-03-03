# TennisReserve

Production-style tennis reservation prototype built with Phoenix LiveView.

## Current Product Scope

- Client booking flow with drag-select time ranges, clear selection, and "find nearest free slot for selected date"
- Admin operations view with attendance, payments, cancellation, block/unblock, CSV exports, and live accounting indicators
- Single source of truth: client and admin share the same reservation state in real time
- Mobile-first responsive layout, Czech copy, and accessibility-focused interaction states
- Build badge + motion toggle (gear icon) in global navigation

## Tech Stack

- Elixir / Phoenix 1.8 / LiveView
- Tailwind CSS v4 + custom design system
- In-memory storage (default) with optional SurrealDB backend
- Req (HTTP client), Resend for email notifications

## Main Routes

- `/client` client reservation interface
- `/admin/login` admin login (demo credentials shown on page)
- `/admin/bookings` admin + accounting view
- `/admin/bookings/export?scope=day&date=YYYY-MM-DD` day export (`.CSV`)
- `/admin/bookings/export?scope=all` full export (`.CSV`)

## Quick Start

```bash
mix setup
mix phx.server
```

Open:

- `http://localhost:4000/client`
- `http://localhost:4000/admin/login`

## Environment Variables

```bash
export ADMIN_EMAIL="admin@resort.com"
export ADMIN_PASSWORD="change-me"
export RESEND_API_KEY="your-resend-key"
export RESEND_FROM="Reservations <reservations@yourdomain.com>"
```

Optional:

```bash
export SITE_PASSWORD="optional-basic-auth-password"
export BUILD_NUMBER="1234"
```

SurrealDB (optional production backend):

```bash
export SURREAL_URL="https://your-surreal-endpoint"
export SURREAL_NS="tennis"
export SURREAL_DB="reservations"
export SURREAL_USER="your-user"
export SURREAL_PASS="your-pass"
```

## Quality Checks

```bash
mix precommit
```

Includes compile (warnings as errors), formatting, and tests.

## Deployment

Fly.io files are included (`fly.toml`, `Dockerfile`, `rel/`):

```bash
fly launch
fly secrets set SECRET_KEY_BASE=$(mix phx.gen.secret)
fly deploy
```

## Documentation

- `DOCS.md` architecture, domain rules, and behavior contracts
- `PROGRESS.md` delivered scope and current status

## Documentation & Proof
- Project narrative: [docs/PROJECT_NARRATIVE.md](docs/PROJECT_NARRATIVE.md)
- CI guard: [.github/workflows/documentation-proof.yml](.github/workflows/documentation-proof.yml)
- This project documentation emphasizes user journey, design methodology, progress, tech stack, key concepts, and implementation evidence.
