#!/bin/sh
# Usage: ./run.sh                     the published package
#        ./run.sh /path/to/package    a local packages/react-native-audio-api
set -eu
cd "$(dirname "$0")"
AUDIO_API_VERSION=1.0.2
REACT_NATIVE_VERSION=0.88.2

fetch() { # name version: the published files only, nothing is installed or executed
  [ -d "build/$1" ] && return
  mkdir -p "build/$1"
  (cd build && tar xzf "$(npm pack "$1@$2" --silent)" -C "$1" --strip-components 1)
}
fetch react-native-audio-api "$AUDIO_API_VERSION"
fetch react-native "$REACT_NATIVE_VERSION" # for the jsi headers
LIB="${1:-build/react-native-audio-api}"
JSI=build/react-native/ReactCommon/jsi
SDK="$(xcrun --sdk macosx --show-sdk-path)"

# dynamic_lookup: the recorder classes are referenced but never reached.
xcrun clang++ -std=c++20 -fobjc-arc -g -w \
  -target "$(uname -m)-apple-ios17.0-macabi" -isysroot "$SDK" \
  -iframework "$SDK/System/iOSSupport/System/Library/Frameworks" \
  -Istub -I"$LIB/ios" -I"$LIB/common/cpp" -I"$JSI" \
  main.mm \
  "$LIB/ios/audioapi/ios/system/AudioEngine.mm" \
  "$LIB/ios/audioapi/ios/system/SystemNotificationManager.mm" \
  "$LIB/ios/audioapi/ios/system/AudioSessionManager.mm" \
  "$LIB/common/cpp/audioapi/core/inputs/ActiveRecorderHandle.cpp" \
  "$JSI/jsi/jsi.cpp" \
  -Wl,-undefined,dynamic_lookup \
  -framework Foundation -framework AVFoundation -framework UIKit -framework MediaPlayer \
  -o build/repro
./build/repro
