from __future__ import annotations

import json
import os
import sys
import traceback
from pathlib import Path

from mathutils import Matrix, Vector

EXPECTED_TOOL_VERSION = "1.2.0_blender_backend"


def load_params(path: Path) -> dict:
    with path.open("r", encoding="utf-8-sig") as stream:
        return json.load(stream)


def validate_params(params: dict) -> None:
    tool_version = str(params.get("tool_version", "")).strip()
    if tool_version != EXPECTED_TOOL_VERSION:
        raise ValueError(
            f"tool_version 必须是 {EXPECTED_TOOL_VERSION}，当前为: {tool_version or '空'}。"
            " 请关闭旧工具窗口并重新打开新版面板后再执行。"
        )

    if bool(params.get("auto_align", False)):
        raise ValueError(
            "auto_align 必须为 false。当前任务仍在请求旧的自动对齐逻辑，"
            "说明旧窗口或旧 runtime 仍在运行。请关闭旧工具窗口并重新打开新版面板。"
        )


def write_report(path: Path, report: dict) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")


def clear_scene(bpy) -> None:
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete()


def import_model(bpy, path: Path) -> list:
    before = set(bpy.data.objects)
    suffix = path.suffix.lower()
    if suffix == ".fbx":
        bpy.ops.import_scene.fbx(filepath=str(path))
    elif suffix == ".obj":
        bpy.ops.wm.obj_import(filepath=str(path))
    else:
        raise ValueError(f"不支持的模型格式: {path.suffix}")
    after = set(bpy.data.objects)
    return [obj for obj in after.difference(before) if obj.type == "MESH"]


def export_model(bpy, path: Path, objects: list) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    if objects:
        bpy.context.view_layer.objects.active = objects[0]

    suffix = path.suffix.lower()
    if suffix == ".fbx":
        bpy.ops.export_scene.fbx(
            filepath=str(path),
            use_selection=True,
            apply_unit_scale=True,
            bake_space_transform=False,
            add_leaf_bones=False,
        )
    elif suffix == ".obj":
        bpy.ops.wm.obj_export(filepath=str(path), export_selected_objects=True)
    else:
        raise ValueError(f"不支持的输出格式: {path.suffix}")


def join_meshes_if_needed(bpy, objects: list, name: str):
    if not objects:
        raise RuntimeError(f"没有导入有效网格: {name}")
    if len(objects) == 1:
        objects[0].name = name
        return objects[0]

    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.join()
    bpy.context.object.name = name
    return bpy.context.object


def world_bounds(bpy, obj) -> tuple[Vector, Vector]:
    bpy.context.view_layer.update()
    corners = [obj.matrix_world @ Vector(corner) for corner in obj.bound_box]
    min_corner = Vector(
        (
            min(corner.x for corner in corners),
            min(corner.y for corner in corners),
            min(corner.z for corner in corners),
        )
    )
    max_corner = Vector(
        (
            max(corner.x for corner in corners),
            max(corner.y for corner in corners),
            max(corner.z for corner in corners),
        )
    )
    center = (min_corner + max_corner) * 0.5
    size = max_corner - min_corner
    return center, size


def max_dimension(size: Vector) -> float:
    return max(size.x, size.y, size.z)


def vector_report(value: Vector) -> list[float]:
    return [round(value.x, 6), round(value.y, 6), round(value.z, 6)]


def matrix_report(value: Matrix) -> list[list[float]]:
    return [[round(cell, 6) for cell in row] for row in value]


def rotation_report(obj) -> list[float]:
    rotation = obj.matrix_world.to_euler()
    return [round(rotation.x, 6), round(rotation.y, 6), round(rotation.z, 6)]


def align_low_to_high_bounds(bpy, low_obj, high_obj) -> dict[str, object]:
    low_center, low_size = world_bounds(bpy, low_obj)
    high_center, high_size = world_bounds(bpy, high_obj)
    low_max = max_dimension(low_size)
    high_max = max_dimension(high_size)
    if low_max <= 0.000001:
        raise RuntimeError("低模包围盒过小，无法自动对齐。")
    if high_max <= 0.000001:
        raise RuntimeError("高模包围盒过小，无法自动对齐。")

    scale_factor = high_max / low_max
    low_obj.scale = low_obj.scale * scale_factor
    bpy.context.view_layer.update()

    scaled_low_center, scaled_low_size = world_bounds(bpy, low_obj)
    translation = high_center - scaled_low_center
    low_obj.location = low_obj.location + translation
    bpy.context.view_layer.update()

    final_low_center, final_low_size = world_bounds(bpy, low_obj)
    return {
        "enabled": True,
        "scale_factor_raw": scale_factor,
        "translation_raw": translation,
        "low_center_before": vector_report(low_center),
        "low_size_before": vector_report(low_size),
        "high_center": vector_report(high_center),
        "high_size": vector_report(high_size),
        "scale_factor": round(scale_factor, 6),
        "translation": vector_report(translation),
        "working_aligned_matrix": matrix_report(low_obj.matrix_world),
        "working_aligned_rotation_euler": rotation_report(low_obj),
        "low_center_after": vector_report(final_low_center),
        "low_size_after": vector_report(final_low_size),
        "note": "包围盒中心对齐 + 最大尺寸等比缩放；不自动旋转。",
    }


def copy_low_for_projection(bpy, low_obj):
    working = low_obj.copy()
    working.data = low_obj.data.copy()
    working.animation_data_clear()
    working.name = "Low_Working_Aligned"
    bpy.context.collection.objects.link(working)
    bpy.context.view_layer.update()
    return working


def write_projected_vertices_back(
    bpy,
    original_obj,
    working_obj,
    working_aligned_matrix: Matrix,
) -> dict[str, object]:
    if len(original_obj.data.vertices) != len(working_obj.data.vertices):
        raise RuntimeError(
            "投射前后顶点数量不一致，无法把工作副本写回原低模空间。"
            f" original={len(original_obj.data.vertices)}, working={len(working_obj.data.vertices)}"
        )

    aligned_world_to_original_local = working_aligned_matrix.inverted()
    for index, original_vertex in enumerate(original_obj.data.vertices):
        working_world = working_obj.matrix_world @ working_obj.data.vertices[index].co
        original_vertex.co = aligned_world_to_original_local @ working_world

    original_obj.data.update()
    bpy.context.view_layer.update()
    center, size = world_bounds(bpy, original_obj)
    return {
        "enabled": True,
        "final_center": vector_report(center),
        "final_size": vector_report(size),
        "working_aligned_matrix": matrix_report(working_aligned_matrix),
        "working_aligned_inverse_matrix": matrix_report(aligned_world_to_original_local),
        "note": "工作副本投射结果已按完整对齐矩阵逆变换逐顶点写回原低模局部空间。",
    }


def add_projection_modifier(bpy, low_obj, high_obj, params: dict):
    mode = str(params.get("projection_mode", "nearest")).lower()
    offset = float(params.get("offset", 0.0))
    apply_modifier = bool(params.get("apply_modifier", True))

    modifier = low_obj.modifiers.new("Xx_Project_To_High", "SHRINKWRAP")
    modifier.target = high_obj
    modifier.offset = offset

    if mode == "nearest":
        modifier.wrap_method = "NEAREST_SURFACEPOINT"
    else:
        modifier.wrap_method = "PROJECT"
        modifier.use_project_x = False
        modifier.use_project_y = False
        modifier.use_project_z = True
        modifier.use_positive_direction = mode == "positive_z"
        modifier.use_negative_direction = mode == "negative_z"
        modifier.project_limit = float(params.get("project_limit", 0.0))

    if apply_modifier:
        bpy.context.view_layer.objects.active = low_obj
        low_obj.select_set(True)
        bpy.ops.object.modifier_apply(modifier=modifier.name)


def count_mesh(obj) -> dict:
    mesh = obj.data
    return {
        "vertices": len(mesh.vertices),
        "edges": len(mesh.edges),
        "polygons": len(mesh.polygons),
    }


def size_delta_ratio(before: Vector, after: Vector) -> float:
    before_max = max_dimension(before)
    after_max = max_dimension(after)
    if before_max <= 0.000001:
        return 0.0
    return abs(after_max - before_max) / before_max


def run(params_path: Path) -> int:
    import bpy

    params = load_params(params_path)
    validate_params(params)
    high_model = Path(params["high_model"])
    low_model = Path(params["low_model"])
    output_model = Path(params["output_model"])
    report_path = Path(params.get("report_path", output_model.with_suffix(".report.json")))

    report = {
        "ok": False,
        "high_model": str(high_model),
        "low_model": str(low_model),
        "output_model": str(output_model),
        "tool_version": params.get("tool_version", "unknown"),
        "projection_mode": params.get("projection_mode", "nearest"),
        "offset": params.get("offset", 0.0),
        "auto_align": bool(params.get("auto_align", False)),
        "manual_aligned_in_max": not bool(params.get("auto_align", False)),
        "warnings": [],
    }

    try:
        clear_scene(bpy)
        high_objects = import_model(bpy, high_model)
        low_objects = import_model(bpy, low_model)
        high_obj = join_meshes_if_needed(bpy, high_objects, "High_Target_ReadOnly")
        low_original = join_meshes_if_needed(bpy, low_objects, "Low_Original_Space")
        low_working = copy_low_for_projection(bpy, low_original)

        original_center, original_size = world_bounds(bpy, low_original)
        report["original_low_center"] = vector_report(original_center)
        report["original_low_size"] = vector_report(original_size)
        report["original_low_matrix"] = matrix_report(low_original.matrix_world)
        report["original_low_rotation_euler"] = rotation_report(low_original)
        report["low_before"] = count_mesh(low_original)
        report["high_target"] = count_mesh(high_obj)
        if bool(params.get("auto_align", False)):
            alignment = align_low_to_high_bounds(bpy, low_working, high_obj)
        else:
            alignment = {
                "enabled": False,
                "working_aligned_matrix": matrix_report(low_working.matrix_world),
                "working_aligned_rotation_euler": rotation_report(low_working),
                "note": "Max 手动对齐模式：后台不移动、不缩放、不旋转低模，直接按当前导入位置投射。",
            }
        working_aligned_matrix = low_working.matrix_world.copy()
        report["alignment"] = {
            key: value
            for key, value in alignment.items()
            if key not in {"scale_factor_raw", "translation_raw"}
        }
        add_projection_modifier(bpy, low_working, high_obj, params)
        report["low_after"] = count_mesh(low_working)
        report["write_back_to_original_space"] = write_projected_vertices_back(
            bpy,
            low_original,
            low_working,
            working_aligned_matrix,
        )

        final_center, final_size = world_bounds(bpy, low_original)
        delta_ratio = size_delta_ratio(original_size, final_size)
        report["final_center"] = vector_report(final_center)
        report["final_size"] = vector_report(final_size)
        report["final_size_delta_ratio"] = round(delta_ratio, 6)
        report["final_matches_original_space"] = delta_ratio <= 0.02
        if delta_ratio > 0.02:
            report["warnings"].append(
                f"最终尺寸和原低模最大尺寸差异超过 2%: {delta_ratio:.2%}"
            )

        export_model(bpy, output_model, [low_original])
        if not output_model.exists():
            raise RuntimeError(f"Blender 导出完成但找不到输出文件: {output_model}")

        report["ok"] = True
        report["message"] = "低模已投射到高模表面，高模未导出。"
        write_report(report_path, report)
        return 0
    except Exception as exc:
        report["error"] = str(exc)
        report["traceback"] = traceback.format_exc()
        write_report(report_path, report)
        return 1


def main(argv: list[str]) -> int:
    if "--params" not in argv:
        print("Usage: blender -b --python project_low_to_high_blender.py -- --params job_params.json")
        return 2
    params_path = Path(argv[argv.index("--params") + 1])
    return run(params_path)


if __name__ == "__main__":
    exit_code = main(sys.argv)
    os._exit(exit_code)
