<div align="center">
 
# VectorForge
 
<img width="2048" height="280" alt="VectorForge banner" src="docs/assets/vectorforge-banner.png" />
 
### Serious math for Roblox Luau
 
**English** · [简体中文](docs/readme/README_zh.md) · [日本語](docs/readme/README_ja.md) ·
[한국어](docs/readme/README_ko.md) · [Tiếng Việt](docs/readme/README_vi.md) · [ไทย](docs/readme/README_th.md) ·
[العربية](docs/readme/README_ar.md) · [Darija](docs/readme/README_darija.md)
 
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow?style=flat-square)](LICENSE)
[![Language: Luau](https://img.shields.io/badge/Language-Luau-blue?style=flat-square)](https://luau.org/)
[![Validate modules](https://github.com/SegfaultDreams0/VectorForge/actions/workflows/validate.yml/badge.svg)](https://github.com/SegfaultDreams0/VectorForge/actions/workflows/validate.yml)
 
</div>
 
Roblox gives you `Vector3` and `CFrame`. After that you're on your own.
 
VectorForge is the stuff I kept needing and kept rewriting: quaternions and Lie groups, linear algebra, Kalman filters, splines, autodiff, rigid-body dynamics, optimizers and trajectory planning. Eight core modules, all in plain Luau, all in `src/VectorForge/`.
 
On top of that there's a big experimental pile: 330 modules across 15 science domains (fluids, quantum, orbital mechanics and so on). Fair warning: that part is rough. More on it [below](#the-experimental-stuff).
 
**Status:** experimental. APIs can change. Don't ship it to a live game without testing your own use case first.
 
---
 
## Install
 
With Rojo:
 
```bash
rojo build default.project.json -o VectorForge.rbxlx
```
 
The project file puts everything where it belongs (`ReplicatedStorage/VectorForge`, `VectorForgeShared`, and `VectorForgeDomains`).
 
Without Rojo: copy the ModuleScripts from `src/VectorForge/` into a `VectorForge` folder in `ReplicatedStorage`, and copy `VectorForgeShared/` next to it. Don't rename anything. The domain folders are optional; if you want them, put each one under `ReplicatedStorage/VectorForgeDomains/<PascalCaseName>` and keep `analysis/`, `models/` and `solvers/` as they are.
 
## Try it
 
```lua
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lie = require(ReplicatedStorage:WaitForChild("VectorForge"):WaitForChild("LieGroupKinematics"))
 
local Rotation = Lie.Quaternion.Exp(Vector3.new(0, 0, math.pi / 2))
local Rotated = Lie.Quaternion.Rotate(Rotation, Vector3.new(1, 0, 0))
-- ~(0, 1, 0)
```
 
Every other module works the same way: grab it from the `VectorForge` folder and `require` it. Full operations and signatures are in the [API reference](docs/API.md).
 
---
 
## Core modules
 
| Module | What it does |
|---|---|
| `LieGroupKinematics` | Quaternions, SO(3)/SE(3) poses, exp/log maps, slerp |
| `SpectralLinearAlgebra` | LU, QR, Cholesky, SVD, eigen, iterative solvers, sparse matrices |
| `BayesianStateEstimation` | EKF and UKF with measurement gating |
| `DifferentialPathGeometry` | Hermite, Bezier, Catmull-Rom and B-spline curves, arc-length tools |
| `AutomaticDifferentiation` | Forward-mode dual numbers: derivatives, gradients, Jacobians, Hessians |
| `RigidBodyDynamics` | Bodies with forces, torques, impulses and quaternion orientation |
| `NumericalOptimization` | Gradient descent, Newton, BFGS, Levenberg-Marquardt |
| `TrajectoryPlanning` | Quintic, trapezoidal and S-curve profiles, path time parameterization |
 
Most of them stand alone. The exceptions:
 
- `BayesianStateEstimation` and `NumericalOptimization` need `SpectralLinearAlgebra` and `AutomaticDifferentiation`.
- `RigidBodyDynamics` needs `SpectralLinearAlgebra` and `LieGroupKinematics`.
 
If you copy one of those by hand, copy its dependencies too. Rojo handles this for you.
 
### LieGroupKinematics
 
Rotations are unit quaternions stored as plain `{W, X, Y, Z}` tables. A pose is a rotation plus a translation. You get composition, inversion, point/vector transforms, exp/log, slerp, and conversion to and from `CFrame`.
 
```lua
local Turn = Lie.Quaternion.Exp(Vector3.new(0, 0, math.pi / 2))
local Pose = Lie.Pose.New(Turn, Vector3.new(2, 0, 0))
local Point = Lie.Pose.TransformPoint(Pose, Vector3.new(1, 0, 0))
-- (2, 1, 0): rotated a quarter turn about Z, then moved 2 along X
```
 
### SpectralLinearAlgebra
 
Matrices are arrays of rows, vectors are flat arrays. `Solve` uses LU with partial pivoting, and if the matrix is singular it returns `nil` plus an error message instead of throwing. Check for it.
 
```lua
local LinearAlgebra = require(ReplicatedStorage:WaitForChild("VectorForge"):WaitForChild("SpectralLinearAlgebra"))
 
local Solution = LinearAlgebra.Solve({{2, 1}, {1, 3}}, {5, 10})
-- {1, 3}
```
 
Also in here: QR, Cholesky, SVD (`Rank` uses the same cutoff), symmetric eigen, conjugate gradient, least squares.
 
### BayesianStateEstimation
 
`new` gives you an EKF, `UKF.new` gives you a UKF. You pass in the transition and measurement functions plus the noise matrices. Jacobians are finite differences by default; set `JacobianMethod = "automatic"` to use autodiff instead. There's also measurement gating (throw out observations that are way off) and `FuseEstimates`.
 
```lua
local Bayesian = require(ReplicatedStorage:WaitForChild("VectorForge"):WaitForChild("BayesianStateEstimation"))
 
local Filter = Bayesian.new({
    InitialState = {0},
    InitialCovariance = {{1}},
    Transition = function(State) return {State[1]} end,
    Measurement = function(State) return {State[1]} end,
    MeasurementNoise = {{0.01}},
})
Filter:Update({10})
local Estimate = Filter:GetEstimate()
-- Estimate.State[1] ends up close to 10
```
 
### DifferentialPathGeometry
 
`Curve.new` builds a piecewise Hermite curve from points (tangents are estimated if you don't give any). You can evaluate it and its derivatives, get curvature and torsion, measure arc length, sample by arc length, or find the closest point. It also does parallel-transport frames, which don't flip at inflection points the way Frenet frames do. `Bezier`, `CatmullRom` and `BSpline` share the same interface.
 
```lua
local PathGeometry = require(ReplicatedStorage:WaitForChild("VectorForge"):WaitForChild("DifferentialPathGeometry"))
 
local Path = PathGeometry.new({Vector3.new(0, 0, 0), Vector3.new(1, 1, 0), Vector3.new(2, 0, 0)})
local Length = Path:ArcLength()
local Midpoint = Path:Evaluate(0.5)
-- Length a bit over 2, Midpoint near (1, 1, 0)
```
 
### AutomaticDifferentiation
 
Forward-mode, dual numbers. You get `Derivative`, `Gradient`, `Jacobian` and `Hessian`. One thing that will bite you: inside a function you're differentiating, use the module's own `Sin`, `Cos`, `Exp` etc., not `math.*`. The built-in math functions throw away the derivative.
 
```lua
local AD = require(ReplicatedStorage:WaitForChild("VectorForge"):WaitForChild("AutomaticDifferentiation"))
 
local Slope = AD.Derivative(function(X) return X * X end, 3)
-- 6
```
 
### RigidBodyDynamics
 
A `Body` holds mass, inertia, position, orientation and velocities. Inertia can be a `Vector3` of principal moments or a symmetric 3x3 matrix. Apply a force at a world-space point and the torque comes along for free. `Step(dt)` integrates it. Gravity defaults to `workspace.Gravity` and you can override it per body.
 
```lua
local RigidBody = require(ReplicatedStorage:WaitForChild("VectorForge"):WaitForChild("RigidBodyDynamics"))
 
local Body = RigidBody.new({
    Mass = 2,
    Position = Vector3.new(0, 10, 0),
    Gravity = Vector3.new(0, -196.2, 0),
})
local State = Body:Step(1 / 60)
-- State.Position.Y is a little under 10
```
 
### NumericalOptimization
 
Four minimizers: `GradientDescent`, `Newton`, `BFGS`, `LevenbergMarquardt`. Each returns the point and a report with a `Converged` flag. Gradients come from autodiff unless you pass your own. If autodiff can't handle your function, Newton falls back to a finite-difference Hessian, and the line search backs off when it hits NaN or infinity instead of giving up.
 
```lua
local Optimization = require(ReplicatedStorage:WaitForChild("VectorForge"):WaitForChild("NumericalOptimization"))
 
local Point, Report = Optimization.Newton(function(P)
    return (P[1] - 1) ^ 2 + (P[2] - 2) ^ 2
end, {0, 0})
-- Report.Converged == true, Point ~ {1, 2}
```
 
### TrajectoryPlanning
 
Scalar motion profiles. `Quintic` matches position, velocity and acceleration at both ends. `Trapezoidal` and `SCurve` move you a given distance within velocity, acceleration and jerk limits. `TimeParameterize` puts speeds and timestamps on samples along an arc-length path, including the two-sample case.
 
```lua
local Trajectory = require(ReplicatedStorage:WaitForChild("VectorForge"):WaitForChild("TrajectoryPlanning"))
 
local Profile = Trajectory.Trapezoidal(10, 2, 1)
local Position, Velocity = Profile:Evaluate(3)
-- Position 4, Velocity 2: two seconds speeding up, then cruising
```
 
---
 
## The experimental stuff
 
Next to the core there are 15 domain folders, each with `analysis/`, `models/` and `solvers/`, plus a small `VectorForgeShared/` with seven utilities. That's 330 extension modules, and I want to be upfront about them: most are starting points, not finished solvers. You'll still need to pick your own discretization, boundary conditions and units. [DOMAIN-IMPLEMENTATION-STATUS.md](docs/DOMAIN-IMPLEMENTATION-STATUS.md) tracks what's actually been checked.
 
Domains: fluid dynamics, control systems, finite elements, signal processing, tensor calculus, differential equations, computational geometry, optimization, quantum mechanics, thermodynamics, electromagnetics, orbital mechanics, rigid-body physics, continuum mechanics, stochastic processes.
 
The extensions are optional and the core doesn't need them. If you do use them, they get core modules through `CoreRegistry`, which won't guess paths, so register what you have at startup:
 
```lua
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local VectorForge = ReplicatedStorage:WaitForChild("VectorForge")
local CoreRegistry = require(ReplicatedStorage:WaitForChild("VectorForgeShared"):WaitForChild("CoreRegistry"))
 
CoreRegistry.Configure({
    SpectralLinearAlgebra = require(VectorForge:WaitForChild("SpectralLinearAlgebra")),
    AutomaticDifferentiation = require(VectorForge:WaitForChild("AutomaticDifferentiation")),
    BayesianStateEstimation = require(VectorForge:WaitForChild("BayesianStateEstimation")),
})
 
local LinearAlgebraCore = CoreRegistry.Require("SpectralLinearAlgebra")
```
 
Only register modules you actually have. If something isn't registered, `Require` errors out loudly. Also keep exactly one `VectorForgeShared` folder so everything resolves to the same instance.
 
![How VectorForge works: computation flow and module overview](docs/assets/how-vectorforge-works.png)
 
---
 
## Other folders
 
- `examples/server/`: five standalone demos (pose interpolation, path following, Kalman tracking, least-squares regression, and one that uses everything together). Good for learning, not for pasting into a live game.
- `experiments/`: exploration scripts. The orbit stuff is simple Newtonian, and the Kalman visualization is a smoothing demo, not a full EKF.
- `simulations/`: `TwoBodyOrbit.lua` (SI units) and `DampedOscillator.lua`, both RK4. No drag, no extra bodies, no relativity. Not a physics engine.
- `visualizations/`: `TrajectoryRenderer` and `VectorFieldRenderer` draw results in a scene with anchored, non-collidable parts. Destroy the returned model when you're done, and don't throw thousands of samples at it.
- `datasets/`: constants, rounded planetary values (reference only, not precision ephemerides), and a small synthetic 2D observation sequence.
- `benchmarks/`: workload scripts. Some still need adapters, and there are no real benchmark results yet. See [docs/BENCHMARKING.md](docs/BENCHMARKING.md).
- `research/` and `computational-research/`: notes and standalone Lua 5.4 scripts. The scripts need porting before they run in Roblox.
 
## Tests
 
Studio tests: put the modules in `ReplicatedStorage/VectorForge`, drop the test runner in `ServerScriptService`, hit Play and read the Output window. Details in [tests/README.md](tests/README.md). Passing doesn't mean everything is correct, it just means nothing obvious broke.
 
The module tree itself is checked by:
 
```bash
python tools/validate.py --luau-compile /path/to/luau-compile
```
 
It counts modules (345 total), checks for duplicates, verifies require chains against the Rojo tree, and with `--luau-compile` it compiles everything and runs `tests/core_regressions.luau`. CI runs it on every push to `main` and every PR.
 
The regression tests exist because these things actually broke once: the EKF measurement residual, time parameterization with two samples, the SVD rank cutoff at large scales, Newton's finite-difference Hessian fallback, and line-search backtracking on non-finite points. If you fix a core bug, add a case that fails before and passes after.
 
## Performance
 
Matrix ops allocate tables, so doing them inside a hot loop adds up. Reuse factorizations (`LUFactor` + `SolveMultiple`) and preallocated buffers where you can, and keep heavy calculations on the server if clients only need results.
 
I haven't benchmarked this properly yet, so measure on your own workload instead of trusting a guess from me.
 
## Known gaps
 
- No numerical integration methods in the core yet (in progress).
- API docs are incomplete.
- Most extension modules haven't been validated.
- Benchmarks are missing.
 
## Repo layout
 
```text
VectorForge/
├── src/VectorForge/        8 core modules
├── VectorForgeShared/      7 shared utilities
├── <15 domain folders>/    330 extension modules
├── examples/               Studio demos
├── experiments/            exploratory scripts
├── simulations/            standalone numerical models
├── visualizations/         3D rendering helpers
├── datasets/               constants and sample inputs
├── benchmarks/             workload scripts
├── research/               math notes
├── computational-research/ standalone Lua 5.4 scripts
├── tests/                  Studio tests and core regressions
├── tools/                  validation tooling
├── docs/                   API, architecture, math references
├── default.project.json    Rojo project
├── CHANGELOG.md
├── CONTRIBUTING.md
└── LICENSE
```
 
## More docs
 
[API](docs/API.md) · [Architecture](docs/ARCHITECTURE.md) · [Mathematics](docs/MATHEMATICS.md) · [Numerical validation](docs/NUMERICAL_VALIDATION.md) · [Benchmarking](docs/BENCHMARKING.md) · [Design decisions](docs/DESIGN_DECISIONS.md) · [Glossary](docs/GLOSSARY.md)
 
## Contributing
 
Found a bug? Open an issue with the module name, a small snippet that reproduces it, what you expected, what happened, and any Output errors from Studio. Read [CONTRIBUTING.md](CONTRIBUTING.md) before sending a PR.
 
## License
 
MIT. See [LICENSE](LICENSE).
 
