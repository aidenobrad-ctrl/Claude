#!/usr/bin/env bash
# Downloads the pinned Godot editor and its Android export templates, checked against the
# checksums published with the release. Usage: ci/get_godot.sh <folder for the editor>
set -euo pipefail
version=4.6.3
base=https://github.com/godotengine/godot/releases/download/$version-stable
editor=Godot_v$version-stable_linux.x86_64
editor_sha=a035258da32b77f966a5376f9fa29c30a6adde826a85ba918e1605bd1fc9823eba7d85f1dd5e748956bd2ba72827c0025ffa11bb82aec91128c407a2e723c99c
templates_sha=da606b61c10157844f8300172df374472665f95015495cb1a7cd132c40ede404faa96cc1016a4b9662db9909ddea69632c4948b2cd11163438dad4808881fb68
dir=$1
templates=$HOME/.local/share/godot/export_templates/$version.stable

if [ ! -x "$dir/godot" ]; then
  mkdir -p "$dir"
  curl -fsSL --retry 4 -o "$dir/editor.zip" "$base/$editor.zip"
  echo "$editor_sha  $dir/editor.zip" | sha512sum -c -
  unzip -q "$dir/editor.zip" -d "$dir"
  mv "$dir/$editor" "$dir/godot"
  rm "$dir/editor.zip"
fi
if [ ! -f "$templates/android_release.apk" ]; then
  mkdir -p "$templates"
  curl -fsSL --retry 4 -o "$dir/templates.tpz" "$base/Godot_v$version-stable_export_templates.tpz"
  echo "$templates_sha  $dir/templates.tpz" | sha512sum -c -
  unzip -q -j "$dir/templates.tpz" templates/android_release.apk templates/android_debug.apk templates/version.txt -d "$templates"
  rm "$dir/templates.tpz"
fi
"$dir/godot" --version
