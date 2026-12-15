#!/bin/zsh
# Says which public test addresses this Mac can really exchange data with. Sends no personal data.
# A connection that "opens" proves nothing: macOS can report a dropped connection as open for a moment. Only an answer
# from the other side counts, so every check below waits for one.
check() { local name=$1; shift; if "$@" >/dev/null 2>&1; then echo "reached  $name"; else echo "no reply $name"; fi }
tls() { /usr/bin/curl -sk -m 8 -o /dev/null "https://$1/"; }

check "RU  TCP 443  77.88.55.242"       tls 77.88.55.242
check "RU  TCP 80   77.88.55.242"       /usr/bin/curl -s -m 8 -o /dev/null http://77.88.55.242/
check "RU  UDP 53   77.88.8.8"          dig +time=3 +tries=1 +notcp example.com @77.88.8.8
check "RU  ping     77.88.8.8"          ping -c 1 -t 4 77.88.8.8
check "RU  IPv6 443 2a02:6b8::feed:0ff" tls "[2a02:6b8::feed:0ff]"
check "BY  TCP 443  178.124.129.12"     tls 178.124.129.12
check "UA  TCP 443  www.ukr.net"        tls www.ukr.net
check "OK  TCP 443  www.apple.com"      tls www.apple.com
check "OK  UDP 53   1.1.1.1"            dig +time=3 +tries=1 +notcp example.com @1.1.1.1
check "OK  ping     1.1.1.1"            ping -c 1 -t 4 1.1.1.1
check "OK  IPv6 443 2606:4700:4700::1111" tls "[2606:4700:4700::1111]"
gateway="$(route -n get default | awk '/gateway/ {print $2}')"
check "LAN ping     router"             ping -c 1 -t 3 "$gateway"
