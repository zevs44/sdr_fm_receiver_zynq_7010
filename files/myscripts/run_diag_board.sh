#!/bin/sh
#
# run_diag_board.sh — диагностика платы Antminer S9 (Zynq-7010) и её образа OpenWrt.
#
# Один и тот же скрипт работает на плате и в QEMU во время сборки:
#   run_diag_board.sh                     профиль board, параметры по умолчанию
#   run_diag_board.sh --profile qemu      проверки, применимые без FPGA и NAND
#   run_diag_board.sh --log /путь/файл    дублировать вывод в файл
#   run_diag_board.sh --sound             добавить проверку воспроизведения
#   run_diag_board.sh --full              добавить полные dmesg и logread
#
# Формат строки результата: «PASS|FAIL|SKIP  проверка: подробность».
# Итог: «TOTAL pass=N fail=N skip=N» и «RESULT: PASS|FAIL».
# Код возврата: 0 — ни одного FAIL, 1 — есть FAIL, 2 — неверные аргументы.
#
# Запуск: UART (консоль), ssh, LuCI («DIAG: board check»), конвейер CI.
# Описание проверок и ожидаемых ответов — docs/04_board_check_ru.md.
#
# Сообщения консоли — на английском: тот же вывод читают конвейер и разбор
# журнала. Комментарии остаются на языке проекта.

PROFILE=board
LOG=/tmp/run_diag_board.log
SOUND=0
FULL=0

usage() {
	cat <<EOF
Usage: run_diag_board.sh [options]

  --profile board|qemu   board (default) runs every check; qemu skips FPGA and NAND
  --log <file>           duplicate the output into a file (default /tmp/run_diag_board.log)
  --sound                add a 1 kHz playback check (about 5 seconds)
  --full                 add the full dmesg and logread
  -h, --help             this help

Result lines: PASS|FAIL|SKIP  check: detail
Summary: TOTAL pass=N fail=N skip=N and RESULT: PASS|FAIL
Exit code: 0 — no FAIL, 1 — at least one FAIL, 2 — bad arguments
EOF
}

while [ $# -gt 0 ]; do
	case "$1" in
		--profile)
			PROFILE="${2:-}"
			[ -n "$PROFILE" ] || { printf 'value required: board|qemu\n' >&2; exit 2; }
			shift 2
			;;
		--log)
			LOG="${2:-}"
			[ -n "$LOG" ] || { printf 'a file path is required\n' >&2; exit 2; }
			shift 2
			;;
		--sound) SOUND=1; shift ;;
		--full)  FULL=1; shift ;;
		-h|--help)
			usage
			exit 0
			;;
		*)
			printf 'Unknown argument: %s\n' "$1" >&2
			exit 2
			;;
	esac
done

case "$PROFILE" in
	board|qemu) ;;
	*) printf 'Profile must be board or qemu, got: %s\n' "$PROFILE" >&2; exit 2 ;;
esac

# Журнал — копия вывода для передачи на анализ. Если файл недоступен,
# скрипт продолжает работу в консоль: проверка важнее журнала.
mkdir -p "$(dirname "$LOG")" 2>/dev/null || true
: > "$LOG" 2>/dev/null || LOG=""

PASS=0
FAIL=0
SKIP=0

emit() {
	if [ -n "$LOG" ]; then
		printf '%s\n' "$*" >> "$LOG"
	fi
	printf '%s\n' "$*"
}

pass() { PASS=$((PASS + 1)); emit "PASS  $*"; }
fail() { FAIL=$((FAIL + 1)); emit "FAIL  $*"; }
skip() { SKIP=$((SKIP + 1)); emit "SKIP  $*"; }

sec() {
	emit ""
	emit "===== $* ====="
}

# Вывод команды с заголовком. Ненулевой код печатается рядом: отказ команды
# и пустой вывод — разные факты.
show() {
	label="$1"
	shift
	out=$("$@" 2>&1)
	rc=$?
	emit "--- $label ---"
	if [ -n "$out" ]; then
		emit "$out"
	fi
	if [ "$rc" -ne 0 ]; then
		emit "(exit code $rc)"
	fi
}

DT=/sys/firmware/devicetree/base

# ── Отметка запуска ──────────────────────────────────────────────────────
emit "run_diag_board.sh: Antminer S9 board diagnostics"
emit "profile   : $PROFILE"
emit "date      : $(date)"
emit "hostname  : $(cat /proc/sys/kernel/hostname 2>/dev/null)"
emit "kernel    : $(uname -r)"
emit "cmdline   : $(cat /proc/cmdline)"
emit "log       : ${LOG:-console only}"

# ── 1. Система ───────────────────────────────────────────────────────────
sec "1. system"
show "openwrt_release" cat /etc/openwrt_release
if [ -f /etc/openwrt_release ] && grep -q '^DISTRIB_ID=' /etc/openwrt_release; then
	rel=$(sed -n 's/^DISTRIB_RELEASE=//p' /etc/openwrt_release | tr -d "'\"")
	pass "system: OpenWrt $rel"
else
	fail "system: /etc/openwrt_release is missing or has no DISTRIB_ID"
fi
root_dev=$(awk '$2 == "/" { print $1 }' /proc/mounts)
root_fs=$(awk '$2 == "/" { print $3 }' /proc/mounts)
rom_fs=$(awk '$2 == "/rom" { print $3 }' /proc/mounts)
case "$root_fs" in
	squashfs|ubifs|ext4|f2fs)
		pass "root filesystem: $root_fs on $root_dev"
		;;
	overlay)
		# squashfs-образ монтирует /rom и кладёт overlay поверх; на NAND
		# корень — ubifs, нижний слой может отсутствовать.
		if [ "$rom_fs" = "squashfs" ]; then
			pass "root filesystem: overlay on $root_dev, /rom is squashfs"
		elif [ -z "$rom_fs" ]; then
			pass "root filesystem: overlay on $root_dev"
		else
			fail "root filesystem: overlay with unexpected lower layer '$rom_fs'"
		fi
		;;
	*)
		fail "root filesystem: unexpected type '$root_fs' on $root_dev"
		;;
esac

total=$(awk '/^MemTotal:/ { print $2 }' /proc/meminfo)
if [ "${total:-0}" -ge 400000 ]; then
	pass "memory: $((total / 1024)) MB"
else
	fail "memory: ${total:-0} kB is less than the expected 400000 kB"
fi

# ── 2. Каталог пользовательских скриптов ─────────────────────────────────
sec "2. /myscripts directory"
# В образе нет утилит stat и hostname: права берём из ls, имя — из /proc.
# shellcheck disable=SC2012  # ls -ld — единственный способ узнать режим в busybox
perm_of() { ls -ld "$1" 2>/dev/null | awk '{print $1}'; }
if [ -d /myscripts ]; then
	perm=$(perm_of /myscripts)
	if [ "$perm" = "drwxrwxrwx" ]; then
		pass "directory /myscripts has mode 777"
	else
		fail "directory /myscripts has mode ${perm:-unknown} instead of drwxrwxrwx"
	fi
else
	fail "directory /myscripts is missing"
fi
if [ -x /myscripts/run_diag_board.sh ]; then
	pass "script /myscripts/run_diag_board.sh is present"
	perm=$(perm_of /myscripts/run_diag_board.sh)
	if [ "$perm" = "-rwxrwxrwx" ]; then
		pass "script /myscripts/run_diag_board.sh has mode 777"
	else
		fail "script /myscripts/run_diag_board.sh has mode ${perm:-unknown} instead of -rwxrwxrwx"
	fi
else
	fail "script /myscripts/run_diag_board.sh is missing"
fi
# Оверлей на карте перекрывает /myscripts файлом прошлой установки.
# На NAND /rom — пустой каталог, сравнение пропускается.
if [ -f /rom/myscripts/run_diag_board.sh ]; then
	here_sum=$(md5sum /myscripts/run_diag_board.sh 2>/dev/null | awk '{print $1}')
	rom_sum=$(md5sum /rom/myscripts/run_diag_board.sh 2>/dev/null | awk '{print $1}')
	if [ -n "$here_sum" ] && [ "$here_sum" = "$rom_sum" ]; then
		pass "overlay: /myscripts/run_diag_board.sh matches /rom"
	else
		fail "overlay: /myscripts/run_diag_board.sh differs from /rom — boot the card and run firstboot -y"
	fi
else
	skip "overlay: no /rom copy of the script (NAND boot or clean image)"
fi

# ── 3. Дерево устройства ─────────────────────────────────────────────────
sec "3. device tree"
missing=""
for n in axi_i2s_adi@43c00000 fm-radio@43c60000 sound audio_clock; do
	if [ ! -e "$DT/$n" ]; then
		missing="$missing $n"
	fi
done
if [ -z "$missing" ]; then
	pass "FPGA nodes in DT: axi_i2s_adi, fm-radio, sound, audio_clock"
else
	fail "DT is missing nodes:$missing"
fi

labels=$(find "$DT" -type f -name label -path '*partition*' -exec cat {} \; 2>/dev/null | tr '\000' '\n')
missing=""
for l in boot uboot fpga uboot_env kernel rootfs; do
	printf '%s\n' "$labels" | grep -qx "$l" || missing="$missing $l"
done
if [ -z "$missing" ]; then
	pass "NAND partitions in DT: six labels"
else
	fail "DT is missing partitions:$missing"
fi

if grep -q 'earlyprintk' /proc/cmdline; then
	fail "kernel command line: extra earlyprintk parameter"
else
	pass "kernel command line: no earlyprintk"
fi

# Индикаторы PS: узлы gpio-leds в DT работают только с kmod-leds-gpio,
# поэтому проверяется результат — записи в /sys/class/leds.
if [ "$PROFILE" = "qemu" ]; then
	skip "PS LEDs: not checked in the QEMU profile"
else
	missing=""
	for l in "s9:red:usr" "s9:green:usr" "s9:red:inner"; do
		if [ ! -e "/sys/class/leds/$l" ]; then
			missing="$missing $l"
		fi
	done
	if [ -z "$missing" ]; then
		pass "PS LEDs registered: s9:red:usr, s9:green:usr, s9:red:inner"
	else
		fail "PS LEDs are missing:$missing (kmod-leds-gpio is not loaded)"
	fi
fi

# Зуммер и температура кристалла: узлы в DTB платы, в дереве QEMU их нет.
if [ "$PROFILE" = "qemu" ]; then
	skip "buzzer: not checked in the QEMU profile"
	skip "XADC: not checked in the QEMU profile"
else
	if [ -e /sys/class/leds/s9:buzzer ]; then
		pass "buzzer: /sys/class/leds/s9:buzzer"
	else
		fail "buzzer: s9:buzzer is missing (DTB node or leds-gpio driver)"
	fi
	if [ -r /sys/bus/iio/devices/iio:device0/name ] &&
	   [ "$(cat /sys/bus/iio/devices/iio:device0/name 2>/dev/null)" = "xadc" ]; then
		pass "XADC: iio device present"
	else
		fail "XADC: iio device is missing (adc node is not enabled)"
	fi
fi
# Кнопки: gpio-button-hotplug не создаёт input-устройство; он разбирает узел
# gpio-keys и рассылает hotplug-события. Поэтому проверяются узел DT, модуль
# и файл журналирования, а не /proc/bus/input/devices.
if [ "$PROFILE" = "qemu" ]; then
	skip "buttons: not checked in the QEMU profile"
else
	btn_node="$(find "$DT" -type d -name 'gpio-keys' 2>/dev/null | head -1)"
	if [ -n "$btn_node" ]; then
		pass "buttons: gpio-keys node is present in the device tree"
	else
		fail "buttons: gpio-keys node is missing in the device tree"
	fi
	if lsmod 2>/dev/null | grep -q '^gpio_button_hotplug'; then
		pass "buttons: gpio_button_hotplug module is loaded"
	else
		fail "buttons: gpio_button_hotplug module is not loaded"
	fi
	if [ -f /etc/hotplug.d/button/00_log ]; then
		pass "buttons: press events are logged to syslog"
		if grep -q '/dev/console' /etc/hotplug.d/button/00_log 2>/dev/null; then
			pass "buttons: press events are copied to the UART"
		else
			fail "buttons: /etc/hotplug.d/button/00_log does not write to /dev/console"
		fi
	else
		fail "buttons: /etc/hotplug.d/button/00_log is missing"
	fi
	# Имя файла — имя события, а не label: gpio-button-hotplug берёт его из
	# карты linux,code (0x168 KEY_VENDOR -> vendor). Без бита x procd хендлер
	# не запускает, поэтому проверяется исполняемость, а не только наличие.
	if [ -x /etc/rc.button/vendor ]; then
		pass "buttons: S2 handler /etc/rc.button/vendor is present"
	else
		fail "buttons: /etc/rc.button/vendor is missing or not executable"
	fi
fi

# Определение карты: свойство cd-gpios из патча 0350 и результат — регистрация
# карты как mmcblk0. Полярность проверяется эффектом, а не чтением строки.
# В DTB есть и выключенный sdhci1: поиск не обрывается на первом совпадении,
# иначе свойства слота не находятся (журнал 2f3eb7b: «not configured» при
# работающем CD — ядро печатает «sdhci-arasan e0100000.mmc: Got CD GPIO»).
if [ "$PROFILE" = "qemu" ]; then
	skip "SD card detect: not checked in the QEMU profile"
else
	sd_nodes="$(find "$DT" -type d \( -name 'mmc@*' -o -name 'sdhci@*' \) 2>/dev/null)"
	sd_found=""
	sd_props=""
	while IFS= read -r d; do
		[ -n "$d" ] || continue
		tr -d '\000' < "$d/compatible" 2>/dev/null | grep -q "arasan,sdhci" || continue
		if [ -e "$d/status" ] &&
			! tr -d '\000' < "$d/status" | grep -qx 'okay\|ok'; then
			continue
		fi
		sd_found="yes"
		if [ -e "$d/cd-gpios" ]; then
			sd_props="cd-gpios"
		fi
		if [ -e "$d/wp-gpios" ]; then
			sd_props="$sd_props wp-gpios"
		fi
	done <<EOF
$sd_nodes
EOF
	if [ -n "$sd_found" ]; then
		if [ -n "$sd_props" ]; then
			pass "SD card detect: ${sd_props} configured in the device tree"
		else
			pass "SD card detect: not configured, SDHCI default detection is used"
		fi
		# Полярность проверяется результатом, а не чтением строки: если карта
		# в слоте, ядро обязано зарегистрировать mmcblk0. При обратном уровне
		# карта не определится ни при загрузке с неё, ни на ходу.
		if [ -b /dev/mmcblk0 ]; then
			pass "SD card detect: card is detected as mmcblk0 (cd-gpios polarity works)"
		else
			skip "SD card detect: no card detected — insert a card and re-run; if the card is in the slot, check cd-gpios polarity"
		fi
	elif [ -b /dev/mmcblk0 ]; then
		pass "SD card detect: card is detected as mmcblk0 (controller node not matched by name)"
	else
		fail "SD card detect: no SDHCI node in the device tree and no /dev/mmcblk0"
	fi
fi

# PL-индикаторы M17/M19/L19/F16 управляются битстримом, в Linux их нет:
# командами проверяется только то, что PS-индикаторы их не перехватили.
# Полярность старой индикации (led_stereo_lock = ~pilot_locked) наблюдается
# глазами; в своём битстриме логику заменит модуль led_ctrl.
if [ "$PROFILE" = "qemu" ]; then
	skip "PL indicators: not checked in the QEMU profile"
else
	skip "PL indicators: driven by the bitstream on M17/M19/L19/F16 — observe visually (stereo lock, station, RDS, audio heartbeat)"
fi

# ── 4. Радиотракт ────────────────────────────────────────────────────────
sec "4. radio path"
if [ "$PROFILE" = "qemu" ]; then
	skip "radio driver: FPGA is not emulated in QEMU"
	skip "FM radio: /dev/mem and PL registers are not emulated in QEMU"
	skip "FM transmitter: /dev/mem and PL registers are not emulated in QEMU"
else
	if [ -e /dev/radio0 ]; then
		pass "radio driver: /dev/radio0"
	else
		fail "radio driver: /dev/radio0 is missing"
	fi
	show "v4l2-ctl --list-devices" v4l2-ctl --list-devices
	if [ -x /usr/bin/fm_radio ]; then
		pass "FM radio: /usr/bin/fm_radio is present"
	else
		fail "FM radio: /usr/bin/fm_radio is missing"
	fi
	# Кнопки LuCI (fm_radio и fmtx) пишут в регистры PL через mmap /dev/mem;
	# драйвер ядра работает через ioremap и без /dev/mem.
	if [ -e /dev/mem ]; then
		pass "FM radio: /dev/mem is present (LuCI controls can map PL registers)"
	else
		fail "FM radio: /dev/mem is missing — LuCI controls cannot reach PL registers (enable CONFIG_DEVMEM)"
	fi
	if [ -x /usr/bin/fmtx ]; then
		pass "FM transmitter: /usr/bin/fmtx is present"
	else
		fail "FM transmitter: /usr/bin/fmtx is missing"
	fi
	if command -v ubus >/dev/null 2>&1; then
		fmtx_info=$(ubus call fmtx get_info 2>/dev/null)
		case "$fmtx_info" in
			*Error*) fail "FM transmitter: ubus get_info reports: $fmtx_info" ;;
			*'"info"'*) pass "FM transmitter: ubus get_info answers" ;;
			*) skip "FM transmitter: ubus get_info gave no answer" ;;
		esac
	else
		skip "FM transmitter: ubus is missing"
	fi
fi

# ── 5. Звук ──────────────────────────────────────────────────────────────
sec "5. sound"
if [ "$PROFILE" = "qemu" ]; then
	skip "ALSA card: FPGA is not emulated in QEMU"
else
	if [ -r /proc/asound/cards ] && grep -q 'audio' /proc/asound/cards; then
		pass "ALSA card: sound card \"audio\""
	else
		fail "ALSA card: no \"audio\" card in /proc/asound/cards"
	fi
	show "aplay -l" aplay -l
	if [ "$SOUND" = "1" ]; then
		emit "playback check: 1 kHz tone; output J2 (PDM)"
		if command -v speaker-test >/dev/null 2>&1; then
			# Ширина слота I2S — 24 бита: S16_LE устройство отвергает.
			# Формат выбирается по первому принятому; вердикт — по коду возврата.
			attempt=/tmp/run_diag_speaker.log
			: > "$attempt"
			fmt=""
			for cand in S32_LE S24_LE S16_LE; do
				if speaker-test -D hw:0,0 -c 2 -t sine -f 1000 -l 1 -F "$cand" >>"$attempt" 2>&1; then
					fmt="$cand"
					break
				fi
			done
			emit "--- speaker-test (last attempt) ---"
			emit "$(tail -n 6 "$attempt")"
			rm -f "$attempt"
			if [ -n "$fmt" ]; then
				pass "playback: 1 kHz tone played ($fmt)"
			else
				fail "playback: hw:0,0 rejected S32_LE, S24_LE and S16_LE"
			fi
		else
			skip "playback: speaker-test is not installed (package alsa-utils-tests)"
		fi
	fi
fi

# ── 6. NAND ──────────────────────────────────────────────────────────────
sec "6. NAND"
if [ "$PROFILE" = "qemu" ]; then
	skip "NAND partitions: NAND is not emulated in QEMU"
	skip "NAND space: UBI is not emulated in QEMU"
	skip "U-Boot environment: the uboot_env partition is unavailable in QEMU"
	skip "nand_install --dry-run: QEMU has no NAND and no SD card as /dev/mmcblk0p1"
else
	# /proc/mtd — файл procfs: его stat-размер всегда 0, поэтому `-s` даёт
	# ложный FAIL. Проверяем читаемость и наличие строк с разделами (П16).
	if [ -r /proc/mtd ] && grep -q '^mtd[0-9]' /proc/mtd; then
		missing=""
		for l in boot uboot fpga uboot_env kernel rootfs; do
			grep -q "\"$l\"" /proc/mtd || missing="$missing $l"
		done
		if [ -z "$missing" ]; then
			pass "NAND partitions: /proc/mtd has six labels"
		else
			fail "/proc/mtd is missing:$missing"
		fi
	else
		fail "NAND partitions: /proc/mtd is empty — the driver did not load"
	fi
	show "cat /proc/mtd" cat /proc/mtd

	# Свободное место в NAND: df показывает размер тома UBIFS после вычета
	# журнала и резерва. Порог 20 MiB — запас для пакетов и журналов.
	nand_size=$(df -Pk / 2>/dev/null | awk 'NR == 2 { print $2 }')
	nand_avail=$(df -Pk / 2>/dev/null | awk 'NR == 2 { print $4 }')
	if [ -n "$nand_size" ] && [ -n "$nand_avail" ]; then
		if [ "$nand_avail" -ge 20480 ]; then
			pass "NAND space: $((nand_avail / 1024)) MiB free of $((nand_size / 1024)) MiB"
		else
			fail "NAND space: only $((nand_avail / 1024)) MiB free of $((nand_size / 1024)) MiB"
		fi
	else
		fail "NAND space: df failed for /"
	fi
	# При загрузке с карты UBI не подключён: ubinfo штатно печатает ошибку.
	# Показываем состояние явно, чтобы журнал не выглядел как отказ (счётчики
	# PASS/FAIL/SKIP не меняются).
	case "$(cat /proc/cmdline)" in
		*root=/dev/mmcblk*)
			emit "--- ubinfo -d 0 ---"
			emit "UBI is not attached when booted from the SD card; nothing to show"
			;;
		*)
			show "ubinfo -d 0" ubinfo -d 0
			;;
	esac

	if [ -f /etc/fw_env.config ]; then
		pass "U-Boot environment: /etc/fw_env.config is present"
	else
		fail "U-Boot environment: /etc/fw_env.config is missing"
	fi
	if command -v fw_printenv >/dev/null 2>&1; then
		env_parts=$(fw_printenv -n mtdparts 2>/dev/null)
		case "$env_parts" in
			*mtdparts=*fpga*)
				pass "U-Boot environment: mtdparts has the board layout"
				;;
			*)
				fail "U-Boot environment: mtdparts is empty or default"
				;;
		esac
	else
		skip "U-Boot environment: fw_printenv utility is missing"
	fi

	if command -v nand_install >/dev/null 2>&1; then
		case "$(cat /proc/cmdline)" in
			*root=/dev/mmcblk*)
				if nand_install --dry-run >/dev/null 2>&1; then
					pass "nand_install --dry-run: plan verified"
				else
					fail "nand_install --dry-run: exited with an error"
				fi
				;;
			*)
				skip "nand_install --dry-run: the system is not booted from the SD card"
				;;
		esac
	else
		fail "nand_install: utility is missing from the system"
	fi
fi

# ── 7. Сеть, MAC, hostname ───────────────────────────────────────────────
sec "7. network"
if [ "$PROFILE" = "qemu" ]; then
	skip "network: the board interface is not emulated in QEMU"
else
	if ip link show eth0 >/dev/null 2>&1; then
		pass "network: interface eth0 is present"
		if ip -4 addr show eth0 2>/dev/null | grep -q 'inet '; then
			pass "network: IPv4 address obtained via DHCP"
		else
			skip "network: no address — check the cable and the DHCP server"
		fi
	else
		fail "network: interface eth0 is missing"
	fi
fi

host_name=$(cat /proc/sys/kernel/hostname 2>/dev/null)
case "$host_name" in
	owrt-zynq7010-*) pass "hostname: $host_name" ;;
	*) fail "hostname: ${host_name:-empty} — expected owrt-zynq7010-XXXX" ;;
esac

if [ -s /etc/antminer-mac ]; then
	pass "MAC: persistent address $(cat /etc/antminer-mac)"
else
	fail "MAC: /etc/antminer-mac is missing"
fi

if [ "$(uci -q get network.lan.proto)" = "dhcp" ]; then
	pass "network configuration: lan uses DHCP"
else
	fail "network configuration: network.lan.proto = \"$(uci -q get network.lan.proto)\" instead of dhcp"
fi

# ── 8. Службы и LuCI ─────────────────────────────────────────────────────
sec "8. services"
if [ -f /www/cgi-bin/luci ]; then
	pass "LuCI: /www/cgi-bin/luci is present"
else
	fail "LuCI: /www/cgi-bin/luci is missing"
fi
if [ "$PROFILE" = "qemu" ]; then
	skip "uhttpd service: not checked in QEMU without network"
else
	if /etc/init.d/uhttpd status >/dev/null 2>&1; then
		pass "uhttpd service: running"
	else
		fail "uhttpd service: not running"
	fi
fi
# myMPD и MPD работают через звуковую карту FPGA: MPD открывает hw:0,0,
# myMPD подключается к MPD. В QEMU карты нет, MPD завершается ошибкой,
# поэтому проверка неприменима и даёт SKIP (BG-002), а не FAIL.
# На плате службы запускаются и проверяются как обычно.
if [ "$PROFILE" = "qemu" ]; then
	skip "myMPD service: the ALSA card is not emulated in QEMU"
	skip "myMPD: port 8080 is not checked without the ALSA card in QEMU"
	skip "MPD: mpc is not checked without the ALSA card in QEMU"
else
	if pgrep -f '/usr/bin/mympd' >/dev/null 2>&1; then
		pass "myMPD service: running"
	else
		fail "myMPD service: /usr/bin/mympd is not running"
	fi
	if grep -q ':1F90 ' /proc/net/tcp /proc/net/tcp6 2>/dev/null; then
		pass "myMPD: listening on port 8080"
	else
		fail "myMPD: port 8080 is not listening"
	fi
	if command -v mpc >/dev/null 2>&1; then
		if mpc status >/dev/null 2>&1; then
			pass "MPD: mpc status answers"
		else
			fail "MPD: mpc cannot reach the server on localhost:6600"
		fi
	else
		skip "MPD: mpc client is missing"
	fi
fi
tail_log=$(logread 2>/dev/null | tail -n 15)
if [ -n "$tail_log" ]; then
	emit "--- logread (tail) ---"
	emit "$tail_log"
fi
# Локальный фид antminer объявлен в списке репозиториев с адресом
# downloads.openwrt.org, которого нет: apk update печатал ошибку и обрывал
# сторонние установщики. Строку убирает /etc/uci-defaults/95_antminer_feeds.
if grep -qs '/antminer/packages\.adb' /etc/apk/repositories.d/*.list; then
	fail "apk repositories: the local antminer feed is still listed (apk update fails)"
else
	pass "apk repositories: no unreachable antminer feed"
fi

# Обёртка логирования команд LuCI — служебный файл образа (/usr/libexec),
# а не пользовательский скрипт в /myscripts. Проверяются три вещи: файл
# исполняемый, каждая запись luci.@command ссылается на него и фактический
# вызов доходит до syslog (именно этого не хватало: журнал был пуст).
if [ -x /usr/libexec/antminer/run_logged ]; then
	pass "LuCI commands: /usr/libexec/antminer/run_logged is executable"
else
	fail "LuCI commands: /usr/libexec/antminer/run_logged is missing or not executable"
fi
# Проверяются значения, а не строки вывода: каждая запись luci.@command
# должна начинаться с обёртки. При расхождении печатается сама команда —
# иначе неизвестно, какая запись обходит журнал (WC-002).
cmd_entries=0
cmd_wrapped=0
cmd_bad=""
for sec in $(uci -q show luci 2>/dev/null | sed -n 's/^luci\.\(@command\[[0-9]*\]\)\.command=.*/\1/p'); do
	cmd_entries=$((cmd_entries + 1))
	case "$(uci -q get "luci.$sec.command")" in
		/usr/libexec/antminer/run_logged*) cmd_wrapped=$((cmd_wrapped + 1)) ;;
		*) cmd_bad="$cmd_bad $sec" ;;
	esac
done
if [ "$cmd_entries" -eq 0 ]; then
	skip "LuCI commands: no command entries configured"
elif [ "$cmd_wrapped" -eq "$cmd_entries" ]; then
	pass "LuCI commands: all $cmd_entries entries run through run_logged"
else
	fail "LuCI commands: $((cmd_entries - cmd_wrapped)) of $cmd_entries entries bypass the logging wrapper:$cmd_bad"
	for sec in $cmd_bad; do
		emit "  $sec = $(uci -q get "luci.$sec.command")"
	done
fi
if [ "$PROFILE" = "qemu" ]; then
	skip "LuCI commands: syslog check is not run in the QEMU profile"
elif [ -x /usr/libexec/antminer/run_logged ]; then
	/usr/libexec/antminer/run_logged diag-selftest /bin/true >/dev/null 2>&1
	sleep 1
	if logread 2>/dev/null | grep -q 'luci-command: start: diag-selftest'; then
		pass "LuCI commands: wrapper writes to syslog"
	else
		fail "LuCI commands: wrapper ran but left no syslog line (logger is broken)"
	fi
fi

# ── 9. b4 ────────────────────────────────────────────────────────────────
# b4 ставится в рантайме официальным установщиком; здесь проверяется
# результат после установки.
sec "9. b4"
if command -v b4 >/dev/null 2>&1; then
	pass "b4 binary: $(command -v b4)"
	if [ -f /etc/b4/b4.json ] || [ -f /opt/etc/b4/b4.json ]; then
		pass "b4 config: present"
	else
		fail "b4 config: /etc/b4/b4.json or /opt/etc/b4/b4.json is missing"
	fi
	if /etc/init.d/b4 status >/dev/null 2>&1; then
		pass "b4 service: running"
	else
		fail "b4 service: not running"
	fi
	if lsmod 2>/dev/null | grep -q '^nft_queue'; then
		pass "b4 kernel module nft_queue: loaded"
	else
		fail "b4 kernel module nft_queue is missing"
	fi
else
	skip "b4 is not installed (optional: install it from the official script)"
fi

# ── 10. Полные журналы ───────────────────────────────────────────────────
if [ "$FULL" = "1" ]; then
	sec "10. full dmesg"
	emit "$(dmesg 2>&1)"
	sec "10.1 full logread"
	emit "$(logread 2>&1)"
fi

# ── Итог ─────────────────────────────────────────────────────────────────
emit ""
emit "TOTAL pass=$PASS fail=$FAIL skip=$SKIP"
if [ "$FAIL" -eq 0 ]; then
	emit "RESULT: PASS"
	exit 0
fi
emit "RESULT: FAIL"
exit 1
