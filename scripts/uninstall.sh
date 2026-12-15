#!/bin/bash
set -euo pipefail
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
DEST=/Library/PrivilegedHelperTools/tr.voicebridge.relay
PLIST=/Library/LaunchDaemons/tr.voicebridge.relay.plist
APP='/Applications/Voice Bridge.app'
STATE=/private/var/run/tr.voicebridge.relay
if [[ ${1:-} == --plan ]]; then
 echo 'Önce PS5 DNS ayarını Otomatik yapın. Yalnız ayrı DNS aktarıcısının doğrulanmış dosyaları silinir; eski native mod, modem, PF ve Mac DNS korunur.'; exit 0
fi
control_only=0
if [[ ${1:-} == --control-only ]]; then control_only=1; shift; fi
[[ $# == 0 && $EUID == 0 ]] || { echo 'sudo bash scripts/uninstall.sh' >&2; exit 1; }
for dir in "$DEST" "$STATE" "$APP"; do
 [[ ! -L "$dir" ]] || exit 1
 if [[ -e "$dir" ]]; then [[ -d "$dir" && $(/usr/bin/stat -f %u "$dir") == 0 ]] || exit 1; fi
done
if [[ ! -d "$DEST" ]]; then echo 'Kurulum yok; hiçbir dosya silinmedi.'; exit 0; fi
RECEIPT="$DEST/receipt.plist"
[[ -f "$RECEIPT" && ! -L "$RECEIPT" && $(/usr/bin/stat -f %u "$RECEIPT") == 0 ]] || exit 1
[[ $(/usr/libexec/PlistBuddy -c 'Print :Package' "$RECEIPT") == tr.voicebridge.relay.v1 ]] || exit 1
verify_optional() {
 local file=$1 field=$2
 [[ -e "$file" || -L "$file" ]] || return 0
 [[ -f "$file" && ! -L "$file" && $(/usr/bin/stat -f %u "$file") == 0 ]] || return 1
 local expected
 expected=$(/usr/libexec/PlistBuddy -c "Print :$field" "$RECEIPT")
 [[ $(/usr/bin/shasum -a 256 "$file" | /usr/bin/awk '{print $1}') == "$expected" ]]
}
verify_optional "$DEST/voicebridge-relay" EngineSHA256
verify_optional "$DEST/tpws" TPWSSHA256
verify_optional "$PLIST" JobSHA256
if [[ -e "$PLIST" ]]; then [[ $(/usr/libexec/PlistBuddy -c 'Print :Label' "$PLIST") == tr.voicebridge.relay ]] || exit 1; fi
if [[ -d "$APP" ]]; then
 [[ $(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Contents/Info.plist") == tr.voicebridge.relay.ui ]] || exit 1
 verify_optional "$APP/Contents/MacOS/VoiceBridge" AppSHA256
 /usr/bin/codesign --verify --strict "$APP"
 while IFS= read -r -d '' file; do
  [[ ! -L "$file" && $(/usr/bin/stat -f %u "$file") == 0 ]] || exit 1
  case "${file#"$APP"/}" in
   Contents/Resources/tr.lproj|Contents/Resources/en.lproj|Contents/Resources/ru.lproj|Contents/Resources/zh-Hans.lproj|Contents|Contents/MacOS|Contents/Resources|Contents/_CodeSignature) [[ -d "$file" ]] || exit 1 ;;
   Contents/Resources/tr.lproj/InfoPlist.strings|Contents/Resources/en.lproj/InfoPlist.strings|Contents/Resources/ru.lproj/InfoPlist.strings|Contents/Resources/zh-Hans.lproj/InfoPlist.strings|Contents/Info.plist|Contents/MacOS/VoiceBridge|Contents/Resources/AppIcon.icns|Contents/_CodeSignature/CodeResources) [[ -f "$file" ]] || exit 1 ;;
   *) echo "Beklenmeyen uygulama dosyası bulundu." >&2; exit 1 ;;
  esac
 done < <(/usr/bin/find "$APP" -mindepth 1 -print0)
fi
# Refuse foreign additions before any deletion. Receipt survives a partial removal for safe retry.
for file in "$DEST"/* "$DEST"/.[!.]* "$DEST"/..?*; do
 [[ -e "$file" || -L "$file" ]] || continue
 case "${file##*/}" in control|tpws|voicebridge-relay|config.json|receipt.plist|.ui-update.lock) ;; *) echo 'Beklenmeyen helper dosyası; kaldırma durdu.' >&2; exit 1;; esac
done
if [[ -d "$STATE" ]]; then
 for file in "$STATE"/* "$STATE"/.[!.]* "$STATE"/..?*; do
  [[ -e "$file" || -L "$file" ]] || continue
  case "${file##*/}" in status.json|session.lock) ;; *) echo 'Beklenmeyen durum dosyası; kaldırma durdu.' >&2; exit 1;; esac
 done
fi
# Optional, independently removable XPC controller.
CONTROL=tr.voicebridge.relay.control
CP=/Library/LaunchDaemons/$CONTROL.plist
if [[ -e "$CP" || -L "$CP" ]]; then
 [[ -f "$CP" && ! -L "$CP" && $(/usr/bin/stat -f %u "$CP") == 0 ]] || exit 1
 [[ $(/usr/libexec/PlistBuddy -c 'Print :Label' "$CP") == "$CONTROL" ]] || exit 1
 [[ $(/usr/libexec/PlistBuddy -c 'Print :ProgramArguments:0' "$CP") == "$DEST/control" ]] || exit 1
 if [[ -e "$DEST/control" || -L "$DEST/control" ]]; then
  [[ -f "$DEST/control" && ! -L "$DEST/control" && $(/usr/bin/stat -f %u "$DEST/control") == 0 ]] || exit 1
  [[ $(/usr/bin/shasum -a 256 "$DEST/control" | /usr/bin/awk '{print $1}') == $(/usr/libexec/PlistBuddy -c 'Print :ProgramArguments:3' "$CP") ]] || exit 1
 fi
 if /bin/launchctl print "system/$CONTROL" >/dev/null 2>&1; then /bin/launchctl bootout "system/$CONTROL"; fi
 /bin/rm -f "$DEST/control" "$CP"
elif [[ -e "$DEST/control" || -L "$DEST/control" ]]; then exit 1
fi
if [[ $control_only == 1 ]]; then echo 'Hızlı erişim kaldırıldı.'; exit 0; fi
if /bin/launchctl print system/tr.voicebridge.relay >/dev/null 2>&1; then /bin/launchctl bootout system/tr.voicebridge.relay; fi
# Wait for the owned process group to leave before removing state.
/bin/sleep 1
if [[ -d "$APP" ]]; then
 for lang in tr en ru zh-Hans; do
  folder="$APP/Contents/Resources/$lang.lproj"
  if [[ -d "$folder" ]]; then
   /bin/rm -f "$folder/InfoPlist.strings"
   /bin/rmdir "$folder"
  fi
 done
 /bin/rm -f "$APP/Contents/"{Info.plist,MacOS/VoiceBridge,Resources/AppIcon.icns,_CodeSignature/CodeResources}
 /bin/rmdir "$APP/Contents/"{MacOS,Resources,_CodeSignature} "$APP/Contents" "$APP"
fi
/bin/rm -f "$PLIST" "$DEST/tpws" "$DEST/voicebridge-relay" "$DEST/config.json" "$DEST/.ui-update.lock"
if [[ -d "$STATE" ]]; then /bin/rm -f "$STATE/status.json" "$STATE/session.lock"; /bin/rmdir "$STATE"; fi
/bin/rm -f "$RECEIPT"
/bin/rmdir "$DEST"
if /usr/sbin/pkgutil --pkg-info tr.voicebridge.relay.installer >/dev/null 2>&1; then
 /usr/sbin/pkgutil --forget tr.voicebridge.relay.installer
fi
echo 'DNS aktarıcı kaldırıldı; eski native mod korundu.'
