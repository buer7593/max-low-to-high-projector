from __future__ import annotations

import json
import tempfile
import unittest
from pathlib import Path

from validate_job import validate_job


class ValidateJobTests(unittest.TestCase):
    def setUp(self) -> None:
        self.temp_dir = tempfile.TemporaryDirectory()
        self.root = Path(self.temp_dir.name)
        self.high_model = self.root / "high_input.fbx"
        self.low_model = self.root / "low_input.fbx"
        self.high_model.write_text("", encoding="utf-8")
        self.low_model.write_text("", encoding="utf-8")

    def tearDown(self) -> None:
        self.temp_dir.cleanup()

    def write_params(self, **overrides: object) -> Path:
        params = {
            "high_model": str(self.high_model),
            "low_model": str(self.low_model),
            "output_model": str(self.root / "low_projected.fbx"),
            "report_path": str(self.root / "report.json"),
            "tool_version": "1.2.0_blender_backend",
            "projection_mode": "nearest",
            "offset": 0.0,
            "project_limit": 0.0,
            "auto_align": False,
            "apply_modifier": True,
        }
        params.update(overrides)
        params_path = self.root / "job_params.json"
        params_path.write_text(json.dumps(params, ensure_ascii=False, indent=2), encoding="utf-8")
        return params_path

    def test_rejects_auto_align_true(self) -> None:
        params_path = self.write_params(auto_align=True)

        with self.assertRaisesRegex(ValueError, "auto_align"):
            validate_job(params_path)

    def test_rejects_missing_tool_version(self) -> None:
        params_path = self.write_params()
        data = json.loads(params_path.read_text(encoding="utf-8"))
        data.pop("tool_version")
        params_path.write_text(json.dumps(data, ensure_ascii=False, indent=2), encoding="utf-8")

        with self.assertRaisesRegex(ValueError, "tool_version"):
            validate_job(params_path)

    def test_rejects_native_plugin_version(self) -> None:
        params_path = self.write_params(tool_version="1.2.0_max_native")

        with self.assertRaisesRegex(ValueError, "1.2.0_blender_backend"):
            validate_job(params_path)


if __name__ == "__main__":
    unittest.main()
