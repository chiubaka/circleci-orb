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

# Install (read): GITHUB_READ_PACKAGES_TOKEN, then legacy GITHUB_TOKEN.
# Publish: GITHUB_WRITE_PACKAGES_TOKEN first so a read-only install token does not
# poison the npmrc used for publish; then GITHUB_TOKEN; then GITHUB_READ_PACKAGES_TOKEN.
# Sets packages_token and packages_token_source (read|write|github_token).
resolve_github_packages_token() {
  local access_lower=$1
  packages_token=
  packages_token_source=

  if [[ "$access_lower" == "publish" ]]; then
    if [[ -n "${GITHUB_WRITE_PACKAGES_TOKEN:-}" ]]; then
      packages_token=$GITHUB_WRITE_PACKAGES_TOKEN
      packages_token_source="write"
    elif [[ -n "${GITHUB_TOKEN:-}" ]]; then
      packages_token=$GITHUB_TOKEN
      packages_token_source="github_token"
    elif [[ -n "${GITHUB_READ_PACKAGES_TOKEN:-}" ]]; then
      packages_token=$GITHUB_READ_PACKAGES_TOKEN
      packages_token_source="read"
    fi
  else
    if [[ -n "${GITHUB_READ_PACKAGES_TOKEN:-}" ]]; then
      packages_token=$GITHUB_READ_PACKAGES_TOKEN
      packages_token_source="read"
    elif [[ -n "${GITHUB_TOKEN:-}" ]]; then
      packages_token=$GITHUB_TOKEN
      packages_token_source="github_token"
    fi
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
    resolve_github_packages_token "$access_lower"
    if [[ -z "$packages_token" ]]; then
      echo "setupNpmRegistryAuth: GITHUB_READ_PACKAGES_TOKEN (install) or GITHUB_WRITE_PACKAGES_TOKEN (publish) must be set when registry-backend is github-packages." >&2
      echo "Legacy fallback: GITHUB_TOKEN." >&2
      echo "Grant read:packages for install-only jobs; add write:packages (and repo scope as needed) for publishing." >&2
      echo "GitHub App installation tokens (ghs_…) are not a packages credential; mint after install or preserve the pre-mint token as GITHUB_READ_PACKAGES_TOKEN." >&2
      exit 1
    fi
    # Reject installation tokens only when the resolver selected GITHUB_TOKEN.
    # An explicit packages credential (read/write) is accepted even if a ghs_
    # GITHUB_TOKEN is also present.
    if [[ "$packages_token" == ghs_* && "$packages_token_source" == "github_token" ]]; then
      echo "setupNpmRegistryAuth: GITHUB_TOKEN is a GitHub App installation token (ghs_…), which cannot download private packages owned by another org." >&2
      echo "Provide GITHUB_READ_PACKAGES_TOKEN (e.g. github-read-packages context) or GITHUB_WRITE_PACKAGES_TOKEN for publish. Prefer minting after install." >&2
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
