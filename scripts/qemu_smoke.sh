#!/usr/bin/env bash
#
# qemu_smoke.sh — загрузка собранного образа OpenWrt в QEMU (xilinx-zynq-a9).
#
# Использование:
#   bash scripts/qemu_smoke.sh <sdcard.img.gz> [таймаут-секунд] [скрипт-диагностики]
#
# Третий аргумент — необязательный путь к свежему run_diag_board.sh. Скрипт
# кладётся в FAT-раздел готового образа и запускается оттуда: правку диагностики
# можно проверить без пересборки. Проверяется логика скрипта, а не его упаковка
# в образ; содержимое /myscripts при этом остаётся прежним.
#
# Что делает:
#   1. распаковывает образ и находит FAT-раздел (первый раздел типа c/e);
#   2. достаёт fit.itb, вынимает из него ядро (dumpimage) и DTB платы;
#   3. грузит ядро в QEMU с DTB и SD-картой, снимает последовательную консоль;
#   4. PASS, если в логе появился признак загрузки OpenWrt и нет kernel panic;
#      итог печатается строками TOTAL и RESULT: PASS|FAIL (BG-001).
#
# Что проверяется: ядро стартует на этом DTB, монтирует squashfs-корень
# с /dev/mmcblk0p2 и доходит до init (procd). PL (радио, I2S) в QEMU не
# эмулируется — это проверка базовой системы, а не звука.
#
# Зависимости: qemu-system-arm, u-boot-tools (dumpimage), device-tree-compiler
# (dtc), mtools, fdisk, gzip. Код возврата: 0 — PASS, 1 — FAIL.
#
# Сообщения консоли — на английском: журнал шага читают в конвейере.
# Комментарии остаются на языке проекта.

set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=/dev/null
. "$HERE/scripts/lib/project.sh"
project_env_load

IMG_GZ="${1:?usage: qemu_smoke.sh <sdcard.img.gz> [timeout-seconds] [diag-script]}"
TIMEOUT="${2:-$QEMU_DEFAULT_TIMEOUT}"
DIAG="${3:-}"
MANIFEST="$HERE/$IMAGE_EXPECTATIONS"
if [ -n "$DIAG" ] && [ ! -f "$DIAG" ]; then
  echo "ERROR: diagnostics script '$DIAG' not found" >&2
  exit 1
fi

for t in qemu-system-arm dumpimage dtc mcopy sfdisk gzip; do
  command -v "$t" >/dev/null 2>&1 || { echo "ERROR: utility '$t' is missing" >&2; exit 1; }
done

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

echo "== unpacking the image =="
gzip -dc "$IMG_GZ" > "$WORK/disk.img"
echo "   size: $(wc -c < "$WORK/disk.img") bytes"

# Модель SD-карты в QEMU принимает только размер-степень-двойки, а образ
# усечён (31 МБ при разделах 16 + 200 МБ). Дополняем нулями до ближайшей
# степени двойки не меньше QEMU_DISK_MIN_MB: если образ вырастет, truncate не урежет его.
need="$(wc -c < "$WORK/disk.img")"
size=$(( QEMU_DISK_MIN_MB * 1024 * 1024 ))
while [ "$size" -lt "$need" ]; do
  size=$((size * 2))
done
truncate -s "$size" "$WORK/disk.img"
echo "   size for QEMU: $size bytes"

echo "== locating the FAT partition =="
# Номер корневого раздела не зашит: он берётся из разметки образа, чтобы
# проверка пережила смену раскладки (root= в командной строке ядра).
fat_off="$(bash "$HERE/scripts/partitions.sh" fat-offset "$WORK/disk.img")"
fat_part="$(bash "$HERE/scripts/partitions.sh" fat-index "$WORK/disk.img")"
root_part="$(bash "$HERE/scripts/partitions.sh" root-index "$WORK/disk.img")"
if [ -z "$fat_off" ]; then
  echo "ERROR: FAT partition not found" >&2
  exit 1
fi
[ -n "$root_part" ] || root_part=2
[ -n "$fat_part" ] || fat_part=1
QEMU_FAT_DEV="/dev/${QEMU_ROOT_DISK}p${fat_part}"
echo "   FAT at offset $fat_off, FAT partition #$fat_part, root partition #$root_part"

echo "== extracting $FIT_FILE =="
export MTOOLS_SKIP_CHECK=1
mcopy -i "$WORK/disk.img@@$fat_off" "::$FIT_FILE" "$WORK/$FIT_FILE"
dumpimage -l "$WORK/$FIT_FILE"

# Свежая диагностика кладётся рядом с FIT в FAT-раздел. Гостю она доступна
# как раздел /dev/mmcblk0p1; запуск идёт через sh, права не требуются.
FAT_DIAG="$(basename "$DIAG_SCRIPT")"
if [ -n "$DIAG" ]; then
  echo "== staging the diagnostics script into the FAT partition =="
  mcopy -o -i "$WORK/disk.img@@$fat_off" "$DIAG" "::$FAT_DIAG"
fi

echo "== extracting the kernel and DTB =="
dumpimage -l "$WORK/$FIT_FILE" > "$WORK/fit.list"
# Порядок образов в FIT может измениться: ищем по типу, индексы 0/1 — запасной путь.
kidx="$(bash "$HERE/scripts/fit.sh" index "$WORK/$FIT_FILE" "$FIT_TYPE_KERNEL")"
didx="$(bash "$HERE/scripts/fit.sh" index "$WORK/$FIT_FILE" "$FIT_TYPE_DTB")"
[ -n "$kidx" ] || kidx=0
[ -n "$didx" ] || didx=1
echo "   FIT images: kernel #$kidx, DTB #$didx"

# Адрес загрузки ядра берём из FIT: QEMU для arm32 ставит PC по заголовку
# uImage. Прежняя сборка линкует ядро на 0x8000, но при смене конфигурации
# адрес может измениться — тогда зашитое значение сломает загрузку.
fit_field() {
  awk -v idx="$1" -v key="$2" '
    /^ *Image [0-9]+/ { cur=$2; sub(/[^0-9].*/, "", cur); next }
    cur == idx && index($0, key ":") { sub(".*" key ": *", ""); print; exit }
  ' "$WORK/fit.list"
}
load_addr="$(fit_field "$kidx" "Load Address")"
[ -n "$load_addr" ] || load_addr="0x8000"
echo "   kernel load address: $load_addr"
dumpimage -T flat_dt -p "$kidx" -o "$WORK/kernel.gz" "$WORK/$FIT_FILE" >/dev/null
dumpimage -T flat_dt -p "$didx" -o "$WORK/board.dtb" "$WORK/$FIT_FILE" >/dev/null
if [ "$(head -c2 "$WORK/kernel.gz" | od -An -tx1 | tr -d ' \n')" = "1f8b" ]; then
  gunzip -c "$WORK/kernel.gz" > "$WORK/Image"
else
  cp "$WORK/kernel.gz" "$WORK/Image"
fi
echo "   kernel: $(wc -c < "$WORK/Image") bytes, DTB: $(wc -c < "$WORK/board.dtb") bytes"

# QEMU не эмулирует подтяжки MIO: кнопки объявлены активным низким уровнем
# (флаг 0x1) и читаются как нажатые. gpio-button-hotplug сообщает о нажатии при
# инициализации, rc.button/failsafe пишет имя кнопки в /tmp/failsafe_button,
# и 30_failsafe_wait включает failsafe вместо обычной загрузки. На плате кнопки
# отпущены подтяжками; это свойство эмулятора, а не дефект образа (BL-002).
# Поэтому только для QEMU у кнопок узла gpio-keys снимается активный низкий
# уровень: отпущенная линия, как на плате. Остальное дерево не меняется;
# поведение кнопок проверяется на плате, профиль qemu даёт SKIP.
echo "== adapting the device tree for QEMU =="
dtc -I dtb -O dts -o "$WORK/board.dts" "$WORK/board.dtb"
awk '
{
  line = $0
  if (inkeys) {
    if (line ~ /gpios = <0x[0-9a-f]+ 0x[0-9a-f]+ 0x0*1>/) sub(/0x0*1>/, "0x0>", line)
    print line
    opens = gsub(/\{/, "{", line)
    closes = gsub(/\}/, "}", line)
    depth += opens - closes
    if (depth <= 0) inkeys = 0
    next
  }
  print
  if (line ~ /^[ \t]*gpio-keys \{/) { inkeys = 1; depth = 1 }
}
' "$WORK/board.dts" > "$WORK/board-qemu.dts"
adapted="$(grep -Ec 'gpios = <0x[0-9a-f]+ 0x[0-9a-f]+ 0x0>;' "$WORK/board-qemu.dts" || true)"
if [ "${adapted:-0}" -lt 1 ]; then
  echo "ERROR: the gpio-keys node is missing in the device tree" >&2
  exit 1
fi
echo "   buttons adapted: $adapted"
dtc -I dts -O dtb -o "$WORK/board-qemu.dtb" "$WORK/board-qemu.dts"

# QEMU для arm32 грузит голый Image по 0x10000, а ядро слинковано по адресу
# из FIT (обычно 0x8000). Заворачиваем Image в uImage с явными адресами —
# QEMU читает их из заголовка и ставит PC правильно.
mkimage -A arm -O linux -T kernel -C none -a "$load_addr" -e "$load_addr" \
        -n "openwrt-qemu-smoke" -d "$WORK/Image" "$WORK/kernel.uImage" >/dev/null
echo "   uImage: $(wc -c < "$WORK/kernel.uImage") bytes (load/entry $load_addr)"

echo "== booting in QEMU (timeout ${TIMEOUT}s) =="
# Консоль платы — ttyPS0 = serial@e0001000 = второй UART QEMU (serial_hd(1)),
# поэтому первый отдаём в null, второй — в stdio. Дисплей не нужен.
#
# stdin QEMU — файл-очередь (FIFO): через него в консоль уходят команды
# диагностики. Оба конца держим открытыми (<>), иначе QEMU получит EOF
# на пустом вводе и завершится раньше времени.
FIFO="$WORK/serial.in"
mkfifo "$FIFO"
exec 3<>"$FIFO"

set +e
timeout "$TIMEOUT" qemu-system-arm \
  -M "$QEMU_MACHINE" -m "$QEMU_MEMORY_MB" -display none -monitor none \
  -serial null -serial stdio \
  -kernel "$WORK/kernel.uImage" -dtb "$WORK/board-qemu.dtb" \
  -append "console=$QEMU_CONSOLE root=/dev/${QEMU_ROOT_DISK}p${root_part} rw rootwait" \
  -drive "file=$WORK/disk.img,format=raw,if=sd" \
  < "$FIFO" > "$WORK/serial.log" 2>&1 &
QPID=$!
set -e

# Ожидание строки в журнале: 0 — строка появилась, 1 — таймаут или QEMU
# завершился (ждать больше нечего).
wait_log() {
  pattern="$1"
  limit="$2"
  i=0
  while [ "$i" -lt "$limit" ]; do
    if grep -qaE "$pattern" "$WORK/serial.log" 2>/dev/null; then
      return 0
    fi
    kill -0 "$QPID" 2>/dev/null || return 1
    sleep 1
    i=$((i + 1))
  done
  return 1
}

booted=0
# Ждём появления консоли: в QEMU строка «procd: - init complete -» не печатается —
# инициализация не доходит до конца (сеть и часы отсутствуют). Готовность
# диагностики обеспечивает цикл ожидания исполняемого файла ниже: uci-defaults
# выставляет права во время init, и цикл дождётся их появления.
if wait_log "procd: - init complete -|Please press Enter to activate" "$TIMEOUT"; then
  booted=1
fi

# Диагностика тем же скриптом, что запускает пользователь на плате:
# профиль qemu пропускает проверки, для которых нужны FPGA и NAND.
# Готовность — не «файл исполняемый» и не «консоль появилась», а «uci-defaults
# применились»: успешные файлы /etc/uci-defaults удаляются в конце их обработки.
# Поэтому ждём исчезновения наших скриптов, а не появления консоли.
# Список файлов, исчезновение которых означает, что uci-defaults применились,
# и путь диагностики в образе — из configs/image_expectations.txt.
WAIT_EXPR=""
while IFS= read -r f; do
  [ -n "$f" ] || continue
  if [ -z "$WAIT_EXPR" ]; then
    WAIT_EXPR="[ -e $f ]"
  else
    WAIT_EXPR="$WAIT_EXPR || [ -e $f ]"
  fi
done < <(manifest_section "$MANIFEST" qemu_wait_absent)
[ -n "$WAIT_EXPR" ] || WAIT_EXPR="false"
DIAG_IN_IMAGE="$(manifest_section "$MANIFEST" qemu_diag_path | head -1)"
if [ -z "$DIAG_IN_IMAGE" ]; then
  # Путь диагностики в образе выводится из DIAG_SCRIPT: files/myscripts/X -> /myscripts/X.
  diag_rel="${DIAG_SCRIPT#"$ROOTFS_FILES_DIR"/}"
  DIAG_IN_IMAGE="/${diag_rel%/*}/$FAT_DIAG"
fi

if [ "$booted" -eq 1 ]; then
  printf '\n' >&3
  sleep 1
  if [ -n "$DIAG" ]; then
    echo "== running the staged diagnostics script (qemu profile) =="
    # shellcheck disable=SC2016  # команда уходит в гостевой shell как есть
    printf 'i=0; while [ $i -lt %s ] && { %s; }; do i=$((i+1)); sleep 1; done; if [ -e %s/%s ]; then sh %s/%s --profile qemu; else mkdir -p /tmp/fat; mount -t vfat %s /tmp/fat; sh /tmp/fat/%s --profile qemu; fi\n' \
      "$QEMU_DIAG_TIMEOUT" "$WAIT_EXPR" "$QEMU_FAT_MOUNT" "$FAT_DIAG" "$QEMU_FAT_MOUNT" "$FAT_DIAG" "$QEMU_FAT_DEV" "$FAT_DIAG" >&3
  else
    echo "== running $DIAG_IN_IMAGE (qemu profile) =="
    # shellcheck disable=SC2016  # команда уходит в гостевой shell как есть
    printf 'i=0; while [ $i -lt %s ] && { %s; }; do i=$((i+1)); sleep 1; done; %s --profile qemu\n' \
      "$QEMU_DIAG_TIMEOUT" "$WAIT_EXPR" "$DIAG_IN_IMAGE" >&3
  fi
  wait_log 'RESULT: (PASS|FAIL)' "$TIMEOUT" || true
fi

# Завершение: команда poweroff, затем сигнал по таймауту-обёртке.
printf 'poweroff -f\n' >&3 2>/dev/null || true
sleep 2
set +e
kill "$QPID" 2>/dev/null
wait "$QPID" 2>/dev/null
exec 3>&-
set -e

# если задан QEMU_LOG — сохраняем лог вне временного каталога (для артефакта CI)
if [ -n "${QEMU_LOG:-}" ]; then
  cp "$WORK/serial.log" "$QEMU_LOG"
fi

echo "== serial console (tail) =="
tail -n 120 "$WORK/serial.log" || true

echo "== diagnostics summary =="
grep -aE '^(FAIL|SKIP|TOTAL|RESULT)' "$WORK/serial.log" | tail -n 40 || true
# BG-001: машинный итог для человека и конвейера. Считаются три проверки:
# загрузка дошла до init, в журнале нет kernel panic, диагностика дала PASS.
pass=0
fail=0
if grep -qa "Kernel panic" "$WORK/serial.log"; then
  echo "FAIL: kernel panic" >&2
  fail=$((fail + 1))
fi
if [ "$booted" -eq 1 ]; then
  pass=$((pass + 1))
else
  echo "FAIL: no boot signs in the log" >&2
  fail=$((fail + 1))
fi
if grep -qa "RESULT: PASS" "$WORK/serial.log"; then
  pass=$((pass + 1))
else
  echo "FAIL: diagnostics reported RESULT: FAIL or did not finish" >&2
  fail=$((fail + 1))
fi
printf 'TOTAL pass=%s fail=%s skip=0\n' "$pass" "$fail"
if [ "$fail" -eq 0 ]; then
  printf '%s: system booted, diagnostics reported no FAIL\n' PASS
  # OW-005: наблюдаемый итог первого запуска — отдельная строка рядом с RESULT (BG-001).
  echo "BOOT: PASS"
  echo "RESULT: PASS"
  exit 0
fi
echo "BOOT: FAIL"
echo "RESULT: FAIL"
exit 1
