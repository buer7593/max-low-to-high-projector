# Max 低模匹配高模工具

## 工具定位

`Max低模匹配高模工具` 用于在 3ds Max 中选择高模和已有低模模板，将低模顶点投射到高模表面。高模只作为只读参考，结果保留低模原拓扑，只改变低模顶点位置。

当前版本采用 Max 作为入口、Blender 作为后台投射器的工作流。

## 当前状态

- 状态：`1.1.0_manual_align` 已落地，待 Max 实机确认新版面板和最新 job 参数一致。
- Max 入口：工具栏分类 `XxTools`，命令 `低模匹配高模`。
- 安装脚本：`DragToMax_Install_LowToHighProjector.ms`。
- Blender 后台脚本：`scripts/project_low_to_high_blender.py`。
- 交接文档：`资料汇总/新对话交接说明_20260617_手动对齐模式.md`。

## 安装方式

1. 打开 3ds Max。
2. 将 `DragToMax_Install_LowToHighProjector.ms` 拖入 Max 视口，或通过 `Scripting > Run Script...` 运行。
3. 安装完成后，在工具栏自定义中选择分类 `XxTools`。
4. 将 `低模匹配高模` 加到工具栏，或直接运行命令打开面板。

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
- 如果 job 仍写出 `auto_align=true` 或缺少 `tool_version=1.1.0_manual_align`，后台会直接拒绝执行，提示关闭旧工具窗口并重新打开新版面板。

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

## 限制

- 只处理已有低模模板投射，不自动生成低模。
- 低模拓扑不变，不新增面。
- 如果低模点数过少，只能贴合大形，不能获得高模细节。
- 当前版本待 Max/Blender 实机验证，首次使用建议先在测试场景运行。
