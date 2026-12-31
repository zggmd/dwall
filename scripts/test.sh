#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
# The standalone command line tools ship Testing.framework outside the SDK.
frameworks="$(xcode-select -p)/Library/Developer/Frameworks"
if [ -d "$frameworks/Testing.framework" ]; then
    exec swift test --build-system native --disable-xctest \
        -Xswiftc "-F$frameworks" -Xlinker "-F$frameworks" \
        -Xlinker -rpath -Xlinker "$frameworks"
fi
exec swift test --disable-xctest
