**Log Analiz Aracı (loganaliz)**

BLM0365 Linux Araçları ve Kabuk Programlama  
2026-2027 Güz Dönemi Projesi — Modül 3.2: Log Analiz ve Raporlama Aracı (Pardus)

# **1\. Proje Hakkında**

loganaliz, Pardus (Debian tabanlı) üzerinde çalışan tek dosyalık bir Bash aracıdır. /var/log altındaki günlük dosyalarını analiz eder; başarısız giriş denemelerini, en çok deneme yapan IP adreslerini ve en sık görülen hata mesajlarını bulur. Tarih aralığı ve anahtar kelime ile süzme yapar ve sonucu özet tablo içeren bir metin raporu olarak dosyaya yazar.

Araç üç kipte çalışır: GUI (Zenity), TUI (whiptail) ve CLI (cron dostu). Üç kip de aynı analiz fonksiyonlarını çağırır; proje tek bir loganaliz.sh dosyasından oluşur.

## **Depo Yapısı**

Proje tek bir betik dosyasından oluşur. Rapor ekran görüntüleri dosya içinde sağlanmıştır

loganaliz.sh -> analiz aracı scripti (tek dosya)

proje_ekran_goruntuleri -> ekran görüntüleri dosyası

README.md -> docx'den markdowna çevrilmiş dosya

# **2\. Özellikler**

## **Log seçimi**

* /var/log altındaki auth.log, secure, syslog ve messages dosyalarını otomatik bulur (--auto).  
* GUI’de dosya seçici, TUI’de yol sorusu, CLI’de \--log ile dosya seçimi.  
* \--list-logs ile okunabilir günlükleri listeler.

## **Analiz**

* Başarısız giriş denemeleri (SSH Failed password, PAM authentication failure, invalid user).  
* En çok deneme yapan IP adresleri.  
* En sık görülen hata mesajları (IP, port ve sayılar maskelenerek gruplanır).  
* Tarih aralığı (--from / \--to) ve anahtar kelime (--keyword) süzgeci.  
* Eşik aşımı uyarısı (THRESHOLD).

## **Raporlama**

* Beş bölümlü metin raporu: özet, IP adresleri, hata mesajları, örnek kayıtlar, uyarılar.  
* \--out ile dosya veya dizin hedefi; dizin verilirse zaman damgalı ad üretilir.

## **Diğer**

* Zaman damgalı işlem ve hata günlüğü (\>\> ve 2\>\>).  
* crontab ile görev ekleme, listeleme, kaldırma.  
* Ayar dosyası (/etc/loganaliz.conf, \~/.config/loganaliz.conf) ve LOGANALIZ\_\* ortam değişkenleri.  
* Anlaşılır çıkış kodları: 0 başarılı, 1 genel hata, 2 kullanım hatası, 3 eksik araç, 4 izin hatası.

# **3\. Bağımlılıklar ve Kurulum**

## **3.1 Bağımlılıklar**

| Araç | Ne için | Kurulum |
| :---- | :---- | :---- |
| bash (4+) | Betiğin çalışması | Pardus’ta kurulu gelir |
| gawk | Tarih süzgeci (awk) | sudo apt install gawk |
| grep, sed, sort, uniq, head, wc, date | Analiz ve rapor | coreutils / grep / sed |
| zenity | GUI kipi | sudo apt install zenity |
| whiptail | TUI kipi | sudo apt install whiptail |
| cron | Zamanlanmış görev | sudo apt install cron |

**Tümünü tek komutla kurmak için:**

sudo apt update  
sudo apt install \-y gawk coreutils grep sed findutils zenity whiptail cron

## **3.2 Kurulum Adımları**

Depoyu klonlayın ve betiği çalıştırılabilir yapın:

git clone https\://github.com/Berra0zrl/linux\_proje.git  
cd linux\_proje  
chmod \+x loganaliz.sh

Ayrı bir kurulum adımı yoktur; betik bulunduğu dizinden çalışır. Yardım ve sürüm kontrolü:

./loganaliz.sh \--help  
./loganaliz.sh \--version

Not: /var/log/auth.log ve /var/log/syslog normal kullanıcıya kapalıdır; analiz için sudo gerekir.

## **3.3 Doğrulama**

sudo ./loganaliz.sh \--auto \--top 5  
ls \-l \~/loganaliz-raporlar/

# **4\. Kullanım — Üç Çalışma Kipi**

Betik, çalışma kipini \--mode ile veya \--gui / \--tui / \--cli kısayollarıyla seçer. Parametresiz çalıştırıldığında grafik oturum varsa GUI, yoksa TUI, o da yoksa CLI kullanılır.

## **4.1 GUI (Zenity)**

sudo ./loganaliz.sh \--gui

* Menüden “Analiz et” seçilir.  
* Açılan dosya seçiciden günlük dosyası seçilir.  
* Formda başlangıç/bitiş tarihi, anahtar kelime ve listelenecek kayıt sayısı girilir.  
* Rapor ayrı bir pencerede gösterilir.

* proje_ekran_goruntuleri/gui ekran görüntüleri 

## **4.2 TUI (whiptail)**

sudo ./loganaliz.sh \--tui

* Menüden “Analiz et” seçilir.  
* Log dosyası yolu, başlangıç/bitiş tarihi, anahtar kelime ve kayıt sayısı sorulur.  
* Rapor kaydırılabilir bir metin kutusunda gösterilir.

* proje_ekran_goruntuleri/tui ekran görüntüleri 

## **4.3 CLI (cron için)**

\# Varsayılan log (auth.log veya syslog)  
sudo ./loganaliz.sh \--auto  

* proje_ekran_goruntuleri/cli ekran görüntüleri 
   
\# Belirli log, son 5 kayıt  
sudo ./loganaliz.sh \--log /var/log/auth.log \--top 5  
   
\# Tarih aralığı \+ anahtar kelime  
sudo ./loganaliz.sh \--auto \--from 2025-11-01 \--to 2025-11-30 \--keyword 'Failed password'  
   
\# Raporu belirli dosyaya yaz  
sudo ./loganaliz.sh \--log /var/log/auth.log \--out \~/raporlar/auth.txt

| Seçenek | Açıklama |
| :---- | :---- |
| \-m, \--mode cli\|tui\|gui | Çalışma kipi |
| \--gui / \--tui / \--cli | Kip kısayolları |
| \-l, \--log DOSYA | Log dosyası (auth, syslog veya tam yol) |
| \-a, \--auto | auth.log/secure/syslog/messages içinden seç |
| \--list-logs | Okunabilir logları listele |
| \-f, \--from / \-t, \--to | Tarih aralığı (YYYY-AA-GG) |
| \-k, \--keyword | Anahtar kelime (büyük/küçük harf duyarsız) |
| \-o, \--out | Rapor dosyası veya dizini |
| \-n, \--top | Listelenecek kayıt sayısı |
| \--cron-add / \--cron-list / \--cron-remove | Zamanlanmış görev yönetimi |
| \-q, \--quiet / \-V / \-h | Sessiz çıktı / sürüm / yardım |

# **5\. Analiz Örneği**

Örnek günlük ile çalıştırıldığında terminal çıktısı:

\$ ./loganaliz.sh \--log ornek-auth.log \--top 5  
Rapor: /home/kullanici/loganaliz-raporlar/log-rapor-20261213-130000.txt

Rapor dosyasının ilk bölümleri:

\==============================================  
              LOG ANALİZ RAPORU  
\==============================================  
Rapor zamanı   : 2026-12-13 13:00:00  
Log dosyası    : ornek-auth.log  
Tarih aralığı  : yok \- yok  
Anahtar kelime : (yok)  
   
1\) ÖZET  
\----------------------------------------------  
Okunan satır        : 82  
Filtreden geçen     : 82  
Başarısız giriş     : 51  
Başarılı giriş      : 3  
   
2\) EN ÇOK DENEYEN IP ADRESLERİ  
\----------------------------------------------  
  30     203.0.113.66  
  15     198.51.100.23  
  4      192.0.2.44

# **6\. Rapor Bölümleri**

* 1\) ÖZET: okunan satır, filtreden geçen kayıt, başarısız/başarılı giriş sayısı.  
* 2\) EN ÇOK DENEYEN IP ADRESLERİ: adet ve IP adresi.  
* 3\) EN SIK GÖRÜLEN HATA MESAJLARI: maskelenmiş mesaj imzaları.  
* 4\) ÖRNEK KAYITLAR: filtreye uyan ilk beş satır.  
* 5\) UYARILAR: eşik aşımı ve boş sonuç uyarıları.

# **7\. Ayarlar**

Okunan dosyalar (kullanıcı dosyası sistemi geçersiz kılar):

* /etc/loganaliz.conf  
* \~/.config/loganaliz.conf

Öncelik: varsayılan \< ayar dosyası \< LOGANALIZ\_\* ortam değişkeni \< komut satırı.

LOG\_DIR="/var/log"  
REPORT\_DIR="/home/kullanici/loganaliz-raporlar"  
TOP\_N="10"  
THRESHOLD="20"  
CRON\_TIME="0 3 \* \* \*"

| Ortam değişkeni | Karşılığı |
| :---- | :---- |
| LOGANALIZ\_LOG\_DIR | LOG\_DIR |
| LOGANALIZ\_REPORT\_DIR | REPORT\_DIR |
| LOGANALIZ\_TOP\_N | TOP\_N |
| LOGANALIZ\_THRESHOLD | THRESHOLD |

# **8\. Zamanlanmış Görev (cron)**

loganaliz \--cron-add                 \# varsayılan: 0 3 \* \* \*  
loganaliz \--cron-add "0 \*/6 \* \* \*"   \# her 6 saatte bir  
loganaliz \--cron-list  
loganaliz \--cron-remove

Eklenen satır örneği:

0 3 \* \* \* /usr/local/bin/loganaliz \--mode cli \--auto \--quiet \--out "/root/loganaliz-raporlar/" \>\> "/root/.loganaliz.log" 2\>\> "/root/.loganaliz-hata.log" \# loganaliz

Görev satırı \# loganaliz işaretiyle eklenir; kaldırırken yalnızca bu satır silinir.

# **9\. Bölüm 4 — Zorunlu Özellikler Tablosu**

| No | Özellik | Dosya:satır | Nasıl karşılandı |
| :---- | :---- | :---- | :---- |
| 1 | Üç çalışma kipi | loganaliz.sh:317, 343, 434, 467 | \--gui/--tui/--cli; üç kip aynı analyze fonksiyonunu çağırır |
| 2 | Cron ile zamanlama | loganaliz.sh:291, 305, 312 | \--cron-add / \--cron-list / \--cron-remove |
| 3 | Günlük tutma | loganaliz.sh:44, 48, 296 | \>\> "\$LOG\_DOSYA" ve 2\>\> "\$HATA\_DOSYA" |
| 4 | Fonksiyonlar | loganaliz.sh:44-474 | 23 fonksiyon (log\_msg, die, analyze, write\_report, gui\_main ...) |
| 5 | Koşul ve döngüler | loganaliz.sh:184 (if), 73 (while), 106/117 (for), 391/467 (case) | if, case, for, while read |
| 6 | Dizi | loganaliz.sh:15, 106 | LOG\_CANDIDATES=(auth.log secure syslog messages) |
| 7 | Pipe zinciri | loganaliz.sh:205-207, 209-213 | grep \| sort \| uniq \-c \| sort \-rn \| head |
| 8 | Düzenli ifade | loganaliz.sh:128, 178, 205, 210 | grep \-E, sed \-E, \[\[ \=\~ \]\] |
| 9 | Ayarlar | loganaliz.sh:69, 92, 97 | Ayar dosyası \+ LOGANALIZ\_\* ortam değişkenleri |
| 10 | Hata kontrolü | loganaliz.sh:48, 62, 417, 462 | die, need, anlamlı çıkış kodları |

# **10\. Bölüm 3.2 — Modül Gereksinimleri**

| Gereksinim | Nerede | Açıklama |
| :---- | :---- | :---- |
| /var/log loglarını seçip analiz etme | auto\_log:104, list\_logs:115, gui\_main:317, tui\_main:343 | Dosya seçici \+ \--auto |
| Başarısız giriş denemeleri | analyze:174 | SSH/PAM desenleri |
| En çok deneme yapan IP | analyze:174, write\_report:221 | Adet \+ IP listesi |
| En sık hata mesajları | analyze:174, write\_report:221 | Maskelenmiş imzalar |
| Tarih aralığına göre süzme | filter\_date:132 | awk ile tarih karşılaştırma |
| Anahtar kelimeye göre süzme | filter\_keyword:164 | grep \-i |
| Özet tablonun dosyaya yazılması | write\_report:221 | log-rapor-\*.txt |

# **11\. Test ve Doğrulama**

Betiğin sözdizimi ve temel akışları şu komutlarla doğrulanabilir:

bash \-n loganaliz.sh  
./loganaliz.sh \--version        \# 1.0.0  
./loganaliz.sh \--list-logs  
./loganaliz.sh \--log ornek-auth.log \--top 5  
./loganaliz.sh \--log ornek-auth.log \--keyword 'Failed password'

# **12\. Tanıtım Videosu**

**[24360859091\_BerraOzerol\_LinuxProjesi.mp4](https://drive.google.com/file/d/1fV-x7haeSiY4oxddKpuhMsBvpS6--kfr/view?usp=sharing)**
