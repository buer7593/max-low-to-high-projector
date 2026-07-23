from __future__ import annotations

import re
import unittest
from pathlib import Path


PROJECT_ROOT = Path(__file__).resolve().parents[1]
INSTALLER_PATH = PROJECT_ROOT / "DragToMax_Install_LowToHighProjector.ms"


class InstallerLoaderTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.source = INSTALLER_PATH.read_text(encoding="utf-8")

    def test_max_native_version_is_visible(self) -> None:
        self.assertIn('XxLHP_Version = "1.2.0_max_native"', self.source)

    def test_native_macro_recovers_when_runtime_function_is_missing(self) -> None:
        macro = re.search(
            r"macroScript XxLowToHighProjectorNative(?P<body>.*?)fn XxLHP_Install",
            self.source,
            flags=re.DOTALL,
        )
        self.assertIsNotNone(macro)
        body = macro.group("body")
        self.assertIn("XxLHP_ShowDialog == undefined", body)
        self.assertIn("fileIn runtimePath", body)
        self.assertIn("XxLHP_ShowDialog != undefined", body)

    def test_installer_writes_startup_and_self_healing_macro(self) -> None:
        self.assertIn("LowToHighProjectorStartup.ms", self.source)
        self.assertIn("XxTools-XxLowToHighProjectorNative.mcr", self.source)
        self.assertIn('toolTip:"低模匹配高模（Max原生）"', self.source)
        self.assertIn("XxLHP_WriteTextUtf8Bom runtimePath sourceText", self.source)
        self.assertIn("XxLHP_WriteTextUtf8Bom userMacroPath userMacro", self.source)

    def test_native_installer_does_not_claim_default_macro(self) -> None:
        self.assertNotRegex(self.source, r"macroScript XxLowToHighProjector\s")


if __name__ == "__main__":
    unittest.main()
