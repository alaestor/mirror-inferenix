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
  case $target in
    inkling2mini|all)
      local manifest=$repo/pkgs/strata-unbiased/sources.json patch_names tree_key patch_hash patch
      upstream_rev=$(native_source_rev '.upstream.rev' "$manifest")
      llama_rev=$(native_source_rev '.llama.rev' "$manifest")
      patch_names=$(jq -er '.patches[]' "$manifest")
      patches=()
      while IFS= read -r patch; do
        patches+=("$repo/pkgs/strata-unbiased/patches/$patch")
      done <<< "$patch_names"
      patch_hash=$(cat -- "${patches[@]}" | sha256sum)
      tree_key=$(printf '%s\n' "$upstream_rev" "$llama_rev" "$patch_hash" | sha256sum)
      strata_src="$work/sources/strata-${tree_key%% *}"

      local inkling_manifest=$repo/pkgs/strata/source.json inkling_patch_names inkling_patch_hash inkling_key
      inkling_rev=$(native_source_rev '.rev' "$inkling_manifest")
      inkling_patch_names=$(jq -r '(.patches // [])[]' "$inkling_manifest")
      inkling_patches=()
      if [[ -n $inkling_patch_names ]]; then
        while IFS= read -r patch; do
          inkling_patches+=("$repo/pkgs/strata/patches/$patch")
        done <<< "$inkling_patch_names"
        inkling_patch_hash=$(cat -- "${inkling_patches[@]}" | sha256sum)
        inkling_key=$(printf '%s\n' "$inkling_rev" "$inkling_patch_hash" | sha256sum)
        inkling_src="$work/sources/inkling-${inkling_key%% *}"
      else
        inkling_src="$work/sources/inkling-$inkling_rev"
      fi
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
  case $target in
    inkling2mini|all)
      local manifest=$repo/pkgs/strata-unbiased/sources.json
      upstream_url=$(jq -er ".upstream | $query" "$manifest")
      llama_url=$(jq -er ".llama | $query" "$manifest")
      inkling_url=$(jq -er "$query" "$repo/pkgs/strata/source.json")
      ;;
  esac
}
