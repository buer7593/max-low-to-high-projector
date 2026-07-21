from __future__ import annotations

import argparse
import json
from pathlib import Path


REQUIRED_KEYS = {
    "high_model",
    "low_model",
    "output_model",
    "tool_version",
    "projection_mode",
    "offset",
    "auto_align",
}

EXPECTED_TOOL_VERSION = "1.2.0_blender_backend"


def validate_job(path: Path) -> dict[str, object]:
    data = json.loads(path.read_text(encoding="utf-8-sig"))
    missing = sorted(REQUIRED_KEYS.difference(data))
    if missing:
        raise ValueError(f"缺少参数: {', '.join(missing)}")

    for key in ("high_model", "low_model"):
        model_path = Path(str(data[key]))
        if not model_path.exists():
            raise FileNotFoundError(f"{key} 不存在: {model_path}")

    output_model = Path(str(data["output_model"]))
    if output_model.suffix.lower() not in {".fbx", ".obj"}:
        raise ValueError(f"output_model 只支持 FBX/OBJ: {output_model}")

    try:
        float(data["offset"])
    except Exception as exc:
        raise ValueError("offset 必须是数字") from exc

    projection_mode = str(data["projection_mode"]).lower()
    if projection_mode not in {"nearest", "positive_z", "negative_z"}:
        raise ValueError("projection_mode 必须是 nearest、positive_z 或 negative_z")

    tool_version = str(data["tool_version"]).strip()
    if tool_version != EXPECTED_TOOL_VERSION:
        raise ValueError(
            f"tool_version 必须是 {EXPECTED_TOOL_VERSION}，当前为: {tool_version or '空'}"
        )

    if bool(data["auto_align"]):
        raise ValueError(
            "auto_align 必须为 false。当前任务来自旧版窗口或旧 runtime，请关闭旧工具窗口后重新打开新版面板。"
        )

    return data


def main() -> int:
    parser = argparse.ArgumentParser(description="校验 Max 低模匹配高模工具的 job_params.json。")
    parser.add_argument("params", type=Path)
    args = parser.parse_args()
    data = validate_job(args.params)
    print(json.dumps({"ok": True, "params": data}, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
