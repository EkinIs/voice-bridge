#!/bin/bash
set -euo pipefail
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
umask 022
ROOT=$(cd "$(dirname "$0")/.." && pwd -P)
DEST=/Library/PrivilegedHelperTools/tr.voicebridge.relay
PLIST=/Library/LaunchDaemons/tr.voicebridge.relay.plist
APP='/Applications/Voice Bridge.app'
if [[ ${1:-} == --plan ]]; then
 cat <<'PLAN'
Kurulum planı
- Native motorlar /Library/PrivilegedHelperTools/tr.voicebridge.relay altına root:wheel 0755 kurulur.
- /Library/LaunchDaemons/tr.voicebridge.relay.plist kaydedilir; servis yüklenecek ama BAŞLAMAYACAK.
- Dört dilli arayüz /Applications/Voice Bridge.app içine kopyalanır.
- PF, DNS, forwarding, NAT, rota, İnternet Paylaşımı ve PS5 ayarları değiştirilmez.
- Başlat yalnız Mac LAN IP üzerinde UDP/TCP53, TCP80/443 ve loopback19082 açar; PS5 + Mac kaynak ACL uygulanır.
- PS5 geçidi modem kalır; DNS adreslerini kullanıcı PS5’te elle girer. DNS geçişi cihazda test edilmelidir.
PLAN
 exit 0
fi
[[ $# == 0 ]] || { echo 'Kullanım: install.sh [--plan]' >&2; exit 2; }
[[ $EUID == 0 ]] || { echo 'Önce --plan çıktısını okuyun; kurulum: sudo bash scripts/install.sh' >&2; exit 1; }
[[ $(uname -m) == arm64 ]] || exit 1
[[ ! -e "$DEST" && ! -L "$DEST" && ! -e "$PLIST" && ! -L "$PLIST" && ! -e "$APP" && ! -L "$APP" ]] || { echo 'Önce mevcut kurulumu kaldırın; mevcut dosyalar üzerine yazılmadı.' >&2; exit 1; }
for path in /Library/LaunchDaemons/tr.voicebridge.relay.control.plist /private/var/run/tr.voicebridge.relay; do
 [[ ! -e "$path" && ! -L "$path" ]] || { echo 'Önce eski Voice Bridge kurulumunu kaldırın.' >&2; exit 1; }
done
[[ ! -L /Library/PrivilegedHelperTools && ! -L /Library/LaunchDaemons ]] || exit 1
[[ -z "$(/usr/bin/find "$ROOT/build/Voice Bridge.app" ! -type d ! -type f -print)" ]] || exit 1
/usr/bin/codesign --verify --strict "$ROOT/build/Voice Bridge.app"
for executable in "$ROOT/build/tpws" "$ROOT/build/voicebridge-relay" "$ROOT/build/Voice Bridge.app/Contents/MacOS/VoiceBridge"; do
 [[ -f "$executable" && ! -L "$executable" && $(/usr/bin/file -b "$executable") == *arm64* ]] || exit 1
 /usr/bin/codesign --verify --strict "$executable"
done
(cd "$ROOT/build" && /usr/bin/shasum -a 256 -c SHA256SUMS)
# All targets were absent above. Roll back only paths created by this attempt.
/bin/launchctl print system/tr.voicebridge.relay >/dev/null 2>&1 && { echo "Bu launchd etiketi kullanımda; işlem durdu." >&2; exit 1; }
made_dest=0
made_app=0
made_plist=0
committed=0
cleanup() {
 result=$?
 if [[ $committed == 0 ]]; then
  set +e
  if [[ $made_plist == 1 ]]; then /bin/rm -f "$PLIST"; fi
  if [[ $made_app == 1 ]]; then /bin/rm -rf "$APP"; fi
  if [[ $made_dest == 1 ]]; then /bin/rm -f "$DEST/tpws" "$DEST/voicebridge-relay" "$DEST/receipt.plist"; /bin/rmdir "$DEST"; fi
 fi
 exit "$result"
}
trap cleanup EXIT
if [[ ! -d /Library/PrivilegedHelperTools ]]; then
 /usr/bin/install -d -o root -g wheel -m 0755 /Library/PrivilegedHelperTools
fi
/bin/mkdir -m 0755 "$DEST"
made_dest=1
/usr/bin/install -o root -g wheel -m 0755 "$ROOT/build/tpws" "$DEST/tpws"
/usr/bin/install -o root -g wheel -m 0755 "$ROOT/build/voicebridge-relay" "$DEST/voicebridge-relay"
/bin/mkdir -m 0755 "$APP"
made_app=1
/bin/mkdir -m 0755 "$APP/Contents"
for folder in MacOS Resources _CodeSignature; do /bin/mkdir -m 0755 "$APP/Contents/$folder"; done
for lang in tr en ru zh-Hans; do
 leaf="Contents/Resources/$lang.lproj"
 /bin/mkdir -m 0755 "$APP/$leaf"
 /usr/bin/install -o root -g wheel -m 0644 "$ROOT/build/Voice Bridge.app/$leaf/InfoPlist.strings" "$APP/$leaf/"
done
for leaf in Info.plist MacOS/VoiceBridge Resources/AppIcon.icns _CodeSignature/CodeResources; do
 mode=0644
 if [[ "$leaf" == MacOS/VoiceBridge ]]; then mode=0755; fi
 /usr/bin/install -o root -g wheel -m "$mode" "$ROOT/build/Voice Bridge.app/Contents/$leaf" "$APP/Contents/$leaf"
done
/usr/bin/codesign --verify --strict "$APP"
/usr/bin/install -o root -g wheel -m 0644 "$ROOT/scripts/tr.voicebridge.relay.plist" "$PLIST"
made_plist=1
/usr/bin/plutil -create xml1 "$DEST/receipt.plist"
/usr/bin/plutil -insert Package -string tr.voicebridge.relay.v1 "$DEST/receipt.plist"
/usr/bin/plutil -insert EngineSHA256 -string "$(/usr/bin/shasum -a 256 "$DEST/voicebridge-relay" | /usr/bin/awk '{print $1}')" "$DEST/receipt.plist"
/usr/bin/plutil -insert TPWSSHA256 -string "$(/usr/bin/shasum -a 256 "$DEST/tpws" | /usr/bin/awk '{print $1}')" "$DEST/receipt.plist"
/usr/bin/plutil -insert JobSHA256 -string "$(/usr/bin/shasum -a 256 "$PLIST" | /usr/bin/awk '{print $1}')" "$DEST/receipt.plist"
/usr/bin/plutil -insert AppSHA256 -string "$(/usr/bin/shasum -a 256 "$APP/Contents/MacOS/VoiceBridge" | /usr/bin/awk '{print $1}')" "$DEST/receipt.plist"
/usr/bin/plutil -insert Complete -bool YES "$DEST/receipt.plist"
/bin/chmod 0644 "$DEST/receipt.plist"
/bin/launchctl bootstrap system "$PLIST"
committed=1
echo 'Kuruldu. Servis başlatılmadı. Voice Bridge uygulamasını açabilirsiniz.'
