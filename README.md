# ASTERRA

Crop-rotation advice from NASA Earth data. A farmer draws a field on a 3D globe, answers a few questions and gets three 3-season rotation plans (as now, water-saving, soil-health), each with its reasons, evidence and data sources. Built by team Sputnik-1 for NASA Space Apps 2026, challenge "Field Shift: Adapting Farms with NASA Data".

| Folder / file | What |
|---|---|
| `frontend/` | Next.js website (3D globe, field dashboard, rotation plans, PDF report). Most NASA data is read here, by server routes in `frontend/app/api/`. |
| `backend/` | Python FastAPI service for the data that needs keys: Copernicus Sentinel-2 NDVI, NASA NASADEM slope, NASA GRACE water trend. See `backend/README.md`. |
| `docker-compose.yml` | Three containers: `web` (Next.js), `api` (FastAPI), `caddy` (HTTPS) |
| `Caddyfile` | Serves `SITE_DOMAIN`, `www.SITE_DOMAIN` (redirect) and `api.SITE_DOMAIN` |
| `deploy/asterra-deploy.sh` | Server script: `git pull` + rebuild. Used by auto-deploy |
| `deploy/deploy.yml` | The new auto-deploy workflow, to copy into `.github/workflows/` (see Auto-deploy) |
| `DEVOPS.md` | Day-to-day operations: logs, restarts, troubleshooting |

## Run it on your computer

Needs Node 22 and [uv](https://docs.astral.sh/uv/) (Python 3.12).

```bash
# backend (optional: only needed for NDVI history, slope and water trend)
cd backend
cp .env.example .env          # add your keys, see "Keys" below
uv sync
uv run uvicorn app.main:app --reload     # http://localhost:8000/api/v1/docs

# frontend, in a second terminal
cd frontend                   # talks to the backend at http://localhost:8000 by default
npm ci
npm run dev                   # http://localhost:3000
```

Checks (the same as CI): `uv run ruff check . && uv run pytest -q` in `backend/`; `npm run lint && npm run typecheck && npm test && npm run build` in `frontend/`.

## Deploy on a server

**Server:** Ubuntu 24.04, 2 vCPU, 4 GB RAM, 20 GB disk or more, ports 22, 80 and 443 open. The built containers take about 3–5 GB.
**Domain:** one you control. Create three DNS **A records** pointing to the server's IP: `@`, `www` and `api`.

On the server, as root:

```bash
# 1. Docker, git, and 2 GB swap (building the website needs the memory)
apt update && apt install -y docker.io docker-compose-v2 docker-buildx git
fallocate -l 2G /swapfile && chmod 600 /swapfile && mkswap /swapfile && swapon /swapfile && echo '/swapfile none swap sw 0 0' >> /etc/fstab

# 2. The code
git clone https://github.com/sudoba222/asterra-ink.git /opt/asterra
cd /opt/asterra

# 3. Your domain
cp .env.example .env && nano .env              # SITE_DOMAIN=yourdomain.com

# 4. Backend settings and keys (never commit this file)
cp backend/.env.example backend/.env && chmod 600 backend/.env && nano backend/.env
#    ASTERRA_ENVIRONMENT=prod
#    ASTERRA_CORS_ORIGINS=["https://yourdomain.com"]
#    ASTERRA_COPERNICUS_CLIENT_ID / ASTERRA_COPERNICUS_CLIENT_SECRET / ASTERRA_EARTHDATA_TOKEN  (see "Keys")

# 5. Start (first build takes 5–10 minutes)
docker compose up -d --build
```

Check: `https://yourdomain.com` opens the site, and `https://api.yourdomain.com/api/v1/health` shows `"copernicus": "configured"` and `"earthdata": "configured"`. Caddy gets the HTTPS certificates by itself once DNS points to the server.

To update later: `cd /opt/asterra && git pull && docker compose up -d --build`, or set up auto-deploy below.

## Keys

The site works without keys; only the Sentinel-2 NDVI history, the slope / erosion risk and the GRACE water trend then answer "not configured". Keys go **only** in the server's `backend/.env`, never in git or in the frontend.

| Setting | Where to get it |
|---|---|
| `ASTERRA_COPERNICUS_CLIENT_ID`, `ASTERRA_COPERNICUS_CLIENT_SECRET` | Free account at [dataspace.copernicus.eu](https://dataspace.copernicus.eu/), then [Sentinel Hub dashboard](https://shapps.dataspace.copernicus.eu/dashboard/) → User settings → OAuth clients → Create (not "SPA"). The secret is shown only once. |
| `ASTERRA_EARTHDATA_TOKEN` | Free account at [urs.earthdata.nasa.gov](https://urs.earthdata.nasa.gov/) → Generate Token. **Expires after 60 days.** Also open Applications → Authorized Apps → Approve More Applications and approve **PO.DAAC Cumulus OPS**, otherwise GRACE answers 401. |

After changing `backend/.env`: `docker compose up -d api`.

## Auto-deploy (optional)

Every push to `main` can update the server through GitHub Actions.

**One-time step first:** the workflow in `.github/workflows/deploy.yml` still points at the old, deleted server, so every merge shows a failed deploy. Replace it with `deploy/deploy.yml`: on the GitHub website open `.github/workflows/deploy.yml` → pencil icon → paste the contents of `deploy/deploy.yml` → Commit. The new workflow is skipped until `DEPLOY_HOST` is set, so merges stay green without a server.

1. On the server, install the deploy script:
   ```bash
   install -m 755 /opt/asterra/deploy/asterra-deploy.sh /usr/local/bin/asterra-deploy
   ```
2. On your computer, make a key just for deploys:
   ```bash
   ssh-keygen -t ed25519 -f asterra_deploy -N "" -C github-actions-deploy
   ```
3. On the server, allow that key to run **only** the deploy script: add one line to `/root/.ssh/authorized_keys`:
   ```
   command="/usr/local/bin/asterra-deploy",restrict ssh-ed25519 AAAA…(contents of asterra_deploy.pub)
   ```
4. In GitHub → Settings → Secrets and variables → Actions:
   - **Secret** `DEPLOY_SSH_KEY`: the private key, as one line: `base64 < asterra_deploy | tr -d '\n'`
   - **Variable** `DEPLOY_HOST`: the server IP
   - **Variable** `DEPLOY_KNOWN_HOSTS`: the output of `ssh-keyscan -t ed25519 <server IP>`
   - **Variable** `SITE_DOMAIN` (optional): your domain, so the workflow checks the site answers after a deploy
   - **Variable** `DEPLOY_USER` (optional): if not `root`
5. Delete the key files from your computer, then Actions → deploy → Run workflow to test.

## Data

NASA: POWER, SMAP L4, MODIS NDVI, HLS (Landsat + Sentinel-2), NASADEM (SRTM), GRACE/GRACE-FO, GIBS. Others: Copernicus Sentinel-2, ESA WorldCover, FAO ECOCROP, OpenStreetMap, Open-Meteo, Esri World Imagery, geoBoundaries, GeoNames. Details and rules: `frontend/docs/DATA_SOURCES.md` and `backend/README.md`.

Parts of the code were written with the help of Claude Code (AI coding assistant); those commits are marked `Co-Authored-By: Claude`. The app itself uses no AI: advice comes from documented rules.
