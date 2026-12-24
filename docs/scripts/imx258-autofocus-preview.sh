#!/bin/sh
# SPDX-License-Identifier: MIT
# Copyright 2026 CompuLab Ltd.
set -eu

export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/0}"
export WAYLAND_DISPLAY="${WAYLAND_DISPLAY:-wayland-0}"
csi1=/base/soc@0/bus@30800000/i2c@30ad0000/imx258_csi1@10
csi2=/base/soc@0/bus@30800000/i2c@30ae0000/imx258_csi2@10

case "${1:-1}" in
    1|2)
        case "${1:-1}" in
            1) camera=$csi1 ;;
            2) camera=$csi2 ;;
        esac
        exec gst-launch-1.0 -e libcamerasrc camera-name="$camera" af-mode=continuous \
            ! video/x-raw,width=1920,height=1080,format=NV12,framerate=30/1 \
            ! queue leaky=downstream max-size-buffers=3 max-size-bytes=0 max-size-time=0 \
            ! waylandsink sync=false
        ;;
    both)
        exec gst-launch-1.0 -e \
            imxcompositor_g2d name=mix background=4278190080 \
                sink_0::xpos=0 sink_0::width=960 sink_0::height=1080 sink_0::keep-ratio=true \
                sink_1::xpos=960 sink_1::width=960 sink_1::height=1080 sink_1::keep-ratio=true \
            ! video/x-raw,format=RGBx,width=1920,height=1080,framerate=30/1 \
            ! waylandsink sync=false \
            libcamerasrc camera-name="$csi1" af-mode=continuous \
            ! video/x-raw,format=NV12,width=960,height=540,framerate=30/1 \
            ! queue leaky=downstream max-size-buffers=1 max-size-bytes=0 max-size-time=0 \
            ! mix.sink_0 \
            libcamerasrc camera-name="$csi2" af-mode=continuous \
            ! video/x-raw,format=NV12,width=960,height=540,framerate=30/1 \
            ! queue leaky=downstream max-size-buffers=1 max-size-bytes=0 max-size-time=0 \
            ! mix.sink_1
        ;;
    *)
        echo "Usage: $0 [1|2|both]" >&2
        exit 2
        ;;
esac
