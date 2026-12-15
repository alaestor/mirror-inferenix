# shellcheck shell=bash
strata_parse_env_args "$@"
set -- "${strata_launch_args[@]}"
if [[ ${1:-} == --help || ${1:-} == -h ]]; then
  echo 'Usage: prepare [--env-file PATH] [MODEL.gguf OUTPUT_DIR [MTP_SOURCE]]'
  exit 0
fi
load_qwen4_env
case $# in
  0) ;;
  2|3)
    STRATA_MODEL=$1
    STRATA_PREPARED_DIR=$2
    if (( $# == 3 )); then STRATA_QWEN4_MTP_SOURCE=$3; fi
    ;;
  *) qwen4_fail 'Usage: prepare [--env-file PATH] [MODEL.gguf OUTPUT_DIR [MTP_SOURCE]]' ;;
esac
qwen4_check_model "$STRATA_MODEL"
if [[ -z $STRATA_PREPARED_DIR ]]; then qwen4_fail 'Output directory must not be empty.'; fi

out=$STRATA_PREPARED_DIR
draft=$STRATA_QWEN4_MTP_SOURCE
dflash2_src=${STRATA_QWEN4_DFLASH2_SOURCE:-}
want_trunk=true
want_pack=true
want_mtp=true
want_dflash2=true

if [[ -e $out/trunk40.gguf || -L $out/trunk40.gguf ]]; then
  want_trunk=false
  if [[ ! -f $out/trunk40.gguf || ! -r $out/trunk40.gguf || ! -s $out/trunk40.gguf ]]; then
    qwen4_warn "Keeping existing $out/trunk40.gguf as-is, but it is not a readable nonempty file."
  fi
fi
if [[ -e $out/pack || -L $out/pack ]]; then
  want_pack=false
  qwen4_check_pack pack "$out/pack" ||
    qwen4_warn 'Keeping the existing pack as-is. Use a fresh output directory to rebuild it.'
fi
if [[ -e $out/mtp || -L $out/mtp ]]; then
  want_mtp=false
  qwen4_check_pack mtp "$out/mtp" ||
    qwen4_warn 'Keeping the existing draft pack as-is. Use a fresh output directory to rebuild it.'
fi
if [[ $want_mtp == true ]]; then
  if [[ -z $draft ]]; then
    want_mtp=false
  elif [[ ! -f $draft || ! -r $draft || ! -s $draft ]]; then
    qwen4_fail "MTP source is not a readable, nonempty file: $draft"
  fi
fi
if [[ -e $out/dflash2 || -L $out/dflash2 ]]; then
  want_dflash2=false
fi
if [[ $want_dflash2 == true ]]; then
  if [[ -z $dflash2_src ]]; then
    want_dflash2=false
  elif [[ -d $dflash2_src ]]; then
    if [[ ! -f $dflash2_src/model.safetensors || ! -r $dflash2_src/model.safetensors || ! -s $dflash2_src/model.safetensors ||
          ! -f $dflash2_src/config.json || ! -r $dflash2_src/config.json || ! -s $dflash2_src/config.json ]]; then
      qwen4_fail "DFlash2 source directory must contain readable model.safetensors and config.json: $dflash2_src"
    fi
  elif [[ ! -f $dflash2_src || ! -r $dflash2_src || ! -s $dflash2_src ]]; then
    qwen4_fail "DFlash2 source is not a readable directory or .pack file: $dflash2_src"
  fi
fi

if [[ $want_trunk == false && $want_pack == false && $want_mtp == false && $want_dflash2 == false ]]; then
  echo "No packs to prepare in $out."
  exit 0
fi
if declare -F qwen4_prepare_dependencies >/dev/null; then qwen4_prepare_dependencies; fi

publish_entry() {
  if ! mv -nT -- "$1" "$2" || [[ -e $1 ]]; then
    qwen4_fail "Could not publish $2 without replacing an existing entry."
  fi
}

mkdir -p -- "$out"
work=$(mktemp -d -- "$out/.prepare.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT

trunk=$out/trunk40.gguf
if [[ $want_trunk == true ]]; then
  "$qwen4_python" "$qwen4_tools/qwen4_split_gguf.py" \
    --gguf "$STRATA_MODEL" \
    --out "$work/trunk40.gguf"
  publish_entry "$work/trunk40.gguf" "$trunk"
  echo "Prepared $trunk"
fi

if [[ $want_pack == true ]]; then
  "$qwen4_python" "$qwen4_tools/iq_pack.py" \
    --gguf "$trunk" \
    --out "$work/pack" \
    --compat-bf16
  "$qwen4_python" "$qwen4_tools/make_profile.py" \
    --no-base --n-layer 40 --n-expert 256 \
    --out "$work/pack/expert-profile.bin"
  qwen4_check_pack pack "$work/pack"
  publish_entry "$work/pack" "$out/pack"
  echo "Prepared $out/pack"
fi

if [[ $want_mtp == true ]]; then
  mtp_experts=${STRATA_QWEN4_MTP_EXPERTS:-}
  if [[ -n $mtp_experts ]]; then
    case $mtp_experts in
      native|iq4_nl|q4_0|q8_0) ;;
      *) qwen4_fail "INFERENIX_MTP_EXPERTS_QWEN4 must be one of: native, iq4_nl, q4_0, q8_0. Got: $mtp_experts" ;;
    esac
  fi
  if [[ $draft == *.safetensors ]]; then
    mtp_experts=${mtp_experts:-q8_0}
    if [[ $mtp_experts == native ]]; then
      qwen4_fail 'INFERENIX_MTP_EXPERTS_QWEN4=native is only supported for GGUF MTP sources; use q8_0, iq4_nl, or q4_0 for safetensors.'
    fi
    "$qwen4_python" "$qwen4_tools/qwen4_mtp_rt.py" \
      --safetensors "$draft" \
      --out "$work/mtp" \
      --experts "$mtp_experts"
  else
    mtp_experts=${mtp_experts:-native}
    "$qwen4_python" "$qwen4_tools/qwen4_mtp_rt.py" \
      --gguf "$draft" \
      --out "$work/mtp" \
      --experts "$mtp_experts"
  fi
  if [[ -n ${qwen4_data:-} && -f $qwen4_data/draft_vocab.bin ]]; then
    cp -- "$qwen4_data/draft_vocab.bin" "$work/mtp/draft_vocab.bin"
  fi
  qwen4_check_pack mtp "$work/mtp"
  publish_entry "$work/mtp" "$out/mtp"
  echo "Prepared $out/mtp"
fi

if [[ $want_dflash2 == true ]]; then
  mkdir -p -- "$work/dflash2"
  if [[ -d $dflash2_src ]]; then
    "$qwen4_python" "$qwen4_tools/dflash2_pack.py" \
      "$dflash2_src/model.safetensors" \
      "$dflash2_src/config.json" \
      "$work/dflash2/dflash2.pack" \
      --q4_0 --q4_0-selector
  else
    cp -- "$dflash2_src" "$work/dflash2/dflash2.pack"
  fi
  if [[ -n ${qwen4_data:-} && -f $qwen4_data/draft_vocab.bin ]]; then
    cp -- "$qwen4_data/draft_vocab.bin" "$work/dflash2/draft_vocab.bin"
  fi
  if [[ ! -f $work/dflash2/dflash2.pack || ! -s $work/dflash2/dflash2.pack ]]; then
    qwen4_fail "DFlash2 pack output is missing or empty: $work/dflash2/dflash2.pack"
  fi
  publish_entry "$work/dflash2" "$out/dflash2"
  echo "Prepared $out/dflash2"
fi
