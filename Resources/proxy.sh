#!/bin/sh
set -e

list_services() {
  networksetup -listnetworkserviceorder | awk '
    /^\([0-9]+\) / { sub(/^\([0-9]+\) /, ""); name = $0; next }
    /^\(\*\) / { name = ""; next }
    name != "" && /Device: [^)]+\)$/ {
      device = $0
      sub(/.*Device: /, "", device)
      sub(/\)$/, "", device)
      print device "\t" name
      name = ""
    }'
}

default_route_service() {
  default_device=$(route -n get default 2>/dev/null | awk '/interface:/ {print $2}')
  list_services | awk -F '\t' -v device="$default_device" '$1 == device { print $2; exit }'
}

first_connected_service() {
  list_services | while IFS="$(printf '\t')" read -r device name; do
    if ipconfig getifaddr "$device" >/dev/null 2>&1; then
      printf '%s\n' "$name"
      break
    fi
  done
}

active_service() {
  service=$(default_route_service)
  service="${service:-$(first_connected_service)}"
  printf '%s\n' "${service:-Wi-Fi}"
}

enabled_address() {
  awk '
    /^Enabled: / { enabled = $2 }
    /^Server: / { server = $2 }
    /^Port: / { port = $2 }
    END { print (enabled == "Yes" ? "Yes " server ":" port : "No") }'
}

show_status() {
  printf 'Network: %s\n' "$SERVICE"
  printf 'HTTP: '; networksetup -getwebproxy "$SERVICE" | enabled_address
  printf 'HTTPS: '; networksetup -getsecurewebproxy "$SERVICE" | enabled_address
}

require_host() {
  if [ "$2" = yes ] && [ -z "$3" ]; then
    echo "Set WIFI_PROXY_$1_HOST before turning the proxy on" >&2
    exit 1
  fi
}

if [ "$1" = services ]; then
  list_services | cut -f 2
  exit 0
fi

SERVICE="${WIFI_PROXY_SERVICE:-$(active_service)}"
HTTP_SELECTED="${WIFI_PROXY_HTTP_SELECTED:-yes}"
HTTP_HOST="$WIFI_PROXY_HTTP_HOST"
HTTP_PORT="${WIFI_PROXY_HTTP_PORT:-8080}"
HTTPS_SELECTED="${WIFI_PROXY_HTTPS_SELECTED:-yes}"
HTTPS_HOST="$WIFI_PROXY_HTTPS_HOST"
HTTPS_PORT="${WIFI_PROXY_HTTPS_PORT:-8080}"

case "$1" in
  on)
    require_host HTTP "$HTTP_SELECTED" "$HTTP_HOST"
    require_host HTTPS "$HTTPS_SELECTED" "$HTTPS_HOST"

    if [ "$HTTP_SELECTED" = yes ]; then
      networksetup -setwebproxy "$SERVICE" "$HTTP_HOST" "$HTTP_PORT"
    else
      networksetup -setwebproxystate "$SERVICE" off
    fi

    if [ "$HTTPS_SELECTED" = yes ]; then
      networksetup -setsecurewebproxy "$SERVICE" "$HTTPS_HOST" "$HTTPS_PORT"
    else
      networksetup -setsecurewebproxystate "$SERVICE" off
    fi
    ;;
  off)
    networksetup -setwebproxystate "$SERVICE" off
    networksetup -setsecurewebproxystate "$SERVICE" off
    ;;
  status) ;;
  *) echo "usage: proxy.sh on|off|status|services" >&2; exit 1 ;;
esac

show_status
