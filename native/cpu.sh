# shellcheck shell=bash
# Physical CPU core detection and default build parallelism for native/.

native_physical_cores() {
  local cpu_dir=${INFERENIX_CPU_SYSFS_DIR:-/sys/devices/system/cpu}
  local -A seen=()
  local cpu base online file siblings

  if [[ -d $cpu_dir ]]; then
    for cpu in "$cpu_dir"/cpu[0-9]*; do
      [[ -d $cpu ]] || continue
      base=${cpu##*/}
      [[ $base =~ ^cpu[0-9]+$ ]] || continue
      if [[ -r $cpu/online ]]; then
        IFS= read -r online < "$cpu/online" || true
        [[ $online == 0 ]] && continue
      fi
      file=
      if [[ -r $cpu/topology/core_cpus_list ]]; then
        file=$cpu/topology/core_cpus_list
      elif [[ -r $cpu/topology/thread_siblings_list ]]; then
        file=$cpu/topology/thread_siblings_list
      fi
      [[ -n $file ]] || continue
      IFS= read -r siblings < "$file" || true
      siblings=${siblings//[[:space:]]/}
      [[ -n $siblings ]] || continue
      seen["$siblings"]=1
    done
    if (( ${#seen[@]} > 0 )); then
      printf '%d\n' "${#seen[@]}"
      return 0
    fi
  fi

  local line
  if command -v lscpu >/dev/null 2>&1; then
    seen=()
    while IFS= read -r line; do
      [[ -z $line || $line == \#* ]] && continue
      [[ $line =~ [0-9] ]] || continue
      seen["$line"]=1
    done < <(lscpu -p=SOCKET,CORE 2>/dev/null || true)
    if (( ${#seen[@]} > 0 )); then
      printf '%d\n' "${#seen[@]}"
      return 0
    fi
  fi

  if [[ -z ${INFERENIX_CPU_SYSFS_DIR:-} && -r /proc/cpuinfo ]]; then
    local phys_id='' core_id=''
    seen=()
    while IFS= read -r line; do
      if [[ -z $line ]]; then
        if [[ -n $phys_id && -n $core_id ]]; then
          seen["$phys_id:$core_id"]=1
        fi
        phys_id=''
        core_id=''
      elif [[ $line =~ ^physical[[:space:]]+id[[:space:]]*:[[:space:]]*([0-9]+) ]]; then
        phys_id=${BASH_REMATCH[1]}
      elif [[ $line =~ ^core[[:space:]]+id[[:space:]]*:[[:space:]]*([0-9]+) ]]; then
        core_id=${BASH_REMATCH[1]}
      fi
    done < /proc/cpuinfo
    if [[ -n $phys_id && -n $core_id ]]; then
      seen["$phys_id:$core_id"]=1
    fi
    if (( ${#seen[@]} > 0 )); then
      printf '%d\n' "${#seen[@]}"
      return 0
    fi
  fi

  local n
  if command -v nproc >/dev/null 2>&1; then
    n=$(nproc 2>/dev/null || true)
    if [[ $n =~ ^[1-9][0-9]*$ ]]; then
      printf '%s\n' "$n"
      return 0
    fi
  fi

  return 1
}

native_default_jobs() {
  local cores
  if cores=$(native_physical_cores) && [[ $cores =~ ^[1-9][0-9]*$ ]]; then
    if (( cores > 1 )); then
      printf '%d\n' $(( cores - 1 ))
    else
      printf '1\n'
    fi
    return 0
  fi
  printf '4\n'
}
