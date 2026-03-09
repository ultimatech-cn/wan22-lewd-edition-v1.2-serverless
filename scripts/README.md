# Scripts

这个目录只保留模板项目里长期有用的脚本，按职责分成两类：

## 构建阶段

- `comfy-node-install.sh`
  - 对 `comfy node install` 做一层包装，安装失败时给出更清晰的错误。
- `install-custom-nodes.sh`
  - 读取 `project-config/custom-nodes.txt`，把当前项目需要的自定义节点安装进镜像。
- `comfy-manager-set-mode.sh`
  - 设置 ComfyUI-Manager 的 `network_mode`，供容器启动时使用。

## 运行 / 交付阶段

- `download-models-to-volume.sh`
  - 读取 `project-config/model-manifest.txt`，把模型下载到 Network Volume。

## 使用原则

- 新项目优先改 `project-config/`，不要优先改脚本本身
- 只有当清单格式不够表达需求时，再扩展脚本
- 如果某个脚本变成只服务单一客户项目，应移出模板项目
