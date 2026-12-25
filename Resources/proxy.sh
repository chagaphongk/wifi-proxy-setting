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

connected_service() {
  service=$(default_route_service)
  printf '%s\n' "${service:-$(first_connected_service)}"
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
  printf 'Connected: %s\n' "${CONNECTED_SERVICE:-none}"
  printf 'HTTP: '; networksetup -getwebproxy "$SERVICE" | enabled_address
  printf 'HTTPS: '; networksetup -getsecurewebproxy "$SERVICE" | enabled_address
}

apply_bypass_list() {
  if [ -n "${WIFI_PROXY_BYPASS+configured}" ]; then
    set -f
    networksetup -setproxybypassdomains "$SERVICE" ${WIFI_PROXY_BYPASS:-Empty}
    set +f
  fi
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

CONNECTED_SERVICE=$(connected_service)
SERVICE="${WIFI_PROXY_SERVICE:-${CONNECTED_SERVICE:-Wi-Fi}}"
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
    apply_bypass_list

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
  bypass)
    networksetup -getproxybypassdomains "$SERVICE" | awk 'NF == 1'
    exit 0
    ;;
  status) ;;
  *) echo "usage: proxy.sh on|off|status|services|bypass" >&2; exit 1 ;;
esac

show_status
