#!/usr/bin/env bash
set -u

APP="loganaliz"
VERSION="1.0.0"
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

filter_date() {
  local giris=$1 cikis=$2

  if [[ -z $FROM_DATE && -z $TO_DATE ]]; then
    cp "$giris" "$cikis"
    return 0
  fi

  awk -v from="$FROM_DATE" -v to="$TO_DATE" -v year="$(date '+%Y')" -v month="$((10#$(date '+%m')))" '
    BEGIN {
      split("Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec", m, " ")
      for (i = 1; i <= 12; i++) MO[m[i]] = i
    }
    {
      day = ""
      if ($0 ~ /^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]/) {
        day = substr($0, 1, 10)
      } else if ($0 ~ /^[A-Z][a-z][a-z] [ 0-9][0-9] /) {
        mo = MO[substr($0, 1, 3)]
        d = substr($0, 5, 2) + 0
        y = year + 0
        if (mo > month + 2) y = y - 1
        day = sprintf("%04d-%02d-%02d", y, mo, d)
      }
      if (day == "") next
      if (from != "" && day < from) next
      if (to != "" && day > to) next
      print
    }
  ' "$giris" >"$cikis"
}

filter_keyword() {
  local giris=$1 cikis=$2

  if [[ -n $KEYWORD ]]; then
    grep -i -- "$KEYWORD" "$giris" >"$cikis" || true
  else
    cp "$giris" "$cikis"
  fi
}

analyze() {
  [[ -n $LOG ]] || die 2 "Log dosyası belirtilmedi"
  [[ -e $LOG ]] || die 2 "Log dosyası bulunamadı: $LOG"
  [[ -r $LOG ]] || die 4 "Log okunamıyor (yetki): $LOG"
  [[ $TOP_N =~ ^[0-9]+$ ]] || die 2 "TOP_N sayı olmalı"
  [[ $THRESHOLD =~ ^[0-9]+$ ]] || die 2 "THRESHOLD sayı olmalı"
  [[ -n $TOP ]] || TOP=$TOP_N
  [[ $TOP =~ ^[0-9]+$ ]] || die 2 "TOP sayı olmalı"
  ((TOP >= 1)) || die 2 "TOP en az 1 olmalı"

  if [[ -n $FROM_DATE ]]; then
    valid_date "$FROM_DATE" || die 2 "Geçersiz başlangıç tarihi: $FROM_DATE (YYYY-AA-GG)"
  fi
  if [[ -n $TO_DATE ]]; then
    valid_date "$TO_DATE" || die 2 "Geçersiz bitiş tarihi: $TO_DATE (YYYY-AA-GG)"
  fi
  if [[ -n $FROM_DATE && -n $TO_DATE && $FROM_DATE > $TO_DATE ]]; then
    die 2 "Başlangıç tarihi bitişten sonra olamaz"
  fi

  IS_DIZIN="$(mktemp -d)" || die 1 "Geçici dizin oluşturulamadı"
  trap '[[ -n $IS_DIZIN ]] && rm -rf "$IS_DIZIN"' EXIT

  TOTAL=$(wc -l <"$LOG")
  filter_date "$LOG" "$IS_DIZIN/tarih.txt"
  filter_keyword "$IS_DIZIN/tarih.txt" "$IS_DIZIN/kelime.txt"
  MATCHED=$(wc -l <"$IS_DIZIN/kelime.txt")

  FAIL=$(grep -ciE 'failed password|authentication failure|invalid user|incorrect password' "$IS_DIZIN/kelime.txt" || true)
  OK=$(grep -c 'Accepted' "$IS_DIZIN/kelime.txt" || true)

  grep -iE 'failed password|authentication failure|invalid user' "$IS_DIZIN/kelime.txt" 2>>"$HATA_DOSYA" |
    grep -oE '([0-9]{1,3}\.){3}[0-9]{1,3}' |
    sort | uniq -c | sort -rn | head -n "$TOP" >"$IS_DIZIN/ip.txt"

  grep -iE 'error|failed|failure|denied|refused|timeout' "$IS_DIZIN/kelime.txt" 2>>"$HATA_DOSYA" |
    sed -E -e 's/^[A-Z][a-z]{2} [ 0-9]{1,2} [0-9]{2}:[0-9]{2}:[0-9]{2} [^ ]+ //' \
      -e 's/^[0-9]{4}-[0-9]{2}-[0-9]{2}[T ][0-9:.]+[^ ]* [^ ]+ //' |
    sed -E -e 's/\[[0-9]+\]//g' -e 's/([0-9]{1,3}\.){3}[0-9]{1,3}/<ip>/g' -e 's/[0-9]+/<n>/g' |
    sort | uniq -c | sort -rn | head -n "$TOP" >"$IS_DIZIN/hata.txt"

  head -n 5 "$IS_DIZIN/kelime.txt" >"$IS_DIZIN/ornek.txt" 2>/dev/null || true

  write_report
  log_msg "Analiz bitti: $RAPOR"
}

write_report() {
  local stamp
  stamp="$(date '+%Y%m%d-%H%M%S')"

  if [[ -z $OUT ]]; then
    RAPOR="$REPORT_DIR/log-rapor-$stamp.txt"
  elif [[ -d $OUT ]]; then
    RAPOR="$OUT/log-rapor-$stamp.txt"
  else
    RAPOR="$OUT"
  fi

  mkdir -p "$(dirname "$RAPOR")" 2>/dev/null || die 4 "Rapor dizini oluşturulamadı"

  {
    echo "=============================================="
    echo "              LOG ANALİZ RAPORU"
    echo "=============================================="
    echo "Rapor zamanı   : $(date '+%Y-%m-%d %H:%M:%S')"
    echo "Log dosyası    : $LOG"
    echo "Tarih aralığı  : ${FROM_DATE:-yok} - ${TO_DATE:-yok}"
    echo "Anahtar kelime : ${KEYWORD:-(yok)}"
    echo
    echo "1) ÖZET"
    echo "----------------------------------------------"
    echo "Okunan satır        : $TOTAL"
    echo "Filtreden geçen     : $MATCHED"
    echo "Başarısız giriş     : $FAIL"
    echo "Başarılı giriş      : $OK"
    echo
    echo "2) EN ÇOK DENEYEN IP ADRESLERİ"
    echo "----------------------------------------------"
    if [[ -s $IS_DIZIN/ip.txt ]]; then
      awk '{ printf "  %-6s %s\n", $1, $2 }' "$IS_DIZIN/ip.txt"
    else
      echo "  kayıt yok"
    fi
    echo
    echo "3) EN SIK GÖRÜLEN HATA MESAJLARI"
    echo "----------------------------------------------"
    if [[ -s $IS_DIZIN/hata.txt ]]; then
      sed 's/^[[:space:]]*/  /' "$IS_DIZIN/hata.txt"
    else
      echo "  kayıt yok"
    fi
    echo
    echo "4) ÖRNEK KAYITLAR"
    echo "----------------------------------------------"
    if [[ -s $IS_DIZIN/ornek.txt ]]; then
      sed 's/^/  /' "$IS_DIZIN/ornek.txt"
    else
      echo "  kayıt yok"
    fi
    echo
    echo "5) UYARILAR"
    echo "----------------------------------------------"
    if ((FAIL >= THRESHOLD)); then
      echo "  [!] $FAIL başarısız giriş denemesi, eşiği ($THRESHOLD) aştı."
    fi
    if ((MATCHED == 0)); then
      echo "  [!] Süzgeçlere uyan kayıt bulunamadı."
    fi
    if ((FAIL < THRESHOLD && MATCHED > 0)); then
      echo "  Önemli bir uyarı yok."
    fi
    echo
    echo "Rapor sonu - $APP v$VERSION"
  } >"$RAPOR" || die 4 "Rapor yazılamadı"
}

cron_add() {
  local time=${1:-$CRON_TIME}
  local line

  need crontab
  line="$time $SCRIPT_PATH --mode cli --auto --quiet --out \"$REPORT_DIR/\" >> \"$LOG_DOSYA\" 2>> \"$HATA_DOSYA\" # loganaliz"

  { crontab -l 2>/dev/null | grep -v '# loganaliz' || true; echo "$line"; } |
    crontab - 2>/dev/null || die 1 "crontab güncellenemedi"

  echo "Görev eklendi: $time"
  log_msg "Cron eklendi: $time"
}

cron_remove() {
  need crontab
  crontab -l 2>/dev/null | grep -v '# loganaliz' | crontab - 2>/dev/null || true
  echo "Görev kaldırıldı"
  log_msg "Cron kaldirildi"
}

cron_list() {
  need crontab
  crontab -l 2>/dev/null | grep '# loganaliz' || echo "Kayıtlı görev yok"
}

gui_main() {
  need zenity
  [[ -n ${DISPLAY:-} ]] || die 3 "Grafik oturum bulunamadı"

  local secim form
  secim=$(zenity --list --title="Log Analiz" --text="İşlem seçin:" \
    --column="No" --column="İşlem" 1 "Analiz et" 2 "Çıkış" 2>/dev/null) || exit 0
  secim="${secim%%|*}"
  [[ $secim == 1 ]] || exit 0

  LOG=$(zenity --file-selection --title="Log dosyası seçin" --filename="$LOG_DIR/" 2>/dev/null) || exit 0
  [[ -f $LOG ]] || die 4 "Dosya bulunamadı: $LOG"

  form=$(zenity --forms --title="Parametreler" --width=500 \
    --add-entry="Başlangıç tarihi (YYYY-AA-GG)" \
    --add-entry="Bitiş tarihi (YYYY-AA-GG)" \
    --add-entry="Anahtar kelime" \
    --add-entry="Listelenecek kayıt sayısı" 2>/dev/null) || exit 0

  IFS='|' read -r FROM_DATE TO_DATE KEYWORD_OPT TOP <<<"$form"
  [[ -n $KEYWORD_OPT ]] && KEYWORD="$KEYWORD_OPT"

  analyze
  zenity --text-info --title="Rapor" --filename="$RAPOR" --width=900 --height=600 2>/dev/null || true
}

tui_main() {
  need whiptail
  [[ -t 0 ]] || die 3 "TUI için terminal gerekli"

  local secim
  secim=$(whiptail --title "Log Analiz" --menu "İşlem seçin:" 15 60 3 \
    1 "Analiz et" 2 "Çıkış" 3>&1 1>&2 2>&3) || exit 0
  [[ $secim == 1 ]] || exit 0

  LOG=$(whiptail --title "Log Analiz" --inputbox "Log dosyası yolu:" 10 70 "$LOG_DIR/auth.log" 3>&1 1>&2 2>&3) || exit 0
  [[ -f $LOG ]] || die 4 "Dosya bulunamadı: $LOG"

  FROM_DATE=$(whiptail --title "Log Analiz" --inputbox "Başlangıç tarihi (YYYY-AA-GG):" 10 70 3>&1 1>&2 2>&3) || exit 0
  TO_DATE=$(whiptail --title "Log Analiz" --inputbox "Bitiş tarihi (YYYY-AA-GG):" 10 70 3>&1 1>&2 2>&3) || exit 0
  KEYWORD_OPT=$(whiptail --title "Log Analiz" --inputbox "Anahtar kelime:" 10 70 3>&1 1>&2 2>&3) || exit 0
  [[ -n $KEYWORD_OPT ]] && KEYWORD="$KEYWORD_OPT"
  TOP=$(whiptail --title "Log Analiz" --inputbox "Listelenecek kayıt sayısı:" 10 70 "$TOP_N" 3>&1 1>&2 2>&3) || exit 0

  analyze
  whiptail --title "Rapor" --scrolltext --textbox "$RAPOR" 35 100 3>&1 1>&2 2>&3 || true
}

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
