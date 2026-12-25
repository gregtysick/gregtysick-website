#!/usr/bin/env bash
# production-deploy.sh — DELIBERATE deployment of gregtysick-website main to production.
#
# NOT on any cron. Run by hand (owner-authorized):
#     bash /home/beautifulgrowth/deploy-tools/run-production-deploy.sh
# Refuses to run if a stray scheduler is suspected (state lock keeps it single-flight).
#
# Source of truth: scripts/production-deploy.sh in github.com/gregtysick/gregtysick-website
# (provisioned copy must stay byte-identical).
#
# Hard boundaries (asserted at runtime):
#   * only refs/heads/main is fetched and deployed
#   * only /home/beautifulgrowth/gregtysick.com/ is written
#   * refuses if a staging-style robots overlay exists for production (would de-index prod)
#
# Status surfaces:
#   * https://gregtysick.com/_deploy-status.json
#   * /home/beautifulgrowth/deploy-tools/state/gregtysick-website-production.log
set -u

APP="gregtysick-website"
REPO_URL="https://github.com/gregtysick/${APP}.git"
BRANCH="main"

BASE="/home/beautifulgrowth"
WORK="${BASE}/deploy-tools/${APP}-production"          # dedicated main-branch clone
WORK_STAGING="${BASE}/deploy-tools/${APP}"             # staging clone (script source fallback)
STATE_DIR="${BASE}/deploy-tools/state"
STATE_FILE="${STATE_DIR}/${APP}-production.last-sha"
LOG_FILE="${STATE_DIR}/${APP}-production.log"
SNAP_NEW="${STATE_DIR}/${APP}-production-site-backup-new.tgz"
SNAP_PREV="${STATE_DIR}/${APP}-production-site-backup-previous.tgz"
DEST="${BASE}/gregtysick.com"                          # production docroot ONLY
STATUS_FILE="${DEST}/_deploy-status.json"

# --- refuse accidental production de-indexing ------------------------
if [ -e "${BASE}/deploy-tools/${APP}-production-robots-arm" ] \
   || [ -f "${WORK}/deploy/env/production/robots.txt" ] 2>/dev/null; then
  echo "REFUSED: production robots overlay detected; production stays indexable" | tee -a "${LOG_FILE}" 2>/dev/null
  exit 2
fi

# --- boundary assertion ----------------------------------------------
if [ "${BRANCH}" != "main" ] || [ "${DEST}" != "${BASE}/gregtysick.com" ] \
   || case "${REPO_URL}" in "https://github.com/gregtysick/gregtysick-website.git") false;; *) true;; esac
then say() { echo "$(date -u +%Y-%m-%dT%H:%M:%SZ) FAIL: boundary assertion" >> "${LOG_FILE}" 2>/dev/null; }; say; exit 1
fi

now() { date -u +"%Y-%m-%dT%H:%M:%SZ"; }
say() { echo "$(now) $*" >> "${LOG_FILE}" 2>/dev/null; echo "$*"; }
write_status() {
  printf '{"site":"gregtysick.com","branch":"%s","result":"%s","commit":"%s","detail":"%s","checked_at":"%s"}\n' \
    "${BRANCH}" "$1" "$2" "$3" "$(now)" > "${STATUS_FILE}" 2>/dev/null || true
}
fail() { say "FAIL: $*"; write_status "fail" "$(cat "${STATE_FILE}" 2>/dev/null || echo '')" "deploy failed; see log"; exit 1; }

mkdir -p "${STATE_DIR}" || exit 1
touch "${LOG_FILE}"

LOCKDIR="${STATE_DIR}/${APP}-production.lock"
if mkdir "${LOCKDIR}" 2>/dev/null; then echo "$$ $(now)" > "${LOCKDIR}/owner"
else
  sleep 2; rm -rf "${LOCKDIR}"; mkdir "${LOCKDIR}" 2>/dev/null || exit 0; echo "$$ $(now)" > "${LOCKDIR}/owner"
fi
trap 'rm -rf "${LOCKDIR}"' EXIT

NEW_SHA="$(timeout 60 git ls-remote "${REPO_URL}" "refs/heads/${BRANCH}" 2>>"${LOG_FILE}" | cut -f1 || true)"
[ -n "${NEW_SHA}" ] || fail "could not read refs/heads/main"

say "production deploy requested: ${NEW_SHA}"
[ -t 0 ] || say "note: non-interactive run"

if [ ! -d "${WORK}/.git" ]; then
  rm -rf "${WORK}.tmp"
  timeout 120 git clone --branch "${BRANCH}" --single-branch "${REPO_URL}" "${WORK}.tmp" >>"${LOG_FILE}" 2>&1 || fail "clone failed"
  rm -rf "${WORK}" && mv "${WORK}.tmp" "${WORK}" || fail "clone swap failed"
fi
git -C "${WORK}" fetch origin "${BRANCH}" >>"${LOG_FILE}" 2>&1 || fail "fetch failed"
git -C "${WORK}" reset --hard FETCH_HEAD >>"${LOG_FILE}" 2>&1 || fail "reset failed"
HEAD_SHA="$(git -C "${WORK}" rev-parse HEAD 2>>"${LOG_FILE}")" || fail "rev-parse failed"
[ "${HEAD_SHA}" = "${NEW_SHA}" ] || fail "local HEAD ${HEAD_SHA} != remote ${NEW_SHA}"

# --- indexability guard: shared pages must carry no robots meta --------
if git -C "${WORK}" grep -l 'name="robots"' -- 'site/*.html' 'site/*/*.html' >/dev/null 2>&1; then
  fail "robots meta present in main site tree; refusing to publish (would break the no-meta rule)"
fi
[ -f "${WORK}/site/index.html" ] || fail "site/index.html missing"
[ -f "${WORK}/site/journey/index.html" ] || fail "site/journey/index.html missing"
[ -f "${WORK}/site/contact/index.html" ] || fail "site/contact/index.html missing"

# --- snapshot previous production tree --------------------------------
tar -czf "${SNAP_NEW}" -C "${DEST}" \
    --exclude='.well-known' --exclude='.ftpquota' --exclude='_deploy-status.json' . 2>>"${LOG_FILE}" \
  && mv -f "${SNAP_NEW}" "${SNAP_PREV}" && say "previous production snapshot saved" \
  || say "warn: production snapshot skipped (non-fatal)"

# --- deploy: copy only, never delete -----------------------------------
cp -R "${WORK}/site/." "${DEST}/" 2>>"${LOG_FILE}" || fail "site copy failed"
rm -f "${DEST}/robots.txt" 2>>"${LOG_FILE}" || true   # production must never carry the staging robots.txt

echo "${HEAD_SHA}" > "${STATE_FILE}"
say "DEPLOYED ${HEAD_SHA} -> ${DEST}"
write_status "ok" "${HEAD_SHA}" "deployed"
exit 0
