#!/bin/sh
cd "$(dirname "$0")/.." || exit 1
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export FAKE_STATE="$work/state"
export PATH="$PWD/tests/fake-bin:$PATH"
export WIFI_PROXY_HTTP_HOST=a.example WIFI_PROXY_HTTP_PORT=80
export WIFI_PROXY_HTTPS_HOST=b.example WIFI_PROXY_HTTPS_PORT=8080
failures=0

check() {
  if [ "$2" = "$3" ]; then
    echo "ok    $1"
  else
    failures=$((failures + 1))
    printf 'FAIL  %s\n  expected: %s\n  got:      %s\n' "$1" "$3" "$2"
  fi
}

reset() { rm -rf "$FAKE_STATE"; mkdir -p "$FAKE_STATE"; }
proxy() { sh Resources/proxy.sh "$@" 2>&1; }
network() { proxy status | sed -n 's/^Network: //p'; }
one_line() { tr '\n' '|'; }

reset
check "lists enabled networks only" "$(proxy services | one_line)" "USB 10/100 LAN|Wi-Fi|"
check "uses the default route" "$(FAKE_DEFAULT_DEVICE=en7 network)" "USB 10/100 LAN"
check "VPN route uses the connected cable" "$(FAKE_DEFAULT_DEVICE=utun4 FAKE_CONNECTED_DEVICES='en7 en0' network)" "USB 10/100 LAN"
check "VPN route uses connected Wi-Fi" "$(FAKE_DEFAULT_DEVICE=utun4 FAKE_CONNECTED_DEVICES=en0 network)" "Wi-Fi"
check "nothing connected falls back to Wi-Fi" "$(FAKE_DEFAULT_DEVICE=utun4 network)" "Wi-Fi"
check "says when nothing is connected" "$(FAKE_DEFAULT_DEVICE=utun4 proxy status | sed -n 2p)" "Connected: none"
check "a chosen network wins" "$(WIFI_PROXY_SERVICE='USB 10/100 LAN' network)" "USB 10/100 LAN"
check "turns both on" "$(proxy on | one_line)" "Network: Wi-Fi|Connected: Wi-Fi|HTTP: Yes a.example:80|HTTPS: Yes b.example:8080|"
check "turns the unselected one off" "$(WIFI_PROXY_HTTPS_SELECTED=no proxy on | one_line)" "Network: Wi-Fi|Connected: Wi-Fi|HTTP: Yes a.example:80|HTTPS: No|"
check "turns both off" "$(proxy off | one_line)" "Network: Wi-Fi|Connected: Wi-Fi|HTTP: No|HTTPS: No|"

reset
(export WIFI_PROXY_HTTPS_HOST=''; proxy on > "$work/output"); check "missing host fails" "$?" 1
check "missing host changes nothing" "$(grep -c '^-set' "$FAKE_STATE/calls")" 0
(export WIFI_PROXY_SERVICE=Missing; proxy on > "$work/output"); check "unknown network fails" "$?" 8

reset
check "reads the system bypass list" "$(proxy bypass | one_line)" "*.local|169.254/16|"
proxy on > "$work/output"; check "leaves the bypass list alone by default" "$(grep -c bypass "$FAKE_STATE/calls")" 1
(export WIFI_PROXY_BYPASS='localhost *.example.com'; proxy on > "$work/output"); check "writes the bypass list" "$(proxy bypass | one_line)" "localhost|*.example.com|"
(export WIFI_PROXY_BYPASS=''; proxy on > "$work/output"); check "clears the bypass list" "$(proxy bypass | one_line)" ""

swiftc -swift-version 5 tests/main.swift Sources/ProxySettings.swift Sources/ProxyStatus.swift \
  Sources/ProxyScript.swift Sources/AutomaticSwitch.swift Sources/ReachabilityMonitor.swift \
  Sources/BypassList.swift Sources/ProxyProfiles.swift Sources/TerminalCommands.swift Sources/ProxyTester.swift -o "$work/unit" || exit 1
"$work/unit" || failures=$((failures + 1))

[ "$failures" = 0 ] && echo "all tests passed"
exit "$failures"
