#!/bin/zsh
# Archives Patchwork Dispatch for the App Store and uploads it to App Store Connect.
#
#     Tools/upload_build.sh [derived data folder]
#
# Raise bundleVersion in PatchworkDispatch.swiftpm/Package.swift before each upload: App Store
# Connect takes each build number once.
#
# The linker flag works around a toolchain fault: Xcode links the app by running swiftc directly,
# and clang then stamps the binary with the deployment target (17.0) as its SDK version, since it
# reads the SDK's version only from -isysroot, not from the --sysroot swiftc gives it. App Store
# Connect refuses a binary that says it was built with the iOS 17 SDK.
set -euo pipefail

HERE=${0:A:h}
DD=${1:-$HERE/../.build/archive}
ARCHIVE=$DD/PatchworkDispatch.xcarchive

cd "$HERE/../PatchworkDispatch.swiftpm"
rm -rf "$ARCHIVE" "$DD/export"
xcodebuild -scheme PatchworkDispatch -destination "generic/platform=iOS" -configuration Release \
    -derivedDataPath "$DD/release" -archivePath "$ARCHIVE" -allowProvisioningUpdates archive \
    'OTHER_LDFLAGS=$(inherited) -Xclang-linker -isysroot -Xclang-linker $(SDKROOT)'

binary="$ARCHIVE/Products/Applications/Patchwork Dispatch.app/Patchwork Dispatch"
xcrun vtool -show-build "$binary" | grep -E "minos|sdk"

cat > "$DD/ExportOptions.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>method</key><string>app-store-connect</string>
    <key>destination</key><string>upload</string>
    <key>teamID</key><string>4W79SG34MW</string>
    <key>signingStyle</key><string>automatic</string>
    <key>uploadSymbols</key><true/>
    <key>manageAppVersionAndBuildNumber</key><false/>
</dict>
</plist>
EOF
xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportOptionsPlist "$DD/ExportOptions.plist" \
    -exportPath "$DD/export" -allowProvisioningUpdates
