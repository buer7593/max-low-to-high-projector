/*
Max Low To High Projector - native 3ds Max projection backend.

Usage:
1. In 3ds Max: Scripting > Run Script... > choose this file.
2. Or drag this file into 3ds Max.
3. Add toolbar button from category: XxTools, command: 低模匹配高模（Max原生）.

High model is read-only. A copy of the low model is projected with
MeshProjIntersect, shape-preserved with Laplacian iterations, and the original
low model is hidden only after a successful result is created.
*/

global XxLHP_ShowDialog
global XxLHP_RuntimePath
global XxLHP_Version
global XxLHP_NativeSafetyVersion
global XxLHP_SilentRun
global XxLHP_HighNode
global XxLHP_LowNode
global XxLHP_LastJobDir
global XxLHP_SilentInstall

XxLHP_Version = "1.2.0_max_native"
XxLHP_NativeSafetyVersion = "auto_limit_quality_v1"
XxLHP_HighNode = undefined
XxLHP_LowNode = undefined
XxLHP_LastJobDir = undefined
if XxLHP_SilentInstall == undefined do XxLHP_SilentInstall = false
if XxLHP_SilentRun == undefined do XxLHP_SilentRun = false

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

-- 旧 Blender 路径只保留为内部兼容参考，不再由正式面板调用。
fn XxLHP_RunLegacyBlenderProjection blenderPath projectionMode offset projectLimit =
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

    -- 兼容路径：仅在人工排障或旧结果对照时手动调用。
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

fn XxLHP_Clamp value minValue maxValue =
(
    if value < minValue then minValue else if value > maxValue then maxValue else value
)

fn XxLHP_TriangleNormal a b c =
(
    local value = cross (b - a) (c - a)
    if (length value) > 0.0000001 then normalize value else [0,0,0]
)

fn XxLHP_GetWorldPositions meshValue nodeTransform =
(
    for vertexIndex = 1 to meshValue.numverts collect ((getVert meshValue vertexIndex) * nodeTransform)
)

fn XxLHP_GetVertexNormals meshValue worldPositions =
(
    local normals = for vertexIndex = 1 to meshValue.numverts collect [0,0,0]
    for faceIndex = 1 to meshValue.numfaces do
    (
        local face = getFace meshValue faceIndex
        local a = face.x as integer
        local b = face.y as integer
        local c = face.z as integer
        local weightedNormal = cross (worldPositions[b] - worldPositions[a]) (worldPositions[c] - worldPositions[a])
        normals[a] += weightedNormal
        normals[b] += weightedNormal
        normals[c] += weightedNormal
    )
    for vertexIndex = 1 to normals.count do
    (
        if (length normals[vertexIndex]) > 0.0000001 then
            normals[vertexIndex] = normalize normals[vertexIndex]
        else
            normals[vertexIndex] = [0,0,0]
    )
    normals
)

fn XxLHP_BuildAdjacency meshValue =
(
    local adjacency = for vertexIndex = 1 to meshValue.numverts collect #()
    for faceIndex = 1 to meshValue.numfaces do
    (
        local face = getFace meshValue faceIndex
        local a = face.x as integer
        local b = face.y as integer
        local c = face.z as integer
        appendIfUnique adjacency[a] b
        appendIfUnique adjacency[a] c
        appendIfUnique adjacency[b] a
        appendIfUnique adjacency[b] c
        appendIfUnique adjacency[c] a
        appendIfUnique adjacency[c] b
    )
    adjacency
)

fn XxLHP_GetBoundaryVertices meshValue =
(
    local openEdges = meshop.getOpenEdges meshValue
    meshop.getVertsUsingEdge meshValue openEdges
)

fn XxLHP_GetHitFaceNormal highMesh highTransform faceIndex sourcePoint hitPoint =
(
    if faceIndex < 0 or faceIndex >= highMesh.numfaces then return [0,0,0]
    local face = getFace highMesh (faceIndex + 1)
    local a = (getVert highMesh (face.x as integer)) * highTransform
    local b = (getVert highMesh (face.y as integer)) * highTransform
    local c = (getVert highMesh (face.z as integer)) * highTransform
    local faceNormal = XxLHP_TriangleNormal a b c
    -- 将法线朝向源点，偏移的正方向始终远离高模表面。
    if (dot faceNormal (sourcePoint - hitPoint)) < 0 do faceNormal = -faceNormal
    faceNormal
)

fn XxLHP_FindClosestFace ops point direction:undefined =
(
    local found = false
    if direction == undefined then
        found = ops.ClosestFace point doubleSided:true
    else if (length direction) > 0.0000001 then
        found = ops.ClosestFace point dir:(normalize direction) doubleSided:true

    if found then
        #(true, ops.GetHitPos(), ops.GetHitDist(), ops.GetHitFace(), ops.GetHitBackfacing())
    else
        #(false, undefined, 0.0, -1, false)
)

fn XxLHP_FindProjectionHit ops point vertexNormal projectionMode =
(
    case projectionMode of
    (
        "normal_both":
        (
            if (length vertexNormal) <= 0.0000001 then return XxLHP_FindClosestFace ops point
            local frontHit = XxLHP_FindClosestFace ops point direction:vertexNormal
            local backHit = XxLHP_FindClosestFace ops point direction:(-vertexNormal)
            if frontHit[1] and backHit[1] then
                (if frontHit[3] <= backHit[3] then frontHit else backHit)
            else if frontHit[1] then frontHit else backHit
        )
        "positive_z": XxLHP_FindClosestFace ops point direction:[0,0,1]
        "negative_z": XxLHP_FindClosestFace ops point direction:[0,0,-1]
        default: XxLHP_FindClosestFace ops point
    )
)

fn XxLHP_ApplyLaplacianShape originalPositions projectedPositions adjacency movableVertices shapeWeight iterations =
(
    local weight = XxLHP_Clamp shapeWeight 0.0 1.0
    local current = for position in projectedPositions collect position
    if weight <= 0.0 or iterations <= 0 then return current

    for iteration = 1 to iterations do
    (
        local nextPositions = for position in current collect position
        for vertexIndex = 1 to current.count where movableVertices[vertexIndex] do
        (
            local neighbors = adjacency[vertexIndex]
            if neighbors.count > 0 do
            (
                local currentAverage = [0,0,0]
                local originalAverage = [0,0,0]
                for neighborIndex in neighbors do
                (
                    currentAverage += current[neighborIndex]
                    originalAverage += originalPositions[neighborIndex]
                )
                currentAverage /= neighbors.count
                originalAverage /= neighbors.count
                local differential = originalPositions[vertexIndex] - originalAverage
                local shapePosition = currentAverage + differential
                nextPositions[vertexIndex] = (projectedPositions[vertexIndex] * (1.0 - weight)) + (shapePosition * weight)
            )
        )
        current = nextPositions
    )
    current
)

fn XxLHP_CountFlippedFaces meshValue originalPositions finalPositions =
(
    local flipped = 0
    for faceIndex = 1 to meshValue.numfaces do
    (
        local face = getFace meshValue faceIndex
        local a = face.x as integer
        local b = face.y as integer
        local c = face.z as integer
        local originalNormal = XxLHP_TriangleNormal originalPositions[a] originalPositions[b] originalPositions[c]
        local finalNormal = XxLHP_TriangleNormal finalPositions[a] finalPositions[b] finalPositions[c]
        if (length originalNormal) > 0.0 and (length finalNormal) > 0.0 and (dot originalNormal finalNormal) < 0.0 do flipped += 1
    )
    flipped
)

fn XxLHP_GetAverageEdgeLength meshValue positions =
(
    local totalLength = 0.0
    local sampleCount = 0
    for faceIndex = 1 to meshValue.numfaces do
    (
        local face = getFace meshValue faceIndex
        local a = face.x as integer
        local b = face.y as integer
        local c = face.z as integer
        totalLength += distance positions[a] positions[b]
        totalLength += distance positions[b] positions[c]
        totalLength += distance positions[c] positions[a]
        sampleCount += 3
    )
    if sampleCount > 0 then totalLength / sampleCount else 0.0
)

fn XxLHP_GetQualityMetrics meshValue originalPositions finalPositions =
(
    local collapsedFaces = 0
    local extremeEdges = 0
    local edgeSamples = 0
    local edgeRatioSum = 0.0
    for faceIndex = 1 to meshValue.numfaces do
    (
        local face = getFace meshValue faceIndex
        local ids = #(face.x as integer, face.y as integer, face.z as integer)
        local oldArea = (length (cross (originalPositions[ids[2]] - originalPositions[ids[1]]) (originalPositions[ids[3]] - originalPositions[ids[1]]))) * 0.5
        local newArea = (length (cross (finalPositions[ids[2]] - finalPositions[ids[1]]) (finalPositions[ids[3]] - finalPositions[ids[1]]))) * 0.5
        if oldArea > 0.0000001 and (newArea / oldArea) < 0.05 do collapsedFaces += 1

        local edgePairs = #(#(ids[1], ids[2]), #(ids[2], ids[3]), #(ids[3], ids[1]))
        for edgePair in edgePairs do
        (
            local oldLength = distance originalPositions[edgePair[1]] originalPositions[edgePair[2]]
            if oldLength > 0.0000001 do
            (
                local ratio = (distance finalPositions[edgePair[1]] finalPositions[edgePair[2]]) / oldLength
                edgeRatioSum += ratio
                edgeSamples += 1
                if ratio > 4.0 or ratio < 0.25 do extremeEdges += 1
            )
        )
    )
    #(collapsedFaces, extremeEdges, edgeSamples, (if edgeSamples > 0 then edgeRatioSum / edgeSamples else 1.0))
)

fn XxLHP_BoolText value = if value then "true" else "false"

fn XxLHP_BuildNativeParams projectionMode offset projectLimit normalAngle lockBoundary preserveShape shapeWeight iterations =
(
    local text = "{\n"
    text += "  \"tool_version\": \"" + XxLHP_Version + "\",\n"
    text += "  \"backend\": \"max_native_meshprojintersect\",\n"
    text += "  \"projection_mode\": \"" + projectionMode + "\",\n"
    text += "  \"offset\": " + (offset as string) + ",\n"
    text += "  \"project_limit\": " + (projectLimit as string) + ",\n"
    text += "  \"normal_angle_limit\": " + (normalAngle as string) + ",\n"
    text += "  \"lock_boundary\": " + (XxLHP_BoolText lockBoundary) + ",\n"
    text += "  \"shape_preserve\": " + (XxLHP_BoolText preserveShape) + ",\n"
    text += "  \"shape_weight\": " + (shapeWeight as string) + ",\n"
    text += "  \"shape_iterations\": " + (iterations as string) + ",\n"
    text += "  \"auto_align\": false\n"
    text += "}\n"
    text
)

fn XxLHP_BuildNativeReport okValue resultName vertexCount faceCount matchedCount movedCount boundaryCount noHitCount distanceRejectCount normalRejectCount normalFlipCount collapsedCount extremeEdgeCount averageEdgeRatio effectiveLimit elapsedMs errorText =
(
    local text = "{\n"
    text += "  \"ok\": " + (XxLHP_BoolText okValue) + ",\n"
    text += "  \"tool_version\": \"" + XxLHP_Version + "\",\n"
    text += "  \"backend\": \"max_native_meshprojintersect\",\n"
    text += "  \"manual_aligned_in_max\": true,\n"
    text += "  \"alignment\": {\"enabled\": false},\n"
    text += "  \"result_name\": \"" + (XxLHP_JsonEscape resultName) + "\",\n"
    text += "  \"vertex_count\": " + (vertexCount as string) + ",\n"
    text += "  \"triangle_count\": " + (faceCount as string) + ",\n"
    text += "  \"matched_vertices\": " + (matchedCount as string) + ",\n"
    text += "  \"moved_vertices\": " + (movedCount as string) + ",\n"
    text += "  \"locked_boundary_vertices\": " + (boundaryCount as string) + ",\n"
    text += "  \"no_hit_vertices\": " + (noHitCount as string) + ",\n"
    text += "  \"distance_rejected_vertices\": " + (distanceRejectCount as string) + ",\n"
    text += "  \"normal_rejected_vertices\": " + (normalRejectCount as string) + ",\n"
    text += "  \"normal_flip_candidates\": " + (normalFlipCount as string) + ",\n"
    text += "  \"collapsed_triangles\": " + (collapsedCount as string) + ",\n"
    text += "  \"extreme_edge_samples\": " + (extremeEdgeCount as string) + ",\n"
    text += "  \"average_edge_ratio\": " + (averageEdgeRatio as string) + ",\n"
    text += "  \"effective_project_limit\": " + (effectiveLimit as string) + ",\n"
    text += "  \"elapsed_ms\": " + (elapsedMs as string) + ",\n"
    text += "  \"error\": \"" + (XxLHP_JsonEscape errorText) + "\"\n"
    text += "}\n"
    text
)

fn XxLHP_RunNativeProjection projectionMode offset projectLimit normalAngle lockBoundary preserveShape shapeWeight iterations hideOriginal:true =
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

    local root = XxLHP_ProjectRoot()
    local jobDir = root + "\\temp\\job_" + XxLHP_NowStamp()
    XxLHP_EnsureDir jobDir
    XxLHP_LastJobDir = jobDir
    local paramsPath = jobDir + "\\job_params.json"
    local reportPath = jobDir + "\\report.json"
    XxLHP_WriteText paramsPath (XxLHP_BuildNativeParams projectionMode offset projectLimit normalAngle lockBoundary preserveShape shapeWeight iterations)

    local startedAt = timestamp()
    local lowOriginal = XxLHP_LowNode
    local highOriginal = XxLHP_HighNode
    local oldSelection = selection as array
    local result = undefined
    local lowMesh = undefined
    local highMesh = undefined
    local ops = undefined
    local vertexCount = 0
    local faceCount = 0
    local matchedCount = 0
    local movedCount = 0
    local boundaryCount = 0
    local noHitCount = 0
    local distanceRejectCount = 0
    local normalRejectCount = 0
    local normalFlipCount = 0
    local collapsedCount = 0
    local extremeEdgeCount = 0
    local averageEdgeRatio = 1.0
    local effectiveLimit = 0.0
    local resultName = ""
    local errorText = ""
    local succeeded = false

    try
    (
        lowMesh = snapshotAsMesh lowOriginal
        highMesh = snapshotAsMesh highOriginal
        vertexCount = lowMesh.numverts
        faceCount = lowMesh.numfaces
        if vertexCount < 3 or faceCount < 1 do throw "低模没有可投射的有效网格。"

        local originalPositions = XxLHP_GetWorldPositions lowMesh lowOriginal.transform
        local vertexNormals = XxLHP_GetVertexNormals lowMesh originalPositions
        local adjacency = XxLHP_BuildAdjacency lowMesh
        local boundaryVertices = XxLHP_GetBoundaryVertices lowMesh
        if lockBoundary do boundaryCount = boundaryVertices.numberSet
        local projectedPositions = for position in originalPositions collect position
        local movableVertices = #{}
        local averageEdgeLength = XxLHP_GetAverageEdgeLength lowMesh originalPositions
        effectiveLimit = if projectLimit > 0.0 then projectLimit else averageEdgeLength * 3.0
        if effectiveLimit <= 0.0000001 do throw "无法根据低模边长计算安全投射距离。"

        local intersector = MeshProjIntersect()
        ops = intersector.rayMeshProjIntersectOps
        ops.SetNode highOriginal
        ops.Build()
        -- Autodesk 要求 ClosestFace 前至少调用一次 IntersectRay；该结果不参与计算。
        ops.IntersectRay originalPositions[1] [0,0,1] doubleSided:true

        local cosLimit = cos (XxLHP_Clamp normalAngle 0.0 90.0)
        for vertexIndex = 1 to vertexCount do
        (
            if lockBoundary and boundaryVertices[vertexIndex] then
            (
                -- 开放边界保持 Max 手动对齐位置，避免洞口被最近面吸塌。
            )
            else
            (
                local sourcePoint = originalPositions[vertexIndex]
                local hit = XxLHP_FindProjectionHit ops sourcePoint vertexNormals[vertexIndex] projectionMode
                if not hit[1] then
                    noHitCount += 1
                else if hit[3] > effectiveLimit then
                    distanceRejectCount += 1
                else
                (
                    local hitNormal = XxLHP_GetHitFaceNormal highMesh highOriginal.transform hit[4] sourcePoint hit[2]
                    local normalAccepted = true
                    if normalAngle < 90.0 and (length vertexNormals[vertexIndex]) > 0.0000001 and (length hitNormal) > 0.0000001 do
                    (
                        normalAccepted = (abs (dot vertexNormals[vertexIndex] hitNormal)) >= cosLimit
                    )
                    if not normalAccepted then
                        normalRejectCount += 1
                    else
                    (
                        projectedPositions[vertexIndex] = hit[2] + (hitNormal * offset)
                        movableVertices[vertexIndex] = true
                        matchedCount += 1
                    )
                )
            )
        )

        if matchedCount == 0 do throw "没有顶点通过命中、距离和法线过滤，请检查对齐或放宽参数。"
        local finalPositions = if preserveShape then
            XxLHP_ApplyLaplacianShape originalPositions projectedPositions adjacency movableVertices shapeWeight iterations
        else
            projectedPositions

        for vertexIndex = 1 to vertexCount where (distance originalPositions[vertexIndex] finalPositions[vertexIndex]) > 0.00001 do movedCount += 1
        normalFlipCount = XxLHP_CountFlippedFaces lowMesh originalPositions finalPositions
        local quality = XxLHP_GetQualityMetrics lowMesh originalPositions finalPositions
        collapsedCount = quality[1]
        extremeEdgeCount = quality[2]
        local edgeSampleCount = quality[3]
        averageEdgeRatio = quality[4]
        local allowedExtremeEdges = (edgeSampleCount * 0.10) as integer
        if allowedExtremeEdges < 10 do allowedExtremeEdges = 10
        local allowedCollapsedFaces = (faceCount * 0.02) as integer
        if allowedCollapsedFaces < 2 do allowedCollapsedFaces = 2
        if extremeEdgeCount > allowedExtremeEdges or collapsedCount > allowedCollapsedFaces do
        (
            throw ("质量检查未通过：极端边样本 " + (extremeEdgeCount as string) + "/" + (edgeSampleCount as string) + "，塌陷三角 " + (collapsedCount as string) + "。请检查手动对齐或减小最大距离。")
        )

        result = copy lowOriginal
        convertToPoly result
        if (polyop.getNumVerts result) != vertexCount do throw "工作副本顶点数发生变化，已中止写入。"
        local inverseTransform = inverse result.transform
        for vertexIndex = 1 to vertexCount do polyop.setVert result vertexIndex (finalPositions[vertexIndex] * inverseTransform)
        update result
        resultName = uniqueName (lowOriginal.name + "_Projected")
        result.name = resultName
        if hideOriginal do lowOriginal.isHidden = true
        select result
        succeeded = true
    )
    catch
    (
        errorText = getCurrentException()
    )

    if ops != undefined do try(ops.Free())catch()
    if lowMesh != undefined do try(free lowMesh)catch()
    if highMesh != undefined do try(free highMesh)catch()

    local elapsedMs = timestamp() - startedAt
    if not succeeded then
    (
        if result != undefined and isValidNode result do try(delete result)catch()
        try(select oldSelection)catch()
        XxLHP_WriteText reportPath (XxLHP_BuildNativeReport false "" vertexCount faceCount matchedCount movedCount boundaryCount noHitCount distanceRejectCount normalRejectCount normalFlipCount collapsedCount extremeEdgeCount averageEdgeRatio effectiveLimit elapsedMs errorText)
        if not XxLHP_SilentRun do messageBox ("Max 原生投射失败，原低模未修改。\n" + errorText + "\n任务目录: " + jobDir) title:"低模匹配高模"
        return "原生投射失败：" + errorText
    )

    XxLHP_WriteText reportPath (XxLHP_BuildNativeReport true resultName vertexCount faceCount matchedCount movedCount boundaryCount noHitCount distanceRejectCount normalRejectCount normalFlipCount collapsedCount extremeEdgeCount averageEdgeRatio effectiveLimit elapsedMs "")
    local summary = "Max 原生投射完成。\n"
    summary += "结果: " + resultName + "\n"
    summary += "匹配/移动: " + (matchedCount as string) + " / " + (movedCount as string) + "\n"
    summary += "锁定边界: " + (boundaryCount as string) + "，法线翻转候选: " + (normalFlipCount as string) + "\n"
    summary += "有效最大距离: " + (effectiveLimit as string) + "，平均边长比: " + (averageEdgeRatio as string) + "\n"
    summary += "耗时: " + (elapsedMs as string) + " ms\n"
    summary += "报告: " + reportPath
    XxLHP_Log summary
    summary
)

fn XxLHP_ShowDialog =
(
    try(destroyDialog XxLHP_Rollout)catch()

    rollout XxLHP_Rollout ("低模匹配高模 " + XxLHP_Version) width:450 height:520
    (
        groupBox objectGroup "对象" pos:[10,10] width:430 height:92
        label highLabel "高模: 未设置" pos:[22,34] width:300 height:18
        button highButton "设置高模" pos:[338,30] width:88 height:24
        label lowLabel "低模: 未设置" pos:[22,64] width:300 height:18
        button lowButton "设置低模" pos:[338,60] width:88 height:24

        groupBox optionGroup "Max 原生投射参数" pos:[10,112] width:430 height:214
        dropdownList modeDrop "方式" items:#("nearest", "normal_both", "positive_z", "negative_z") selection:2 pos:[22,136] width:170 height:42
        spinner offsetSpin "表面偏移" range:[-1000,1000,0] type:#float fieldwidth:70 pos:[220,136] width:150
        spinner limitSpin "最大距离" range:[0,100000,0] type:#float fieldwidth:70 pos:[220,166] width:150
        spinner normalAngleSpin "法线夹角" range:[0,90,75] type:#float fieldwidth:70 pos:[220,196] width:150
        checkbox boundaryCheck "锁定开放边界" checked:true pos:[24,208] width:150 height:18
        checkbox shapeCheck "启用 Laplacian 保形" checked:true pos:[24,236] width:175 height:18
        spinner shapeWeightSpin "保形强度" range:[0,1,0.65] type:#float scale:0.05 fieldwidth:65 pos:[220,230] width:145
        spinner iterationSpin "迭代次数" range:[0,50,12] type:#integer fieldwidth:65 pos:[220,260] width:145
        label alignNote "先在 Max 手动对齐；距离 0=自动 3 倍平均边长，90°=关闭法线过滤。" pos:[22,296] width:410 height:18

        button runButton "执行 Max 原生投射" pos:[20,338] width:410 height:34
        button openJobButton "打开最近任务目录" pos:[20,382] width:195 height:28
        button openReportButton "打开最近报告" pos:[235,382] width:195 height:28
        editText statsText "" pos:[20,420] width:410 height:82 readOnly:true

        fn refreshLabels =
        (
            highLabel.text = "高模: " + (if XxLHP_IsGeometryNode XxLHP_HighNode then XxLHP_HighNode.name else "未设置")
            lowLabel.text = "低模: " + (if XxLHP_IsGeometryNode XxLHP_LowNode then XxLHP_LowNode.name else "未设置")
        )

        on XxLHP_Rollout open do
        (
            statsText.text = ("版本: " + XxLHP_Version + "\n后端: Max MeshProjIntersect\n边界保护 + 法线/距离过滤 + Laplacian 保形；高模只读。")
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
            local summary = XxLHP_RunNativeProjection modeDrop.selected offsetSpin.value limitSpin.value normalAngleSpin.value boundaryCheck.checked shapeCheck.checked shapeWeightSpin.value iterationSpin.value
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

macroScript XxLowToHighProjectorNative
category:"XxTools"
toolTip:"低模匹配高模（Max原生）"
buttonText:"低模匹配高模（Max原生）"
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
    local userMacroPath = getDir #userMacros + "\\XxTools-XxLowToHighProjectorNative.mcr"

    local sourceText = XxLHP_ReadText sourcePath
    if sourceText != undefined do XxLHP_WriteTextUtf8Bom runtimePath sourceText

    local startup = ""
    startup += "-- Auto-generated by Low To High Projector.\n"
    startup += "try(fileIn @\"" + runtimePath + "\")catch(format \"[LowToHighProjector] startup failed\\n\")\n"
    XxLHP_WriteText startupPath startup

    local userMacro = ""
    userMacro += "macroScript XxLowToHighProjectorNative\n"
    userMacro += "category:\"XxTools\"\n"
    userMacro += "toolTip:\"低模匹配高模（Max原生）\"\n"
    userMacro += "buttonText:\"低模匹配高模（Max原生）\"\n"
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
        messageBox ("低模匹配高模 Max 原生版已安装。\n版本: " + XxLHP_Version + "\n后端: Max 原生 MeshProjIntersect + Laplacian 保形\n入口: XxTools > 低模匹配高模（Max原生）") title:"低模匹配高模"
    )
)

currentSource = ""
try(currentSource = getSourceFileName())catch()

if not (matchPattern currentSource pattern:"*LowToHighProjectorRuntime.ms") then
(
    XxLHP_Install()
)
