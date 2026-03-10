#!/usr/bin/env bash
#
# 批量下载模型到 Network Volume 的脚本（按 project-config/model-manifest.txt）
#
# 重要说明：Network Volume 挂载点差异
# - 临时 Pod：Network Volume 通常挂载在 /workspace（少数模板挂 /runpod-volume）
# - Endpoint：Network Volume 挂载在 /runpod-volume
# 这是同一块 Network Volume，只是挂载点不同；下载时用你当前 Pod 里实际存在的路径即可。
#
# 路径自动检测：
# - 若存在 VOLUME_ROOT/storage 目录，使用 VOLUME_ROOT/storage/models
# - 否则使用 VOLUME_ROOT/models
# Endpoint 的 start.sh 需能读到 /runpod-volume/storage/models 或 /runpod-volume/models（与下载时一致）
#
# 用法：
#   bash scripts/download-models-to-volume.sh [VOLUME_ROOT] [MANIFEST_PATH] [FAIL_LOG]
#   VOLUME_ROOT   默认 /workspace（临时 Pod 常见）；若挂的是 /runpod-volume 则传 /runpod-volume
#   MANIFEST_PATH 默认 project-config/model-manifest.txt
#   FAIL_LOG      默认 /tmp/download-models-failed.txt
#
# 支持 HF_TOKEN 环境变量（Hugging Face 需登录时）。
# Manifest 格式：relative_path|filename|url|action（action: file|unzip|untar）

# 自动修复 Windows 换行符（若脚本在 Windows 上编辑过）
if command -v sed &>/dev/null; then
  if grep -q $'\r' "$0" 2>/dev/null; then
    sed -i 's/\r$//' "$0" 2>/dev/null || true
  fi
fi

set -uo pipefail

volume_root="${1:-/workspace}"
manifest_path="${2:-project-config/model-manifest.txt}"
fail_log="${3:-/tmp/download-models-failed.txt}"

# 自动检测 storage 子目录
if [[ -d "${volume_root}/storage" ]]; then
  models_root="${volume_root}/storage/models"
  echo "download-models-to-volume: 检测到 storage 目录，使用 ${models_root}"
else
  models_root="${volume_root}/models"
  echo "download-models-to-volume: 使用标准路径 ${models_root}"
fi

if [[ ! -d "${volume_root}" ]]; then
  echo "download-models-to-volume: 错误: Volume 路径不存在: ${volume_root}" >&2
  echo "请确认 Network Volume 已正确挂载（临时 Pod 常见 /workspace 或 /runpod-volume）" >&2
  exit 1
fi

if [[ ! -f "${manifest_path}" ]]; then
  echo "download-models-to-volume: manifest 不存在: ${manifest_path}" >&2
  exit 1
fi

mkdir -p "${models_root}"
echo "download-models-to-volume: using manifest ${manifest_path}"
echo "download-models-to-volume: writing failures to ${fail_log}"
> "${fail_log}"

any_failed=0

download_file() {
  local url="$1"
  local output_path="$2"
  local description="$3"

  mkdir -p "$(dirname "${output_path}")"

  # Optional Hugging Face auth
  local curl_args=()
  if [[ -n "${HF_TOKEN:-}" && "${url}" == https://huggingface.co/* ]]; then
    curl_args+=(-H "Authorization: Bearer ${HF_TOKEN}")
  fi

  if command -v wget >/dev/null 2>&1; then
    if ! wget -q --show-progress -O "${output_path}" "${url}"; then
      echo "download-models-to-volume: FAILED ${description} (${url})" >&2
      echo "${url}|${output_path}|${description}" >> "${fail_log}"
      any_failed=1
      return 1
    fi
    return 0
  fi

  if ! curl -fL "${curl_args[@]}" -o "${output_path}" "${url}"; then
    echo "download-models-to-volume: FAILED ${description} (${url})" >&2
    echo "${url}|${output_path}|${description}" >> "${fail_log}"
    any_failed=1
    return 1
  fi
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
      download_file "${url}" "${target_file}" "file:${filename}" || true
      ;;
    unzip)
      archive_path="${target_dir}/${filename}"
      marker_path="${target_dir}/.unzipped-${filename//[^A-Za-z0-9._-]/_}"
      if [[ -f "${marker_path}" ]]; then
        echo "download-models-to-volume: skip existing archive extraction ${target_dir}"
        continue
      fi
      echo "download-models-to-volume: downloading archive ${filename} -> ${target_dir}"
      download_file "${url}" "${archive_path}" "zip:${filename}" || true
      if [[ -f "${archive_path}" ]]; then
        unzip -o "${archive_path}" -d "${target_dir}"
        rm -f "${archive_path}"
        touch "${marker_path}"
      fi
      ;;
    untar)
      archive_path="${target_dir}/${filename}"
      marker_path="${target_dir}/.untarred-${filename//[^A-Za-z0-9._-]/_}"
      if [[ -f "${marker_path}" ]]; then
        echo "download-models-to-volume: skip existing archive extraction ${target_dir}"
        continue
      fi
      echo "download-models-to-volume: downloading archive ${filename} -> ${target_dir}"
      download_file "${url}" "${archive_path}" "tar:${filename}" || true
      if [[ -f "${archive_path}" ]]; then
        tar -xf "${archive_path}" -C "${target_dir}"
        rm -f "${archive_path}"
        touch "${marker_path}"
      fi
      ;;
    *)
      echo "download-models-to-volume: unsupported action '${action}' in line: ${line}" >&2
      exit 1
      ;;
  esac
done < "${manifest_path}"

echo "download-models-to-volume: done"
if [[ "${any_failed}" -ne 0 ]]; then
  echo "download-models-to-volume: 有失败项，见 ${fail_log}" >&2
  exit 1
fi
