#!/usr/bin/env bash
set -u

APP="loganaliz"
VERSION="0.1.0"
SCRIPT_PATH="$(readlink -f "$0" 2>/dev/null || echo "$0")"

HOME_DIR="${HOME:-/tmp}"
LOG_DOSYA="$HOME_DIR/.loganaliz.log"
HATA_DOSYA="$HOME_DIR/.loganaliz-hata.log"
REPORT_DIR="$HOME_DIR/loganaliz-raporlar"
IS_DIZIN=""

LOG_DIR="/var/log"
TOP_N=10
THRESHOLD=20
CRON_TIME="0 3 * * *"
KEYWORD=""

MODE="auto"
LOG=""
AUTO=0
FROM_DATE=""
TO_DATE=""
KEYWORD_OPT=""
OUT=""
TOP=""
QUIET=0
CRON_ADD=""
CRON_ADD_SET=0
CRON_REMOVE=0
CRON_LIST=0
LIST_LOGS=0
SHOW_HELP=0
SHOW_VERSION=0

RAPOR=""
TOTAL=0
MATCHED=0
FAIL=0
OK=0

log_msg() {
  echo "$(date '+%Y-%m-%d %H:%M:%S') $*" >>"$LOG_DOSYA"
}

die() {
  local code=$1
  shift
  local msg="$*"
  echo "$(date '+%Y-%m-%d %H:%M:%S') HATA: $msg" >>"$LOG_DOSYA"
  echo "Hata: $msg" >&2
  if [[ $MODE == gui ]] && command -v zenity >/dev/null 2>&1; then
    zenity --error --title="Log Analiz" --text="$msg" >/dev/null 2>&1 || true
  elif [[ $MODE == tui ]] && command -v whiptail >/dev/null 2>&1; then
    whiptail --title "Log Analiz" --msgbox "$msg" 10 70 3>&1 1>&2 2>&3 || true
  fi
  exit "$code"
}

need() {
  local cmd
  for cmd in "$@"; do
    command -v "$cmd" >/dev/null 2>&1 || die 3 "Gerekli komut yok: $cmd"
  done
}

read_config() {
  local file=$1 line key value
  [[ -r $file ]] || return 0

  while IFS= read -r line || [[ -n $line ]]; do
    [[ $line =~ ^[[:space:]]*(#|$) ]] && continue
    [[ $line == *=* ]] || continue

    key="${line%%=*}"
    value="${line#*=}"
    value="${value%\"}"
    value="${value#\"}"

    case $key in
      LOG_DIR) LOG_DIR="$value" ;;
      REPORT_DIR) REPORT_DIR="$value" ;;
      TOP_N) TOP_N="$value" ;;
      THRESHOLD) THRESHOLD="$value" ;;
      CRON_TIME) CRON_TIME="$value" ;;
    esac
  done <"$file"
}

load_config() {
  read_config "/etc/loganaliz.conf"
  read_config "$HOME_DIR/.config/loganaliz.conf"
}

apply_env() {
  [[ -n ${LOGANALIZ_LOG_DIR:-} ]] && LOG_DIR="$LOGANALIZ_LOG_DIR"
  [[ -n ${LOGANALIZ_REPORT_DIR:-} ]] && REPORT_DIR="$LOGANALIZ_REPORT_DIR"
  [[ -n ${LOGANALIZ_TOP_N:-} ]] && TOP_N="$LOGANALIZ_TOP_N"
  [[ -n ${LOGANALIZ_THRESHOLD:-} ]] && THRESHOLD="$LOGANALIZ_THRESHOLD"
}

auto_log() {
  local name
  for name in auth.log secure syslog messages; do
    if [[ -r $LOG_DIR/$name ]]; then
      LOG="$LOG_DIR/$name"
      return 0
    fi
  done
  die 4 "Otomatik log bulunamadı: $LOG_DIR"
}

list_logs() {
  local name found=0
  for name in auth.log secure syslog messages kern.log daemon.log; do
    if [[ -r $LOG_DIR/$name ]]; then
      echo "  $LOG_DIR/$name"
      found=1
    fi
  done
  ((found == 0)) && echo "  okunabilir log yok ($LOG_DIR)"
  return 0
}

valid_date() {
  [[ $1 =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || return 1
  date -d "$1" >/dev/null 2>&1
}

filter_date() { die 3 "Bu özellik bu sürümde henüz eklenmedi."; }

filter_keyword() { die 3 "Bu özellik bu sürümde henüz eklenmedi."; }

analyze() { die 3 "Bu özellik bu sürümde henüz eklenmedi."; }

write_report() { die 3 "Bu özellik bu sürümde henüz eklenmedi."; }

cron_add() { die 3 "Bu özellik bu sürümde henüz eklenmedi."; }

cron_remove() { die 3 "Bu özellik bu sürümde henüz eklenmedi."; }

cron_list() { die 3 "Bu özellik bu sürümde henüz eklenmedi."; }

gui_main() { die 3 "Bu özellik bu sürümde henüz eklenmedi."; }

tui_main() { die 3 "Bu özellik bu sürümde henüz eklenmedi."; }

usage() {
  cat <<'EOF'
Kullanım: loganaliz.sh [SEÇENEK]

  -m, --mode KİP     cli | tui | gui
      --gui          Grafik arayüz
      --tui          Terminal arayüzü
  -l, --log DOSYA    Analiz edilecek log dosyası
  -a, --auto         auth.log/syslog seç
      --list-logs    Okunabilir logları listele
  -f, --from TARIH   Başlangıç (YYYY-AA-GG)
  -t, --to TARIH     Bitiş (YYYY-AA-GG)
  -k, --keyword IFADE Anahtar kelime
  -o, --out YOL      Rapor dosyası veya dizini
  -n, --top SAYI     Listelenecek kayıt sayısı
      --cron-add [IFADE]  crontab'a görev ekle
      --cron-list    Görevleri göster
      --cron-remove  Görevleri kaldır
  -q, --quiet        Özet çıktıyı kapat
  -V, --version      Sürüm
  -h, --help         Yardım
EOF
}

parse_args() {
  while (($# > 0)); do
    case $1 in
      -h | --help) SHOW_HELP=1; shift ;;
      -V | --version) SHOW_VERSION=1; shift ;;
      -m | --mode) MODE="${2:-}"; shift 2 ;;
      --gui) MODE="gui"; shift ;;
      --tui) MODE="tui"; shift ;;
      -l | --log) LOG="${2:-}"; shift 2 ;;
      -a | --auto) AUTO=1; shift ;;
      -f | --from) FROM_DATE="${2:-}"; shift 2 ;;
      -t | --to) TO_DATE="${2:-}"; shift 2 ;;
      -k | --keyword) KEYWORD="${2:-}"; shift 2 ;;
      -o | --out) OUT="${2:-}"; shift 2 ;;
      -n | --top) TOP="${2:-}"; shift 2 ;;
      --cron-add)
        CRON_ADD_SET=1
        if [[ ${2:-} == *" "* ]]; then
          CRON_ADD="$2"
          shift 2
        else
          shift
        fi
        ;;
      --cron-list) CRON_LIST=1; shift ;;
      --cron-remove) CRON_REMOVE=1; shift ;;
      --list-logs) LIST_LOGS=1; shift ;;
      -q | --quiet) QUIET=1; shift ;;
      *) echo "Bilinmeyen seçenek: $1" >&2; usage >&2; exit 2 ;;
    esac
  done
}

choose_mode() {
  if ((CRON_LIST || CRON_REMOVE || CRON_ADD_SET || LIST_LOGS)) || ((AUTO)) || [[ -n $LOG$FROM_DATE$TO_DATE$OUT$TOP ]]; then
    MODE="cli"
  elif [[ -n ${DISPLAY:-} ]] && command -v zenity >/dev/null 2>&1; then
    MODE="gui"
  elif [[ -t 0 ]] && command -v whiptail >/dev/null 2>&1; then
    MODE="tui"
  else
    MODE="cli"
  fi
}

cli_main() {
  if ((LIST_LOGS)); then list_logs; exit 0; fi
  if ((CRON_LIST)); then cron_list; exit 0; fi
  if ((CRON_REMOVE)); then cron_remove; exit 0; fi
  if ((CRON_ADD_SET)); then cron_add "${CRON_ADD:-$CRON_TIME}"; exit 0; fi

  ((AUTO)) && [[ -z $LOG ]] && auto_log
  [[ -n $LOG ]] || die 2 "Log belirtilmedi (--log veya --auto)"

  analyze
  ((QUIET)) || echo "Rapor: $RAPOR"
}

main() {
  parse_args "$@"

  if ((SHOW_HELP)); then
    usage
    exit 0
  fi
  if ((SHOW_VERSION)); then
    echo "$APP $VERSION"
    exit 0
  fi

  load_config
  apply_env

  [[ $MODE =~ ^(cli|tui|gui|auto)$ ]] || die 2 "Geçersiz kip: $MODE"
  [[ $MODE == auto ]] && choose_mode

  log_msg "Basladi: kip=$MODE kullanici=$(id -un 2>/dev/null || echo '?')"

  case $MODE in
    gui) gui_main ;;
    tui) tui_main ;;
    cli) cli_main ;;
  esac
}

main "$@"
