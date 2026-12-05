# shellcheck shell=bash
# Consumed by fetch and build. Only fetch uses the network.
native_source_rev() {
  local rev
  if ! rev=$(jq -er "$1 | strings | select(test(\"^[0-9a-f]{40}$\"))" "$2"); then
    native_fail "Expected a full Git commit ID at $1 in $2."
    return
  fi
  printf '%s\n' "$rev"
}

native_source_paths() {
  local manifest=$repo/pkgs/maya/sources.json patch_names tree_key patch_hash patch
  maya_rev=$(native_source_rev '.upstream.rev' "$manifest")
  llama_rev=$(native_source_rev '.llama.rev' "$manifest")
  llama_vision_rev=$(native_source_rev '.llamaVision.rev' "$manifest")
  patch_names=$(jq -er '.patches[]' "$manifest")
  patches=()
  while IFS= read -r patch; do
    [[ -n $patch ]] && patches+=("$repo/pkgs/maya/patches/$patch")
  done <<< "$patch_names"
  if (( ${#patches[@]} )); then
    patch_hash=$(cat -- "${patches[@]}" | sha256sum)
  else
    patch_hash=none
  fi
  tree_key=$(printf '%s\n' "$maya_rev" "$patch_hash" | sha256sum)
  maya_src="$work/sources/maya-${tree_key%% *}"
  llama_src="$work/sources/llama-$llama_rev"
  llama_vision_src="$work/sources/llama-$llama_vision_rev"
}

native_source_urls() {
  local manifest=$repo/pkgs/maya/sources.json
  local query='"https://github.com/\(.owner)/\(.repo).git"'
  maya_url=$(jq -er ".upstream | $query" "$manifest")
  llama_url=$(jq -er ".llama | $query" "$manifest")
  llama_vision_url=$(jq -er ".llamaVision | $query" "$manifest")
}
