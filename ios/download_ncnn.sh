#!/bin/sh
set -eu
version=20261020
root="$SRCROOT/../build/ncnn/ios"
if [ ! -f "$root/device/ncnn.framework/Headers/ncnn/net.h" ] || [ ! -f "$root/device/ncnn.framework/Versions/A/ncnn" ] || [ ! -f "$root/device/openmp.framework/Headers/omp.h" ] || [ ! -f "$root/device/openmp.framework/Versions/A/openmp" ]; then
  mkdir -p "$root/device"
  archive="$root/ncnn-$version-ios.zip"
  if [ ! -f "$archive" ]; then
    curl -L --fail --silent --show-error "https://github.com/Tencent/ncnn/releases/download/$version/ncnn-$version-ios.zip" -o "$archive"
  fi
  unzip -o -q "$archive" -d "$root/device"
fi
if [ ! -f "$root/simulator/ncnn.framework/Headers/ncnn/net.h" ] || [ ! -f "$root/simulator/ncnn.framework/Versions/A/ncnn" ] || [ ! -f "$root/simulator/openmp.framework/Headers/omp.h" ] || [ ! -f "$root/simulator/openmp.framework/Versions/A/openmp" ]; then
  mkdir -p "$root/simulator"
  archive="$root/ncnn-$version-ios-simulator.zip"
  if [ ! -f "$archive" ]; then
    curl -L --fail --silent --show-error "https://github.com/Tencent/ncnn/releases/download/$version/ncnn-$version-ios-simulator.zip" -o "$archive"
  fi
  unzip -o -q "$archive" -d "$root/simulator"
fi
