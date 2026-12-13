"""Lab14: two independently compiled/executed clients, one HTTP contract.

The Pascal CLI is a standalone FPC binary. The TypeScript client runs
as .mts using Node's built-in type stripping (Node >= 22.6).
No npm install, Docker, services or port binding outside 127.0.0.1.
"""

from __future__ import annotations

import json
import re
import shutil
import subprocess
import sys
import unittest

from test_lab13_api_contract_v1 import serve
from external_support import (
    ROOT, binary_path, heaptrc_environment, heaptrc_report_clean, read_heaptrc,
    http_oracle_workspace, request,
)
from source_support import uses_of


LAB = "14-multiclient"
BIN = binary_path(LAB)
BASE = ROOT / "labs" / LAB
NODE = shutil.which("node")


def node_command() -> list[str]:
    """Use type stripping; enable its flag for older supporting Node versions."""
    if NODE is None:
        raise AssertionError(
            "Lab14 requires installed Node >=22.6 for .mts execution; "
            "no installer will be run"
        )
    p = subprocess.run([NODE, "--version"], text=True, capture_output=True,
                       check=False, timeout=5)
    version = re.fullmatch(r"v(\d+)\.(\d+)\.(\d+)", p.stdout.strip())
    if p.returncode or version is None:
        raise AssertionError(f"Cannot determine Node version: {p.stdout} {p.stderr}")
    major, minor, _ = map(int, version.groups())
    if major < 22 or (major == 22 and minor < 6):
        raise AssertionError(
            f"Node >=22.6 required for no-build .mts execution; got {p.stdout.strip()}"
        )
    # On v22.6..22.17 (and early v23) the feature needs its explicit flag.
    if (major == 22 and minor < 18) or (major == 23 and minor < 6):
        return [NODE, "--experimental-strip-types"]
    return [NODE]


def run_client(language: str, port: int, mode: str, asset: str | None = None):
    args = [str(port), mode]
    if asset is not None:
        args.append(asset)
    if language == "PASCAL":
        if not BIN.is_file():
            raise AssertionError(f"Missing Pascal binary; build: {BIN}")
        argv = [str(BIN), *args]
    elif language == "TYPESCRIPT":
        argv = [*node_command(), str(BASE / "client.mts"), *args]
    else:
        raise ValueError(language)
    with http_oracle_workspace(f"mormot-lab14-{language.lower()}-") as folder:
        heap = folder / "heaptrc.log"
        kwargs = {"env": heaptrc_environment(heap)} if language == "PASCAL" else {}
        p = subprocess.run(
            argv, cwd=ROOT, stdin=subprocess.DEVNULL, capture_output=True,
            text=True, timeout=12, check=False, **kwargs,
        )
        out = p.stdout.strip()
        (folder / "client.log").write_text(p.stdout + "\n" + p.stderr)
        if language == "PASCAL":
            report = read_heaptrc(heap)
            if not heaptrc_report_clean(report):
                raise AssertionError(
                    f"Pascal HeapTrc leaked/incomplete:\n{report}\n{out}\n{p.stderr}"
                )
        return p.returncode, out, p.stderr


class Lab14MulticlientTests(unittest.TestCase):
    def test_native_pascal_cli_consumes_real_lab13_http(self):
        with serve() as base:
            port = int(base.rsplit(":", 1)[1])
            for mode, asset, payload in (
                ("service", None, "service,ok,lab-service,1"),
                ("asset", "edge-01", "asset,edge-01,alive,healthy,enabled,1763913600000"),
                ("asset", "edge-02", "asset,edge-02,late,degraded,maintenance,1763913600000"),
            ):
                with self.subTest(mode=mode, asset=asset):
                    rc, output, err = run_client("PASCAL", port, mode, asset)
                    self.assertEqual(rc, 0, output + err)
                    self.assertEqual(output, "CLIENT,PASCAL," + payload)

    def test_typescript_client_consumes_same_real_server(self):
        node_command()
        with serve() as base:
            port = int(base.rsplit(":", 1)[1])
            for mode, asset, payload in (
                ("service", None, "service,ok,lab-service,1"),
                ("asset", "edge-01", "asset,edge-01,alive,healthy,enabled,1763913600000"),
                ("asset", "edge-02", "asset,edge-02,late,degraded,maintenance,1763913600000"),
            ):
                with self.subTest(mode=mode, asset=asset):
                    rc, output, err = run_client("TYPESCRIPT", port, mode, asset)
                    self.assertEqual(rc, 0, output + err)
                    self.assertEqual(output, "CLIENT,TYPESCRIPT," + payload)

    def test_identical_http_dto_meaning_and_errors_across_clients(self):
        node_command()
        with serve() as base:
            port = int(base.rsplit(":", 1)[1])
            for mode, asset in (
                ("service", None), ("asset", "edge-01"), ("asset", "edge-02"),
            ):
                with self.subTest(mode=mode, asset=asset):
                    p_rc, p_out, p_err = run_client("PASCAL", port, mode, asset)
                    t_rc, t_out, t_err = run_client("TYPESCRIPT", port, mode, asset)
                    self.assertEqual((p_rc, t_rc), (0, 0), p_err + t_err)
                    self.assertEqual(
                        p_out.replace("CLIENT,PASCAL,", "", 1),
                        t_out.replace("CLIENT,TYPESCRIPT,", "", 1),
                    )
                    path = ("/api/v1/health" if mode == "service"
                            else f"/api/v1/assets/{asset}/health")
                    status, headers, data = request("GET", base + path)
                    self.assertEqual(status, 200)
                    parsed = json.loads(data)
                    if mode == "asset":
                        expected = [
                            "asset", parsed["assetId"], parsed["liveness"],
                            parsed["functionalHealth"], parsed["adminMode"],
                            str(parsed["lastObservedAtMs"]),
                        ]
                    else:
                        expected = [
                            "service", parsed["status"], parsed["service"],
                            parsed["apiVersion"],
                        ]
                    self.assertEqual(
                        p_out.replace("CLIENT,PASCAL,", "", 1),
                        ",".join(expected),
                    )

            for asset, status, expected_code in (
                ("missing", 404, "asset_not_found"),
                ("BadId", 400, "invalid_asset_id"),
            ):
                with self.subTest(error_asset=asset):
                    for language in ("PASCAL", "TYPESCRIPT"):
                        rc, output, err = run_client(language, port, "asset", asset)
                        self.assertEqual(rc, 4, err + output)
                        self.assertEqual(
                            output, f"ERROR,{language},{status},{expected_code}",
                        )

    def test_invalid_cli_fails_without_contacting_external_hosts(self):
        node_command()
        for language in ("PASCAL", "TYPESCRIPT"):
            for port, mode, asset in (
                (0, "service", None), (65536, "service", None),
                (12345, "write", None), (12345, "asset", None),
                (12345, "asset", "evil/path"),
            ):
                with self.subTest(language=language, port=port, mode=mode, asset=asset):
                    rc, out, err = run_client(language, port, mode, asset)
                    self.assertEqual(rc, 2, out + err)
                    self.assertIn("Usage:", out)

    def test_contract_boundaries_and_toolchain_are_explicit(self):
        node_command()
        source = (BASE / "main.pas").read_text(encoding="utf-8")
        ts = (BASE / "client.mts").read_text(encoding="utf-8")
        imports = uses_of(BASE / "main.pas")
        self.assertIn("mormot.net.client", imports)
        self.assertIn("mormot.core.variants", imports)
        self.assertFalse(any(x.startswith(("mormot.orm", "mormot.rest", "sqlite"))
                             for x in imports))
        self.assertNotIn("TOrm", re.sub(r"//[^\r\n]*", "", source))
        self.assertIn("127.0.0.1", source)
        self.assertIn("127.0.0.1", ts)
        self.assertIn("fetch(", ts)
        self.assertIn("type AssetHealth", ts)
        self.assertIn("function isAsset(", ts)
        self.assertIn("process.exitCode = await run(", ts)
        tsc = shutil.which("tsc")
        if tsc is not None:
            version = subprocess.run(
                [tsc, "--version"], cwd=ROOT,
                capture_output=True, text=True, timeout=5,
            )
            parsed = re.search(r"Version\s+(\d+)\.(\d+)", version.stdout)
            if version.returncode == 0 and parsed is not None and (
                tuple(map(int, parsed.groups())) >= (5, 8)
            ):
                # No npx/npm install. Older compilers do not know
                # erasableSyntaxOnly, so only compatible tsc can run.
                result = subprocess.run(
                    [tsc, "-p", str(BASE / "tsconfig.json")],
                    cwd=ROOT, capture_output=True, text=True, timeout=15,
                )
                self.assertEqual(
                    result.returncode, 0,
                    "Strict TypeScript typecheck failed:\n"
                    + result.stdout + result.stderr,
                )
        build = (ROOT / "scripts" / "build-labs.sh").read_text()
        self.assertIn("main.pas", build)
        self.assertTrue((BASE / "main.pas").is_file())
        # Load test is deliberately opt-in, never part of the full suite.
        # Catch script syntax mistakes and CLI guard regressions without
        # applying load to the fixture during ordinary test runs.
        stress = ROOT / "scripts" / "stress-lab14.py"
        self.assertTrue(stress.is_file())
        source_stress = stress.read_text(encoding="utf-8")
        compile(source_stress, str(stress), "exec")
        self.assertIn('"127.0.0.1"', source_stress)
        for cli_args in (("--help",), ("--requests", "20001")):
            proc = subprocess.run(
                [sys.executable, str(stress), *cli_args],
                cwd=ROOT, capture_output=True, text=True, timeout=5,
            )
            if "--help" in cli_args:
                self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)
                self.assertIn("--concurrency", proc.stdout)
            else:
                self.assertEqual(proc.returncode, 2, proc.stdout + proc.stderr)
                self.assertIn("requests must be", proc.stderr)
        # The Lab13 API is not altered and both consumers depend on its schema.
        openapi = json.loads((ROOT / "labs" / "13-api-contract-v1" /
                              "openapi.json").read_text())
        self.assertEqual(set(openapi["paths"]), {
            "/api/v1/health", "/api/v1/assets/{id}/health",
        })
        self.assertTrue({"assetId", "liveness", "functionalHealth", "adminMode",
                         "lastObservedAtMs"}.issubset(
            openapi["components"]["schemas"]["AssetHealth"]["properties"],
        ))


if __name__ == "__main__":
    unittest.main()
