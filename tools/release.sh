#!/bin/zsh
# Publishes the version in build.sh as a GitHub release. PokerFace's updater installs from there.
# Run on an up-to-date main, after raising VERSION / BUILD_NUMBER and adding a CHANGELOG entry.
set -euo pipefail
cd "${0:A:h}/.."

REPO=idna001/PokerFace
VERSION=$(sed -n 's/^VERSION=//p' build.sh)
TAG="v$VERSION"

[[ $(git branch --show-current) == main ]] || { echo "Switch to main first."; exit 1 }
[[ -z $(git status --porcelain) ]] || { echo "Commit your changes first."; exit 1 }
git fetch -q origin main
[[ $(git rev-parse HEAD) == $(git rev-parse origin/main) ]] || { echo "main and origin/main differ."; exit 1 }

NOTES=$(awk -v v="## [$VERSION]" 'index($0, v) == 1 {on=1; next} /^## \[/ {on=0} on' CHANGELOG.md)
[[ -n "$NOTES" ]] || { echo "CHANGELOG.md has no entry for $VERSION."; exit 1 }

./build.sh
codesign --verify --strict PokerFace.app
ditto -c -k --keepParent PokerFace.app build/PokerFace.zip

# Draft first: the updater must never see a release without its file.
gh release create "$TAG" build/PokerFace.zip --repo "$REPO" --target "$(git rev-parse HEAD)" \
  --title "PokerFace $VERSION" --notes "$NOTES" --draft
LOCAL="sha256:$(shasum -a 256 build/PokerFace.zip | cut -d' ' -f1)"
REMOTE=$(gh release view "$TAG" --repo "$REPO" --json assets --jq '.assets[0].digest')
[[ "$LOCAL" == "$REMOTE" ]] || { echo "Upload damaged ($REMOTE). The draft was not published."; exit 1 }
gh release edit "$TAG" --repo "$REPO" --draft=false --latest
