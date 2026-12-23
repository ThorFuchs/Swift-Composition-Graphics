#!/usr/bin/env bash
# For CI, until Swift-DiagramKit has a release without dependencies: lets SwiftPM resolve
# Swift-DiagramKit at the reviewed candidate commit (Swift-DiagramKit#10) as if it were 0.3.2.
#
# DiagramKit 0.3.1 still brings Swift-DesignTokens, whose module name Swift-Styles also uses,
# so this package does not resolve with it. The manifest names published packages only; the
# stand-in is a local clone with a local tag, reached through git's `insteadOf`. Once a
# 0.3.x tag from 0.3.2 on is published, this script changes nothing and can be removed.
#
# It writes the git configuration named by GIT_CONFIG_GLOBAL (default ~/.gitconfig), and SwiftPM
# remembers the commit of a tag it has seen, so run it on a disposable machine only.
set -euo pipefail
candidate=9441a96d0478c0d8df6f1a3c069f44d98d22179e
standin=0.3.2
url=https://github.com/ThorFuchs/Swift-DiagramKit.git
published="$(git ls-remote --tags "$url" | sed -n 's#.*refs/tags/\(0\.3\.[0-9]*\)$#\1#p' | sort -t. -k3 -n | tail -1)"
if [ "${published##*.}" -ge "${standin##*.}" ]; then
  echo "Swift-DiagramKit $published is published; no stand-in needed."
  exit 0
fi
clone="$(mktemp -d)/Swift-DiagramKit.git"
git init -q --bare "$clone"
git -C "$clone" fetch -q "$url" "$candidate" 'refs/tags/*:refs/tags/*'
git -C "$clone" update-ref refs/heads/main "$candidate"
git -C "$clone" symbolic-ref HEAD refs/heads/main
git -C "$clone" tag "$standin" "$candidate"
git config --global "url.file://$clone.insteadOf" "$url"
echo "Stand-in: Swift-DiagramKit $standin is candidate $candidate (published: $published)."
