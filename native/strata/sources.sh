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
  if [[ $1 != qwen38 ]]; then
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
  fi
}

native_source_urls() {
  local manifest=$repo/pkgs/strata-unbiased/sources.json
  local query='"https://github.com/\(.owner)/\(.repo).git"'
  upstream_url=$(jq -er ".upstream | $query" "$manifest")
  llama_url=$(jq -er ".llama | $query" "$manifest")
  if [[ $1 != qwen38 ]]; then
    inkling_url=$(jq -er "$query" "$repo/pkgs/strata/source.json")
  fi
}
