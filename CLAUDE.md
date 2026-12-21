# Cykliczny Trader · Kar Digital

Claude Code notes for this repository (`remi-cloud/new_projekt`).

This is the **Kar Digital** web app: an educational market-cycle desk served as a single-port WWW app. It is **not** a Next.js site and it does **not** use Tailwind.

## Stack

| Layer | Actual stack |
| --- | --- |
| Frontend | React 19, React Router 7, TypeScript 5.7, Vite 6, Vitest, ESLint, Playwright |
| Styling | Plain CSS in `frontend/src/styles/` (`index.css` is the entry) |
| Backend | Python 3.12, FastAPI, Uvicorn |
| Package manager | **npm** (`frontend/package-lock.json`). There is no root `package.json`. |
| Product URL | `http://127.0.0.1:8080` (FastAPI serves the built SPA from `backend/static`) |

Locked frontend versions from the lockfile: React `19.2.7`, Vite `6.4.6`, TypeScript `5.7.3`, ESLint `10.15.0`, React Router `7.18.5`.

## Layout

```
frontend/     React SPA (Vite). App code lives in frontend/src/
backend/      FastAPI API + static SPA hosting
scripts/      install, build-www, www-up / www-down, audit, Mac helpers
docs/         product and deploy notes
.claude/      Claude Code settings and verification hooks
```

Brand in the UI: **Cykliczny Trader · Kar Digital** with `KarDigitalLogo`.

## Commands

Run these from the repo root unless noted.

```bash
# Install backend venv + frontend npm deps
./scripts/install.sh

# Frontend only
cd frontend && npm ci

# Dev WWW (installs, builds SPA, serves on :8080)
./scripts/dev-up.sh

# Frontend hot reload (proxies /api to :8080)
cd frontend && npm run dev

# Lint
cd frontend && npm run lint

# Typecheck (no dedicated npm script; build also runs tsc -b)
cd frontend && npx tsc --noEmit

# Frontend unit tests
cd frontend && npm test

# Production frontend build
cd frontend && npm run build

# Build SPA and copy it into backend/static
./scripts/build-www.sh

# Start / stop the detached WWW process
./scripts/www-up.sh
./scripts/www-down.sh
```

There is no root `npm run build`. The frontend build is `cd frontend && npm run build`. After frontend changes that should show up on `:8080`, also run `./scripts/build-www.sh`.

## Project rules

- Keep the existing professional look and layout unless explicitly asked to change it.
- Present Kar Digital Ltd as a professional firm. Do not add memes, satire, or unrelated personal content.
- Public contact details: email `contact@kardigital.ltd` only. Do not add personal phone numbers, personal emails, or physical street addresses unless explicitly requested.
- Never commit `.env` files, API keys, tokens, private keys, or other secrets. Local secrets belong in `.env` (gitignored). `.env.example` is the committed template and must stay free of real values.
- Keep changes minimal. Verify with a clean frontend build before finishing. Avoid overengineering.
- Do not redesign pages, routing, or styling unless the task asks for that.

## Verification hooks

Claude Code loads project hooks from `.claude/settings.json`.

- **PreToolUse** runs `.claude/hooks/guard-secrets.sh` before `Write`, `Edit`, `MultiEdit`, `NotebookEdit`, `Bash`, and `PowerShell`. It blocks writes or edits to `.env` / `.env.*` (except `.env.example`), and it blocks obvious secret material such as private keys and API tokens. A deny is returned as PreToolUse `permissionDecision: "deny"`.
- **Stop** runs `.claude/hooks/verify-build.sh` when Claude tries to finish a turn. If frontend files changed and `frontend/node_modules` is present, it runs `npm run lint` and `npm run build`. A failure returns Stop `decision: "block"` so the turn continues until the check is clean. If dependencies are missing, or no frontend files changed, the hook exits 0 and does not interrupt the session.

Hook scripts are POSIX `sh`. They parse hook JSON with Python 3, which this repo already uses.
