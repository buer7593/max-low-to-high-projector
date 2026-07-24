# Max 低模匹配高模工具

## 工具定位

`Max低模匹配高模工具` 用于在 3ds Max 中选择已手动对齐的高模和低模模板，保持低模拓扑并把低模顶点匹配到高模表面。高模始终只读，成功后创建新的结果对象，原低模隐藏保留。

项目当前同时提供两套可并存插件：Blender 后台版是默认入口，Max 原生版作为独立备用入口保留。两套插件拥有独立的版本号、全局变量、runtime、startup、工具栏宏、配置和结果后缀。

## 两套入口

| 版本 | 安装脚本 | 工具栏命令 | 结果后缀 | 运算后端 |
| --- | --- | --- | --- | --- |
| `1.2.0_blender_backend` | `DragToMax_Install_LowToHighProjector_Blender.ms` | `低模匹配高模`（默认） | `_Projected_Blender` | Blender 4.0 `Shrinkwrap` |
| `1.2.0_max_native` | `DragToMax_Install_LowToHighProjector.ms` | `低模匹配高模（Max原生）` | `_Projected` | Max 2022 `MeshProjIntersect + Laplacian` |

两套命令都位于 Max 工具栏分类 `XxTools`。

## 安装方式

### Max 原生版

1. 在 3ds Max 2022 中运行或拖入 `DragToMax_Install_LowToHighProjector.ms`。
2. 在 `XxTools` 分类添加 `低模匹配高模（Max原生）`。
3. 面板标题应显示 `低模匹配高模 1.2.0_max_native`。

### Blender 后台版

1. 保留原生版，无需卸载或覆盖。
2. 运行或拖入 `DragToMax_Install_LowToHighProjector_Blender.ms`。
3. 原有 `XxTools > 低模匹配高模` 按钮会直接改为打开 Blender 版，无需重建工具栏。
4. 面板标题应显示 `低模匹配高模 Blender 1.2.0_blender_backend`。
5. 检查 Blender 路径；本机已验证默认路径 `T:\Program Files\Blender Foundation\Blender 4.0\blender.exe`。

`低模匹配高模（Blender备用入口）` 与默认入口功能相同，仅用于兼容已经添加过的 Blender 专用按钮。

## 共存隔离

原生版安装到：

```text
scripts/XxLowToHighProjector/LowToHighProjectorRuntime.ms
scripts/startup/LowToHighProjectorStartup.ms
usermacros/XxTools-XxLowToHighProjectorNative.mcr
```

Blender 版安装到：

```text
scripts/XxLowToHighProjectorBlender/LowToHighProjectorBlenderRuntime.ms
scripts/startup/LowToHighProjectorBlenderStartup.ms
usermacros/XxTools-XxLowToHighProjectorBlender.mcr
usermacros/XxTools-XxLowToHighProjector.mcr
```

原生版使用 `XxLHP_*`，Blender 版使用 `XxLHPB_*`，两套窗口和对象状态不会互相覆盖。

## 通用使用流程

1. 在 Max 中手动对齐高模和低模的位置、方向和尺度。
2. 选择高模并点击 `设置高模`。
3. 选择低模并点击 `设置低模`。
4. 点击默认 `低模匹配高模` 使用 Blender；需要原生算法时打开 `低模匹配高模（Max原生）`。
5. 查看面板摘要及 `temp/job_*/report.json`。

两套协议都保持 `auto_align=false`，不会在后台自动移动、缩放或旋转低模。

## Max 原生版

- 默认使用低模顶点法线双向命中。
- 默认锁定开放边界。
- 提供法线夹角、最大距离和表面偏移过滤。
- `最大距离=0` 时自动使用低模平均三角边长的 3 倍。
- 使用 Laplacian 差分坐标保形，默认强度 `0.65`、迭代 `12` 次。
- 写入前检查面积塌陷和极端边拉伸，不通过时保留原低模并拒绝结果。

当前实现是 Laplacian 保形近似，不是完整 ARAP。

## Blender 后台版

- Max 导出 `high_input.fbx` 和 `low_input.fbx`。
- Blender 4.0 后台运行 `scripts/project_low_to_high_blender.py`。
- 支持 `nearest`、`positive_z`、`negative_z`。
- Blender 使用 Max 手动对齐结果，不执行自动对齐。
- 成功后导回 `_Projected_Blender`，恢复原低模 transform，并尽量继承材质和图层。
- 失败时不隐藏或替换原低模，并保留 FBX、日志和报告用于排查。

Blender 后台只接受 `tool_version=1.2.0_blender_backend` 和 `auto_align=false`，可阻止原生版或旧窗口误发任务。

## 任务目录

原生版生成：

```text
temp/job_yyyyMMdd_HHmmss/
  job_params.json
  report.json
```

Blender 版生成：

```text
temp/job_yyyyMMdd_HHmmss/
  high_input.fbx
  low_input.fbx
  job_params.json
  low_projected.fbx
  report.json
  blender_stdout.txt
```

## 安全行为

- 高模不修改。
- 原低模在成功前不修改，失败时保持原状。
- 不自动重拓扑，不改变低模顶点和面连接数量。
- `temp/`、本机 Autodesk runtime 和 Disney 工程内容不进入仓库。
- 两套插件可同时安装和打开；默认宏归 Blender，原生版使用独立 Native 宏。

## 验证状态

- Max 2022 同时返回 `native=1.2.0_max_native`、`blender=1.2.0_blender_backend`。
- 两套 `ShowDialog` 函数同时存在，Blender 面板已实机打开。
- 两套 runtime、startup、用户宏均存在且路径独立。
- 两套项目源码与各自本机 runtime SHA256 一致。
- Blender 可执行文件为 `4.0.2`。
- Max 原生版已完成安全失败基准。
- Blender 版本次完成安装、加载和协议测试，尚未使用已确认对齐的真实模型执行完整 FBX 往返投射。
- 默认宏 `XxLowToHighProjector` 已切到 Blender，原生宏为 `XxLowToHighProjectorNative`。
- Max 默认宏实机探针：`blender_called=true`、`native_called=false`。
- Python 回归测试：16 项通过。

## 限制

- 不自动生成低模或重拓扑。
- 原生版的边界功能是锁定低模开放边界，不是高低模对应边界弧长匹配。
- 原生版不是完整 ARAP。
- Blender 版依赖有效 Blender 路径、FBX 导入导出插件和项目后台脚本。
- 低模点数不足时，两套方案都只能贴合大形，不能生成不存在的细节。

## 交接文档

- 交接说明：`资料汇总/Max低模匹配高模工具_详细交接说明_20260724.md`
- 阶段周报：`资料汇总/Max低模匹配高模工具_周报_20260724.md`
