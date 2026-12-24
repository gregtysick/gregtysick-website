# gregtysick-website

Canonical repository for Greg Tysick's personal website.

## Current architecture

The project is one integrated website, not separate animated and static sites.

- **Production:** `https://gregtysick.com` — branch `main`; do not modify/deploy without explicit production approval.
- **Staging/review:** `https://staging.gregtysick.com` — branch `staging`.
- **Compact profile site:** `https://greg.tysick.com` — separate existing site and not replaced by staging work in this branch.

## Staging site structure

`staging` is the active development branch.

- `/` — static homepage (`Greg Tysick | Systems, Operations & AI`, interim owner-approved layout from 2026-12-23)
- `/journey/` — animated Journey (`From Ledgers to Agents`), linked from the homepage and navigation
- `/experience/` — conventional/static professional experience layer
- `/projects/` — conventional/static projects layer
- `/writing/` — conventional/static writing layer
- `/about/` — conventional/static about layer
- LinkedIn — external professional profile
- GitHub — external project/profile evidence
- Contact — direct contact action (a dedicated static contact page may be added during cleanup)

The persistent navigation is intentionally visible above the Journey so visitors can leave the animation immediately and reach factual professional information.

Core rule:

> The journey explains the arc. The conventional pages prove it.

## Public deployable surface

Only `site/` is deployed.

- `site/index.html` — static homepage and persistent navigation
- `site/journey/index.html` — animated Journey page (`From Ledgers to Agents`)
- `site/map.config.js` — Greg-specific six-chapter Journey configuration
- `site/assets/` — public Journey/static-site assets
- `site/experience/`, `site/projects/`, `site/writing/`, `site/about/` — conventional pages
- `site/styles/` — shared conventional-page styling

## Staging deployment (automated)

Pushing `staging` deploys automatically:

1. Commit and push to `staging` on `github.com/gregtysick/gregtysick-website`.
2. A cPanel cron on the hosting account runs every 5 minutes: `scripts/staging-deploy.sh`
   fetches `refs/heads/staging` and copies `site/*` to `/home/beautifulgrowth/staging.gregtysick.com/`
   (plus the staging `deploy/env/staging/robots.txt` overlay). No credentials; no force-push needed.
3. Verify the result at `https://staging.gregtysick.com/_deploy-status.json` — it reports the
   deployed commit, result and check time. Detailed history: server log
   `/home/beautifulgrowth/deploy-tools/state/gregtysick-website-staging.log`.

The script is branch/destination-bound: only branch `staging` ever writes to the staging
docroot; production `main` and `/home/beautifulgrowth/gregtysick.com/` are outside its boundary.
Rollback: redeploy the previous commit from Git, or restore
`deploy-tools/state/gregtysick-website-staging-site-backup-previous.tgz` over the docroot.

`staging/.cpanel.yml` remains as a manual fallback (copies `site/*` to the staging docroot
from a verified branch-`staging` cPanel checkout). If `scripts/staging-deploy.sh` changes
in the repo, re-provision the server copy at `/home/beautifulgrowth/deploy-tools/run-staging-deploy.sh`
to keep them byte-identical.

See `docs/deployment.md` for full notes, including the 2026-12-24 UTF-8 corruption lesson.

## Current execution priority

1. Keep the complete rough integrated structure working on staging.
2. Replace remaining placeholder traveler/demo assets with the approved Practical Engineer Beaver assets.
3. Develop/tune Greg-specific scenery, movement, scale, grounding, pacing and mobile composition.
4. Preserve the conventional pages and navigation while visual work proceeds.
5. Refine content after the visual experience is convincing.

## Repository cleanup boundary

Historical prototypes, placeholder Cartographer assets, legacy `/details/` material and unused source files should be reviewed before deletion. Do not remove anything merely because it appears old until its replacement is confirmed in `staging` and the prior production sites are safely archived in the Managed Folder.
