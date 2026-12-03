import unittest

from macgamebridge.diagnose import analyze_log, format_diagnosis

D3DMETAL_LOG = r"""
0024:trace:loaddll:build_module Loaded L"C:\\windows\\system32\\d3d12.dll" at 00006FFFFB660000: builtin
0024:trace:loaddll:build_module Loaded L"C:\\windows\\system32\\dxgi.dll" at 00006FFFFD690000: builtin
0024:trace:loaddll:build_module Loaded L"C:\\windows\\system32\\XINPUT1_4.dll" at 00006FFFFA360000: builtin
[D3DMetal:LOG:3336B4][EncodeDispatch_block_invoke:2277] Unsupported API: Detected ClearShader shader missing UAV barrier
"""

WINED3D_LOG = r"""
0024:trace:loaddll:build_module Loaded L"C:\\windows\\system32\\dxgi.dll" at 00006FFFFD690000: builtin
0024:trace:loaddll:build_module Loaded L"C:\\windows\\system32\\wined3d.dll" at 00006FFFFC000000: builtin
0024:err:winediag:wined3d_adapter_create Using the Vulkan renderer for d3d10/11 applications.
"""


class DiagnoseTests(unittest.TestCase):
    def test_d3dmetal_active(self) -> None:
        diagnosis = analyze_log(D3DMETAL_LOG, "d3dmetal")

        self.assertEqual(set(diagnosis.loaded), {"d3d12", "dxgi"})
        self.assertIn(r"C:\windows\system32\d3d12.dll", diagnosis.loaded["d3d12"])
        self.assertTrue(diagnosis.d3dmetal_active)
        self.assertFalse(diagnosis.wined3d_fallback)
        self.assertEqual(diagnosis.verdict, "D3DMetal loaded and is rendering.")

    def test_wined3d_fallback_is_flagged(self) -> None:
        diagnosis = analyze_log(WINED3D_LOG, "d3dmetal")

        self.assertTrue(diagnosis.wined3d_fallback)
        self.assertFalse(diagnosis.d3dmetal_active)
        self.assertIn("wined3d", diagnosis.verdict)

    def test_no_graphics_dlls(self) -> None:
        diagnosis = analyze_log("0024:fixme:bcrypt:BCryptGenRandom ignoring selected algorithm\n", None)

        self.assertEqual(diagnosis.loaded, {})
        self.assertIn("No Direct3D DLLs loaded", diagnosis.verdict)

    def test_format_lists_dlls_and_verdict(self) -> None:
        text = format_diagnosis("MECCHA", analyze_log(D3DMETAL_LOG, "d3dmetal"), None)

        self.assertIn("d3d12", text)
        self.assertIn("Fell back to wined3d: no", text)
        self.assertIn("Verdict: D3DMetal loaded and is rendering.", text)


if __name__ == "__main__":
    unittest.main()
