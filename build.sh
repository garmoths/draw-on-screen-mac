#!/bin/zsh
# Derler ve build/DrawOnScreen.app üretir.
set -e
cd "${0:A:h}"
APP=build/DrawOnScreen.app
rm -rf build; mkdir -p $APP/Contents/MacOS $APP/Contents/Resources build/AppIcon.iconset
swiftc -O -swift-version 5 -target $(uname -m)-apple-macosx13.0 Sources/*.swift -o $APP/Contents/MacOS/DrawOnScreen
swiftc icon.swift -o build/icon && build/icon build/AppIcon.iconset
iconutil -c icns build/AppIcon.iconset -o $APP/Contents/Resources/AppIcon.icns
cp Info.plist $APP/Contents/
rm -rf build/icon build/AppIcon.iconset
codesign --force --sign - $APP
echo "Hazır: $APP"
