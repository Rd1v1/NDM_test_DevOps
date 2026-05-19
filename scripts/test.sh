#!/usr/bin/env sh
set -eu

get_xff() {
    url="$1"
    shift
    curl -fsS "$@" "$url" | sed -n 's/.*"x_forwarded_for": "\([^"]*\)".*/\1/p'
}

check() {
    name="$1"
    url="$2"
    expected="$3"
    shift 3

    got="$(get_xff "$url" "$@")"
    if [ "$got" != "$expected" ]; then
        printf 'FAIL: %s\n  expected: %s\n       got: %s\n' "$name" "$expected" "$got" >&2
        exit 1
    fi

    printf 'OK: %s -> %s\n' "$name" "$got"
}

client_ip="$(get_xff http://localhost:18081/)"
client_ip="${client_ip%%,*}"

check "direct nginx1" "http://localhost:18081/" "$client_ip, 172.30.0.11"
check "direct nginx2" "http://localhost:18082/" "$client_ip, 172.30.0.12"
check "direct nginx3" "http://localhost:18083/" "$client_ip, 172.30.0.13"
check "nginx1 -> nginx2" "http://localhost:18081/to-nginx2/" "$client_ip, 172.30.0.11, 172.30.0.12"
check "nginx2 -> nginx3" "http://localhost:18082/to-nginx3/" "$client_ip, 172.30.0.12, 172.30.0.13"
check "nginx1 -> nginx2 -> nginx3" "http://localhost:18081/to-nginx2/to-nginx3/" "$client_ip, 172.30.0.11, 172.30.0.12, 172.30.0.13"
check "spoofed XFF is stripped on direct request" "http://localhost:18081/" "$client_ip, 172.30.0.11" \
    -H "X-Forwarded-For: 198.51.100.10, 203.0.113.20"
check "spoofed XFF is stripped before proxy chain" "http://localhost:18081/to-nginx2/to-nginx3/" "$client_ip, 172.30.0.11, 172.30.0.12, 172.30.0.13" \
    -H "X-Forwarded-For: 198.51.100.10, 203.0.113.20"
