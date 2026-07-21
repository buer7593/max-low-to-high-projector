from __future__ import annotations

import re
import unittest
from pathlib import Path


PROJECT_ROOT = Path(__file__).resolve().parents[1]
INSTALLER_PATH = PROJECT_ROOT / "DragToMax_Install_LowToHighProjector.ms"


class MaxNativeSourceTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.source = INSTALLER_PATH.read_text(encoding="utf-8")

    def test_formal_ui_calls_only_max_native_projection(self) -> None:
        handler = re.search(
            r"on runButton pressed do\s*\((?P<body>.*?)\n\s*\)",
            self.source,
            flags=re.DOTALL,
        )
        self.assertIsNotNone(handler)
        body = handler.group("body")
        self.assertIn("XxLHP_RunNativeProjection", body)
        self.assertNotIn("XxLHP_RunLegacyBlenderProjection", body)
        self.assertNotIn("blenderText", body)

    def test_meshprojintersect_is_primed_before_closest_face(self) -> None:
        native = self.source.index("fn XxLHP_RunNativeProjection")
        prime = self.source.index("ops.IntersectRay", native)
        closest = self.source.index("XxLHP_FindProjectionHit", prime)
        self.assertLess(prime, closest)

    def test_native_safety_and_shape_features_are_present(self) -> None:
        required = (
            "MeshProjIntersect()",
            "meshop.getOpenEdges",
            "normal_angle_limit",
            "projectLimit > 0.0",
            "XxLHP_ApplyLaplacianShape",
            "XxLHP_CountFlippedFaces",
            "XxLHP_GetQualityMetrics",
            "averageEdgeLength * 3.0",
            "max_native_meshprojintersect",
        )
        for token in required:
            with self.subTest(token=token):
                self.assertIn(token, self.source)

    def test_blender_path_is_explicitly_legacy_only(self) -> None:
        self.assertIn("fn XxLHP_RunLegacyBlenderProjection", self.source)
        self.assertNotIn('editText blenderText "Blender"', self.source)


if __name__ == "__main__":
    unittest.main()
