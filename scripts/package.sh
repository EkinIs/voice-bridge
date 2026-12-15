#!/bin/bash
# Build only. Never invoke Installer or any privileged operation here.
set -euo pipefail
cd "$(dirname "$0")/.."
[[ $(uname -m) == arm64 && $EUID -ne 0 ]]
app="Voice Bridge.app"
version=0.8.0
[[ $(plutil -extract CFBundleShortVersionString raw "build/$app/Contents/Info.plist") == "$version" ]]
(cd build && shasum -a 256 -c SHA256SUMS)
codesign --verify --strict "build/$app"
mkdir -p dist
stage=$(mktemp -d "$PWD/build/pack.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
payload="$stage/hooks"
mkdir -p "$payload/scripts" "$payload/build" "$stage/resources"
cp -R packaging/*.lproj "$stage/resources/"
mkdir -p "$stage/resources/tr.lproj"
cp packaging/*.txt "$stage/resources/tr.lproj/"
{
 cat docs/NOTICES.md LICENSE licenses/{Zapret-MIT,epoll-shim,Go-runtime,C-notices}.txt
 find source/vendor -name LICENSE -exec cat {} \;
} > "$stage/resources/notices.txt"
cp scripts/install.sh scripts/tr.voicebridge.relay.plist "$payload/scripts/"
cp build/{voicebridge-relay,tpws,SHA256SUMS} "$payload/build/"
ditto --noextattr --noqtn "build/$app" "$payload/build/$app"
cat > "$payload/postinstall" <<'HOOK'
#!/bin/bash
set -euo pipefail
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
[[ "${3:-}" == "/" ]] || exit 1
cd "$(dirname "$0")"
exec /bin/bash scripts/install.sh
HOOK
chmod 755 "$payload/postinstall"
pkgbuild --nopayload --scripts "$payload" --identifier tr.voicebridge.relay.installer --version "$version" "$stage/relay.pkg"
name="Voice-Bridge-$version-beta.1-arm64.pkg"
productbuild --distribution packaging/distribution.xml --resources "$stage/resources" --package-path "$stage" "$stage/$name"
pkgutil --expand-full "$stage/$name" "$stage/inspect"
hooks="$stage/inspect/relay.pkg/Scripts"
test -x "$hooks/postinstall"
for path in postinstall scripts/install.sh scripts/tr.voicebridge.relay.plist build/SHA256SUMS; do
 cmp "$payload/$path" "$hooks/$path"
done
(cd "$hooks/build" && shasum -a 256 -c SHA256SUMS)
codesign --verify --strict "$hooks/build/$app"
for exe in tpws voicebridge-relay; do
 test -x "$hooks/build/$exe"
 codesign --verify --strict "$hooks/build/$exe"
done
mv "$stage/$name" "dist/$name"
(cd dist && shasum -a 256 "$name" > "$name.sha256")
