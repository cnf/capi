#!/usr/bin/env bash
set -euo pipefail

readonly socket="${CAPI_ADMIN_SOCKET:-/run/capi/admin.sock}"
readonly api_base="http://localhost"
readonly routes_path="/config/apps/http/servers/srv0/routes"
readonly lock_file="/run/capi/capi.lock"

die() {
  printf 'capi: %s\n' "$*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage:
  capi add <name> <port|unix//absolute/socket/path>
  capi remove <name>
  capi list

Names become <name>.localhost. Numeric upstreams are interpreted as
localhost ports. Unix socket upstreams use Caddy's unix//path syntax.
EOF
}

validate_name() {
  local name=$1
  [[ ${#name} -le 63 ]] || die "name must be at most 63 characters"
  [[ "$name" =~ ^[a-z0-9]([a-z0-9-]*[a-z0-9])?$ ]] ||
    die "invalid name '$name' (use lowercase letters, digits and hyphens)"
}

api() {
  local method=$1 path=$2 data=${3-}
  local args=(
    --silent
    --show-error
    --fail-with-body
    --retry 10
    --retry-connrefused
    --retry-delay 0
    --retry-max-time 5
    --unix-socket "$socket"
    --request "$method"
  )

  if [[ -n "$data" ]]; then
    args+=(--header 'Content-Type: application/json' --data-binary "$data")
  fi

  curl "${args[@]}" "${api_base}${path}"
}

http_status() {
  local path=$1
  curl \
    --silent \
    --show-error \
    --output /dev/null \
    --write-out '%{http_code}' \
    --retry 10 \
    --retry-connrefused \
    --retry-delay 0 \
    --retry-max-time 5 \
    --unix-socket "$socket" \
    "${api_base}${path}"
}

with_lock() {
  # The setgid runtime directory makes this lock file group-writable by capi.
  umask 0002
  exec 9>"$lock_file"
  flock -x 9
}

add() {
  local name=$1 upstream=$2 dial id host route status
  validate_name "$name"

  if [[ "$upstream" =~ ^[0-9]+$ ]]; then
    (( upstream >= 1 && upstream <= 65535 )) ||
      die "port must be between 1 and 65535"
    dial="localhost:${upstream}"
  elif [[ "$upstream" == unix//* ]]; then
    [[ "${upstream#unix//}" == /* ]] ||
      die "Unix socket path must be absolute (use unix//path)"
    dial=$upstream
  else
    die "upstream must be a port number or unix//absolute/socket/path"
  fi

  id="capi-app-${name}"
  host="${name}.localhost"

  route=$(jq -cn \
    --arg id "$id" \
    --arg host "$host" \
    --arg dial "$dial" \
    '{
      "@id": $id,
      "match": [{ "host": [$host] }],
      "handle": [{
        "handler": "reverse_proxy",
        "upstreams": [{ "dial": $dial }]
      }]
    }')

  with_lock
  status=$(http_status "/id/${id}")
  case "$status" in
    200)
      api PATCH "/id/${id}" "$route" >/dev/null
      ;;
    404)
      # Insert at index 0 so the catch-all 404 route remains last.
      api PUT "${routes_path}/0" "$route" >/dev/null
      ;;
    *)
      die "unexpected response checking existing route: HTTP ${status}"
      ;;
  esac

  printf 'Registered http://%s -> %s\n' "$host" "$dial"
}

remove() {
  local name=$1 id status
  validate_name "$name"
  id="capi-app-${name}"

  with_lock
  status=$(http_status "/id/${id}")
  case "$status" in
    200)
      api DELETE "/id/${id}" >/dev/null
      ;;
    404)
      ;;
    *)
      die "unexpected response checking route: HTTP ${status}"
      ;;
  esac

  printf 'Unregistered %s.localhost\n' "$name"
}

list() {
  api GET "$routes_path" |
    jq -r '
      .[]
      | select((.["@id"] // "") | startswith("capi-app-"))
      | [
          (.["@id"] | sub("^capi-app-"; "")),
          (.match[0].host[0] // ""),
          (.handle[0].upstreams[0].dial // "")
        ]
      | @tsv
    '
}

case "${1-}" in
  add)
    [[ $# -eq 3 ]] || { usage >&2; exit 2; }
    add "$2" "$3"
    ;;
  remove|rm)
    [[ $# -eq 2 ]] || { usage >&2; exit 2; }
    remove "$2"
    ;;
  list|ls)
    [[ $# -eq 1 ]] || { usage >&2; exit 2; }
    list
    ;;
  -h|--help|help|"")
    usage
    ;;
  *)
    usage >&2
    die "unknown command '$1'"
    ;;
esac
