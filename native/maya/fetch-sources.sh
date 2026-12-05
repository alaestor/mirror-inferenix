#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=native/maya/common.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"
# shellcheck source=native/maya/sources.sh
source "$native_dir/sources.sh"

usage() { echo 'Usage: native/maya/fetch-sources.sh'; }
case ${1:-} in
  '') ;;
  -h|--help) usage; exit 0 ;;
  *) usage >&2; exit 2 ;;
esac
(( $# <= 1 )) || { usage >&2; exit 2; }
native_require git jq sha256sum tar patch flock mkdir mktemp mv rm cat
native_source_paths
native_source_urls

mkdir -p -- "$work/sources"
exec 9>"$work/fetch.lock"
flock 9
scratch=$(mktemp -d -- "$work/.fetch.XXXXXXXX")
trap 'rm -rf -- "$scratch"' EXIT

fetch_commit() {
  local git_dir=$1 name=$2 url=$3 rev=$4 actual
  echo "Fetching $name at $rev"
  git --git-dir="$git_dir" init --quiet --bare --template= --object-format=sha1
  GIT_ALLOW_PROTOCOL=https GIT_TERMINAL_PROMPT=0 \
    git --git-dir="$git_dir" -c fetch.fsckObjects=true fetch --quiet --depth=1 \
      --no-tags --no-recurse-submodules -- "$url" "$rev"
  if ! actual=$(git --git-dir="$git_dir" rev-parse --verify 'FETCH_HEAD^{commit}') || [[ $actual != "$rev" ]]; then
    native_fail "Fetched commit for $name does not match the pin $rev."
    return
  fi
}

export_tree() {
  local git_dir=$1 rev=$2 dest=$3
  mkdir -p -- "$dest"
  # Use the committed archive attributes, independent of host Git settings.
  GIT_ATTR_NOSYSTEM=1 git --git-dir="$git_dir" -c core.attributesFile=/dev/null \
    -c tar.umask=0002 archive --format=tar "$rev" |
    tar -xf - --no-same-owner -C "$dest"
}

if [[ ! -d $maya_src ]]; then
  fetch_commit "$scratch/maya.git" 'maya-inkling-mini' "$maya_url" "$maya_rev"
  export_tree "$scratch/maya.git" "$maya_rev" "$scratch/maya"
  for patch_file in "${patches[@]}"; do
    patch --batch --forward --fuzz=0 -p1 -d "$scratch/maya" -i "$patch_file"
  done
  mv -T -- "$scratch/maya" "$maya_src"
fi
if [[ ! -d $llama_src ]]; then
  fetch_commit "$scratch/llama.git" 'llama.cpp' "$llama_url" "$llama_rev"
  export_tree "$scratch/llama.git" "$llama_rev" "$scratch/llama"
  mv -T -- "$scratch/llama" "$llama_src"
fi
if [[ ! -d $llama_vision_src ]]; then
  fetch_commit "$scratch/llama-vision.git" 'llama.cpp (vision)' "$llama_vision_url" "$llama_vision_rev"
  export_tree "$scratch/llama-vision.git" "$llama_vision_rev" "$scratch/llama-vision"
  mv -T -- "$scratch/llama-vision" "$llama_vision_src"
fi
echo "Sources ready in $work/sources"
