#!/usr/bin/env bash
# Puts the source to build into DIR: the upstream base (the latest release, or
# the ref in deploy.json) with every feature branch of the fork merged in.
# Fails when a feature branch doesn't merge cleanly, so nothing is built.
# Conflicts in the generated files listed under "generated" in deploy.json are
# not real conflicts: one side is kept, and the workflow regenerates the files.
#
# Usage: compose-source.sh CONFIG DIR
# Writes base, base_sha, source_sha, source_short, features and key to
# $GITHUB_OUTPUT (or stdout); key changes exactly when the base or a feature
# branch moves.
set -euo pipefail

config="$1"
dir="$2"
out="${GITHUB_OUTPUT:-/dev/stdout}"

upstream="$(jq -r '.upstream' "$config")"
fork="$(jq -r '.fork' "$config")"
base="$(jq -r '.base' "$config")"
mapfile -t features < <(jq -r '.features[]' "$config")
mapfile -t generated < <(jq -r '.generated // [] | .[].path' "$config")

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

is_generated() {
  local path="$1" candidate
  for candidate in "${generated[@]}"; do [ "$path" = "$candidate" ] && return 0; done
  return 1
}

identity=(-c user.name='budgero-deploy' -c user.email='41898282+github-actions[bot]@users.noreply.github.com')
picked=()
upstreamed=0
for feature in "${features[@]}"; do
  sha="$(git rev-parse "refs/remotes/fork/$feature")"
  if git merge-base --is-ancestor "$sha" "$base_sha"; then
    echo "::notice::$feature ($sha) is already part of $base"
    upstreamed=$((upstreamed + 1))
    continue
  fi
  message="Merge $feature"
  if ! git "${identity[@]}" merge --quiet --no-ff --no-edit -m "$message" "$sha"; then
    mapfile -t conflicts < <(git diff --name-only --diff-filter=U)
    real=()
    for path in "${conflicts[@]}"; do is_generated "$path" || real+=("$path"); done
    if [ "${#conflicts[@]}" -eq 0 ] || [ "${#real[@]}" -gt 0 ]; then
      echo "::error::$feature ($sha) does not merge cleanly onto $base: ${real[*]:-see the log}"
      git merge --abort || true
      exit 1
    fi
    # Only generated files conflict: keep ours, the workflow regenerates them.
    git checkout --ours -- "${conflicts[@]}"
    git add -- "${conflicts[@]}"
    git "${identity[@]}" commit --quiet --no-edit -m "$message"
    echo "::notice::$feature: conflict only in generated files (${conflicts[*]}), they are regenerated"
  fi
  picked+=("$feature@$sha")
done

key="$(printf '%s\n' "$base_sha" "${picked[@]}" | sha256sum | cut -c1-12)"
{
  echo "base=$base"
  echo "all_upstream=$([ "$upstreamed" -eq "${#features[@]}" ] && echo true || echo false)"
  echo "base_sha=$base_sha"
  echo "source_sha=$(git rev-parse HEAD)"
  echo "source_short=$(git rev-parse --short HEAD)"
  echo "features=${picked[*]}"
  echo "key=$key"
} >> "$out"
