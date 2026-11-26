#!/usr/bin/env bash
# Puts the source to build into DIR: the upstream base (the latest release, or
# the ref in deploy.json) with every feature branch of the fork merged in.
# Fails when a feature branch doesn't merge cleanly, so nothing is built.
#
# Usage: compose-source.sh CONFIG DIR
# Writes base, base_sha, source_sha, source_short, features and key to $GITHUB_OUTPUT
# (or stdout); key changes exactly when the base or a feature branch moves.
set -euo pipefail

config="$1"
dir="$2"
out="${GITHUB_OUTPUT:-/dev/stdout}"

upstream="$(jq -r '.upstream' "$config")"
fork="$(jq -r '.fork' "$config")"
base="$(jq -r '.base' "$config")"
mapfile -t features < <(jq -r '.features[]' "$config")

if [ "$base" = "latest-release" ]; then
  base="$(gh release view --repo "$upstream" --json tagName --jq '.tagName')"
fi

git clone --quiet --filter=blob:none --no-checkout "https://github.com/$upstream.git" "$dir"
cd "$dir"
git checkout --quiet --detach "$base"
base_sha="$(git rev-parse HEAD)"

git remote add fork "https://github.com/$fork.git"
refspecs=()
for feature in "${features[@]}"; do refspecs+=("refs/heads/$feature:refs/remotes/fork/$feature"); done
git fetch --quiet --filter=blob:none fork "${refspecs[@]}"

identity=(-c user.name='budgero-deploy' -c user.email='41898282+github-actions[bot]@users.noreply.github.com')
picked=()
for feature in "${features[@]}"; do
  sha="$(git rev-parse "refs/remotes/fork/$feature")"
  if ! git "${identity[@]}" merge --quiet --no-ff --no-edit -m "Merge $feature" "$sha"; then
    echo "::error::$feature ($sha) does not merge cleanly onto $base"
    git merge --abort || true
    exit 1
  fi
  picked+=("$feature@$sha")
done

key="$(printf '%s\n' "$base_sha" "${picked[@]}" | sha256sum | cut -c1-12)"
{
  echo "base=$base"
  echo "base_sha=$base_sha"
  echo "source_sha=$(git rev-parse HEAD)"
  echo "source_short=$(git rev-parse --short HEAD)"
  echo "features=${picked[*]}"
  echo "key=$key"
} >> "$out"
