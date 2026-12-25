#!/bin/sh
set -e
active_service() {
  device=$(route -n get default 2>/dev/null | awk '/interface:/ {print $2}')
  networksetup -listnetworkserviceorder | awk -v device="$device" '
    /^\([0-9]+\) / { sub(/^\([0-9]+\) /, ""); name = $0 }
    index($0, "Device: " device ")") { print name; exit }'
}
SERVICE="${PROXY_SERVICE:-$(active_service)}"
SERVICE="${SERVICE:-Wi-Fi}"
HTTP_SELECTED="${WIFI_PROXY_HTTP_SELECTED:-yes}"
HTTP_HOST="${WIFI_PROXY_HTTP_HOST:-proxy.example.com}"
HTTP_PORT="${WIFI_PROXY_HTTP_PORT:-8080}"
HTTPS_SELECTED="${WIFI_PROXY_HTTPS_SELECTED:-yes}"
HTTPS_HOST="${WIFI_PROXY_HTTPS_HOST:-proxy.example.com}"
HTTPS_PORT="${WIFI_PROXY_HTTPS_PORT:-8080}"

show_status() {
  printf 'HTTP : '; networksetup -getwebproxy "$SERVICE" | sed -n 's/^Enabled: //p'
  printf 'HTTPS: '; networksetup -getsecurewebproxy "$SERVICE" | sed -n 's/^Enabled: //p'
}

case "$1" in
  on|off) want=$1 ;;
  status) show_status; exit 0 ;;
  "") networksetup -getwebproxy "$SERVICE" | grep -q '^Enabled: Yes' && want=off || want=on ;;
  *) echo "usage: proxy [on|off|status]" >&2; exit 1 ;;
esac

if [ "$want" = on ]; then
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
else
  networksetup -setwebproxystate "$SERVICE" off
  networksetup -setsecurewebproxystate "$SERVICE" off
fi
echo "proxy $want ($SERVICE)"
show_status
