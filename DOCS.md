# TennisReserve Docs

## Architecture

The app is a LiveView-first reservation system with one authoritative reservation state shared between client and admin.

- Domain logic: `lib/tennis_reserve/bookings.ex`
- Client UI: `lib/tennis_reserve_web/live/client/booking_live.ex`
- Admin UI: `lib/tennis_reserve_web/live/admin/booking_live.ex`
- Layout shell + global controls: `lib/tennis_reserve_web/components/layouts.ex`
- Global JS hooks: `assets/js/hooks.js`

## Single Source Of Truth

All reservation changes are written through `TennisReserve.Bookings` and broadcast on day topics.

- `Bookings.subscribe_day/1` and `Bookings.unsubscribe_day/1`
- Client/admin subscribe to current selected date
- On `{:bookings_changed, date, _payload}` both views refresh if date matches

This ensures immediate consistency across `/client` and `/admin/bookings`.

## Reservation Model

Bookings are stored per slot key and may span multiple 30-minute slots.

- Slot key: `date|suite|court|time`
- Grouped booking stores `slot_keys` for full duration
- Canceling a booking removes all grouped slot keys

Key fields include:

- `type` (`:booking` or `:blocked`)
- `attendance_status` (`:unknown`, `:arrived`, `:no_show`)
- `payment_status` (`:pending`, `:paid`)
- `source` (for audit visibility in admin ledger)

## Client Behavior Contract

- Date-first flow with nearest available search for that date
- Drag-select range on same court to pick multi-slot duration
- True cancel selection:
  - clears active selection state
  - removes active slot highlight/range
  - disables submit until user selects a slot again
- Selected range uses persistent styling; hover states no longer imitate action on selected entities

## Admin Behavior Contract

- Unified operations page (no separate reservation source)
- Attendance + payment updates on existing booking rows
- Reservation cancellation directly from ledger row
- Operational block/unblock for availability control
- CSV exports:
  - `rezervace-YYYY-MM-DD.CSV`
  - `rezervace-vse.CSV`

## Motion / Accessibility Control

- Global gear button toggles motion on/off
- Preference is persisted in localStorage (`tr:motion`)
- Hooks honor the motion flag (`reducedMotionEnabled`)
- CSS disables transitions/animations when `html[data-motion='off']`

## Build Badge

Build badge uses `TennisReserve.BuildInfo`:

- Number format: `YYYY.DDD.REV`
- `REV` comes from `BUILD_NUMBER` or commit SHA fallback
- Useful for demo traceability and reviewer references

## Authentication

- Admin auth via `ADMIN_EMAIL` + `ADMIN_PASSWORD`
- Login page shows demo credentials for demo mode
- Optional site-wide basic auth via `SITE_PASSWORD` (username `tennis`)

## Data Storage

- Default: in-memory storage adapter
- Optional: SurrealDB adapter via runtime env configuration

## Test Coverage Highlights

- Client selection + nearest slot + range behaviors
- Admin queue/ledger controls
- Booking synchronization event behavior
- CSV export headers and payload assertions
