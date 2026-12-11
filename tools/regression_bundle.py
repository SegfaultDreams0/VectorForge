#!/usr/bin/env python3
"""Build and run the core regression bundle.

The core modules require each other through
script.Parent:WaitForChild(...), which the plain Luau CLI cannot
load. This tool rewrites those requires against a registry table,
wraps every core module in dependency order, appends
tests/core_regressions.luau, and runs the result with the Luau CLI.
"""

import argparse
import os
import re
import subprocess
import sys
import tempfile

MODULE_ORDER = [
    "SpectralLinearAlgebra",
    "AutomaticDifferentiation",
    "LieGroupKinematics",
    "BayesianStateEstimation",
    "NumericalOptimization",
    "RigidBodyDynamics",
    "TrajectoryPlanning",
    "DifferentialPathGeometry",
    "NumericalIntegration",
    "FourierAnalysis",
    "ControlTheory",
    "ProbabilityDistributions",
]

REQUIRE = re.compile(r'require\(script\.Parent:WaitForChild\("(\w+)"\)\)')

HEADER = """
local Vector3Shim = {}
Vector3Shim.__index = Vector3Shim
function Vector3Shim.__add(A, B)
    return Vector3.new(A.X + B.X, A.Y + B.Y, A.Z + B.Z)
end
function Vector3Shim.__sub(A, B)
    return Vector3.new(A.X - B.X, A.Y - B.Y, A.Z - B.Z)
end
function Vector3Shim.__mul(A, B)
    if type(A) == "number" then
        return Vector3.new(A * B.X, A * B.Y, A * B.Z)
    end
    return Vector3.new(A.X * B, A.Y * B, A.Z * B)
end
function Vector3Shim.__div(A, B)
    return Vector3.new(A.X / B, A.Y / B, A.Z / B)
end
function Vector3Shim.__unm(A)
    return Vector3.new(-A.X, -A.Y, -A.Z)
end
Vector3 = {}
function Vector3.new(X, Y, Z)
    local Value = {X = X or 0, Y = Y or 0, Z = Z or 0, __Vector3Shim = true}
    Value.Magnitude = math.sqrt(Value.X * Value.X + Value.Y * Value.Y + Value.Z * Value.Z)
    return setmetatable(Value, Vector3Shim)
end
Vector3.zero = Vector3.new(0, 0, 0)
Vector3.xAxis = Vector3.new(1, 0, 0)
Vector3.yAxis = Vector3.new(0, 1, 0)
Vector3.zAxis = Vector3.new(0, 0, 1)
local RealTypeof = typeof
typeof = function(Value)
    if type(Value) == "table" and Value.__Vector3Shim then
        return "Vector3"
    end
    return RealTypeof(Value)
end
local Registry = {}
"""


def build_bundle(root):
    parts = [HEADER]
    for name in MODULE_ORDER:
        path = os.path.join(root, "src", "VectorForge", name + ".lua")
        with open(path, encoding="utf-8") as handle:
            source = handle.read()
        source = REQUIRE.sub(r"Registry.\1", source)
        parts.append("Registry.%s = (function()\n%s\nend)()\n" % (name, source))
    cases_path = os.path.join(root, "tests", "core_regressions.luau")
    with open(cases_path, encoding="utf-8") as handle:
        cases = handle.read()
    parts.append("local RunCases = (function()\n%s\nend)()\n" % cases)
    parts.append("RunCases(Registry)\n")
    return "".join(parts)


def run_regressions(root, luau_binary):
    bundle = build_bundle(root)
    handle = tempfile.NamedTemporaryFile(
        "w", suffix=".luau", delete=False, encoding="utf-8"
    )
    try:
        handle.write(bundle)
        handle.close()
        result = subprocess.run(
            [luau_binary, handle.name], capture_output=True, text=True, timeout=300
        )
        return result.returncode, (result.stdout or "") + (result.stderr or "")
    finally:
        os.unlink(handle.name)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", default=os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    parser.add_argument("--luau", default=None, help="path to the luau CLI binary")
    parser.add_argument("--output", default=None, help="write the bundle to this path instead of running it")
    args = parser.parse_args()

    if args.output:
        with open(args.output, "w", encoding="utf-8") as handle:
            handle.write(build_bundle(args.root))
        print("Bundle written to %s" % args.output)
        return 0
    if not args.luau:
        parser.error("--luau is required unless --output is given")
    code, output = run_regressions(args.root, args.luau)
    sys.stdout.write(output)
    return code


if __name__ == "__main__":
    sys.exit(main())
