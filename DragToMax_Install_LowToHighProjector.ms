/*
Max Low To High Projector - 3ds Max entry, Blender projection backend.

Usage:
1. In 3ds Max: Scripting > Run Script... > choose this file.
2. Or drag this file into 3ds Max.
3. Add toolbar button from category: XxTools, command: 低模匹配高模.

High model is read-only. Low model is exported to Blender, projected onto the
high model, imported back as a new result, and the original low model is hidden.
*/

global XxLHP_ShowDialog
global XxLHP_RuntimePath
global XxLHP_Version
global XxLHP_HighNode
global XxLHP_LowNode
global XxLHP_LastJobDir
global XxLHP_ConfigPath
global XxLHP_SilentInstall

XxLHP_Version = "1.1.1_loader_repair"
XxLHP_HighNode = undefined
XxLHP_LowNode = undefined
XxLHP_LastJobDir = undefined
if XxLHP_SilentInstall == undefined do XxLHP_SilentInstall = false

fn XxLHP_Log msg =
(
    format "[低模匹配高模] %\n" msg
)

fn XxLHP_ProjectRoot =
(
    local srcRoot = (dotNetClass "System.Environment").GetEnvironmentVariable "XX_LHP_ROOT"
    if srcRoot == undefined or srcRoot == "" do
    (
        local marker = (getDir #userScripts) + "\\XxLowToHighProjector\\project-root.txt"
        if doesFileExist marker do
        (
            try(srcRoot = (dotNetClass "System.IO.File").ReadAllText marker (dotNetClass "System.Text.Encoding").UTF8)catch(srcRoot = undefined)
        )
    )
    if srcRoot == undefined or srcRoot == "" do srcRoot = (getDir #userScripts) + "\\XxLowToHighProjector"
    srcRoot
)

fn XxLHP_InstallDir =
(
    getDir #userScripts + "\\XxLowToHighProjector"
)

fn XxLHP_StartupDir =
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

fn XxLHP_EnsureDir dir =
(
    if not (doesFileExist dir) do makeDir dir all:true
)

fn XxLHP_ReadText filePath =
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

fn XxLHP_WriteText filePath content =
(
    local ok = false
    try
    (
        local dir = getFilenamePath filePath
        if dir != undefined and dir != "" do XxLHP_EnsureDir dir
        local utf8NoBom = dotNetObject "System.Text.UTF8Encoding" false
        (dotNetClass "System.IO.File").WriteAllText filePath content utf8NoBom
        ok = true
    )
    catch(ok = false)
    ok
)

fn XxLHP_WriteTextUtf8Bom filePath content =
(
    local ok = false
    try
    (
        local dir = getFilenamePath filePath
        if dir != undefined and dir != "" do XxLHP_EnsureDir dir
        local utf8Bom = dotNetObject "System.Text.UTF8Encoding" true
        (dotNetClass "System.IO.File").WriteAllText filePath content utf8Bom
        ok = true
    )
    catch(ok = false)
    ok
)

fn XxLHP_IsGeometryNode obj =
(
    obj != undefined and isValidNode obj and superclassof obj == GeometryClass
)

fn XxLHP_SafeName value =
(
    local text = value as string
    local invalid = #("\\", "/", ":", "*", "?", "\"", "<", ">", "|", " ")
    for item in invalid do text = substituteString text item "_"
    text
)

fn XxLHP_NowStamp =
(
    (dotNetClass "System.DateTime").Now.ToString "yyyyMMdd_HHmmss"
)

fn XxLHP_Quote path =
(
    "\"" + path + "\""
)

fn XxLHP_JsonEscape value =
(
    local text = value as string
    text = substituteString text "\\" "/"
    text = substituteString text "\"" "\\\""
    text
)

fn XxLHP_WriteConfig blenderPath =
(
    local configDir = XxLHP_InstallDir()
    XxLHP_EnsureDir configDir
    XxLHP_ConfigPath = configDir + "\\config.ini"
    XxLHP_WriteText XxLHP_ConfigPath blenderPath
)

fn XxLHP_ReadConfig =
(
    local configPath = XxLHP_InstallDir() + "\\config.ini"
    if doesFileExist configPath then
    (
        local text = XxLHP_ReadText configPath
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

fn XxLHP_SetSelectedAsHigh =
(
    if selection.count != 1 do
    (
        messageBox "请选择一个高模对象。" title:"低模匹配高模"
        return false
    )
    if not (XxLHP_IsGeometryNode selection[1]) do
    (
        messageBox "高模必须是几何体对象。" title:"低模匹配高模"
        return false
    )
    XxLHP_HighNode = selection[1]
    true
)

fn XxLHP_SetSelectedAsLow =
(
    if selection.count != 1 do
    (
        messageBox "请选择一个低模模板对象。" title:"低模匹配高模"
        return false
    )
    if not (XxLHP_IsGeometryNode selection[1]) do
    (
        messageBox "低模必须是几何体对象。" title:"低模匹配高模"
        return false
    )
    XxLHP_LowNode = selection[1]
    true
)

fn XxLHP_ExportSelectedFbx node filePath =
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

fn XxLHP_ImportFbx filePath =
(
    local before = for obj in objects collect obj
    importFile filePath #noPrompt using:FBXIMP
    local after = for obj in objects collect obj
    local imported = #()
    for obj in after do
    (
        if (findItem before obj) == 0 and XxLHP_IsGeometryNode obj do append imported obj
    )
    imported
)

fn XxLHP_TryCopyNodeState source target =
(
    local warnings = #()
    try(target.transform = source.transform)catch(append warnings "Transform 恢复失败")
    try(target.material = source.material)catch(append warnings "材质继承失败")
    try(target.layer = source.layer)catch(append warnings "图层继承失败")
    append warnings "未复制父级和 pivot，避免父级或轴心造成二次偏移"
    warnings
)

fn XxLHP_BuildParams highPath lowPath outputPath reportPath projectionMode offset projectLimit applyModifier =
(
    local text = "{\n"
    text += "  \"high_model\": \"" + XxLHP_JsonEscape highPath + "\",\n"
    text += "  \"low_model\": \"" + XxLHP_JsonEscape lowPath + "\",\n"
    text += "  \"output_model\": \"" + XxLHP_JsonEscape outputPath + "\",\n"
    text += "  \"report_path\": \"" + XxLHP_JsonEscape reportPath + "\",\n"
    text += "  \"tool_version\": \"" + XxLHP_Version + "\",\n"
    text += "  \"projection_mode\": \"" + projectionMode + "\",\n"
    text += "  \"offset\": " + (offset as string) + ",\n"
    text += "  \"project_limit\": " + (projectLimit as string) + ",\n"
    text += "  \"auto_align\": false,\n"
    text += "  \"apply_modifier\": " + (if applyModifier then "true" else "false") + "\n"
    text += "}\n"
    text
)

fn XxLHP_RunProcess exePath arguments workingDir logPath =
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
    XxLHP_WriteText logPath ("exe: " + exePath + "\narguments: " + arguments + "\nexit_code: " + (shell.ExitCode as string) + "\n")
    shell.ExitCode
)

fn XxLHP_OpenPath path =
(
    if path != undefined and doesFileExist path do shellLaunch "explorer.exe" (XxLHP_Quote path)
)

fn XxLHP_RunProjection blenderPath projectionMode offset projectLimit =
(
    if not (XxLHP_IsGeometryNode XxLHP_HighNode) do
    (
        messageBox "请先设置高模对象。" title:"低模匹配高模"
        return "缺少高模。"
    )
    if not (XxLHP_IsGeometryNode XxLHP_LowNode) do
    (
        messageBox "请先设置低模模板对象。" title:"低模匹配高模"
        return "缺少低模。"
    )
    if XxLHP_HighNode == XxLHP_LowNode do
    (
        messageBox "高模和低模不能是同一个对象。" title:"低模匹配高模"
        return "高模低模相同。"
    )
    if not (doesFileExist blenderPath) do
    (
        messageBox ("找不到 Blender: " + blenderPath) title:"低模匹配高模"
        return "Blender 路径无效。"
    )

    XxLHP_WriteConfig blenderPath

    local root = XxLHP_ProjectRoot()
    local scriptPath = root + "\\scripts\\project_low_to_high_blender.py"
    if not (doesFileExist scriptPath) do
    (
        messageBox ("找不到 Blender 后台脚本: " + scriptPath) title:"低模匹配高模"
        return "缺少后台脚本。"
    )

    local jobDir = root + "\\temp\\job_" + XxLHP_NowStamp()
    XxLHP_EnsureDir jobDir
    XxLHP_LastJobDir = jobDir

    local highPath = jobDir + "\\high_input.fbx"
    local lowPath = jobDir + "\\low_input.fbx"
    local outputPath = jobDir + "\\low_projected.fbx"
    local reportPath = jobDir + "\\report.json"
    local paramsPath = jobDir + "\\job_params.json"
    local logPath = jobDir + "\\blender_stdout.txt"

    local oldSelection = selection as array
    local lowOriginal = XxLHP_LowNode
    local lowName = lowOriginal.name

    if not (XxLHP_ExportSelectedFbx XxLHP_HighNode highPath) do
    (
        messageBox "高模导出失败，未替换低模。" title:"低模匹配高模"
        try(select oldSelection)catch()
        return "高模导出失败。"
    )
    if not (XxLHP_ExportSelectedFbx lowOriginal lowPath) do
    (
        messageBox "低模导出失败，未替换低模。" title:"低模匹配高模"
        try(select oldSelection)catch()
        return "低模导出失败。"
    )

    local params = XxLHP_BuildParams highPath lowPath outputPath reportPath projectionMode offset projectLimit true
    XxLHP_WriteText paramsPath params

    -- 阶段 1 先保留本工具内部直调 Blender，等手动对齐版稳定后再评估迁入统一底座任务。
    local arguments = "--factory-startup -b --python " + XxLHP_Quote scriptPath + " -- --params " + XxLHP_Quote paramsPath
    local exitCode = XxLHP_RunProcess blenderPath arguments root logPath
    if exitCode != 0 or not (doesFileExist outputPath) do
    (
        messageBox ("Blender 投射失败，未替换低模。\n任务目录: " + jobDir) title:"低模匹配高模"
        try(select oldSelection)catch()
        return "Blender 投射失败，详见任务目录。"
    )

    local imported = #()
    try(imported = XxLHP_ImportFbx outputPath)catch(imported = #())
    if imported.count == 0 do
    (
        messageBox ("结果导回 Max 失败，原低模已保留。\n任务目录: " + jobDir) title:"低模匹配高模"
        try(select oldSelection)catch()
        return "结果导入失败。"
    )

    local result = imported[1]
    local warnings = XxLHP_TryCopyNodeState lowOriginal result
    result.name = uniqueName (lowName + "_Projected")
    lowOriginal.isHidden = true
    select result

    local summary = "投射完成。\n"
    summary += "高模: " + XxLHP_HighNode.name + "\n"
    summary += "低模: " + lowName + "\n"
    summary += "结果: " + result.name + "\n"
    summary += "任务目录: " + jobDir + "\n"
    if warnings.count > 0 do summary += "警告: " + (warnings as string) + "\n"
    XxLHP_Log summary
    summary
)

fn XxLHP_ShowDialog =
(
    try(destroyDialog XxLHP_Rollout)catch()

    rollout XxLHP_Rollout ("低模匹配高模 " + XxLHP_Version) width:430 height:430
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
            highLabel.text = "高模: " + (if XxLHP_IsGeometryNode XxLHP_HighNode then XxLHP_HighNode.name else "未设置")
            lowLabel.text = "低模: " + (if XxLHP_IsGeometryNode XxLHP_LowNode then XxLHP_LowNode.name else "未设置")
        )

        on XxLHP_Rollout open do
        (
            blenderText.text = XxLHP_ReadConfig()
            statsText.text = ("版本: " + XxLHP_Version + "\nMax 手动对齐模式 / auto_align=false。\n后台直接投射，不自动移动/缩放；导回恢复原低模 transform。")
            refreshLabels()
        )

        on highButton pressed do
        (
            if XxLHP_SetSelectedAsHigh() do refreshLabels()
        )

        on lowButton pressed do
        (
            if XxLHP_SetSelectedAsLow() do refreshLabels()
        )

        on runButton pressed do
        (
            local summary = XxLHP_RunProjection blenderText.text modeDrop.selected offsetSpin.value limitSpin.value
            statsText.text = summary
        )

        on openJobButton pressed do
        (
            if XxLHP_LastJobDir != undefined then XxLHP_OpenPath XxLHP_LastJobDir else messageBox "还没有任务目录。" title:"低模匹配高模"
        )

        on openReportButton pressed do
        (
            if XxLHP_LastJobDir != undefined then
            (
                local report = XxLHP_LastJobDir + "\\report.json"
                if doesFileExist report then shellLaunch report "" else messageBox "最近任务没有 report.json。" title:"低模匹配高模"
            )
            else messageBox "还没有任务报告。" title:"低模匹配高模"
        )
    )

    createDialog XxLHP_Rollout
)

macroScript XxLowToHighProjector
category:"XxTools"
toolTip:"低模匹配高模"
buttonText:"低模匹配高模"
(
    global XxLHP_ShowDialog

    on execute do
    (
        local runtimePath = getDir #userScripts + "\\XxLowToHighProjector\\LowToHighProjectorRuntime.ms"
        if XxLHP_ShowDialog == undefined and doesFileExist runtimePath do
        (
            try(fileIn runtimePath)catch(format "[LowToHighProjector] runtime reload failed\n")
        )

        if XxLHP_ShowDialog != undefined then
            XxLHP_ShowDialog()
        else
            messageBox "插件 runtime 未加载，请重新运行安装脚本。" title:"低模匹配高模"
    )
)

fn XxLHP_Install =
(
    local sourcePath = getSourceFileName()
    local installDir = XxLHP_InstallDir()
    local startupDir = XxLHP_StartupDir()
    XxLHP_EnsureDir installDir
    local sourceRoot = getFilenamePath sourcePath
    if doesFileExist (sourceRoot + "scripts\\project_low_to_high_blender.py") do
    (
        XxLHP_WriteText (installDir + "\\project-root.txt") (trimRight sourceRoot "\\/")
    )
    XxLHP_EnsureDir startupDir

    local runtimePath = installDir + "\\LowToHighProjectorRuntime.ms"
    local startupPath = startupDir + "\\LowToHighProjectorStartup.ms"
    local userMacroPath = getDir #userMacros + "\\XxTools-XxLowToHighProjector.mcr"

    local sourceText = XxLHP_ReadText sourcePath
    if sourceText != undefined do XxLHP_WriteTextUtf8Bom runtimePath sourceText

    local startup = ""
    startup += "-- Auto-generated by Low To High Projector.\n"
    startup += "try(fileIn @\"" + runtimePath + "\")catch(format \"[LowToHighProjector] startup failed\\n\")\n"
    XxLHP_WriteText startupPath startup

    local userMacro = ""
    userMacro += "macroScript XxLowToHighProjector\n"
    userMacro += "category:\"XxTools\"\n"
    userMacro += "toolTip:\"低模匹配高模\"\n"
    userMacro += "buttonText:\"低模匹配高模\"\n"
    userMacro += "(\n"
    userMacro += "    global XxLHP_ShowDialog\n"
    userMacro += "    on execute do\n"
    userMacro += "    (\n"
    userMacro += "        local runtimePath = @\"" + runtimePath + "\"\n"
    userMacro += "        if XxLHP_ShowDialog == undefined and doesFileExist runtimePath do\n"
    userMacro += "        (\n"
    userMacro += "            try(fileIn runtimePath)catch(format \"[LowToHighProjector] runtime reload failed\\n\")\n"
    userMacro += "        )\n"
    userMacro += "        if XxLHP_ShowDialog != undefined then\n"
    userMacro += "            XxLHP_ShowDialog()\n"
    userMacro += "        else\n"
    userMacro += "            messageBox \"插件 runtime 未加载，请重新运行安装脚本。\" title:\"低模匹配高模\"\n"
    userMacro += "    )\n"
    userMacro += ")\n"
    XxLHP_WriteTextUtf8Bom userMacroPath userMacro

    XxLHP_RuntimePath = runtimePath
    try(fileIn runtimePath)catch()
    if not XxLHP_SilentInstall do
    (
        messageBox ("低模匹配高模已安装并修复加载入口。\n版本: " + XxLHP_Version + "\n模式: Max 手动对齐 / auto_align=false\n现在可以直接从菜单重新打开。") title:"低模匹配高模"
    )
)

currentSource = ""
try(currentSource = getSourceFileName())catch()

if not (matchPattern currentSource pattern:"*LowToHighProjectorRuntime.ms") then
(
    XxLHP_Install()
)
