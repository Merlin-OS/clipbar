#!/bin/bash
# Lance les tests, avec Xcode ou avec les seuls Command Line Tools.
set -euo pipefail
cd "$(dirname "$0")/.."
flags=()
CLT=/Library/Developer/CommandLineTools
if [ "$(xcode-select -p)" = "$CLT" ]; then
    # Sans Xcode, le module Testing n'est pas dans les chemins par défaut.
    F=$CLT/Library/Developer/Frameworks
    flags=(-Xswiftc -F -Xswiftc "$F" -Xlinker -F -Xlinker "$F"
           -Xlinker -rpath -Xlinker "$F" -Xlinker -rpath -Xlinker "$CLT/Library/Developer/usr/lib")
fi
swift test --scratch-path .build/tests ${flags[@]+"${flags[@]}"}
