#!/bin/sh
# check_b4_prereqs.sh — pre-install checks for b4 on OpenWrt.
#
# Run before the official installer:
#   curl -fsSL https://raw.githubusercontent.com/DanielLavrushin/b4/main/install.sh | sh
#
# Checks: curl, CA certificates, package manager, free overlay space, nftables
# queue modules, HTTPS reachability. Prints PASS/FAIL/SKIP per check, then
# TOTAL and RESULT; exit 0 — no FAIL, 1 — at least one FAIL.
# Console messages are English: the build and the journal read them.

pass() { printf 'PASS  %s\n' "$1"; }
fail() { printf 'FAIL  %s\n' "$1"; fails=$((fails + 1)); }
skip() { printf 'SKIP  %s\n' "$1"; skips=$((skips + 1)); }

fails=0
skips=0
checks=0
check() { checks=$((checks + 1)); }

echo "b4 pre-install checks"
echo "arch      : $(uname -m)"
echo "kernel    : $(uname -r)"
echo

check
if command -v curl >/dev/null 2>&1; then
	pass "curl: $(curl --version 2>/dev/null | head -n1)"
else
	fail "curl is missing: install the curl package"
fi

check
if [ -s /etc/ssl/certs/ca-certificates.crt ] || ls /etc/ssl/certs/*.pem >/dev/null 2>&1; then
	pass "CA certificates: present under /etc/ssl/certs"
else
	fail "CA certificates are missing: install ca-certificates or ca-bundle"
fi

check
if command -v apk >/dev/null 2>&1; then
	pass "package manager: apk"
elif command -v opkg >/dev/null 2>&1; then
	pass "package manager: opkg"
else
	fail "no apk or opkg found"
fi

check
free_kb="$(df -k /overlay 2>/dev/null | awk 'NR==2 {print $4}')"
if [ -z "$free_kb" ]; then
	free_kb="$(df -k / 2>/dev/null | awk 'NR==2 {print $4}')"
fi
if [ -n "$free_kb" ] && [ "$free_kb" -ge 2048 ] 2>/dev/null; then
	pass "free space: ${free_kb} KB (b4 needs at least 2 MB)"
else
	fail "free space: ${free_kb:-unknown} KB, b4 needs at least 2 MB"
fi

check
if command -v nft >/dev/null 2>&1; then
	pass "nft: $(nft --version 2>/dev/null | head -n1)"
else
	fail "nft is missing: install nftables-json"
fi

check
if lsmod 2>/dev/null | grep -q '^nft_queue'; then
	pass "kernel module nft_queue: loaded"
else
	fail "kernel module nft_queue is missing: b4 cannot queue packets"
fi

check
if lsmod 2>/dev/null | grep -q '^nft_ct'; then
	pass "kernel module nft_ct: loaded"
else
	fail "kernel module nft_ct is missing: conntrack rules will not work"
fi

check
if lsmod 2>/dev/null | grep -q '^nft_compat'; then
	pass "kernel module nft_compat: loaded"
else
	skip "kernel module nft_compat is absent; b4 may report it cannot queue packets"
fi

# Установщик b4 называет эти модули рекомендованными. Их отсутствие не мешает
# установке и запуску, но часть режимов (TProxy, socket) может не работать.
for module in nft_tproxy nft_socket nf_conntrack_netlink; do
	check
	if lsmod 2>/dev/null | grep -q "^${module}"; then
		pass "kernel module ${module}: loaded"
	else
		skip "kernel module ${module} is absent; the b4 installer lists it as recommended"
	fi
done

check
if curl -fsS --max-time 10 -o /dev/null https://raw.githubusercontent.com >/dev/null 2>&1; then
	pass "HTTPS: raw.githubusercontent.com is reachable"
else
	skip "HTTPS: raw.githubusercontent.com is not reachable — check network and DNS"
fi

echo
printf 'TOTAL pass=%s fail=%s skip=%s\n' "$((checks - fails - skips))" "$fails" "$skips"
if [ "$fails" -gt 0 ]; then
	echo "RESULT: FAIL"
	exit 1
fi
echo "RESULT: PASS"
exit 0
