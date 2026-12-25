# Deployment Notes

## Public surface

Only files under `site/` are deployable.

## Branch/domain boundaries

### Production

- Domain: `https://gregtysick.com`
- Branch: `main`
- Document root: `/home/beautifulgrowth/gregtysick.com/`
- Do not merge/deploy production without explicit production approval.

### Staging

- Domain: `https://staging.gregtysick.com`
- Branch: `staging`
- Document root: `/home/beautifulgrowth/staging.gregtysick.com/`
- This is the active review/development surface for the integrated Journey + conventional professional site.

### Separate compact profile

`https://greg.tysick.com` remains a separate compact profile/business-card site. It is not the deployment target of this repository branch.

## Automated staging deployment (2026-12-24)

`scripts/staging-deploy.sh` runs from cPanel cron every 5 minutes:

1. `git ls-remote` reads the current `refs/heads/staging` SHA from GitHub (public, unauthenticated).
2. If the state file (`/home/beautifulgrowth/deploy-tools/state/gregtysick-website-staging.last-sha`)
   already matches, it exits quietly after refreshing `_deploy-status.json`.
3. Otherwise it refreshes a dedicated single-branch clone `/home/beautifulgrowth/deploy-tools/gregtysick-website`,
   `reset --hard` to the remote SHA (guarded: local HEAD must equal the remote SHA),
   snapshots the previously deployed `site` tree to
   `state/gregtysick-website-staging-site-backup-previous.tgz` (one generation deep),
   then copies `site/*` into the staging docroot and applies the `deploy/env/staging/robots.txt`
   overlay. It never deletes files inside the docroot (the legacy `cartographers-desk/`,
   `content/`, `src/`, `cgi-bin/` and `.well-known/` directories stay untouched) and never
   writes outside the staging docroot.

### Staging protections (no per-page robots metas anywhere)

Shared pages carry **no** robots meta. Staging is kept out of search engines by two
deploy-time overlays only (both installed/updated by `scripts/staging-deploy.sh`):

- `staging.gregtysick.com/robots.txt` — `Disallow: /` (from `deploy/env/staging/robots.txt`)
- `staging.gregtysick.com/.htaccess` — `X-Robots-Tag: noindex, nofollow` header (from `deploy/env/staging/.htaccess`)

Production therefore ships with **no** robots meta, **no** robots.txt and **no**
X-Robots-Tag header — indexable by default. The only remaining branch difference in the
repository is `.cpanel.yml` (per-environment deploy destination).

### Verification and failure visibility

- `https://staging.gregtysick.com/_deploy-status.json` — `result`, `commit`, `detail`, `checked_at`.
- `/home/beautifulgrowth/deploy-tools/state/gregtysick-website-staging.log` — every run, change detection,
  failures with reasons, deployed SHAs.
- A failed run writes `result:"fail"` to the status file without touching site files.

### History/lesson (2026-12-23 deploy)

The 2026-12-23 manual deploy used MCP `fs_read` → text transform → `fs_write` roundtrips, which
corrupted UTF-8 punctuation (`—`, `·`, `’`, `─`) on `about/`, `experience/`, `writing/` and the
Journey page (latin-1/UTF-8 roundtrip). Fixed on 2026-12-24 by restoring clean content from Git
and deploying through the automated pipeline. Never edit hosted site content via text
roundtrips; change the repository instead.

### Manual fallback

`staging/.cpanel.yml` still supports a cPanel Git checkout deploy (branch must be `staging`,
target `/home/beautifulgrowth/staging.gregtysick.com/`). The historical cPanel checkout at
`~/gregtysick-website` had gone stale (2026-11-09) despite API success — always verify served
bytes instead of trusting a success response.

## Staging deploy flow (manual fallback)

1. In cPanel Git Version Control, use a separate checkout of `gregtysick/gregtysick-website` for staging.
2. Verify that checkout is on `staging`.
3. Pull/update from the GitHub remote.
4. Confirm the intended remote HEAD SHA.
5. Deploy HEAD. The branch `.cpanel.yml` copies `site/*` to `/home/beautifulgrowth/staging.gregtysick.com/`.
6. Verify `/` opens into the animated Journey and that the persistent navigation reaches Experience, Projects, Writing, About, LinkedIn, GitHub and Contact.
7. Smoke-test desktop and phone.
8. Explicitly confirm production `gregtysick.com` remains unchanged.

## Safety/recovery rule

Before aggressive repository cleanup or any future production cutover, confirm current snapshots of both existing public sites (`gregtysick.com` and `greg.tysick.com`) are archived in the Greg Tysick Personal Site Managed Folder under `Previous Site Versions`.

Do not publish repository documentation outside `site/`.
