#! /usr/bin/env bash
# Resolve GITHUB_TOKEN for downstream orb steps: mint a GitHub App installation token
# when GITHUB_APP_ID, GITHUB_APP_PRIVATE_KEY, and GITHUB_APP_INSTALLATION_ID are set;
# otherwise use GITHUB_TOKEN when provided directly.
set -euo pipefail

github_api_url=${GITHUB_API_URL:-https://api.github.com}

base64url_encode() {
  openssl base64 -e -A | tr '+/' '-_' | tr -d $'\n=' 
}

normalize_app_private_key() {
  local raw=$1
  if [[ "$raw" == *'-----BEGIN'* ]]; then
    if [[ "$raw" == *'\\n'* ]]; then
      printf '%b' "$raw"
    else
      printf '%s' "$raw"
    fi
    return 0
  fi
  printf '%s' "$raw" | base64 -d
}

count_set_github_app_credentials() {
  local count=0
  [[ -n "${GITHUB_APP_ID:-}" ]] && count=$((count + 1))
  [[ -n "${GITHUB_APP_PRIVATE_KEY:-}" ]] && count=$((count + 1))
  [[ -n "${GITHUB_APP_INSTALLATION_ID:-}" ]] && count=$((count + 1))
  printf '%s' "$count"
}

build_github_app_jwt() {
  local app_id=$1
  local private_key_pem=$2
  local key_file now issued_at expires_at header payload unsigned signature

  now=$(date +%s)
  issued_at=$((now - 60))
  expires_at=$((now + 540))

  header='{"alg":"RS256","typ":"JWT"}'
  payload=$(printf '{"iat":%s,"exp":%s,"iss":"%s"}' "$issued_at" "$expires_at" "$app_id")

  header_b64=$(printf '%s' "$header" | base64url_encode)
  payload_b64=$(printf '%s' "$payload" | base64url_encode)
  unsigned="${header_b64}.${payload_b64}"

  signature=$(
    key_file=$(mktemp)
    trap 'rm -f "$key_file"' EXIT
    normalize_app_private_key "$private_key_pem" >"$key_file"
    printf '%s' "$unsigned" | openssl dgst -sha256 -sign "$key_file" -binary | base64url_encode
  )
  printf '%s.%s' "$unsigned" "$signature"
}

parse_installation_token_from_response() {
  local response=$1
  if [[ "$response" =~ \"token\"[[:space:]]*:[[:space:]]*\"([^\"]+)\" ]]; then
    printf '%s' "${BASH_REMATCH[1]}"
    return 0
  fi
  echo "mintGithubToken: GitHub API response did not include an installation token." >&2
  return 1
}

mint_github_app_installation_token() {
  local app_id=$1
  local private_key_pem=$2
  local installation_id=$3
  local jwt response token

  jwt=$(build_github_app_jwt "$app_id" "$private_key_pem")
  response=$(
    curl -fsS -X POST \
      -H "Authorization: Bearer ${jwt}" \
      -H "Accept: application/vnd.github+json" \
      -H "X-GitHub-Api-Version: 2022-11-28" \
      "${github_api_url%/}/app/installations/${installation_id}/access_tokens"
  )
  token=$(parse_installation_token_from_response "$response") || exit 1
  if [[ -z "$token" ]]; then
    echo "mintGithubToken: GitHub API returned an empty installation token." >&2
    exit 1
  fi
  printf '%s' "$token"
}

export_github_token() {
  local token=$1
  export GITHUB_TOKEN="$token"
  export GH_TOKEN="$token"
  if [[ -n "${BASH_ENV:-}" ]]; then
    {
      printf 'export GITHUB_TOKEN=%q\n' "$token"
      printf 'export GH_TOKEN=%q\n' "$token"
    } >>"$BASH_ENV"
  fi
}

# Preserve the pre-mint packages-read credential so pnpm install / setup-npm-registry-auth
# can still authenticate to GitHub Packages after GITHUB_TOKEN is replaced with ghs_….
# Prefer GITHUB_READ_PACKAGES_TOKEN; also set deprecated read/catch-all aliases during transition.
preserve_github_packages_token() {
  local previous_token=$1

  if [[ -z "$previous_token" ]]; then
    return 0
  fi
  # Installation tokens are not packages-read credentials. Copying a prior ghs_…
  # (e.g. from an earlier mint) would make assertGithubPackagesTokenForInstall and
  # setupNpmRegistryAuth treat it as a valid packages token.
  if [[ "$previous_token" == ghs_* ]]; then
    return 0
  fi
  if [[ -n "${GITHUB_READ_PACKAGES_TOKEN:-}" ||
    -n "${GITHUB_PACKAGES_READ_TOKEN:-}" ||
    -n "${GITHUB_PACKAGES_TOKEN:-}" ]]; then
    return 0
  fi

  export GITHUB_READ_PACKAGES_TOKEN="$previous_token"
  export GITHUB_PACKAGES_READ_TOKEN="$previous_token"
  export GITHUB_PACKAGES_TOKEN="$previous_token"
  if [[ -n "${BASH_ENV:-}" ]]; then
    {
      printf 'export GITHUB_READ_PACKAGES_TOKEN=%q\n' "$previous_token"
      printf 'export GITHUB_PACKAGES_READ_TOKEN=%q\n' "$previous_token"
      printf 'export GITHUB_PACKAGES_TOKEN=%q\n' "$previous_token"
    } >>"$BASH_ENV"
  fi
  echo "mintGithubToken: preserved previous GITHUB_TOKEN as GITHUB_READ_PACKAGES_TOKEN (and deprecated GITHUB_PACKAGES_READ_TOKEN / GITHUB_PACKAGES_TOKEN) for package installs."
}

resolve_github_token() {
  local app_credentials_set=${1:-0}

  if [[ "$app_credentials_set" -eq 3 ]]; then
    mint_github_app_installation_token \
      "$GITHUB_APP_ID" \
      "$GITHUB_APP_PRIVATE_KEY" \
      "$GITHUB_APP_INSTALLATION_ID"
    return 0
  fi

  if [[ "$app_credentials_set" -ne 0 ]]; then
    echo "mintGithubToken: set all of GITHUB_APP_ID, GITHUB_APP_PRIVATE_KEY, and GITHUB_APP_INSTALLATION_ID together, or none of them." >&2
    exit 1
  fi

  if [[ -n "${GITHUB_TOKEN:-}" ]]; then
    printf '%s' "$GITHUB_TOKEN"
    return 0
  fi

  echo "mintGithubToken: set GITHUB_APP_ID, GITHUB_APP_PRIVATE_KEY, and GITHUB_APP_INSTALLATION_ID to mint a token, or set GITHUB_TOKEN directly." >&2
  exit 1
}

mint_github_token_main() {
  local token app_credentials_set previous_token

  app_credentials_set=$(count_set_github_app_credentials)
  previous_token="${GITHUB_TOKEN:-}"
  token=$(resolve_github_token "$app_credentials_set")

  if [[ "$app_credentials_set" -eq 3 ]]; then
    preserve_github_packages_token "$previous_token"
  fi

  export_github_token "$token"

  if [[ "$app_credentials_set" -eq 3 ]]; then
    echo "mintGithubToken: exported minted GitHub App installation token as GITHUB_TOKEN."
  else
    echo "mintGithubToken: exported provided GITHUB_TOKEN."
  fi
}

if [[ "${MINT_GITHUB_TOKEN_SOURCE_ONLY:-}" != "true" ]]; then
  mint_github_token_main "$@"
fi
