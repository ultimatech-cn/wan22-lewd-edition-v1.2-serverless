#!/usr/bin/env bash
set -euo pipefail

# Manifest format:
#   relative_path|filename|url|action
# Actions:
#   file | unzip | untar

volume_root="${1:-/runpod-volume}"
manifest_path="${2:-project-config/model-manifest.txt}"
models_root="${volume_root}/models"

if [[ ! -f "${manifest_path}" ]]; then
  echo "download-models-to-volume: manifest not found: ${manifest_path}" >&2
  exit 1
fi

mkdir -p "${models_root}"
echo "download-models-to-volume: using manifest ${manifest_path}"

download_file() {
  local url="$1"
  local output_path="$2"

  if command -v wget >/dev/null 2>&1; then
    wget -O "${output_path}" "${url}"
    return
  fi

  curl -L "${url}" -o "${output_path}"
}

trim() {
  local value="$1"
  value="${value#"${value%%[![:space:]]*}"}"
  value="${value%"${value##*[![:space:]]}"}"
  printf '%s' "${value}"
}

while IFS= read -r raw_line || [[ -n "${raw_line}" ]]; do
  line="$(trim "${raw_line}")"

  if [[ -z "${line}" || "${line}" == \#* ]]; then
    continue
  fi

  IFS='|' read -r relative_path filename url action <<< "${line}"
  relative_path="$(trim "${relative_path:-}")"
  filename="$(trim "${filename:-}")"
  url="$(trim "${url:-}")"
  action="$(trim "${action:-file}")"

  if [[ -z "${relative_path}" || -z "${filename}" || -z "${url}" ]]; then
    echo "download-models-to-volume: invalid line: ${line}" >&2
    exit 1
  fi

  target_dir="${models_root}/${relative_path}"
  mkdir -p "${target_dir}"

  case "${action}" in
    ""|file)
      target_file="${target_dir}/${filename}"
      if [[ -f "${target_file}" ]]; then
        echo "download-models-to-volume: skip existing file ${target_file}"
        continue
      fi
      echo "download-models-to-volume: downloading ${filename} -> ${target_dir}"
      download_file "${url}" "${target_file}"
      ;;
    unzip)
      archive_path="${target_dir}/${filename}"
      marker_path="${target_dir}/.unzipped-${filename//[^A-Za-z0-9._-]/_}"
      if [[ -f "${marker_path}" ]]; then
        echo "download-models-to-volume: skip existing archive extraction ${target_dir}"
        continue
      fi
      echo "download-models-to-volume: downloading archive ${filename} -> ${target_dir}"
      download_file "${url}" "${archive_path}"
      unzip -o "${archive_path}" -d "${target_dir}"
      rm -f "${archive_path}"
      touch "${marker_path}"
      ;;
    untar)
      archive_path="${target_dir}/${filename}"
      marker_path="${target_dir}/.untarred-${filename//[^A-Za-z0-9._-]/_}"
      if [[ -f "${marker_path}" ]]; then
        echo "download-models-to-volume: skip existing archive extraction ${target_dir}"
        continue
      fi
      echo "download-models-to-volume: downloading archive ${filename} -> ${target_dir}"
      download_file "${url}" "${archive_path}"
      tar -xf "${archive_path}" -C "${target_dir}"
      rm -f "${archive_path}"
      touch "${marker_path}"
      ;;
    *)
      echo "download-models-to-volume: unsupported action '${action}' in line: ${line}" >&2
      exit 1
      ;;
  esac
done < "${manifest_path}"

echo "download-models-to-volume: done"
