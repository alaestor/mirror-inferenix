# shellcheck shell=bash
# Consumed by fetch, build and prepare. Only fetch uses the network.
native_source_rev() {
  local rev
  if ! rev=$(jq -er "$1 | strings | select(test(\"^[0-9a-f]{40}$\"))" "$2"); then
    native_fail "Expected a full Git commit ID at $1 in $2."
    return
  fi
  printf '%s\n' "$rev"
}

native_source_paths() {
  local target=${1:-all}
  case $target in
    qwen4|qwen38|all)
      local q4_manifest=$repo/pkgs/strata/q4lite-source.json q4_patch_names q4_patch_hash q4_key q4_patch
      strata_v2_rev=$(native_source_rev '.rev' "$q4_manifest")
      q4_patch_names=$(jq -r '(.patches // [])[]' "$q4_manifest")
      strata_v2_patches=()
      if [[ -n $q4_patch_names ]]; then
        while IFS= read -r q4_patch; do
          strata_v2_patches+=("$repo/pkgs/strata/patches/$q4_patch")
        done <<< "$q4_patch_names"
        q4_patch_hash=$(cat -- "${strata_v2_patches[@]}" | sha256sum)
        q4_key=$(printf '%s\n' "$strata_v2_rev" "$q4_patch_hash" | sha256sum)
        strata_v2_src="$work/sources/strata-v2-${q4_key%% *}"
      else
        strata_v2_src="$work/sources/strata-v2-$strata_v2_rev"
      fi
      ;;
  esac
  case $target in
    images|all)
      local sd_manifest=$repo/pkgs/stable-diffusion-cpp/sources.json sd_patch_names sd_patch_hash sd_key sd_patch
      sd_rev=$(native_source_rev '.upstream.rev' "$sd_manifest")
      sd_ggml_rev=$(native_source_rev '.ggml.rev' "$sd_manifest")
      sd_patches=()
      sd_patch_names=$(jq -r '(.patches // [])[]' "$sd_manifest")
      if [[ -n $sd_patch_names ]]; then
        while IFS= read -r sd_patch; do
          sd_patches+=("$repo/pkgs/stable-diffusion-cpp/patches/$sd_patch")
        done <<< "$sd_patch_names"
        sd_patch_hash=$(cat -- "${sd_patches[@]}" | sha256sum)
        sd_key=$(printf '%s\n' "$sd_rev" "$sd_ggml_rev" "$sd_patch_hash" | sha256sum)
      else
        sd_key=$(printf '%s\n' "$sd_rev" "$sd_ggml_rev" | sha256sum)
      fi
      sd_src="$work/sources/sd-cpp-${sd_key%% *}"
      ;;
  esac
}

native_source_urls() {
  local target=${1:-all}
  local query='"https://github.com/\(.owner)/\(.repo).git"'
  case $target in
    qwen4|qwen38|all)
      strata_v2_url=$(jq -er "$query" "$repo/pkgs/strata/q4lite-source.json")
      ;;
  esac
  case $target in
    images|all)
      local sd_manifest=$repo/pkgs/stable-diffusion-cpp/sources.json
      sd_url=$(jq -er ".upstream | $query" "$sd_manifest")
      sd_ggml_url=$(jq -er ".ggml | $query" "$sd_manifest")
      ;;
  esac
}

# Standalone runners consume the same manifest and ordered patches as Nix.
native_standalone_source() {
  local target=$1 manifest patch_query='.patches // []' patch_name patch_hash key
  case $target in
    muse15glimmer) manifest=$repo/pkgs/strata/glimmer-source.json ;;
    nemochonknano) manifest=$repo/pkgs/strata/nemochonk-source.json ;;
    sovomni1mini)
      manifest=$repo/pkgs/llama-cpp/source.json
      patch_query='.sovOmniAudioPatches'
      ;;
    *) native_fail "Unknown standalone source: $target"; return ;;
  esac
  standalone_rev=$(native_source_rev '.rev' "$manifest")
  standalone_version=$(jq -er '.version' "$manifest")
  standalone_url=$(jq -er '"https://github.com/\(.owner)/\(.repo).git"' "$manifest")
  standalone_patches=()
  local names
  names=$(jq -er "$patch_query | join(\"\\n\")" "$manifest")
  if [[ -n $names ]]; then
    while IFS= read -r patch_name; do
      standalone_patches+=("${manifest%/*}/patches/$patch_name")
    done <<< "$names"
    patch_hash=$(cat -- "${standalone_patches[@]}" | sha256sum)
    key=$(printf '%s\n' "$standalone_rev" "$patch_hash" | sha256sum)
    standalone_src="$work/sources/$target-${key%% *}"
  else
    standalone_src="$work/sources/$target-$standalone_rev"
  fi
  case $target in
    muse15glimmer) standalone_subdir=engine/src/glimmer ;;
    nemochonknano) standalone_subdir=engine/src/nemochonk ;;
    sovomni1mini) standalone_subdir=. ;;
  esac
}
