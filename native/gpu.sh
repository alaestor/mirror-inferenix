# shellcheck shell=bash
# Shared AMD GPU detection, support checks, and ROCm path discovery for native/.

native_gpu() {
  [[ $1 =~ ^gfx[0-9a-f]+$ ]] ||
    native_fail "Invalid GPU target: '$1'. Use a gfx name such as gfx1100 or gfx1201."
}

native_gpu_supported_list() {
  case $1 in
    qwen4|qwen38|images)
      printf '%s\n' 'gfx1100 gfx1201 gfx1101 gfx1200 gfx1010 gfx1011 gfx1012 gfx1102 gfx1103 gfx1030 gfx1031 gfx1032 gfx1034 gfx1150 gfx1151 gfx1152'
      ;;
    inkling2mini)
      printf '%s\n' 'gfx1200 gfx1201 gfx1100 gfx1101 gfx1102 gfx1103 gfx1150 gfx1151 gfx1152 gfx1153 gfx1170 gfx1171 gfx1172 gfx1250 gfx1030 gfx1031 gfx1032'
      ;;
    maya)
      printf '%s\n' 'gfx1100 gfx1201 gfx1151 gfx1101 gfx1200 gfx1010 gfx1011 gfx1012 gfx1102 gfx1103 gfx1030 gfx1031 gfx1034 gfx1150 gfx908 gfx906 gfx942 gfx950'
      ;;
    *)
      native_fail "Unknown GPU support target: $1"
      return
      ;;
  esac
}

native_gpu_is_supported() {
  local backend=$1 arch=$2 list
  if [[ $backend == all ]]; then
    native_gpu_is_supported inkling2mini "$arch" &&
      native_gpu_is_supported qwen4 "$arch" &&
      native_gpu_is_supported qwen38 "$arch" &&
      native_gpu_is_supported images "$arch"
    return
  fi
  list=$(native_gpu_supported_list "$backend") || return
  [[ " $list " == *" $arch "* ]]
}

native_rocm_root() {
  rocm_root=
  if [[ -v ROCM_PATH ]]; then
    rocm_root=$ROCM_PATH
  elif [[ -d /opt/rocm ]]; then
    rocm_root=/opt/rocm
  fi
}

native_find_rocm_tool() {
  local tool=$1
  if command -v "$tool" >/dev/null 2>&1; then
    command -v "$tool"
    return 0
  fi
  native_rocm_root
  if [[ -n $rocm_root ]]; then
    local candidate
    for candidate in "$rocm_root/bin/$tool" "$rocm_root/llvm/bin/$tool"; do
      if [[ -x $candidate ]]; then
        printf '%s\n' "$candidate"
        return 0
      fi
    done
  fi
  return 1
}

native_parse_gfx_target_version() {
  local raw=$1 v major minor stepping
  [[ $raw =~ ^[0-9]+$ ]] || return 1
  v=$((10#$raw))
  (( v > 0 )) || return 1
  major=$(( v / 10000 ))
  minor=$(( (v / 100) % 100 ))
  stepping=$(( v % 100 ))
  (( major > 0 && minor < 16 && stepping < 16 )) || return 1
  printf 'gfx%d%x%x\n' "$major" "$minor" "$stepping"
}

native_parse_hsa_override() {
  local raw=$1 major minor stepping
  if [[ $raw =~ ^([0-9]+)\.([0-9]+)\.([0-9]+)$ ]]; then
    major=$((10#${BASH_REMATCH[1]}))
    minor=$((10#${BASH_REMATCH[2]}))
    stepping=$((10#${BASH_REMATCH[3]}))
    if (( major > 0 && minor < 16 && stepping < 16 )); then
      printf 'gfx%d%x%x\n' "$major" "$minor" "$stepping"
      return 0
    fi
  fi
  return 1
}

native_detect_gpus() {
  native_detected_arches=()
  native_detected_vram=()
  native_detected_simds=()
  native_detected_source=

  local kfd_dir=${INFERENIX_KFD_NODES_DIR:-/sys/class/kfd/kfd/topology/nodes}
  if [[ -d $kfd_dir ]]; then
    local -a kfd_nodes=()
    local node base
    for node in "$kfd_dir"/*; do
      [[ -d $node ]] || continue
      base=${node##*/}
      [[ $base =~ ^[0-9]+$ ]] || continue
      kfd_nodes[10#$base]=$node
    done
    local key val simd_count gfx_ver arch vram bank heap_type bank_size
    for node in "${kfd_nodes[@]}"; do
      [[ -r $node/properties ]] || continue
      simd_count=0
      gfx_ver=0
      while read -r key val _; do
        case $key in
          simd_count) simd_count=$val ;;
          gfx_target_version) gfx_ver=$val ;;
        esac
      done < "$node/properties"
      [[ $simd_count =~ ^[0-9]+$ ]] || continue
      (( 10#$simd_count > 0 )) || continue
      arch=$(native_parse_gfx_target_version "$gfx_ver") || continue
      vram=0
      for bank in "$node"/mem_banks/*/properties; do
        [[ -r $bank ]] || continue
        heap_type=0
        bank_size=0
        while read -r key val _; do
          case $key in
            heap_type) heap_type=$val ;;
            size_in_bytes) bank_size=$val ;;
          esac
        done < "$bank"
        if [[ ($heap_type == 1 || $heap_type == 2) && $bank_size =~ ^[0-9]+$ ]]; then
          vram=$(( vram + 10#$bank_size ))
        fi
      done
      native_detected_arches+=("$arch")
      native_detected_vram+=("$vram")
      native_detected_simds+=("$((10#$simd_count))")
    done
    if (( ${#native_detected_arches[@]} )); then
      native_detected_source=kfd
      return 0
    fi
  fi

  local tool line
  if tool=$(native_find_rocm_tool rocminfo); then
    local in_agent=0 agent_name='' agent_type='' agent_cus=0 trimmed
    while IFS= read -r line || [[ -n $line ]]; do
      if [[ $line =~ ^Agent[[:space:]]+[0-9]+ ]]; then
        if (( in_agent )) && [[ $agent_type == GPU && $agent_name =~ ^gfx[0-9a-f]+$ && $agent_name != gfx000 ]]; then
          native_detected_arches+=("$agent_name")
          native_detected_vram+=(0)
          native_detected_simds+=("$agent_cus")
        fi
        in_agent=1 agent_name='' agent_type='' agent_cus=0
        continue
      fi
      (( in_agent )) || continue
      if [[ $line =~ ^[[:space:]]*Name:[[:space:]]*([^[:space:]]+) ]]; then
        trimmed=${BASH_REMATCH[1]%%:*}
        if [[ $trimmed =~ ^gfx[0-9a-f]+$ ]]; then agent_name=$trimmed; fi
      elif [[ $line =~ ^[[:space:]]*Device[[:space:]]Type:[[:space:]]*([^[:space:]]+) ]]; then
        agent_type=${BASH_REMATCH[1]}
      elif [[ $line =~ ^[[:space:]]*Compute[[:space:]]Unit:[[:space:]]*([0-9]+) ]]; then
        agent_cus=$((10#${BASH_REMATCH[1]}))
      fi
    done < <("$tool" 2>/dev/null || true)
    if (( in_agent )) && [[ $agent_type == GPU && $agent_name =~ ^gfx[0-9a-f]+$ && $agent_name != gfx000 ]]; then
      native_detected_arches+=("$agent_name")
      native_detected_vram+=(0)
      native_detected_simds+=("$agent_cus")
    fi
    if (( ${#native_detected_arches[@]} )); then
      native_detected_source=rocminfo
      return 0
    fi
  fi

  local fallback
  for fallback in rocm_agent_enumerator amdgpu-arch; do
    if tool=$(native_find_rocm_tool "$fallback"); then
      while IFS= read -r line; do
        line=${line%%:*}
        if [[ $line =~ ^gfx[0-9a-f]+$ && $line != gfx000 ]]; then
          native_detected_arches+=("$line")
          native_detected_vram+=(0)
          native_detected_simds+=(0)
        fi
      done < <("$tool" 2>/dev/null || true)
      if (( ${#native_detected_arches[@]} )); then
        native_detected_source=$fallback
        return 0
      fi
    fi
  done

  return 0
}

native_resolve_gpu() {
  local backend=$1 explicit=${2:-}
  gpu=
  native_gpu_auto=0
  native_gpu_ordinal=
  native_gpu_auto_visible_device=

  if [[ -n $explicit ]]; then
    native_gpu "$explicit" || return
    gpu=$explicit
    return 0
  fi
  if [[ -n ${INFERENIX_GPU:-} ]]; then
    native_gpu "$INFERENIX_GPU" || return
    gpu=$INFERENIX_GPU
    return 0
  fi

  native_detect_gpus
  if (( ${#native_detected_arches[@]} == 0 )); then
    native_fail "Could not detect an AMD GPU. Pass --gpu TARGET (for example --gpu gfx1100 or --gpu gfx1201) or set INFERENIX_GPU."
    return
  fi

  local chosen_idx=0 user_selected=0 var_name raw_vis first_vis idx
  for var_name in HIP_VISIBLE_DEVICES ROCR_VISIBLE_DEVICES GPU_DEVICE_ORDINAL; do
    raw_vis=${!var_name:-}
    if [[ -n $raw_vis ]]; then
      first_vis=${raw_vis%%,*}
      if [[ $first_vis =~ ^[0-9]+$ ]]; then
        idx=$((10#$first_vis))
        if (( idx >= ${#native_detected_arches[@]} )); then
          native_fail "Selected GPU ordinal $idx ($var_name=$raw_vis) was not found; detected ${#native_detected_arches[@]} AMD GPU(s)."
          return
        fi
        chosen_idx=$idx
        user_selected=1
      fi
      break
    fi
  done

  if (( ! user_selected && ${#native_detected_arches[@]} > 1 )); then
    local i best_vram=${native_detected_vram[0]} best_simds=${native_detected_simds[0]}
    for (( i = 1; i < ${#native_detected_arches[@]}; i++ )); do
      if (( native_detected_vram[i] > best_vram ||
        (native_detected_vram[i] == best_vram && native_detected_simds[i] > best_simds) )); then
        chosen_idx=$i
        best_vram=${native_detected_vram[i]}
        best_simds=${native_detected_simds[i]}
      fi
    done
  fi

  local detected_arch=${native_detected_arches[$chosen_idx]} override_arch
  if [[ -n ${HSA_OVERRIDE_GFX_VERSION:-} ]]; then
    if override_arch=$(native_parse_hsa_override "$HSA_OVERRIDE_GFX_VERSION"); then
      detected_arch=$override_arch
    fi
  fi

  if ! native_gpu_is_supported "$backend" "$detected_arch"; then
    local reason hint='' alt_idx
    if [[ $backend == all ]]; then
      if native_gpu_is_supported inkling2mini "$detected_arch"; then
        reason="supported by inkling2mini but not qwen4/qwen38/images. Build inkling2mini directly, or pass --gpu TARGET"
      elif native_gpu_is_supported qwen38 "$detected_arch"; then
        reason="supported by qwen4/qwen38/images but not inkling2mini. Build a specific target directly, or pass --gpu TARGET"
      else
        reason="not supported by all targets. Pass --gpu TARGET or set INFERENIX_GPU to override"
      fi
    else
      reason="not supported by $backend. Pass --gpu TARGET or set INFERENIX_GPU to override"
    fi
    if (( ! user_selected )); then
      for (( alt_idx = 0; alt_idx < ${#native_detected_arches[@]}; alt_idx++ )); do
        if native_gpu_is_supported "$backend" "${native_detected_arches[$alt_idx]}"; then
          hint=" Another detected GPU is supported: ${native_detected_arches[$alt_idx]} (device $alt_idx; set ROCR_VISIBLE_DEVICES=$alt_idx or pass --gpu ${native_detected_arches[$alt_idx]})."
          break
        fi
      done
    fi
    native_fail "Detected primary AMD GPU '$detected_arch', which is $reason.$hint"
    return
  fi

  gpu=$detected_arch
  native_gpu_auto=1
  native_gpu_ordinal=$chosen_idx
  if (( ! user_selected && chosen_idx != 0 )) &&
    [[ $native_detected_source == kfd && -z ${HIP_VISIBLE_DEVICES:-} && -z ${ROCR_VISIBLE_DEVICES:-} && -z ${CUDA_VISIBLE_DEVICES:-} && -z ${GPU_DEVICE_ORDINAL:-} ]]; then
    native_gpu_auto_visible_device=$chosen_idx
  fi
}

native_apply_auto_visible_device() {
  if [[ -n ${native_gpu_auto_visible_device:-} ]]; then
    export ROCR_VISIBLE_DEVICES=$native_gpu_auto_visible_device
    printf 'inferenix: using primary GPU %s (device %s; ROCR_VISIBLE_DEVICES=%s)\n' \
      "$gpu" "$native_gpu_auto_visible_device" "$native_gpu_auto_visible_device" >&2
  fi
}

native_existing_builds() {
  local work_dir=$1 subdir=$2 ready dir found=()
  for ready in "$work_dir"/build/*/"$subdir"/ready; do
    [[ -f $ready ]] || continue
    dir=${ready%/"$subdir"/ready}
    found+=("${dir##*/}")
  done
  if (( ${#found[@]} )); then
    printf '%s\n' "${found[*]}"
  fi
}

native_rocm_cmake_env() {
  native_rocm_root
  if [[ -n $rocm_root ]]; then
    case ":${CMAKE_PREFIX_PATH:-}:" in
      *":$rocm_root:"*) ;;
      *) export CMAKE_PREFIX_PATH="${CMAKE_PREFIX_PATH:+$CMAKE_PREFIX_PATH:}$rocm_root" ;;
    esac
  fi
}

native_ensure_rocm_ld_path() {
  local binary=$1 result
  if result=$(ldd "$binary" 2>&1) && [[ $result != *'not found'* ]]; then
    return 0
  fi
  native_rocm_root
  if [[ -n $rocm_root && -d $rocm_root/lib ]]; then
    case ":${LD_LIBRARY_PATH:-}:" in
      *":$rocm_root/lib:"*) ;;
      *)
        export LD_LIBRARY_PATH="${LD_LIBRARY_PATH:+$LD_LIBRARY_PATH:}$rocm_root/lib"
        ;;
    esac
  fi
}
