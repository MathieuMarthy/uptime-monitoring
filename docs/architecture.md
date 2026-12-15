# Architecture

This document describes the project structure and conventions used in uptime-monitoring.

## Tech Stack

- **[Axum](https://github.com/tokio-rs/axum)** — HTTP framework
- **[Askama](https://github.com/askama-rs/askama)** — Compile-time HTML templating (Jinja2-like syntax)
- **[askama_web](https://github.com/askama-rs/askama_web)** — Askama integration for Axum (implements `IntoResponse` for
  templates)
- **[SQLx](https://github.com/launchbadge/sqlx)** — Async SQL toolkit for SQLite, with embedded migrations
- **[reqwest](https://github.com/seanmonstar/reqwest)** with **rustls** (`ring`) — HTTP client of the check engine;
  certificates are verified against the system store
- **[rust-embed](https://github.com/pyrossh/rust-embed)** — Static assets embedded in the binary
- **[Tokio](https://tokio.rs/)** — Async runtime
- **[jiff](https://github.com/BurntSushi/jiff)** — Timezones, with the tz database embedded (the image needs no
  `/usr/share/zoneinfo`)

The release binary is self-contained: templates are compiled in, migrations and static assets are embedded. It runs
from any working directory.

## Project Structure

```
uptime-monitoring/
├── docs/                         # Project documentation
├── migrations/                   # SQL migrations, embedded and applied at startup
├── src/
│   ├── main.rs                   # Entry point: tracing, config, DB pool, serve with graceful shutdown;
│   │                             # `healthcheck` subcommand
│   ├── lib.rs                    # `app(state) -> Router`: routes + static assets + 404 fallback + tracing layer
│   ├── config.rs                 # Config::from_env(): DATABASE_URL, BIND_ADDR, TRUST_PROXY_HEADERS, PUBLIC_URL
│   ├── healthcheck.rs            # Probe of /health used by the Docker HEALTHCHECK
│   ├── error.rs                  # AppError → HTML error pages (404, 405, 403, 429, 500…)
│   ├── i18n/                     # Lang, t()/tf()/tn(), askama filters; catalog.txt (fr, es, de)
│   ├── auth/                     # Argon2 hashing, random tokens, session cookie
│   │   ├── pending.rs            # Logins waiting for their two-factor code
│   │   ├── rate_limit.rs         # In-memory limit on failed logins per IP
│   │   └── totp.rs               # RFC 6238 codes, base32, QR code SVG
│   ├── middleware.rs             # set_language, require_session (session + CSRF), security headers
│   ├── server.rs                 # HTTP/1.1 server with connection limits (header and request timeouts, max connections)
│   ├── time.rs                   # now_ms(), local days and hours, date formatting
│   ├── windows.rs                # Maintenance windows in time (pure) + Maintenances, the shared set
│   ├── maintenance.rs            # Hourly upkeep: daily rollups, then purges
│   ├── page_cache.rs             # Rendered public pages, kept 60 s
│   ├── assets.rs                 # /static/* served from embedded files
│   ├── db.rs                     # SQLite pool (WAL, foreign keys) + migrations; backup() (VACUUM INTO)
│   ├── transfer/                 # Configuration export and import
│   │   ├── mod.rs                # Export: the JSON document, entities linked by name; Export::load
│   │   ├── import.rs             # parse() (detects the format), apply(): adds through the admin forms
│   │   └── kuma.rs               # Uptime Kuma 1.x backup → Export
│   ├── state.rs                  # AppState: pool, setup token, login limiter, hashing semaphore, engine handle,
│   │                             # guard, notifier, public page cache, PUBLIC_URL, form-test semaphore,
│   │                             # maintenance windows
│   ├── engine/                   # Check engine
│   │   ├── mod.rs                # start(), supervisor (one task per active monitor), EngineHandle::reload
│   │   ├── scheduler.rs          # The loop of one monitor: check, record, sleep
│   │   ├── http.rs               # One HTTP(S) check → CheckOutcome
│   │   ├── verdict.rs            # Pure pending/up/down state machine
│   │   ├── slowness.rs           # Pure degraded state: slow-check series, slowdowns
│   │   └── guard.rs              # Private-target blocking (resolver, literal IPs, redirects)
│   ├── notify/                   # Alerts
│   │   ├── mod.rs                # Notifier: queue, dispatcher, retries, delivery log
│   │   ├── message.rs            # Title and text of an event, whatever the channel
│   │   ├── channel.rs            # Channel configs; each gives an HTTP request or an e-mail (Outgoing)
│   │   └── email.rs              # E-mail: the mail and its SMTP delivery
│   ├── models/                   # Entities and their SQL queries
│   │   ├── admin.rs              # The single admin account
│   │   ├── channel.rs            # Notification channels + monitor links
│   │   ├── check.rs              # Raw check results
│   │   ├── daily_stat.rs         # Daily rollups
│   │   ├── incident.rs           # Outage periods
│   │   ├── maintenance.rs        # Maintenance windows + their monitors
│   │   ├── monitor.rs            # Monitor configuration + CRUD
│   │   ├── monitor_state.rs      # Runtime state; record() writes a check, its state, incident, cert warning
│   │   ├── notification_log.rs   # Deliveries, final result after retries
│   │   ├── session.rs            # Login sessions (token stored as SHA-256)
│   │   ├── settings.rs           # The single settings row; StorageUse for the disk estimate
│   │   ├── slowdown.rs           # Degraded periods
│   │   ├── stats.rs              # Bucket: availability summed over a time bucket
│   │   └── status_page.rs        # Public pages + their monitors
│   ├── forms/
│   │   ├── auth.rs               # SetupForm, LoginForm, TotpLoginForm
│   │   ├── channel.rs            # ChannelForm → ChannelInput | FieldErrors
│   │   ├── incident.rs           # NoteForm → NoteInput
│   │   ├── maintenance.rs        # MaintenanceForm → MaintenanceInput | FieldErrors
│   │   ├── monitor.rs            # MonitorForm (raw strings) → MonitorInput | FieldErrors
│   │   ├── settings.rs           # GeneralForm, DataForm, PasswordForm
│   │   └── status_page.rs        # StatusPageForm → StatusPageInput | FieldErrors
│   ├── views/                    # Askama template structs and view models
│   │   ├── activity.rs           # Activity page: events of all monitors, filters, pages
│   │   ├── alerts.rs
│   │   ├── auth.rs
│   │   ├── errors.rs
│   │   ├── heartbeat.rs          # Hourly and daily bars, their axis, uptime labels
│   │   ├── incidents.rs          # An incident unfolded: facts, failed checks, alerts sent
│   │   ├── maintenances.rs       # Maintenance list and form
│   │   ├── monitors.rs
│   │   ├── settings.rs           # Settings page, disk estimates
│   │   └── status_pages.rs       # Admin list and form, public page
│   └── routes/                   # Handlers, grouped by domain
│       ├── mod.rs                # Router assembly (public / protected) + parse_id()
│       ├── activity.rs           # /activity
│       ├── alerts.rs             # /alerts/*
│       ├── auth.rs               # /setup, /login, /login/totp, /logout
│       ├── health.rs             # GET /health
│       ├── incidents.rs          # /incidents/{id}/note
│       ├── maintenances.rs       # /maintenances/*, /monitors/{id}/maintenance
│       ├── monitors.rs           # /, /monitors/*, /groups/rename
│       ├── settings.rs           # /settings/*
│       └── status_pages.rs       # /public-pages/* (admin), /status/{slug} (public)
├── templates/                    # Askama templates: base.html → layout.html (admin) | public.html;
│                                 # partials/ holds fragments included by several pages
├── static/                       # CSS, JS, fonts (embedded at build time)
├── tests/                        # Integration tests against the real router
├── Dockerfile                    # musl static binary on distroless/static, non-root
├── compose.yaml                  # Deployment example
└── .github/workflows/ci.yml      # fmt, clippy, tests; image pushed to GHCR on a v* tag
```

## Conventions

- **Layers.** `models/` owns SQL, `forms/` owns input validation, `views/` owns presentation, `routes/` wires them
  together. Handlers stay thin.
- **Errors.** Handlers return `Result<_, AppError>` and use `?`. `AppError::Internal` is logged with its source; the
  user only sees a generic 500 page. No SQL or framework error text reaches a response.
- **Forms.** Every form field is deserialized as a `String`, so a blank or malformed value becomes a field error shown
  under its input instead of a raw 422. Validation reports all errors at once. Lengths are counted in UTF-16 units (`forms::text_len`), as
  the browser's `maxlength` counts them.
- **Ids.** Integer ids. Path ids are parsed with `routes::parse_id` (the `PathId` extractor); anything that is not a positive integer is a 404.
- **Time.** Timestamps are Unix epoch milliseconds (`i64`), from `time::now_ms()`.
- **Protected by default.** `routes::all` merges a protected router, behind `middleware::require_session`, and a
  public one (`/health`, `/setup`, `/login`, `/status/{slug}`, `/push/{token}`, static assets). A new route goes in the protected router unless it must be
  reachable without logging in.
- **CSRF.** `require_session` checks the `csrf_token` field of every non-GET request against the session's token, so
  handlers cannot forget it. Every admin form carries `<input type="hidden" name="csrf_token" value="{{ csrf_token }}">`;
  admin template structs therefore have a `csrf_token` field, taken from the `Extension<Session>`.
- **No inline CSS or JS.** The Content-Security-Policy only allows same-origin files: no `style=` or `on*=` attributes
  and no inline `<script>`. Behaviour goes in `static/js/` (e.g. `data-confirm` handled by `confirm.js`).
- **Vocabulary.** The domain entity is a *monitor* everywhere: database, code, routes and UI.
- **Every user-facing text is translated** (see Languages): `{{ "Save"|t }}` in templates, `t("Save")` in Rust,
  then an entry in `src/i18n/catalog.txt`. A test fails on any text without a translation and on any stale entry.

## Languages

English, French, Spanish and German. English text is the key: there are no message ids.

- **Where the language comes from.** One language per instance, `settings.language`, set during setup and on the
  settings page, kept in `AppState::language` (an atomic, changed live). Before setup, a page uses the `lang` query
  parameter (the setup page's picker), else the browser's `Accept-Language`, else English.
- **How it reaches the text.** The `set_language` middleware runs each request inside a Tokio task-local, so
  handlers, forms, views and templates call `t()` without passing anything; outside a request (tests, the engine)
  it is English. The notifier wraps each message in `i18n::sync_scope` with the language it reads from the settings.
  Public pages are cached rendered: a language change clears the cache.
- **Calls.** `t("…")` returns a `&'static str`; `tf("… {} …", &[&a, &b])` fills `{}` in order; `tn(n, "{} day",
  "{} days")` picks the form by the language's plural rule (French: 0 and 1 are singular). Templates use the
  filters `|t`, `|tf(a)`, `|tf2(a, b)` and `n|tn("…", "…")` (`n` an `i64`). A sentence is one key, its variable parts
  are `{}`, so each language orders it its own way. A text holding a link or `<code>` is a key with that HTML,
  rendered with `|safe`, and only with arguments that are not user input.
- **Catalog.** `src/i18n/catalog.txt`, embedded and parsed once: an English line, then `fr: …`, `es: …`, `de: …`;
  `\n` is a line break. A missing translation shows the English text. `i18n::tests` extracts every key from
  `src/` and `templates/` and checks the catalog against it, along with the `{}` count and the HTML tags of each
  translation. Another test refuses plain English in the `aria-label`, `title`,
  `placeholder`, `alt` and `data-confirm` attributes of templates (sample values such as addresses aside).
- **Dates in words.** `i18n::dates` names days and months and orders them per language (`1 de noviembre de
  2026`, `Sonntag, 1. November`); never `strftime` with `%A`/`%B`/`%b`, which only knows English.
- **JavaScript.** Scripts hold no text: the page passes it in `data-*` attributes (`copy.js`, `theme.js`, `bulk.js`,
  `settings.js`).
- **Not translated.** Check errors recorded by the engine (`connection refused`, `HTTP 502, expected 200-299`) are
  stored text, kept in English, like logs. The label of the monitors without a group, `Ungrouped`, is shown translated
  and reserved in every language, so no group shares it. Byte units (KiB, MiB) stay as they are.

## Configuration

| Variable       | Default                                 |
|----------------|-----------------------------------------|
| `DATABASE_URL` | `sqlite://uptime.db`                    |
| `BIND_ADDR`    | `0.0.0.0:8080`                          |
| `TRUST_PROXY_HEADERS` | `false`                          |
| `PUBLIC_URL`   | unset                                   |
| `RUST_LOG`     | `uptime_monitoring=info,tower_http=info` |
| `PUID`, `PGID` | `65532` (only used when started as root) |

An invalid value stops startup with a message.

`PUBLIC_URL` is an http(s) origin, without path (routes are root-absolute, so no sub-path deployment), query,
fragment or credentials; the trailing `/` is dropped. When set,
alerts link to `{PUBLIC_URL}/monitors/{id}` and the first-launch setup URL is printed in full.

`TRUST_PROXY_HEADERS=true` takes the client IP (used by the login rate limit) from the last `X-Forwarded-For` entry,
as set by the reverse proxy. Enable it only behind a proxy: otherwise anyone can forge the header. Left off behind a
proxy, every client shares the proxy's IP and the limit becomes global.

## Authentication

- **First launch.** While no admin exists, a one-time token is generated at startup (in memory, new on each restart)
  and `/setup?token=…` is printed on stderr (whatever `RUST_LOG` says). If the admin row disappears while running, the
  next login attempt starts setup again. Every page redirects to `/setup`, which only shows the account form with
  the right token. The browser's timezone is sent in a hidden field (`static/js/setup.js`); anything that does not look
  like an IANA name falls back to `UTC`.
- **Passwords.** Argon2id with the `argon2` crate defaults (19 MiB, t=2, p=1), run on the blocking pool, one at a
  time (`AppState::password_hashing`); a request that waits more than 5 s for its turn gets a 429. Login always verifies the password and compares usernames through their SHA-256, so timing does not reveal the
  username.
- **Sessions.** 32 random bytes, hex, in the `__Host-session` cookie (`HttpOnly; Secure; SameSite=Lax; Path=/`),
  valid 30 days from login. Only the SHA-256 is stored. Expired sessions are purged at each login. Settings › Security shows how many other sessions are open and
  logs them out (`POST /settings/sessions`), as a password change does. Because the cookie is
  `Secure`, logging in over plain HTTP only works on `localhost`; public pages show a warning otherwise
  (`static/js/insecure-warning.js`).
- **Rate limit.** 10 login attempts per client per 15 minutes, then 429 until the window ends; a successful login
  resets the count. Attempts are counted before the password check, so concurrent requests cannot exceed the budget.
  IPv6 clients are keyed on their /64. In memory, at most 10 000 clients: when full, unknown clients are refused until
  entries expire (the table is swept at most once a minute).
- **Two-factor (optional).** TOTP per RFC 6238: HMAC-SHA1, 6 digits, 30 s steps, one step of drift on each side.
  When it is on, a right password creates no session: it starts a pending login (in memory, 5 minutes, at most 100,
  `__Host-login` cookie) and redirects to `/login/totp`. Each code counts toward the login rate limit; 5 wrong codes,
  or a password change meanwhile, end the pending login. Past 30 wrong codes from all clients in 15 minutes, codes are
  refused (429, logged as an error) until the window ends. Turning it on or off asks for the password and a code. A code is used once: `admin.totp_last_step` only moves
  forward, through a conditional `UPDATE`. No recovery codes: a lost app is fixed on the server with the `disable-totp` command.
- **Headers.** Every response carries a strict CSP, `X-Content-Type-Options: nosniff`, `X-Frame-Options: DENY` and
  `Referrer-Policy: same-origin`; protected pages add `Cache-Control: no-store`. HSTS is left to the reverse proxy.
- **Connections** (`server.rs`). `axum::serve` sets no timer, so hyper's header timeout would never apply: the binary
  serves HTTP/1.1 through hyper itself. 10 s to send the headers, idle keep-alive connections included; 30 s to read
  the body and produce the response (408 past it; a streamed body such as the backup download is not counted). At
  most 512 connections at once, plus 8 for loopback clients only, so that the healthcheck still gets in; past that,
  a new connection is closed at once. On shutdown, requests in flight get 10 s. No HTTP/2: the reverse proxy speaks
  HTTP/1.1 to it. A per-client limit belongs to the proxy, behind which every client has its address.

## Check engine

- **Supervisor.** `engine::start` spawns one task per active monitor, first checks spread at random over
  `min(interval, 60 s)`. Every monitor route calls `state.engine.reload(id)` after a change: the supervisor stops the
  monitor's task, waits for it to end, re-reads the monitor and, unless it is paused or deleted, starts a new task that
  checks at once. At most 20 checks run at the same time.
- **Push monitors.** `kind = 'push'`: no request goes out. `GET|HEAD|POST /push/{token}` looks up the active monitor
  (unknown token → 404, paused → 200 and ignored) and hands a success, or with `?status=down&msg=…` a `reported`
  failure, to `EngineHandle::ping`. Pings go through a bounded queue (256) to the supervisor, then to the monitor's
  task (4); beyond, they are dropped, as are those queued when a reload restarts the task. The task
  (`Scheduler::run_push`) records a ping at most once per second; a ping ready at a deadline wins over it. With no
  ping `interval_s + grace_s` after the last check, it records a `missed` failure, then one more per `interval_s` (a
  push monitor stores `retry_interval_s = interval_s`: `failure_threshold` counts missed runs). Deadlines count from
  the last recorded check, so a restart or an edit does not postpone them; an overdue monitor gets `grace_s` after the
  task starts. Recording, incidents and alerts are shared with HTTP checks; alerts carry no URL (`null` in webhooks).
- **Form test.** The monitor form's Test button posts to `/monitors/new/test` or `/monitors/{id}/edit/test`: the
  values are validated, then checked once by `AppState::form_checker` (its own `HttpChecker`, with the shared
  `Guard`), with the timeout capped at 30 s, and the form comes back with the result; nothing is saved. A certificate
  already within the warning period is pointed out: saving would alert at once. Two tests run at once at most
  (`AppState::monitor_tests`); a third is told to retry. Push monitors have nothing to test.
- **Pace.** The next check starts `interval_s` after the start of the previous one, or `retry_interval_s` while a
  failure series has not reached `failure_threshold`.
- **Check.** One shared client per `(follow_redirects, ignore_tls_errors)` pair, no proxy, no connection reuse (each
  check does DNS + TCP + TLS for real and keeps no idle socket), at most 10 redirects. `timeout_s` bounds the whole
  check, body included. Latency is the time to the response headers. The body is read only when a keyword is set, up
  to 1 MiB. No `Accept-Encoding` is sent. The server certificate's `notAfter` is stored in
  `monitor_state.tls_expires_at`; with redirects, it is the last hop's.
- **State machine** (`verdict.rs`). A success makes the monitor `up` (and resolves the incident if it was `down`);
  `failure_threshold` consecutive failures make it `down` and open an incident dated from the first failure of the
  series, with that failure's error. The transition is logged and turned into alerts.
  A pause resolves the open incident at the last check: nothing is known after it.
- **Recording.** One transaction per check. Its first statement updates `monitor_state` only if the monitor is still
  active and its state is still the one the task knows, so a check that finishes after a pause, an unpause or a
  deletion is dropped and its task ends. A response without TLS clears `tls_expires_at`; a check without a response
  keeps it.
- **Degraded** (`slowness.rs`). An HTTP monitor may have a `latency_warn_ms` threshold (1 ms to just under its
  timeout). A successful check slower than it extends the slow series (`monitor_state.slow_checks`, `slow_since`);
  `failure_threshold` slow checks in a row make the monitor degraded (`degraded_since`) and open a slowdown dated
  from the first of them. One check at or under the threshold ends it; slow checks while degraded change nothing (no write). A failed
  check leaves the series as it is. Going down ends the slowdown silently where the outage starts; a pause ends it
  at the last check; changing or removing the threshold ends it at the edit and drops the series. During a window a fast check ends it
  silently and a slow one drops the series. The monitor stays `up`: uptime ignores slowness. The second state
  is read from the first statement's `RETURNING`, which leaves it alone, and written in the same transaction.
- **Certificate warning.** When a check leaves `tls_expires_at` within the monitor's `tls_expiry_warn_days`, the
  same transaction sets `tls_warned_for` to that date: one warning per expiry date, again after a renewal.
- **Private targets.** With `settings.block_private_targets`, loopback, private, link-local (cloud metadata), CGNAT,
  benchmarking, multicast and reserved addresses are refused, including when embedded in IPv6 (mapped, NAT64, 6to4): by the DNS resolver (the connection uses exactly the checked
  addresses, so DNS rebinding cannot slip through), for literal IP hosts, and on every redirect. The check fails with
  `error_kind = blocked`. The flag is read at startup; the settings page changes it at once through the `Guard` shared in `AppState`.
- **Certificates.** Verified against the system store (`rustls-platform-verifier`): the Docker image needs
  `ca-certificates`, and an internal CA added to the host store is trusted.

## Maintenance windows

- **Schedule** (`windows.rs`, pure). One-off (`[starts_at, ends_at)`) or weekly: days (bit 0 = Monday), a local
  start time in the instance timezone and a duration in real time, at most the gap between two picked days (a week for
  one day) so occurrences never overlap. A start in a DST gap moves forward
  by the gap (jiff's compatible rule); in a fold, the first is taken.
- **Shared set.** `Maintenances` holds every window in memory (`Arc<RwLock>`), with the timezone. Saving, deleting or
  starting a window, and changing the timezone, reload it whole, and drop the cached status pages; deleting a monitor
  reloads it too, since SQLite reuses the last id. Reloads run one at a time. The engine asks it at each check.
- **Effect on a check** (`MonitorState::record`, `in_maintenance`). The check is recorded and shown, with
  `covered_ms = 0` and `down = 0`, so it counts in no uptime figure. The state machine is frozen (`verdict::frozen`):
  no transition, no incident opened or resolved, no alert, no certificate warning; a failure series below the
  threshold starts again after the window. A success ends an outage: the incident is resolved at that check, without
  an *up* alert; a failure leaves a down monitor down, its incident open. The check after the window covers the gap since the last one as usual. A push
  monitor's missed deadline in a window is a check like the others.
- **Pages.** `/maintenances` lists windows in progress, upcoming and past, and edits them; the form's group boxes
  pick the group's members when saved (no lasting link to the group). A monitor's page has *Maintenance now* (15 min
  to 4 h, one-off window on that monitor). Dashboard, detail and status pages show *Maintenance* (half-filled blue
  lamp; after *Paused*, before the state); such a monitor is not counted down in headlines. A status page shows a
  banner per window in progress on its monitors, titled only when the window is announced
  (`show_on_status_pages`), and announced windows starting within 7 days. The Activity page computes starts and
  ends from the schedules (`type=maintenance`), from the window's `created_at` on (a window created while on starts
  then); a deleted or edited window rewrites its past events.
- **Retention.** One-off windows ended before the history cutoff are purged with the history; weekly ones stay.

## Alerts

- **Events.** After recording a check, the scheduler hands the notifier `down` (cause, start of the outage), `up`
  (downtime) and `tls_expiring` events, plus `degraded` (latency, threshold, start) when the monitor's `latency_alerts`
  is on, and `latency_normal` (length) when the slowdown's start was alerted (`slowdowns.alerted`), so the two
  always come in pairs whatever the setting does meanwhile. Only transitions alert: nothing on startup, pause or deletion.
- **Down reminders.** With `settings.down_reminder_min` set, a check of a monitor still down (outside maintenance)
  that passes another whole period since the outage started (compared with the previous recorded check, so a restart
  sends one, not a burst) adds a `still_down` event (cause, start, length). It is never grouped, and the incident
  timeline leaves it out (it lists `down` and `up` only).
- **Dispatch** (`notify/mod.rs`). A bounded queue (1 000; beyond, alerts are dropped and logged) feeds one task,
  which reads the monitor's enabled channels as each alert arrives. Channels with `group_alerts` (any kind but
  webhook, `Channel::groups`) share a window: a `down` or `up` opens it for 15 s (fixed, not sliding), and every
  alert for those channels received until it closes is sent with it; other alerts, and every alert for the other
  channels, go at once. For each grouping channel, the downs of a window become one message (`N monitors are down`, one line
  per monitor with its cause, at most 20 lines and 3,500 bytes, linked to the dashboard), the ups another, anything
  else stays alone; an alert never joins a message sent before one already holding its monitor (`group`). Webhooks
  always get one request per alert, in the usual format. Each message is its own task, which first waits for the
  previous messages of the same monitors on that channel, so a retried `down` never lands after the `up` that
  followed it; everything else runs in parallel, at most 5 requests at a time overall. The channel is read again
  just before sending (edited, disabled or deleted meanwhile). Each delivery is tried at once, then after 10 s and 60 s;
  a 4xx other than 408/429 is not retried. The final result goes to `notification_log`, one row per monitor of the
  message (channel or monitor NULL if deleted meanwhile); errors never include the URL, which holds the webhook's
  secret. Alerts still queued or waiting in a window when the process stops are lost.
- **Certificate warning delivery.** `tls_warned_for` is set when the warning is queued, not when it is delivered: a
  warning lost (no channel linked, every attempt failed) is not repeated. An expired certificate still fails the check
  and alerts `down`, unless the monitor ignores TLS errors.
- **Requests.** One client: 10 s timeout, no redirect, no proxy, no idle connection, and the engine's `Guard` (with
  `block_private_targets`, private destinations are refused like check targets). Webhook: JSON
  `{event, monitor: {id, name, url, link} | null, title, message, at}`. Discord: one embed coloured by severity. ntfy:
  JSON publishing to the server root (`topic`, `title`, `message`, `priority` 4 for down, `tags`), bearer token if
  set. Telegram: `sendMessage` of the Bot API (`{server}/bot{token}/sendMessage`) with `chat_id` and a plain-text
  `text` (severity emoji, title, message, link; cut to 4,000 characters, keeping the link), so nothing needs
  escaping; link previews are off; a refusal is logged with Telegram's `description` (`HTTP 400: Bad Request: chat
  not found`). The guard checks the URL of the built request. With `PUBLIC_URL`, the detail page's address is `monitor.link`, the embed's `url`, ntfy's
  `click` and the last line of the Telegram text (`link` is `null` without it).
- **E-mail** (`notify/email.rs`, `lettre`, rustls with ring, no connection pool). Through the user's SMTP relay
  only, never straight to MX servers (port 25 is often blocked, and unsigned mail lands in spam). The relay's name
  (stored lowercase, international names in punycode) goes through `Guard::resolve_host`; each allowed address is
  tried in turn until one answers, while TLS checks the certificate against the name. EHLO sends the host of `PUBLIC_URL`,
  else the `[127.0.0.1]` address literal. The TLS settings of each relay (rustls config and platform verifier) are
  built once and kept in `email::Mailer`, at most 32 relays. Recipients are split on commas outside quotes and angle
  brackets (`"Doe, John" <john@example.com>` stays whole), in the form and the Kuma import. Security: `starttls` (required, 587), `tls` (465) or `none` (25, refused by the form
  with credentials). Plain-text UTF-8 mail: subject = title (control characters as spaces), body = text then link,
  one mail to every recipient (To, up to 10), `Message-ID` on the sender's domain. Each command times out after
  10 s, the whole delivery after 30 s; SMTP 5xx, TLS errors (certificate, no STARTTLS) and client errors (no
  AUTH mechanism) are not retried; 4xx, connection, timeout and DNS errors are. The form leaves the port blank when
  it is the security's default, so changing the security changes the port.
- **UI.** `/alerts` lists channels (monitor count, last delivery) and the last 50 deliveries. The channel form's
  *Send Test* button (`…/new/test`, `…/{id}/edit/test`) sends the channel as typed, once, without saving or logging
  it, and shows the form again with the result; *Group simultaneous alerts* (`group_alerts`, on by default) is
  hidden for webhooks; a typed ntfy token is kept in the field. The ntfy token, the Telegram bot token and the SMTP password are never sent back to the
  browser: left blank, the stored one is kept (for ntfy, unless the server changed; for e-mail, unless the host or
  username changed; a Telegram channel always needs one). Monitors pick their
  channels in their form (checkboxes `channel_<id>`, gathered by `MonitorForm::other`); a new monitor starts with
  every enabled channel checked.

## Data and pages

- **Uptime.** Each check stores the time it covers (`covered_ms`: the gap since the previous check, 0 beyond twice
  the interval) and whether that time was downtime (`down`: an incident was open; opening an incident also marks the
  checks of its failure series). Uptime over any window is then `1 − Σ down covered / Σ covered`, one `GROUP BY` on
  the checks (`models::Bucket`): about 35 ms for 100 monitors over 24 h.
  A check's whole coverage counts in the bucket of its `checked_at`, so long intervals make hourly figures lumpy.
- **Local time.** Days and hours are those of `settings.timezone`, read on each request; unknown names fall back to UTC.
- **Maintenance** (`maintenance.rs`, at startup then hourly). Rolls every completed day since the last one rolled up
  into `daily_stats`, with a nearest-rank p95 latency. A day is complete 5 min after local midnight plus the longest
  failure series of any monitor (`failure_threshold × (retry_interval_s + timeout_s)`), since an incident opening later
  marks earlier checks as downtime. Then it deletes checks and the notification log older than
  `checks_retention_days` (never the checks of a day not rolled up yet), resolved incidents and daily stats older than
  `history_retention_days` (if set), and expired sessions. The schema requires `checks_retention_days ≥ 2` and
  `history_retention_days ≥ checks_retention_days`.
- **Changing the timezone** (from the settings page) resumes the rollup from the last day key: the first day
  in the new zone overlaps the last one (moving east) or leaves hours out (moving west).
- **Dashboard.** One query for monitors and states (no body or headers), one for the 24 hourly bars of all monitors
  (`?range=90d`: the 90 daily bars, through `DailyHistory::load_many`). Monitors are listed down first, then degraded,
  pending, up and paused, by name within each state; a sentence on top names the down ones, or counts the
  degraded ones. A degraded monitor shows as such (lamp, label, `status=degraded`) only while up and not in maintenance. Every row shares one time axis.
- **Groups.** A monitor's optional `group_name` is free text, invisible characters dropped and spaces collapsed so
  that look-alike names make one group (*Ungrouped* is refused: it titles the monitors without one); its form suggests the groups in use (`<datalist>`). A group
  exists while a monitor uses it: renaming means editing its monitors. Once any monitor has a group, the dashboard
  shows one `<details>` per group, by name ignoring case (spelled as on its first monitor by name), *Ungrouped* last,
  each headed by its worst state's lamp and its counts; the order above applies within a group, the headline still
  covers every monitor. The `<details>` id is the hex of the group's key, so `live.js` keeps it folded across
  refreshes. Without any group, the list has no headers.
  Bars (`Tick::class`): a dot without checks, short green, mid-height orange with failures but no downtime, red with
  downtime, full height once it reaches a tenth of the bar's time. Uptime is truncated, never rounded up to 100 %.
- **Detail page.** A status sentence (from `monitor_state` and the latest incident), 24 h and 30 d uptime, 24 h average
  latency, days left on the certificate, 24 hourly bars with the hourly average latency drawn as bars under
  them, 90 daily bars (daily stats, then raw checks for the days not rolled up yet), the last 20 incidents unfolded
  like on the Activity page, the last 20 checks, then the configuration.
- **Live refresh.** `static/js/live.js` refetches the page every 30 s while the tab is visible and swaps the elements
  marked `data-live` (each with an id) whose content changed, keeping the focused link or summary and the `<details>`
  the user opened or closed (by id). A changed status sentence (`data-announce`) is read out by a polite live region,
  nothing else. A redirect (expired session) reloads the page. No extra route or JSON. A form being edited
  (focused, or changed since load, such as an incident's note) is carried over into the swapped block by id.
- **Incident notes.** Each unfolded incident (detail and Activity pages) has a note form posting to
  `/incidents/{id}/note`. Line breaks count once, as `maxlength` counts them. Saving drops every cached status page,
  so a public note shows (or goes) at once, then returns to the `Referer`'s path and query (never its host) at
  `#incident-{id}`, which `open-target.js` unfolds; the monitor's page without a `Referer`.
- **Search and filters.** The dashboard state lives in its URL (`/?range=90d&q=api&status=down&group=Web`):
  `DashboardFilter` renders every row and marks those left out `hidden`, with the groups left empty, so the page
  works without JS and a link shares it. The search matches name, URL and group (`data-search`), ignoring case and
  accents; `status` is `down`, `degraded` or `paused`; `group` compares like group names, `Ungrouped` picking the monitors
  without one. The state chips count every monitor and are a `data-live` block. `static/js/filter.js` applies the
  same filter at once in the browser, keeps the URL in step with `history.replaceState` (so the live refresh
  fetches the same filter), unfolds groups with matches; `/` focuses the search, Esc clears it.
- **Bulk actions.** The dashboard rows sit in one form (`POST /monitors/bulk`: `action`, `id` repeated, `group` or
  `channel`, `back`): pause, resume, move to a group (cleaned by `clean_group`, as in the monitor form), link or
  unlink a channel, delete. Each is one statement over `json_each`; unknown ids are skipped and the count is what
  actually changed. The redirect goes back to `back` (only `/` or `/?…`, never off the site) with
  `done=paused&count=2`, shown as a notice (an error banner when nothing was done); `bulk.js` then drops it from
  the URL, so a reload does not repeat it. `static/js/bulk.js` shows the actions once a row is ticked, ticks the
  rows on screen on "Select all", and unticks a row the filter hides or a folded group covers. The form is in the live block, so `live.js` keeps it, rows frozen,
  while a box is ticked. The Move button comes first in the form so Enter in the group field moves.
- **Add several.** `GET|POST /monitors/new/bulk` (`forms/bulk_monitor.rs`) takes pasted URLs, one per line (blank
  lines skipped, at most 200, `https://` added unless the line starts with a scheme), a group and the channel boxes
  (`partials/channel-boxes.html`, shared with the monitor form). Each line is an HTTP monitor with the add form's
  defaults, named after its host without `www.` (in Unicode, not punycode), numbered `host (2)` when the name is
  taken. Every line goes through `MonitorForm::validate`; one faulty line and nothing is saved, the form comes back
  with the paste and the line numbers. `Monitor::create_many` stores all in one transaction (retried once if a name
  was taken meanwhile), then `/?done=added&count=N`. `EngineHandle::reload_staggered` starts them with first checks
  spread evenly over the interval (at most a minute), so a paste does not check in lockstep.

## Activity

`GET /activity` lists, latest first and grouped by local day, the incidents and slowdowns started in the period, the failed checks
that did not count as downtime (`ok = 0 AND NOT down`, minus the first failure of each incident), the last
certificate warning of each monitor (`monitor_state.tls_warned_at`) and the starts and ends of maintenance windows.
Failed checks made during a window show too: they did not count. Filters are query parameters read leniently
(anything unexpected falls back to the default): `type` (`outages`, `slowdowns`, `checks`, `certificates`, `maintenance`), `monitor`, `days` (7,
30 or 90) and `before`, the cursor of the next page: `time-source-id`, since events sort by time, then source, then
id, so two events logged in the same millisecond never fall between pages. A page holds 50 events: each source is
read with `LIMIT 51`, then merged. An incident unfolds (`<details>`, no JS) to its facts, its last 10 failed checks
with their count (one query, `COUNT(*) OVER ()`) and the alerts logged for it: its down alert before the next incident
of the monitor starts, its up alert within 5 min of its end and before the next incident ends. A slowdown unfolds to its start, end,
threshold and the `degraded` / `latency_normal` alerts logged from its start to 5 min after its end, and before
the monitor's next slowdown starts. Failed checks and
alerts follow the checks retention: older incidents only show their facts.

## Look

- **Theme.** One stylesheet of tokens (`static/css/style.css`): an enamel grey-green ground, plates for panels, round
  status lamps (hollow when paused). Each colour is `light-dark(day, night)`: the system theme picks one, unless the
  header's switch (system, light, dark) set `data-theme` on `<html>`. `static/js/theme.js`, loaded without `defer`
  in `<head>`, applies the choice before the page is drawn; it is kept in `localStorage`, so per browser. The status
  page has no switch but follows a choice made in the admin.
- **Fonts.** Barlow (text) and Barlow Semi Condensed (titles), self-hosted woff2 under the SIL Open Font License
  (`static/fonts/OFL.txt`), tabular figures everywhere.
- **Traces.** The height of a bar tells the state, its colour only confirms it, so the bars read without colour.
  Their tooltip is CSS (`data-tip`), a mouse convenience: the detail page lists the same figures in an *Hourly
  figures* table, and dashboard rows hide the trace from screen readers (the row reads name, state, uptime and
  response). A computed height is never a `style` attribute, which the CSP forbids: the latency bars take one of 20
  height classes (`lat-1` to `lat-20`).
- **Motion.** Bars rise once on load (`live.js` then marks the page `settled`, so swapped blocks stay still), a down
  lamp sends out a ring three times (under the 5 s after which moving content must be pausable), tooltips and
  unfolded incidents fade in. `prefers-reduced-motion` turns all of it off.
- **Accessibility.** Colour pairs meet WCAG AA in both palettes (4.5:1 for text, 3:1 for lamps and bars); a state is
  always written out next to its lamp, except *Up* (visually hidden).
- **Menu.** A page marks its menu entry by filling the matching `nav_*` block of `layout.html`. Under 720 px, CSS alone
  puts the brand and three icon buttons (theme, settings, log out; named by `aria-label`) on one line and
  the five sections as equal tabs under them (*Maintenance* shortened to *Maint.*).
- **Footer.** Admin pages end with the version (`VERSION`), a link to the repository (`REPO_URL`) and *Report a
  bug*, a new GitHub issue labelled `bug` whose body starts with the version. Public and login pages have none.

## Public pages

- **Admin** (`/public-pages`). A page has a title, a slug (`[a-z0-9]+(-[a-z0-9]+)*`, at most 64, unique), an
  optional description and a *published* flag. Its form lists every monitor: checkbox `monitor_<id>`, display name
  `display_name_<id>` (blank = the monitor's name) and order `position_<id>` (0–9999; blank orders last, ties keep
  the form's order, by name). Stored positions are renumbered from 0. `/public-pages/{id}/preview` shows the page,
  published or not, never cached.
- **Public** (`GET /status/{slug}`, no session). An unpublished page is a 404, like an unknown slug. It shows the
  overall state as a sentence naming what is down (*Billing is down*, *2 services are down*, *Some services are
  slow* when none is down but some are degraded, *All services are running*; paused monitors are ignored), then per monitor its display
  name, status, 90 daily bars and 90-day uptime, then the last 10 incidents open at some point in the last 90 days, open
  ones first, with their start and duration. A monitor's URL, errors and incident causes are never shown: they can reveal
  internal hosts. `live.js` refreshes it like the admin pages.
- **Cache** (`page_cache.rs`). The rendered HTML is kept 60 s per page id, behind one async mutex per page, so
  concurrent requests wait for a single render: at most one render per page per minute, whatever the traffic. The
  slug lookup still runs on every request (one indexed read), so unpublishing or deleting takes effect at once and
  unknown slugs add no entry; the render reads the page again by id once it holds the slot, so a request racing an
  edit never caches stale data. Editing or deleting a page drops its entry, and expired entries are dropped at the
  next request; other changes (monitor renamed, paused) show within 60 s. Responses carry `Cache-Control: no-cache`:
  browsers and proxies revalidate instead of keeping a page that was unpublished.
- **Daily bars** of several monitors come from `DailyHistory::load_many`: one query on `daily_stats`, then one
  `Bucket::query` per day not rolled up yet, for all of them at once.

## Settings

`/settings?section=…` shows one of four sections (`general` by default, also for an unknown value). A rail lists
them, each with a one-line summary of its stored state (`SettingsTemplate::summary`); on phones it becomes a 2 × 2
grid. Each form is posted and validated on its own (`/settings/general`, `/settings/data`, `/settings/blocking`,
`/settings/password`, `/settings/totp/disable`, `/settings/import`); success redirects to
`/settings?section=…&saved=…`, an error re-renders the form's section.

- **General.** The timezone, chosen among the names of the embedded tz database, and the language.
- **Data.** Raw checks retention (2–365 days) and history retention (blank = forever, otherwise at least
  the checks retention), applied by the next hourly maintenance.
- **Security.** Private-target blocking, applied at once; password; two-factor authentication.
- **Backup.** Export, database copy and import (below).


- **Disk estimate.** Under the retention fields: `Σ 86 400 / interval_s` checks a day over the monitors that are not paused × days
  × 32 bytes, and monitors × days × 36 bytes of daily stats (incidents are left out: about 100 bytes each). The sizes
  were measured with `dbstat`; `static/js/settings.js` recomputes them while typing. The page also shows the database
  file's size. Retention does not change memory use.
- **Password.** Current password, new one twice (setup rules). The new password is checked first; then the attempt
  counts toward the client's login limit and the current password is verified on the hashing semaphore. On success,
  every other session is deleted in the same transaction as the new hash.
- **Two-factor authentication.** Off: a link to `/settings/totp`, which shows a new secret (text and QR code, drawn
  as one SVG path from the `qrcode` crate) in a hidden field. The secret is stored only when a code of it is posted
  back with the current password; every other session then ends, in the same transaction. On: turning it off takes
  the current password and a code. Both count toward the login limit like a password change.

### Backup and import

- **Export** (`GET /settings/export`). A JSON file (`format: "uptime-monitoring"`, `version: 1`) of the channels,
  monitors, public pages and maintenance windows, as stored, secrets included (push tokens, channel tokens, SMTP passwords). Links go
  by name: a monitor lists its channels' names, a page and a window their monitors' names. No account, settings or
  history.
- **Database copy** (`GET /settings/backup`). `VACUUM INTO` a file next to the database (in the temporary directory
  for an in-memory one, where it lands in memory instead: tests use a file), opened then unlinked at once, and
  streamed in 64 KiB chunks. One copy at a time: the next one waits until the download ends. The copy runs in its
  own task, so a request dropped mid-copy (timeout, closed connection) still unlinks it.
- **Import** (`POST /settings/import`, field `document`; `static/js/import.js` loads a chosen file into it). The only
  form allowed above `MAX_BODY_BYTES`: up to 8 MiB, also in the CSRF check. The format is detected: an export, or an
  Uptime Kuma 1.x backup (`monitorList`), converted to an export first. Import only adds, in one transaction: an
  entry whose name (channel: ASCII case-insensitive, like `COLLATE NOCASE`; monitor: name key; page: slug;
  window: title key and schedule, since titles repeat) is taken is skipped, and every entry goes through its admin form's validation, so an invalid
  one is skipped with the form's messages. Links resolve against existing and imported entries; a monitor's missing channels are listed on the result page. A push token is
  kept unless malformed or taken; otherwise the monitor gets a new URL and the result page says so. One-off
  windows keep their exact times (the form checks them in UTC, so a clock change cannot turn one around). Then the engine starts the new monitors
  (staggered), windows reload and the public page cache is cleared.
- **Kuma mapping.** `http` and `keyword` monitors (not inverted) → HTTP, `push` → push with a new token, `group`
  → the group name of its children, other types skipped. `maxretries + 1` → failure threshold (1–10), retry
  interval capped by the interval, timeout (default 80 % of the interval) capped by 120 s and the interval,
  `maxredirects = 0` → no redirects, `expiryNotification` → 14-day certificate warning, `active = 0` → paused.
  Notifications: webhook, Discord, ntfy (token or none; user/password skipped), Telegram, SMTP (`smtpSecure` → `tls`,
  else `starttls`, which is then required; To and Cc kept, Bcc dropped since it would become visible;
  `smtpIgnoreTLSError` skipped); others skipped. Twin
  names get ` (2)`, ` (3)`…, so their monitors stay linked to the right one.

## Deployment

- **Image.** `Dockerfile` builds a static musl binary (dependencies in their own layer) and copies it onto
  `gcr.io/distroless/static-debian13`, which has the CA certificates and no shell. Both images are pinned by digest
  (Dependabot proposes updates). `DATABASE_URL` points to the `/data` volume, also the working directory. About 21 MB, under 3 MiB of RAM at rest. amd64 only.
- **Privileges** (`privileges.rs`). The image starts as root, like official images whose entrypoint runs `chown`
  then `gosu`, but without a shell: before the async runtime, any file or socket, the binary gives the database's
  directory, the database and its journals (nothing else) to `PUID:PGID` (default 65532), without following
  symlinks, then drops supplementary groups, sets its gid and uid, and checks that root cannot be regained. A
  bind-mounted directory created by Docker as root thus works as is. Started as another user (`user:` in Compose,
  Kubernetes), it changes nothing. The `healthcheck` subcommand drops root too, without touching files. The directory is
  handed over only when it is dedicated to the database: already owned by `PUID:PGID`, holding the database, or
  empty (`lost+found` aside); `/`, `/etc` and the like are refused.
- **File modes.** The umask is 077 once root is dropped (earlier, directories root creates for the database would
  not be traversable by the user): the database holds the password hash and every channel's secret. Existing
  database files are brought to 0600 at startup, through a handle opened without following symlinks.
- **Compose** (`compose.yaml`). The example drops every capability but `CHOWN`, `SETUID` and `SETGID` (used only
  before root is dropped), sets `no-new-privileges`, a read-only root filesystem (only `/data` is written, backups
  included), and a memory limit.
- **Health.** No shell in the image: `HEALTHCHECK` runs `uptime-monitoring healthcheck`, which sends `GET /health` to
  `BIND_ADDR` (loopback when it is unspecified) and exits 0 on a 200 within 5 s.
- **Logs.** No colour codes unless stdout is a terminal.
- **SQLite memory.** 512 KiB of page cache per connection (5 connections): with 100 monitors and a week of checks,
  about 5 MiB less RSS than SQLite's 2 MiB default, for the same dashboard time.
- **CI** (`.github/workflows/ci.yml`). On every push to `main` and pull request: `cargo fmt --check`, clippy with
  `-D warnings`, tests, and an image build without push. On a `v*` tag, the image is built and pushed to
  `ghcr.io/<owner>/uptime-monitoring` with the version and `major.minor` tags, plus `latest` for a version that is not
  a pre-release. The release fails unless the tag is `v` + the `Cargo.toml` version, so bump it before tagging.
  Actions are pinned by commit.
- **Supply chain** (`.github/workflows/audit.yml`, `deny.toml`, `.github/dependabot.yml`). `cargo deny` checks
  RustSec advisories, licences and sources (crates.io only) on every push, pull request and each Monday. An ignored
  advisory needs its reason in `deny.toml`. Dependabot proposes crate, action and base image updates weekly.

## Tests

```bash
cargo test                                   # unit + integration tests (in-memory SQLite)
cargo clippy --all-targets -- -D warnings
```

Integration tests build the router on an in-memory database (`tests/common/mod.rs`) and call it with
`tower::ServiceExt::oneshot`; no server or network is involved. `test_app()` is already logged in (`get` sends the
session cookie, `post_form` also adds the CSRF token); `app_with_admin()` and `fresh_app()` cover login and first
launch; `test_app_with_engine()` also runs the check engine. Engine, HTTP check and alert tests start a local axum server on
`127.0.0.1:0` as their target or receiver (`Notifier::start_with` shortens the retry delays); `tests/fixtures/cert.der` is a certificate with a known expiry. The `argon2` and `blake2` crates are built optimized in the dev profile so hashing stays fast in tests.
