#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=native/strata/common.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"
# shellcheck source=native/strata/sources.sh
source "$native_dir/sources.sh"

usage() { echo 'Usage: native/strata/fetch-sources.sh [qwen4|qwen38|images|inkling2mini|all]'; }
case ${1:-all} in
  -h|--help) usage; exit 0 ;;
  qwen4|qwen38|images|inkling2mini|all) model=${1:-all} ;;
  *) usage >&2; exit 2 ;;
esac
(( $# <= 1 )) || { usage >&2; exit 2; }
native_require git jq sha256sum tar patch flock mkdir mktemp mv rm cat
native_source_paths "$model"
native_source_urls "$model"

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

if [[ $model == qwen4 || $model == qwen38 || $model == all ]] && [[ ! -d $strata_v2_src ]]; then
  fetch_commit "$scratch/strata-v2.git" 'Strata' "$strata_v2_url" "$strata_v2_rev"
  export_tree "$scratch/strata-v2.git" "$strata_v2_rev" "$scratch/strata-v2"
  if (( ${#strata_v2_patches[@]} )); then
    for patch_file in "${strata_v2_patches[@]}"; do
      patch --batch --forward --fuzz=0 -p1 -d "$scratch/strata-v2" -i "$patch_file"
    done
  fi
  mv -T -- "$scratch/strata-v2" "$strata_v2_src"
fi

if [[ $model == images || $model == all ]] && [[ ! -d $sd_src ]]; then
  fetch_commit "$scratch/sd.git" 'stable-diffusion.cpp' "$sd_url" "$sd_rev"
  gitlink=$(git --git-dir="$scratch/sd.git" ls-tree "$sd_rev" -- ggml)
  [[ $gitlink == "160000 commit $sd_ggml_rev"$'\tggml' ]] ||
    native_fail "stable-diffusion.cpp's ggml gitlink does not match the pin $sd_ggml_rev."
  fetch_commit "$scratch/sd-ggml.git" 'stable-diffusion.cpp ggml' "$sd_ggml_url" "$sd_ggml_rev"
  export_tree "$scratch/sd.git" "$sd_rev" "$scratch/sd-cpp"
  rm -rf -- "$scratch/sd-cpp/ggml"
  export_tree "$scratch/sd-ggml.git" "$sd_ggml_rev" "$scratch/sd-cpp/ggml"
  if (( ${#sd_patches[@]} )); then
    for patch_file in "${sd_patches[@]}"; do
      patch --batch --forward --fuzz=0 -p1 -d "$scratch/sd-cpp" -i "$patch_file"
    done
  fi
  mv -T -- "$scratch/sd-cpp" "$sd_src"
fi

if [[ $model == inkling2mini || $model == all ]]; then
  if [[ ! -d $strata_src ]]; then
    fetch_commit "$scratch/upstream.git" UnbiasedStrata "$upstream_url" "$upstream_rev"
    gitlink=$(git --git-dir="$scratch/upstream.git" ls-tree "$upstream_rev" -- third_party/llama.cpp)
    [[ $gitlink == "160000 commit $llama_rev"$'\tthird_party/llama.cpp' ]] ||
      native_fail "UnbiasedStrata's third_party/llama.cpp gitlink does not match the pin $llama_rev."
    fetch_commit "$scratch/llama.git" llama.cpp "$llama_url" "$llama_rev"
    export_tree "$scratch/upstream.git" "$upstream_rev" "$scratch/strata"
    export_tree "$scratch/llama.git" "$llama_rev" "$scratch/strata/third_party/llama.cpp"
    for patch_file in "${patches[@]}"; do
      patch --batch --forward --fuzz=0 -p1 -d "$scratch/strata" -i "$patch_file"
    done
    mv -T -- "$scratch/strata" "$strata_src"
  fi
  if [[ ! -d $inkling_src ]]; then
    fetch_commit "$scratch/inkling.git" 'Inkling 2 Mini' "$inkling_url" "$inkling_rev"
    export_tree "$scratch/inkling.git" "$inkling_rev" "$scratch/inkling"
    if (( ${#inkling_patches[@]} )); then
      for patch_file in "${inkling_patches[@]}"; do
        patch --batch --forward --fuzz=0 -p1 -d "$scratch/inkling" -i "$patch_file"
      done
    fi
    mv -T -- "$scratch/inkling" "$inkling_src"
  fi
fi

echo "Sources ready in $work/sources"
