# Max 低模匹配高模工具

## 工具定位

`Max低模匹配高模工具` 用于在 3ds Max 中选择高模和已有低模模板，将低模顶点投射到高模表面。高模只作为只读参考，结果保留低模原拓扑，只改变低模顶点位置。

当前版本采用 Max 作为入口、Blender 作为后台投射器的工作流。

## 当前状态

- 状态：`1.1.1_loader_repair` 已落地，Max 2022 已实机热加载并成功打开面板；真实模型投射仍需回归。
- 底座策略：当前阶段保留项目内直调 Blender 的正式通道，先把 Max 手动对齐版跑稳；后续如继续扩展多个 Blender 后台任务，再分阶段迁入 `G:\Wrok\提效工具目录\Blender后台处理插件底座`。
- Max 入口：工具栏分类 `XxTools`，命令 `低模匹配高模`。
- 安装脚本：`DragToMax_Install_LowToHighProjector.ms`。
- Blender 后台脚本：`scripts/project_low_to_high_blender.py`。
- 交接文档：`资料汇总/Max低模匹配高模工具_详细交接说明_20260721.md`。

## 安装方式

1. 打开 3ds Max。
2. 将 `DragToMax_Install_LowToHighProjector.ms` 拖入 Max 视口，或通过 `Scripting > Run Script...` 运行。
3. 安装完成后，在工具栏自定义中选择分类 `XxTools`。
4. 将 `低模匹配高模` 加到工具栏，或直接运行命令打开面板。

安装器会同时部署 runtime、启动加载器和自恢复用户宏。即使启动加载器被清理，点击菜单时也会先尝试重新加载 runtime，不再直接调用未定义函数。

## 使用方式

1. 先在 Max 中手动把高模和低模模板对齐到同一位置、方向和尺度。
2. 在 Max 中选择高模对象，点击 `设置高模`。
3. 选择低模模板对象，点击 `设置低模`。
4. 设置 Blender 路径。
5. 点击 `执行投射并替换低模`。
6. 工具会复制一份低模工作副本，保持 Max 当前对齐结果直接投射到高模，再把新低模结果导回当前场景。

## 默认行为

- 高模不修改。
- Blender 后台默认使用 Max 手动对齐结果，不再移动、缩放或旋转低模；投射后逐顶点写回原低模局部空间。
- 导回结果创建新的 `<低模名>_Projected` 对象，并隐藏原低模。
- 不再额外创建 `<低模名>_投射前备份`。
- 导回结果恢复原低模 transform，保证 X=90° 等对象旋转能回到原方向；不复制父级或 pivot，避免二次偏移。
- 尽量继承原低模材质和图层。
- 失败时不替换低模，并在任务目录写入报告。
- 如果 job 仍写出 `auto_align=true` 或缺少 `tool_version=1.1.1_loader_repair`，后台会直接拒绝执行，提示关闭旧工具窗口并重新打开新版面板。
- 当前正式通道仍是 `RunProcess(blender.exe --python project_low_to_high_blender.py ...)`；这不是漏接底座，而是阶段 1 的明确选择。

## 中转目录

每次执行会生成独立 job：

```text
temp/job_yyyyMMdd_HHmmss/
  high_input.fbx
  low_input.fbx
  job_params.json
  low_projected.fbx
  report.json
  blender_stdout.txt
```

## 与 Blender 底座的关系

- 现在还没有正式接入 `Blender后台处理插件底座`。
- 当前工具的 Max 侧成本主要在导出 FBX、导回 Max、恢复 transform、继承材质和图层；即使未来接入底座，这部分仍保留在本工具内。
- 目前优先级是先稳住 `1.1.1_loader_repair` 真机链路，因此暂不改正式执行通道。
- 后续推荐的迁移顺序：
  1. 先保持当前直调链路完成实机验证。
  2. 再把 Blender 核心处理迁成底座任务 `model_project_low_to_high`。
  3. 最后视任务扩展情况补 Max 侧轻量桥接层，统一调 `scripts/run_task.ps1` 和 `outputs/<job_id>/result.json`。

## 预留的底座任务接口

后续如果迁入底座，任务最小入参继续沿用当前语义：

- `high_model`
- `low_model`
- `output_model`
- `projection_mode`
- `offset`
- `project_limit`
- `tool_version`
- `auto_align=false`

预期结果需要至少覆盖：

- `ok`
- `tool_version`
- `manual_aligned_in_max`
- `alignment.enabled`
- 最终输出路径
- 错误信息和 traceback

## 限制

- 只处理已有低模模板投射，不自动生成低模。
- 低模拓扑不变，不新增面。
- 如果低模点数过少，只能贴合大形，不能获得高模细节。
- Max 2022 面板加载已经实机验证；Blender 投射与导回仍建议先在测试场景用真实模型回归。
