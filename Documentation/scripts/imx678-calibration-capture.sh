#!/bin/bash
# SPDX-License-Identifier: MIT
# Capture IMX678 RAW frames for calibration in the preview orientation.
set -euo pipefail
usage() {
    echo "Usage: $0 smoke|dark [exposure-us [gain]]" >&2
    echo "       $0 chart kelvin lux [exposure-us [gain]]" >&2
    echo 'Dark frames require a completely covered lens; chart labels must be measured.' >&2
    exit 2
}
[[ $# -ge 1 ]] || usage
mode=$1
shift
case $mode in
    smoke|dark) prefix=$mode ;;
    chart)
        [[ $# -ge 2 ]] || usage
        kelvin=$1; lux=$2; shift 2
        [[ $kelvin =~ ^[1-9][0-9]*$ && $lux =~ ^[1-9][0-9]*$ ]] || usage
        prefix="${kelvin}k_${lux}l"
        ;;
    *) usage ;;
esac
[[ $# -le 2 ]] || usage
exposure=${1:-10000}
gain=${2:-1.0}
[[ $exposure =~ ^[1-9][0-9]*$ && $gain =~ ^[0-9]+([.][0-9]+)?$ ]] || usage
camera=${CAMERA_NAME:-/base/soc@0/bus@30800000/i2c@30ae0000/imx678_csi2@1a}
case $camera in */imx678_csi[12]@1a) ;; *) echo 'Select an IMX678 camera' >&2; exit 2 ;; esac
# Match the normal preview; rot180 selects native readout with 180-degree DT metadata.
capture_orientation=${CAPTURE_ORIENTATION:-rot0}
case $capture_orientation in rot0|rot180) ;; *) usage ;; esac
capture_root=${CAPTURE_ROOT:-/root/imx678-tuning/captures}
run_dir="$capture_root/${mode}-$(date -u +%Y%m%dT%H%M%SZ)-$$"
mkdir -p "$run_dir/all" "$run_dir/selected"
cat > "$run_dir/controls.yaml" <<YAML
frames:
  - 0:
      ExposureTimeMode: 1
      ExposureTime: $exposure
      AnalogueGainMode: 1
      AnalogueGain: $gain
      AwbEnable: false
      ColourGains: [1.0, 1.0]
YAML
printf 'camera=%s\nmode=%s\norientation=%s\nrequested_exposure_us=%s\nrequested_gain=%s\n' \
    "$camera" "$mode" "$capture_orientation" "$exposure" "$gain" > "$run_dir/settings.txt"
if [[ $mode == chart ]]; then printf 'kelvin=%s\nlux=%s\n' "$kelvin" "$lux" >> "$run_dir/settings.txt"; fi
timeout -s INT -k 3 20 cam -c "$camera" --orientation="$capture_orientation" \
    -s role=raw,width=1920,height=1080 --script "$run_dir/controls.yaml" \
    --capture=8 --metadata --file="$run_dir/all/${prefix}-#.dng" \
    > "$run_dir/capture.log" 2>&1
shopt -s nullglob
images=("$run_dir"/all/*.dng)
[[ ${#images[@]} -ge 3 ]] || { echo "Not enough DNG images; see $run_dir/capture.log" >&2; exit 1; }
# Keep every frame, and separately select late frames after control settling.
for ((i=${#images[@]}-3; i<${#images[@]}; i++)); do
    cp -p -- "${images[i]}" "$run_dir/selected/"
done
printf 'Captured %s RAW frames. Selected images: %s/selected\n' "${#images[@]}" "$run_dir"
echo 'DNG black-level tags are the current fallback, not a dark-frame measurement.'
