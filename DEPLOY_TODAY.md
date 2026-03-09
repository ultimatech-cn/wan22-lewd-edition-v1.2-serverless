# WAN 2.2 Today Deploy

## 目标

今天先把 `project-inputs/workflow.json` 这套 WAN 2.2 工作流整理成一个可在 RunPod Serverless 上测试的项目。

当前项目已经准备好的文件：

- `project-config/custom-nodes.txt`
- `project-config/model-manifest.txt`
- `project-inputs/workflow.json`
- `PROJECT_STATUS.md`

## 今天的执行顺序

1. 构建或推送项目代码
2. 准备 Network Volume
3. 下载模型到 Volume
4. 创建 RunPod Serverless Endpoint
5. 跑通最小测试
6. 修正个别近似 LoRA

## 1. 本地构建镜像（可选）

在项目根目录执行：

```powershell
docker build --platform linux/amd64 -t wan22-lewd-edition-v1.2-serverless:local .
```

如果你今天走 GitHub 部署：

- 直接把这个项目目录推到独立仓库
- RunPod Endpoint 里选择 GitHub 集成

如果你今天走 Docker 部署：

- 把镜像推到你常用的 registry

## 2. Network Volume 规划（必须）

Volume 根路径默认：

```text
/runpod-volume
```

模型根目录默认：

```text
/runpod-volume/models
```

本项目会用到的主要目录：

```text
/runpod-volume/models/clip
/runpod-volume/models/loras/WAN
/runpod-volume/models/unet
/runpod-volume/models/vae
```

## 3. 下载模型到 Volume（必须）

最省事的做法：

- 开一个临时 Pod
- 挂载同一个 Network Volume
- 把这个项目代码放进 Pod
- 直接运行现成脚本

在临时 Pod 里执行（注意：这里是在 **RunPod 容器的 bash 里**，不是本地 PowerShell）：

```bash
bash scripts/download-models-to-volume.sh /runpod-volume project-config/model-manifest.txt
```

如果你想把失败记录到其他位置，可以加第三个参数（失败清单路径）：

```bash
HF_TOKEN=<your_hf_token_optional> \
bash scripts/download-models-to-volume.sh /runpod-volume project-config/model-manifest.txt /tmp/download-models-failed.txt
```

如果代码是刚 clone 下来的，完整示例：

```bash
git clone <your-repo-url> app
cd app
bash scripts/download-models-to-volume.sh /runpod-volume project-config/model-manifest.txt
```

下载完成后，建议抽查目录结构和失败清单：

```bash
find /runpod-volume/models/loras/WAN -maxdepth 1 -type f | sort
find /runpod-volume/models/unet -maxdepth 1 -type f | sort
find /runpod-volume/models/vae -maxdepth 1 -type f | sort
find /runpod-volume/models/clip -maxdepth 1 -type f | sort
```

如果脚本返回非 0 或你想确认是否有失败条目，可以查看：

```bash
cat /tmp/download-models-failed.txt || true
```

有内容说明有模型下载失败，需要人工处理（比如浏览器登录 Hugging Face 手动下载，然后上传到对应的 `/runpod-volume/models/...` 路径）。

## 4. 自定义节点

当前自定义节点清单已经整理在：

```text
project-config/custom-nodes.txt
```

镜像构建时会自动安装。

当前项目依赖的节点仓库包括：

- `rgthree`
- `WAS Node Suite`
- `Comfyroll`
- `ComfyUI-GIMM-VFI`
- `Easy-Use`
- `Custom-Scripts`
- `KJNodes`
- `VideoHelperSuite`
- `Wan-Video`

## 5. RunPod 创建时优先检查

- Network Volume 已挂载
- 代码来源正确
- `project-config/model-manifest.txt` 已是当前版本
- `project-config/custom-nodes.txt` 已是当前版本
- 不要先纠结每个 LoRA 是否 100% 精确，先跑通第一轮结果

## 6. 第一轮测试建议

第一轮不要一次把所有变量都打开。

建议先验证：

- 工作流能正常启动
- 节点没有缺失
- 基础模型能加载
- 视频主链路能跑
- 输出结果是否明显偏题

如果明显偏题，再回头替换 `PROJECT_STATUS.md` 里标注为 approximate mapping 的 LoRA。

## 7. 今天最重要的判断标准

今天不是要把依赖表做到完美，而是要先得到：

- 可启动
- 可出结果
- 可进入 Postman 测试

只要这三点达成，这个项目今天就算推进成功。
