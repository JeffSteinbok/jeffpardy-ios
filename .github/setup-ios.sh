#!/bin/bash
set -euo pipefail

export DEVELOPER_DIR=/Applications/Xcode_27.2.app/Contents/Developer
xcodebuild -version
xcrun swift --version
sdk="$(xcrun --sdk iphoneos --show-sdk-version)"
echo "iPhoneOS SDK $sdk"
[[ "$sdk" == "27.2" ]]
echo "DEVELOPER_DIR=$DEVELOPER_DIR" >> "$GITHUB_ENV"
echo "IOS_SIMULATOR=platform=iOS Simulator,name=iPhone 17,OS=$sdk" >> "$GITHUB_ENV"

brew install xcodegen
xcodegen generate
