#!/usr/bin/env bash
# staging-deploy.sh — GitHub-push deployment for gregtysick-website (branch: staging)
#
# Runs from cPanel cron every 5 minutes on the hosting account (premium316), invoked as:
#     bash /home/beautifulgrowth/deploy-tools/run-staging-deploy.sh
# The provisioned server copy must stay byte-identical to THIS file.
# Source of truth: github.com/gregtysick/gregtysick-website (scripts/staging-deploy.sh).
#
# Hard boundaries (asserted at runtime):
#   * only refs/heads/staging is fetched and deployed
#   * only /home/beautifulgrowth/staging.gregtysick.com/ is written
#   * production /home/beautifulgrowth/gregtysick.com/ is never touched
#
# Status surfaces:
#   * https://staging.gregtysick.com/_deploy-status.json (small JSON, unlinked, robots-blocked)
#   * /home/beautifulgrowth/deploy-tools/state/staging-deploy.log (detailed history)
#
# No credentials required: the repository is public and fetch is unauthenticated.
# Rollback: redeploy the previous commit (restore from Git), or restore
# state/gregtysick-website-staging-site-backup-previous.tgz over the docroot.
set -u

APP="gregtysick-website"
REPO_URL="https://github.com/gregtysick/${APP}.git"
BRANCH="staging"

BASE="/home/beautifulgrowth"
WORK="${BASE}/deploy-tools/${APP}"                    # dedicated single-branch clone
STATE_DIR="${BASE}/deploy-tools/state"
STATE_FILE="${STATE_DIR}/${APP}-${BRANCH}.last-sha"
LOG_FILE="${STATE_DIR}/${APP}-${BRANCH}.log"
SNAP_NEW="${STATE_DIR}/${APP}-${BRANCH}-site-backup-new.tgz"
SNAP_PREV="${STATE_DIR}/${APP}-${BRANCH}-site-backup-previous.tgz"
DEST="${BASE}/staging.gregtysick.com"                 # staging docroot ONLY
STATUS_FILE="${DEST}/_deploy-status.json"
ROBOTS_SRC="${WORK}/deploy/env/${BRANCH}/robots.txt"

# --- locate git (cron PATH is minimal; cPanel bundles git) ----------
GIT_BIN="$(command -v git 2>/dev/null || true)"
[ -z "${GIT_BIN}" ] && GIT_BIN="/usr/local/cpanel/3rdparty/bin/git"
[ -x "${GIT_BIN}" ] || { echo "$(now) FAIL: no git executable" >> "${LOG_FILE}" 2>/dev/null; exit 1; }

now() { date -u +"%Y-%m-%dT%H:%M:%SZ"; }
say() { echo "$(now) $*" >> "${LOG_FILE}" 2>/dev/null; }
write_status() { # $1 result, $2 commit, $3 detail
  printf '{"site":"staging.gregtysick.com","branch":"%s","result":"%s","commit":"%s","detail":"%s","checked_at":"%s"}\n' \
    "${BRANCH}" "$1" "$2" "$3" "$(now)" > "${STATUS_FILE}" 2>/dev/null || true
}
last_sha() { cat "${STATE_FILE}" 2>/dev/null || echo ""; }
fail() { say "FAIL: $*"; write_status "fail" "$(last_sha)" "deploy failed; see server log"; exit 1; }

# --- boundary assertion: branch-to-docroot binding ------------------
if [ "${BRANCH}" != "staging" ] || [ "${DEST}" != "${BASE}/staging.gregtysick.com" ] \
   || case "${REPO_URL}" in "https://github.com/gregtysick/gregtysick-website.git") false;; *) true;; esac
then say "FAIL: boundary assertion (branch/docroot binding) refused"; exit 1
fi

mkdir -p "${STATE_DIR}" || { say "FAIL: cannot create state dir"; exit 1; }
touch "${LOG_FILE}"

# --- single-flight lock (steals only if owner died or >30 min old) ---
LOCKDIR="${STATE_DIR}/${APP}-${BRANCH}.lock"
if mkdir "${LOCKDIR}" 2>/dev/null; then
  echo "$$ $(now)" > "${LOCKDIR}/owner"
else
  OWNER_PID="$(cut -d' ' -f1 "${LOCKDIR}/owner" 2>/dev/null || echo 0)"
  LOCK_AGE=$(( $(date +%s) - $(stat -c %Y "${LOCKDIR}" 2>/dev/null || echo "$(date +%s)") ))
  ALIVE=0
  [ -n "$(command -v ps 2>/dev/null)" ] && [ -n "$("${PS:-ps}" -p "${OWNER_PID}" -o pid= 2>/dev/null)" ] && ALIVE=1
  if [ "${ALIVE}" = "0" ] && [ "${LOCK_AGE}" -gt 1800 ]; then
    rm -rf "${LOCKDIR}"; mkdir "${LOCKDIR}" 2>/dev/null || exit 0
    echo "$$ $(now)" > "${LOCKDIR}/owner"
  else
    exit 0   # a fresh run is already in flight
  fi
fi
trap 'rm -rf "${LOCKDIR}"' EXIT

# --- check remote ----------------------------------------------------
NEW_SHA="$(timeout 60 "${GIT_BIN}" ls-remote "${REPO_URL}" "refs/heads/${BRANCH}" 2>>"${LOG_FILE}" | cut -f1 || true)"
[ -n "${NEW_SHA}" ] || fail "could not read refs/heads/${BRANCH} from ${REPO_URL}"

LAST="$(last_sha)"
if [ "${NEW_SHA}" = "${LAST}" ]; then
  write_status "ok" "${NEW_SHA}" "up to date"
  exit 0
fi
say "change detected: ${LAST:-none} -> ${NEW_SHA}"

# --- refresh the dedicated clone --------------------------------------
if [ ! -d "${WORK}/.git" ]; then
  rm -rf "${WORK}.tmp"
  timeout 120 "${GIT_BIN}" clone --branch "${BRANCH}" --single-branch "${REPO_URL}" "${WORK}.tmp" >>"${LOG_FILE}" 2>&1 \
    || fail "clone failed"
  rm -rf "${WORK}" && mv "${WORK}.tmp" "${WORK}" || fail "clone swap failed"
fi
"${GIT_BIN}" -C "${WORK}" fetch origin "${BRANCH}" >>"${LOG_FILE}" 2>&1 || fail "fetch failed"
"${GIT_BIN}" -C "${WORK}" reset --hard FETCH_HEAD >>"${LOG_FILE}" 2>&1 || fail "reset failed"
HEAD_SHA="$("${GIT_BIN}" -C "${WORK}" rev-parse HEAD 2>>"${LOG_FILE}")" || fail "rev-parse failed"
[ "${HEAD_SHA}" = "${NEW_SHA}" ] || fail "local HEAD ${HEAD_SHA} != remote ${NEW_SHA}"

# --- sanity: required intended content present -------------------------
[ -f "${WORK}/site/index.html" ]       || fail "site/index.html missing in ${HEAD_SHA}"
[ -f "${WORK}/site/contact/index.html" ] || fail "site/contact/index.html missing in ${HEAD_SHA}"
[ -f "${WORK}/scripts/staging-deploy.sh" ] || say "note: deploy script absent in commit"

# --- snapshot previous deployed tree (kept one generation deep) --------
tar -czf "${SNAP_NEW}" -C "${DEST}" \
    --exclude='cartographers-desk' --exclude='.well-known' --exclude='cgi-bin' \
    --exclude='_deploy-status.json' --exclude='robots.txt' --exclude='.htaccess' . 2>>"${LOG_FILE}" \
  && mv -f "${SNAP_NEW}" "${SNAP_PREV}" && say "previous site snapshot saved" \
  || say "warn: previous-site snapshot skipped (non-fatal)"

# --- deploy: copy only, never delete, only inside staging docroot ------
cp -R "${WORK}/site/." "${DEST}/" 2>>"${LOG_FILE}" || fail "site copy failed"
if [ -f "${ROBOTS_SRC}" ]; then
  cp "${ROBOTS_SRC}" "${DEST}/robots.txt" 2>>"${LOG_FILE}" || fail "robots.txt overlay failed"
else
  say "warn: no robots.txt overlay for this environment"
fi
HTACCESS_SRC="${WORK}/deploy/env/${BRANCH}/.htaccess"
if [ -f "${HTACCESS_SRC}" ]; then
  cp "${HTACCESS_SRC}" "${DEST}/.htaccess" 2>>"${LOG_FILE}" || fail "X-Robots-Tag htaccess overlay failed"
fi

echo "${HEAD_SHA}" > "${STATE_FILE}"
say "DEPLOYED ${HEAD_SHA} -> ${DEST}"
write_status "ok" "${HEAD_SHA}" "deployed"
exit 0
