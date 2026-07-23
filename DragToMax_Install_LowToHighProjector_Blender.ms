/*
Max Low To High Projector - standalone Blender projection variant.

This variant coexists with the Max-native plugin. It uses independent globals,
runtime, startup loader, toolbar macro, config, and result naming.

Usage:
1. In 3ds Max: Scripting > Run Script... > choose this file.
2. Or drag this file into 3ds Max.
3. Existing toolbar command 低模匹配高模 opens this Blender variant by default.
4. The compatibility command 低模匹配高模（Blender备用入口） opens the same panel.

High model is read-only. Low model is exported to Blender, projected onto the
high model, imported back as a new result, and the original low model is hidden.
*/

global XxLHPB_ShowDialog
global XxLHPB_RuntimePath
global XxLHPB_Version
global XxLHPB_HighNode
global XxLHPB_LowNode
global XxLHPB_LastJobDir
global XxLHPB_ConfigPath
global XxLHPB_SilentInstall

XxLHPB_Version = "1.2.0_blender_backend"
XxLHPB_HighNode = undefined
XxLHPB_LowNode = undefined
XxLHPB_LastJobDir = undefined
if XxLHPB_SilentInstall == undefined do XxLHPB_SilentInstall = false

fn XxLHPB_Log msg =
(
    format "[低模匹配高模] %\n" msg
)

fn XxLHPB_ProjectRoot =
(
    local srcRoot = (dotNetClass "System.Environment").GetEnvironmentVariable "XX_LHP_ROOT"
    if srcRoot == undefined or srcRoot == "" do
    (
        local marker = (getDir #userScripts) + "\\XxLowToHighProjectorBlender\\project-root.txt"
        if doesFileExist marker do
        (
            try(srcRoot = (dotNetClass "System.IO.File").ReadAllText marker (dotNetClass "System.Text.Encoding").UTF8)catch(srcRoot = undefined)
        )
    )
    if srcRoot == undefined or srcRoot == "" do srcRoot = (getDir #userScripts) + "\\XxLowToHighProjectorBlender"
    srcRoot
)

fn XxLHPB_InstallDir =
(
    getDir #userScripts + "\\XxLowToHighProjectorBlender"
)

fn XxLHPB_StartupDir =
(
    local dir = undefined
    try(dir = getDir #userStartupScripts)catch()
    if dir == undefined do
    (
        try(dir = getDir #startupScripts)catch()
    )
    if dir == undefined do dir = getDir #userScripts + "\\startup"
    dir
)

fn XxLHPB_EnsureDir dir =
(
    if not (doesFileExist dir) do makeDir dir all:true
)

fn XxLHPB_ReadText filePath =
(
    local text = undefined
    try
    (
        local utf8 = (dotNetClass "System.Text.Encoding").UTF8
        text = (dotNetClass "System.IO.File").ReadAllText filePath utf8
    )
    catch(text = undefined)
    text
)

fn XxLHPB_WriteText filePath content =
(
    local ok = false
    try
    (
        local dir = getFilenamePath filePath
        if dir != undefined and dir != "" do XxLHPB_EnsureDir dir
        local utf8NoBom = dotNetObject "System.Text.UTF8Encoding" false
        (dotNetClass "System.IO.File").WriteAllText filePath content utf8NoBom
        ok = true
    )
    catch(ok = false)
    ok
)

fn XxLHPB_WriteTextUtf8Bom filePath content =
(
    local ok = false
    try
    (
        local dir = getFilenamePath filePath
        if dir != undefined and dir != "" do XxLHPB_EnsureDir dir
        local utf8Bom = dotNetObject "System.Text.UTF8Encoding" true
        (dotNetClass "System.IO.File").WriteAllText filePath content utf8Bom
        ok = true
    )
    catch(ok = false)
    ok
)

fn XxLHPB_IsGeometryNode obj =
(
    obj != undefined and isValidNode obj and superclassof obj == GeometryClass
)

fn XxLHPB_SafeName value =
(
    local text = value as string
    local invalid = #("\\", "/", ":", "*", "?", "\"", "<", ">", "|", " ")
    for item in invalid do text = substituteString text item "_"
    text
)

fn XxLHPB_NowStamp =
(
    (dotNetClass "System.DateTime").Now.ToString "yyyyMMdd_HHmmss"
)

fn XxLHPB_Quote path =
(
    "\"" + path + "\""
)

fn XxLHPB_JsonEscape value =
(
    local text = value as string
    text = substituteString text "\\" "/"
    text = substituteString text "\"" "\\\""
    text
)

fn XxLHPB_WriteConfig blenderPath =
(
    local configDir = XxLHPB_InstallDir()
    XxLHPB_EnsureDir configDir
    XxLHPB_ConfigPath = configDir + "\\config.ini"
    XxLHPB_WriteText XxLHPB_ConfigPath blenderPath
)

fn XxLHPB_ReadConfig =
(
    local configPath = XxLHPB_InstallDir() + "\\config.ini"
    if doesFileExist configPath then
    (
        local text = XxLHPB_ReadText configPath
        if text != undefined then trimRight text "\n\r" else ""
    )
    else
    (
        local configured = (dotNetClass "System.Environment").GetEnvironmentVariable "BLENDER_EXE"
        if configured != undefined and configured != "" then configured else
        (
            local programFiles = (dotNetClass "System.Environment").GetEnvironmentVariable "ProgramFiles"
            if programFiles == undefined then "" else
            (
                local installs = (for d in (getDirectories (programFiles + "\\Blender Foundation\\Blender *")) where doesFileExist (d + "blender.exe") collect (d + "blender.exe"))
                if installs.count > 0 then installs[installs.count] else (programFiles + "\\Blender Foundation\\Blender 4.0\\blender.exe")
            )
        )
    )
)

fn XxLHPB_SetSelectedAsHigh =
(
    if selection.count != 1 do
    (
        messageBox "请选择一个高模对象。" title:"低模匹配高模"
        return false
    )
    if not (XxLHPB_IsGeometryNode selection[1]) do
    (
        messageBox "高模必须是几何体对象。" title:"低模匹配高模"
        return false
    )
    XxLHPB_HighNode = selection[1]
    true
)

fn XxLHPB_SetSelectedAsLow =
(
    if selection.count != 1 do
    (
        messageBox "请选择一个低模模板对象。" title:"低模匹配高模"
        return false
    )
    if not (XxLHPB_IsGeometryNode selection[1]) do
    (
        messageBox "低模必须是几何体对象。" title:"低模匹配高模"
        return false
    )
    XxLHPB_LowNode = selection[1]
    true
)

fn XxLHPB_ExportSelectedFbx node filePath =
(
    local ok = false
    try
    (
        select node
        exportFile filePath #noPrompt selectedOnly:true using:FBXEXP
        ok = doesFileExist filePath
    )
    catch(ok = false)
    ok
)

fn XxLHPB_ImportFbx filePath =
(
    local before = for obj in objects collect obj
    importFile filePath #noPrompt using:FBXIMP
    local after = for obj in objects collect obj
    local imported = #()
    for obj in after do
    (
        if (findItem before obj) == 0 and XxLHPB_IsGeometryNode obj do append imported obj
    )
    imported
)

fn XxLHPB_TryCopyNodeState source target =
(
    local warnings = #()
    try(target.transform = source.transform)catch(append warnings "Transform 恢复失败")
    try(target.material = source.material)catch(append warnings "材质继承失败")
    try(target.layer = source.layer)catch(append warnings "图层继承失败")
    append warnings "未复制父级和 pivot，避免父级或轴心造成二次偏移"
    warnings
)

fn XxLHPB_BuildParams highPath lowPath outputPath reportPath projectionMode offset projectLimit applyModifier =
(
    local text = "{\n"
    text += "  \"high_model\": \"" + XxLHPB_JsonEscape highPath + "\",\n"
    text += "  \"low_model\": \"" + XxLHPB_JsonEscape lowPath + "\",\n"
    text += "  \"output_model\": \"" + XxLHPB_JsonEscape outputPath + "\",\n"
    text += "  \"report_path\": \"" + XxLHPB_JsonEscape reportPath + "\",\n"
    text += "  \"tool_version\": \"" + XxLHPB_Version + "\",\n"
    text += "  \"projection_mode\": \"" + projectionMode + "\",\n"
    text += "  \"offset\": " + (offset as string) + ",\n"
    text += "  \"project_limit\": " + (projectLimit as string) + ",\n"
    text += "  \"auto_align\": false,\n"
    text += "  \"apply_modifier\": " + (if applyModifier then "true" else "false") + "\n"
    text += "}\n"
    text
)

fn XxLHPB_RunProcess exePath arguments workingDir logPath =
(
    local shell = dotNetObject "System.Diagnostics.Process"
    shell.StartInfo.FileName = exePath
    shell.StartInfo.Arguments = arguments
    shell.StartInfo.WorkingDirectory = workingDir
    shell.StartInfo.UseShellExecute = false
    shell.StartInfo.RedirectStandardOutput = false
    shell.StartInfo.RedirectStandardError = false
    shell.StartInfo.CreateNoWindow = true
    local started = shell.Start()
    shell.WaitForExit()
    XxLHPB_WriteText logPath ("exe: " + exePath + "\narguments: " + arguments + "\nexit_code: " + (shell.ExitCode as string) + "\n")
    shell.ExitCode
)

fn XxLHPB_OpenPath path =
(
    if path != undefined and doesFileExist path do shellLaunch "explorer.exe" (XxLHPB_Quote path)
)

fn XxLHPB_RunProjection blenderPath projectionMode offset projectLimit =
(
    if not (XxLHPB_IsGeometryNode XxLHPB_HighNode) do
    (
        messageBox "请先设置高模对象。" title:"低模匹配高模"
        return "缺少高模。"
    )
    if not (XxLHPB_IsGeometryNode XxLHPB_LowNode) do
    (
        messageBox "请先设置低模模板对象。" title:"低模匹配高模"
        return "缺少低模。"
    )
    if XxLHPB_HighNode == XxLHPB_LowNode do
    (
        messageBox "高模和低模不能是同一个对象。" title:"低模匹配高模"
        return "高模低模相同。"
    )
    if not (doesFileExist blenderPath) do
    (
        messageBox ("找不到 Blender: " + blenderPath) title:"低模匹配高模"
        return "Blender 路径无效。"
    )

    XxLHPB_WriteConfig blenderPath

    local root = XxLHPB_ProjectRoot()
    local scriptPath = root + "\\scripts\\project_low_to_high_blender.py"
    if not (doesFileExist scriptPath) do
    (
        messageBox ("找不到 Blender 后台脚本: " + scriptPath) title:"低模匹配高模"
        return "缺少后台脚本。"
    )

    local jobDir = root + "\\temp\\job_" + XxLHPB_NowStamp()
    XxLHPB_EnsureDir jobDir
    XxLHPB_LastJobDir = jobDir

    local highPath = jobDir + "\\high_input.fbx"
    local lowPath = jobDir + "\\low_input.fbx"
    local outputPath = jobDir + "\\low_projected.fbx"
    local reportPath = jobDir + "\\report.json"
    local paramsPath = jobDir + "\\job_params.json"
    local logPath = jobDir + "\\blender_stdout.txt"

    local oldSelection = selection as array
    local lowOriginal = XxLHPB_LowNode
    local lowName = lowOriginal.name

    if not (XxLHPB_ExportSelectedFbx XxLHPB_HighNode highPath) do
    (
        messageBox "高模导出失败，未替换低模。" title:"低模匹配高模"
        try(select oldSelection)catch()
        return "高模导出失败。"
    )
    if not (XxLHPB_ExportSelectedFbx lowOriginal lowPath) do
    (
        messageBox "低模导出失败，未替换低模。" title:"低模匹配高模"
        try(select oldSelection)catch()
        return "低模导出失败。"
    )

    local params = XxLHPB_BuildParams highPath lowPath outputPath reportPath projectionMode offset projectLimit true
    XxLHPB_WriteText paramsPath params

    -- 阶段 1 先保留本工具内部直调 Blender，等手动对齐版稳定后再评估迁入统一底座任务。
    local arguments = "--factory-startup -b --python " + XxLHPB_Quote scriptPath + " -- --params " + XxLHPB_Quote paramsPath
    local exitCode = XxLHPB_RunProcess blenderPath arguments root logPath
    if exitCode != 0 or not (doesFileExist outputPath) do
    (
        messageBox ("Blender 投射失败，未替换低模。\n任务目录: " + jobDir) title:"低模匹配高模"
        try(select oldSelection)catch()
        return "Blender 投射失败，详见任务目录。"
    )

    local imported = #()
    try(imported = XxLHPB_ImportFbx outputPath)catch(imported = #())
    if imported.count == 0 do
    (
        messageBox ("结果导回 Max 失败，原低模已保留。\n任务目录: " + jobDir) title:"低模匹配高模"
        try(select oldSelection)catch()
        return "结果导入失败。"
    )

    local result = imported[1]
    local warnings = XxLHPB_TryCopyNodeState lowOriginal result
    result.name = uniqueName (lowName + "_Projected_Blender")
    lowOriginal.isHidden = true
    select result

    local summary = "投射完成。\n"
    summary += "高模: " + XxLHPB_HighNode.name + "\n"
    summary += "低模: " + lowName + "\n"
    summary += "结果: " + result.name + "\n"
    summary += "任务目录: " + jobDir + "\n"
    if warnings.count > 0 do summary += "警告: " + (warnings as string) + "\n"
    XxLHPB_Log summary
    summary
)

fn XxLHPB_ShowDialog =
(
    try(destroyDialog XxLHPB_Rollout)catch()

    rollout XxLHPB_Rollout ("低模匹配高模 Blender " + XxLHPB_Version) width:430 height:430
    (
        groupBox objectGroup "对象" pos:[10,10] width:410 height:92
        label highLabel "高模: 未设置" pos:[22,34] width:285 height:18
        button highButton "设置高模" pos:[320,30] width:86 height:24
        label lowLabel "低模: 未设置" pos:[22,64] width:285 height:18
        button lowButton "设置低模" pos:[320,60] width:86 height:24

        groupBox optionGroup "投射参数" pos:[10,112] width:410 height:128
        editText blenderText "Blender" pos:[22,136] width:384 height:20
        dropdownList modeDrop "方式" items:#("nearest", "positive_z", "negative_z") selection:1 pos:[22,166] width:160 height:40
        spinner offsetSpin "偏移" range:[-1000,1000,0] type:#float fieldwidth:70 pos:[205,166] width:120
        spinner limitSpin "投射距离" range:[0,100000,0] type:#float fieldwidth:70 pos:[205,194] width:120
        label alignNote "请先在 Max 中手动对齐高模和低模；后台不再移动/缩放低模。" pos:[22,212] width:384 height:18

        button runButton "执行投射并替换低模" pos:[20,252] width:390 height:34
        button openJobButton "打开最近任务目录" pos:[20,294] width:185 height:28
        button openReportButton "打开最近报告" pos:[225,294] width:185 height:28
        editText statsText "" pos:[20,334] width:390 height:78 readOnly:true

        fn refreshLabels =
        (
            highLabel.text = "高模: " + (if XxLHPB_IsGeometryNode XxLHPB_HighNode then XxLHPB_HighNode.name else "未设置")
            lowLabel.text = "低模: " + (if XxLHPB_IsGeometryNode XxLHPB_LowNode then XxLHPB_LowNode.name else "未设置")
        )

        on XxLHPB_Rollout open do
        (
            blenderText.text = XxLHPB_ReadConfig()
            statsText.text = ("版本: " + XxLHPB_Version + "\nMax 手动对齐模式 / auto_align=false。\n后台直接投射，不自动移动/缩放；导回恢复原低模 transform。")
            refreshLabels()
        )

        on highButton pressed do
        (
            if XxLHPB_SetSelectedAsHigh() do refreshLabels()
        )

        on lowButton pressed do
        (
            if XxLHPB_SetSelectedAsLow() do refreshLabels()
        )

        on runButton pressed do
        (
            local summary = XxLHPB_RunProjection blenderText.text modeDrop.selected offsetSpin.value limitSpin.value
            statsText.text = summary
        )

        on openJobButton pressed do
        (
            if XxLHPB_LastJobDir != undefined then XxLHPB_OpenPath XxLHPB_LastJobDir else messageBox "还没有任务目录。" title:"低模匹配高模"
        )

        on openReportButton pressed do
        (
            if XxLHPB_LastJobDir != undefined then
            (
                local report = XxLHPB_LastJobDir + "\\report.json"
                if doesFileExist report then shellLaunch report "" else messageBox "最近任务没有 report.json。" title:"低模匹配高模"
            )
            else messageBox "还没有任务报告。" title:"低模匹配高模"
        )
    )

    createDialog XxLHPB_Rollout
)

macroScript XxLowToHighProjector
category:"XxTools"
toolTip:"低模匹配高模"
buttonText:"低模匹配高模"
(
    global XxLHPB_ShowDialog

    on execute do
    (
        local runtimePath = getDir #userScripts + "\\XxLowToHighProjectorBlender\\LowToHighProjectorBlenderRuntime.ms"
        if XxLHPB_ShowDialog == undefined and doesFileExist runtimePath do
        (
            try(fileIn runtimePath)catch(format "[LowToHighProjector] runtime reload failed\n")
        )

        if XxLHPB_ShowDialog != undefined then
            XxLHPB_ShowDialog()
        else
            messageBox "插件 runtime 未加载，请重新运行安装脚本。" title:"低模匹配高模"
    )
)

macroScript XxLowToHighProjectorBlender
category:"XxTools"
toolTip:"低模匹配高模（Blender备用入口）"
buttonText:"低模匹配高模（Blender备用入口）"
(
    global XxLHPB_ShowDialog

    on execute do
    (
        local runtimePath = getDir #userScripts + "\\XxLowToHighProjectorBlender\\LowToHighProjectorBlenderRuntime.ms"
        if XxLHPB_ShowDialog == undefined and doesFileExist runtimePath do
        (
            try(fileIn runtimePath)catch(format "[LowToHighProjector] runtime reload failed\n")
        )

        if XxLHPB_ShowDialog != undefined then
            XxLHPB_ShowDialog()
        else
            messageBox "插件 runtime 未加载，请重新运行安装脚本。" title:"低模匹配高模"
    )
)

fn XxLHPB_BuildUserMacro macroName label runtimePath =
(
    local userMacro = ""
    userMacro += "macroScript " + macroName + "\n"
    userMacro += "category:\"XxTools\"\n"
    userMacro += "toolTip:\"" + label + "\"\n"
    userMacro += "buttonText:\"" + label + "\"\n"
    userMacro += "(\n"
    userMacro += "    global XxLHPB_ShowDialog\n"
    userMacro += "    on execute do\n"
    userMacro += "    (\n"
    userMacro += "        local runtimePath = @\"" + runtimePath + "\"\n"
    userMacro += "        if XxLHPB_ShowDialog == undefined and doesFileExist runtimePath do\n"
    userMacro += "        (\n"
    userMacro += "            try(fileIn runtimePath)catch(format \"[LowToHighProjector] runtime reload failed\\n\")\n"
    userMacro += "        )\n"
    userMacro += "        if XxLHPB_ShowDialog != undefined then\n"
    userMacro += "            XxLHPB_ShowDialog()\n"
    userMacro += "        else\n"
    userMacro += "            messageBox \"插件 runtime 未加载，请重新运行安装脚本。\" title:\"低模匹配高模\"\n"
    userMacro += "    )\n"
    userMacro += ")\n"
    userMacro
)

fn XxLHPB_Install =
(
    local sourcePath = getSourceFileName()
    local installDir = XxLHPB_InstallDir()
    local startupDir = XxLHPB_StartupDir()
    XxLHPB_EnsureDir installDir
    local sourceRoot = getFilenamePath sourcePath
    if doesFileExist (sourceRoot + "scripts\\project_low_to_high_blender.py") do
    (
        XxLHPB_WriteText (installDir + "\\project-root.txt") (trimRight sourceRoot "\\/")
    )
    XxLHPB_EnsureDir startupDir

    local runtimePath = installDir + "\\LowToHighProjectorBlenderRuntime.ms"
    local startupPath = startupDir + "\\LowToHighProjectorBlenderStartup.ms"
    local userMacroPath = getDir #userMacros + "\\XxTools-XxLowToHighProjector.mcr"
    local blenderMacroPath = getDir #userMacros + "\\XxTools-XxLowToHighProjectorBlender.mcr"

    local sourceText = XxLHPB_ReadText sourcePath
    if sourceText != undefined do XxLHPB_WriteTextUtf8Bom runtimePath sourceText

    local startup = ""
    startup += "-- Auto-generated by Low To High Projector.\n"
    startup += "try(fileIn @\"" + runtimePath + "\")catch(format \"[LowToHighProjector] startup failed\\n\")\n"
    XxLHPB_WriteText startupPath startup

    local userMacro = XxLHPB_BuildUserMacro "XxLowToHighProjector" "低模匹配高模" runtimePath
    local blenderMacro = XxLHPB_BuildUserMacro "XxLowToHighProjectorBlender" "低模匹配高模（Blender备用入口）" runtimePath
    XxLHPB_WriteTextUtf8Bom userMacroPath userMacro
    XxLHPB_WriteTextUtf8Bom blenderMacroPath blenderMacro

    XxLHPB_RuntimePath = runtimePath
    try(fileIn runtimePath)catch()
    if not XxLHPB_SilentInstall do
    (
        messageBox ("低模匹配高模 Blender 版已设为默认入口。\n版本: " + XxLHPB_Version + "\n模式: Max 手动对齐 / auto_align=false\n现有‘低模匹配高模’按钮将默认打开 Blender 版。") title:"低模匹配高模"
    )
)

currentSource = ""
try(currentSource = getSourceFileName())catch()

if not (matchPattern currentSource pattern:"*LowToHighProjectorBlenderRuntime.ms") then
(
    XxLHPB_Install()
)
