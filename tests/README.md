# Tests

Two kinds of tests live here.

## Studio tests

`ComprehensiveTester.lua`, `SmallTester.lua`, and `VectorForgeIntegrationTest.lua` run inside Roblox Studio. Install the core modules in `ReplicatedStorage/VectorForge`, place the test runner in `ServerScriptService`, start a Play session, and read the Output window. They cover quaternion operations, matrix decompositions, linear solves, eigen calculations, optimization, EKF operations, curve properties, arc length, trajectory boundary conditions, automatic differentiation, and rigid-body dynamics.

- `ComprehensiveTester.lua` — broad regression suite covering robotics, dynamics, estimation, numerical mathematics, and differential geometry.
- `VectorForgeIntegrationTest.lua` — integrated demonstration checks for the expanded module set.
- `SmallTester.lua` — compact smoke checks for quick Studio sessions.

A green Studio run is a regression check, not a proof of numerical correctness.

## Core regressions

`core_regressions.luau` holds regression cases for core behavior that has broken before. They run outside Studio through the validation tool:

```bash
python tools/validate.py --luau-compile /path/to/luau-compile
```

When a Luau compiler is provided, `tools/validate.py` compiles every module and runs these cases with the `luau` binary next to the compiler, using `tools/regression_bundle.py` to load the core modules outside Studio. The same command runs in CI.

New core fixes should add a case here that fails without the fix.

Analytic and runtime coverage for the 300 domain topic modules is tracked in `docs/DOMAIN-VALIDATION-PENDING.md`.
