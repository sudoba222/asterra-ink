# ASTERRA DevOps

How ASTERRA runs on a server, and what to do when something is wrong. First-time setup and auto-deploy are in `README.md`; app code is described in `frontend/README.md` and `backend/README.md`.

```
              DNS: SITE_DOMAIN, www, api  →  server IP
                              │
Browser ──HTTPS──▶  ┌─────────┴──────────────────────────────────────────┐
                    │ caddy  (ports 80/443, automatic Let's Encrypt)       │
                    │   SITE_DOMAIN      → web:3000  (Next.js)             │
                    │   www.SITE_DOMAIN  → redirect to SITE_DOMAIN         │
                    │   api.SITE_DOMAIN  → api:8000  (FastAPI)             │
                    └──────────────────────────────────────────────────────┘
                       web ──▶ NASA POWER, GIBS, HLS, SMAP, Open-Meteo, …
                       web ──▶ api (http://api:8000, internal) ──▶ Copernicus, NASA Earthdata
```

## How a change goes live

1. Open a pull request. **ci** runs: backend lint + tests, frontend lint + typecheck + tests + build, compose check. Don't merge a red ❌.
2. Merge into `main`. If auto-deploy is set up (README; first replace `.github/workflows/deploy.yml` with `deploy/deploy.yml`), **deploy** connects to the server, runs `asterra-deploy` (`git pull`, `docker compose up -d --build`, remove old images) and, if `SITE_DOMAIN` is set as a variable, checks that the site and API health answer. Without `DEPLOY_HOST` the job is skipped.
3. The change is live 1–3 minutes later; the site can show a 502 for a few seconds while containers restart.

Deploy again by hand: **Actions → deploy → Run workflow**, or `asterra-deploy` on the server.

## Settings and secrets

| Where | What | Note |
|---|---|---|
| `.env` (repo root, server only) | `SITE_DOMAIN` | used by Caddy; copy `.env.example` |
| `backend/.env` (server only, `chmod 600`) | environment, CORS, Copernicus ID + secret, Earthdata token, limits | copy `backend/.env.example`; never commit |
| GitHub → Actions secrets | `DEPLOY_SSH_KEY` | private key that may only run the deploy script |
| GitHub → Actions variables | `DEPLOY_HOST`, `DEPLOY_KNOWN_HOSTS`, `SITE_DOMAIN`, `DEPLOY_USER` | not secret |

The **Earthdata token expires every 60 days**. When it does, slope and water trend answer `EARTHDATA_AUTH_FAILED`: generate a new token, put it in `backend/.env`, run `docker compose up -d api`.

## On the server

Always `cd /opt/asterra` first.

| Task | Command |
|---|---|
| What is running | `docker compose ps` |
| Logs (web / api / caddy) | `docker compose logs --tail 50 api` |
| Follow logs live | `docker compose logs -f web` (Ctrl+C to stop) |
| Restart one part | `docker compose restart web` |
| Apply a changed `backend/.env` | `docker compose up -d api` |
| Deploy by hand | `asterra-deploy` (or `git pull && docker compose up -d --build`) |
| API health | `curl -s https://api.$(grep SITE_DOMAIN .env | cut -d= -f2)/api/v1/health` |
| Memory and disk | `free -h` and `df -h /` |
| Container CPU and memory | `docker stats --no-stream` |

Docker volumes: `api_cache` (downloaded NASA/Copernicus answers, NASADEM tiles and the GRACE file; safe to delete, it refills) and `caddy_data` (HTTPS certificates; deleting it forces new ones).

## When something is wrong

| Symptom | Look at | Usual cause / fix |
|---|---|---|
| Site shows 502 | `docker compose ps`, `docker compose logs --tail 50 web` | a container is restarting or crashed; wait 10 s, or `docker compose up -d` |
| Site only answers on `localhost`, no HTTPS for your domain | the repo root | `SITE_DOMAIN` not set: `cp .env.example .env`, set your domain, `docker compose up -d caddy` |
| HTTPS error / no certificate | `docker compose logs caddy \| grep -i certificate` | DNS for `@`, `www` or `api` doesn't point to the server yet, or ports 80/443 are closed |
| Health shows `"copernicus": "missing"` or `"earthdata": "missing"` | `backend/.env` | keys not set; add them, then `docker compose up -d api` |
| NDVI answers `COPERNICUS_AUTH_FAILED` | Copernicus dashboard | OAuth client deleted or expired, or secret copied wrong; create a new one |
| Slope / water answer `EARTHDATA_AUTH_FAILED` | Earthdata profile | token expired (60 days), or "PO.DAAC Cumulus OPS" not approved |
| NDVI answers `COPERNICUS_BUSY` | Copernicus dashboard → usage | free monthly quota used up; wait, answers already cached still work |
| deploy run red at "Deploy over SSH" | the Actions log | `Permission denied`: key not in `authorized_keys` or wrong secret; host key error: update `DEPLOY_KNOWN_HOSTS` |
| deploy run red at "git pull" | the Actions log | files were edited on the server; `git status` there and undo local changes |
| Build killed / very slow | `free -h` | not enough memory; add the 2 GB swap from the README |
| Disk full | `df -h /` | `docker system prune -f` (never `-a --volumes`: that deletes the cache and certificates) |

## Security

- Open only ports 22, 80 and 443 in the cloud firewall. Don't rely on `ufw`: Docker bypasses it.
- Use SSH keys only; turn off password login (`PasswordAuthentication no`).
- Only Caddy is reachable from outside; `web` and `api` are on the internal Docker network.
- Keys live only in `backend/.env` on the server; the browser never sees them.
