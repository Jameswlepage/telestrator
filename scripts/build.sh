#!/bin/zsh
# Builds build/Telestrator.app. Pass --install to also copy it to /Applications and open it.
set -euo pipefail
cd "${0:A:h}/.."

swift build -c release
APP=build/Telestrator.app
rm -rf build
mkdir -p $APP/Contents/{MacOS,Resources}
cp "$(swift build -c release --show-bin-path)/Telestrator" $APP/Contents/MacOS/
cp scripts/Info.plist $APP/Contents/
swift scripts/icon.swift build/AppIcon.iconset
iconutil -c icns build/AppIcon.iconset -o $APP/Contents/Resources/AppIcon.icns

# With a development certificate, macOS remembers the Accessibility permission across rebuilds.
# Without one the app still runs, but you have to allow it again after each build.
IDENTITY=$(security find-identity -v -p codesigning | awk '/Apple Development/ {print $2; exit}')
codesign --force --sign "${IDENTITY:--}" $APP
codesign --verify --strict $APP
echo "Built $APP"

if [[ "${1:-}" == "--install" ]]; then
    pkill -x Telestrator && sleep 0.5 || true
    rm -rf /Applications/Telestrator.app
    ditto $APP /Applications/Telestrator.app
    open /Applications/Telestrator.app
    echo "Installed to /Applications"
fi
