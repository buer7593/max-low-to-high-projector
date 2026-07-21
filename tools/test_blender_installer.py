from __future__ import annotations

import unittest
from pathlib import Path


PROJECT_ROOT = Path(__file__).resolve().parents[1]
INSTALLER_PATH = PROJECT_ROOT / "DragToMax_Install_LowToHighProjector_Blender.ms"


class BlenderInstallerTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.source = INSTALLER_PATH.read_text(encoding="utf-8")

    def test_blender_variant_has_independent_identity(self) -> None:
        self.assertTrue(INSTALLER_PATH.read_bytes().startswith(b"\xef\xbb\xbf"))
        self.assertFalse(self.source.lstrip("\ufeff").startswith("Exit code:"))
        self.assertIn('XxLHPB_Version = "1.2.0_blender_backend"', self.source)
        self.assertIn("macroScript XxLowToHighProjectorBlender", self.source)
        self.assertIn('toolTip:"低模匹配高模（Blender）"', self.source)
        self.assertIn("XxLowToHighProjectorBlender", self.source)
        self.assertNotIn("global XxLHP_ShowDialog", self.source)

    def test_runtime_and_startup_do_not_overwrite_native_plugin(self) -> None:
        self.assertIn("LowToHighProjectorBlenderRuntime.ms", self.source)
        self.assertIn("LowToHighProjectorBlenderStartup.ms", self.source)
        self.assertIn("XxTools-XxLowToHighProjectorBlender.mcr", self.source)
        self.assertNotIn('installDir + "\\LowToHighProjectorRuntime.ms"', self.source)

    def test_blender_variant_uses_separate_result_name(self) -> None:
        self.assertIn('lowName + "_Projected_Blender"', self.source)

    def test_blender_variant_keeps_manual_alignment_protocol(self) -> None:
        self.assertIn('\\"auto_align\\": false', self.source)
        self.assertIn("project_low_to_high_blender.py", self.source)


if __name__ == "__main__":
    unittest.main()
