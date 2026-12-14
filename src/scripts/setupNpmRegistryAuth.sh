#! /usr/bin/env bash
# Configures ~/.npmrc (or NPMRC_PATH) for npmjs and/or GitHub Packages per ADR 0034.
# Dual-registry: only the given scope (default @chiubaka) is mapped to GitHub Packages;
# the default registry remains registry.npmjs.org for public packages.
set -euo pipefail

registry_backend=${REGISTRY_BACKEND:-npmjs}
owner=${NPM_OWNER:-chiubaka}
npmrc_path=${NPMRC_PATH:-"$HOME/.npmrc"}

if [[ "${npmrc_path:0:1}" == '~' ]]; then
  npmrc_path="${npmrc_path/#\~/$HOME}"
fi

if [[ "${ALWAYS_AUTH:-}" == "true" ]] || [[ "${ALWAYS_AUTH:-}" == "1" ]]; then
  always_auth=true
elif [[ "${ALWAYS_AUTH:-}" == "false" ]] || [[ "${ALWAYS_AUTH:-}" == "0" ]]; then
  always_auth=false
else
  if [[ "$registry_backend" == "github-packages" ]]; then
    always_auth=true
  else
    always_auth=false
  fi
fi

# True when a dedicated packages credential the resolver can select for this access
# mode is set (preferred or deprecated). Install must not count WRITE-only envs.
github_packages_env_set() {
  local access_lower=$1
  if [[ "$access_lower" == "publish" ]]; then
    [[ -n "${GITHUB_WRITE_PACKAGES_TOKEN:-}" ||
      -n "${GITHUB_READ_PACKAGES_TOKEN:-}" ||
      -n "${GITHUB_PACKAGES_READ_TOKEN:-}" ||
      -n "${GITHUB_PACKAGES_TOKEN:-}" ]]
  else
    [[ -n "${GITHUB_READ_PACKAGES_TOKEN:-}" ||
      -n "${GITHUB_PACKAGES_READ_TOKEN:-}" ||
      -n "${GITHUB_PACKAGES_TOKEN:-}" ]]
  fi
}

# Install (read): GITHUB_READ_PACKAGES_TOKEN, then deprecated read/catch-all aliases, then
# legacy GITHUB_TOKEN. Publish: GITHUB_WRITE_PACKAGES_TOKEN first so a read-only install
# token does not poison the npmrc used for publish.
resolve_github_packages_token() {
  local access_lower=$1
  if [[ "$access_lower" == "publish" ]]; then
    printf '%s' "${GITHUB_WRITE_PACKAGES_TOKEN:-${GITHUB_PACKAGES_TOKEN:-${GITHUB_TOKEN:-${GITHUB_READ_PACKAGES_TOKEN:-${GITHUB_PACKAGES_READ_TOKEN:-}}}}}"
  else
    printf '%s' "${GITHUB_READ_PACKAGES_TOKEN:-${GITHUB_PACKAGES_READ_TOKEN:-${GITHUB_PACKAGES_TOKEN:-${GITHUB_TOKEN:-}}}}"
  fi
}

case "$registry_backend" in
  npmjs)
    if [[ -n "${NPM_TOKEN:-}" ]]; then
      {
        echo "//registry.npmjs.org/:_authToken=${NPM_TOKEN}"
        if [[ "$always_auth" == "true" ]]; then
          echo "//registry.npmjs.org/:always-auth=true"
        fi
      } >>"$npmrc_path"
    else
      registry_access=${REGISTRY_ACCESS:-publish}
      access_lower=$(printf '%s' "$registry_access" | tr '[:upper:]' '[:lower:]')
      if [[ "$access_lower" == "read" ]]; then
        echo "setupNpmRegistryAuth: NPM_TOKEN unset; skipping npmjs auth lines (public registry install)." >&2
      else
        echo "setupNpmRegistryAuth: NPM_TOKEN must be set when registry-backend is npmjs (or use registry-access read for tokenless public installs)." >&2
        exit 1
      fi
    fi
    ;;
  github-packages)
    registry_access=${REGISTRY_ACCESS:-read}
    access_lower=$(printf '%s' "$registry_access" | tr '[:upper:]' '[:lower:]')
    packages_token=$(resolve_github_packages_token "$access_lower")
    if [[ -z "$packages_token" ]]; then
      echo "setupNpmRegistryAuth: GITHUB_READ_PACKAGES_TOKEN (install) or GITHUB_WRITE_PACKAGES_TOKEN (publish) must be set when registry-backend is github-packages." >&2
      echo "Deprecated fallbacks: GITHUB_PACKAGES_READ_TOKEN, GITHUB_PACKAGES_TOKEN; legacy: GITHUB_TOKEN." >&2
      echo "Grant read:packages for install-only jobs; add write:packages (and repo scope as needed) for publishing." >&2
      echo "GitHub App installation tokens (ghs_…) are not a packages credential; mint after install or preserve the pre-mint token as GITHUB_READ_PACKAGES_TOKEN." >&2
      exit 1
    fi
    if [[ "$packages_token" == ghs_* ]] && ! github_packages_env_set "$access_lower"; then
      echo "setupNpmRegistryAuth: GITHUB_TOKEN is a GitHub App installation token (ghs_…), which cannot download private packages owned by another org." >&2
      echo "Provide GITHUB_READ_PACKAGES_TOKEN (e.g. github-packages-read context) or GITHUB_WRITE_PACKAGES_TOKEN for publish; deprecated/legacy fallbacks remain. Prefer minting after install." >&2
      exit 1
    fi
    {
      echo "@${owner}:registry=https://npm.pkg.github.com"
      echo "//npm.pkg.github.com/:_authToken=${packages_token}"
      if [[ "$always_auth" == "true" ]]; then
        echo "//npm.pkg.github.com/:always-auth=true"
      fi
    } >>"$npmrc_path"
    ;;
  *)
    echo "setupNpmRegistryAuth: unknown REGISTRY_BACKEND: ${registry_backend}" >&2
    exit 1
    ;;
esac
