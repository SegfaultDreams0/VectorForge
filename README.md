<div align="center">

# VectorForge

<img width="2048" height="280" alt="github jan banner" src="https://github.com/SegfaultDreams0/VectorForge/blob/main/docs/assets/vectorforge-banner.png" />

### Advanced Computational Mathematics for Roblox Luau

**English** · [简体中文](docs/readme/README_zh.md) · [日本語](docs/readme/README_ja.md) ·
[한국어](docs/readme/README_ko.md) · [Tiếng Việt](docs/readme/README_vi.md) · [ไทย](docs/readme/README_th.md) ·
[العربية](docs/readme/README_ar.md) · [Darija](docs/readme/README_darija.md)

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow?style=flat-square)](LICENSE)
[![Language: Luau](https://img.shields.io/badge/Language-Luau-blue?style=flat-square)](https://luau.org/)
[![Validate modules](https://github.com/SegfaultDreams0/VectorForge/actions/workflows/validate.yml/badge.svg)](https://github.com/SegfaultDreams0/VectorForge/actions/workflows/validate.yml)

</div>

VectorForge is a computational mathematics library for Roblox Luau. The core is twelve modules in
`src/VectorForge/`: rotations and poses, linear algebra, state estimation, curve geometry, automatic
differentiation, rigid-body dynamics, optimization, trajectory planning, and numerical integration. Around that core sits a larger
experimental layer of 330 modules across fifteen scientific domains, sharing seven utility modules in
`VectorForgeShared/`.

The project is experimental. Core APIs can still change, and the extension modules are research scaffolding
rather than validated solvers, so check a module's assumptions and units before trusting it in a live
experience.

## Quick Start

### Rojo

```bash
rojo build default.project.json -o VectorForge.rbxlx
```

The project file maps `src/VectorForge` to `ReplicatedStorage/VectorForge`, `VectorForgeShared/` to
`ReplicatedStorage/VectorForgeShared`, and the fifteen domain folders under
`ReplicatedStorage/VectorForgeDomains` with PascalCase names, matching the paths the modules require at
runtime.

### Manual install

Copy the ModuleScripts from `src/VectorForge/` into a `VectorForge` folder in `ReplicatedStorage`, and the
contents of `VectorForgeShared/` into `ReplicatedStorage/VectorForgeShared`, keeping the original names. The
domain folders are optional; if you use them, place each under
`ReplicatedStorage/VectorForgeDomains/<PascalCaseDomain>` with its `analysis/`, `models/`, and `solvers/`
subfolders intact.

### First call

```lua
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lie = require(ReplicatedStorage:WaitForChild("VectorForge"):WaitForChild("LieGroupKinematics"))

local Rotation = Lie.Quaternion.Exp(Vector3.new(0, 0, math.pi / 2))
local Rotated = Lie.Quaternion.Rotate(Rotation, Vector3.new(1, 0, 0))
-- Rotated is (0, 1, 0), up to floating-point error
```

Every module is loaded the same way, by name from the `VectorForge` folder. The [API reference](docs/API.md)
lists the operations, parameters, and return values.

---

## Core Modules

| Module | What it does |
|---|---|
| `LieGroupKinematics` | Quaternions, SO(3)/SE(3) poses, exp/log maps, slerp |
| `SpectralLinearAlgebra` | Dense and sparse linear algebra: LU, QR, Cholesky, SVD, eigen, iterative solvers |
| `BayesianStateEstimation` | EKF and UKF state estimation with measurement gating |
| `DifferentialPathGeometry` | Hermite, Bezier, Catmull-Rom, and B-spline curves with arc-length tools |
| `AutomaticDifferentiation` | Forward-mode dual numbers; derivatives, gradients, Jacobians, Hessians |
| `RigidBodyDynamics` | Rigid bodies with forces, torques, impulses, and quaternion orientation |
| `NumericalOptimization` | Gradient descent, Newton, BFGS, and Levenberg-Marquardt minimizers |
| `TrajectoryPlanning` | Quintic, trapezoidal, and S-curve motion profiles; path time parameterization |
| `NumericalIntegration` | RK4 and adaptive Dormand-Prince RK45 ODE stepping for flat-array states |
| `FourierAnalysis` | Radix-2 FFT and direct DFT transforms, magnitude and phase spectra, Hann, Hamming, and Blackman windows |
| `ControlTheory` | LQR gains by Riccati sign iteration, controllability checks, PID stepping |
| `ProbabilityDistributions` | Normal, uniform, exponential, Poisson, and binomial densities, CDFs, and quantiles |

Most modules stand alone. The exceptions are `BayesianStateEstimation` and `NumericalOptimization`, which
build on `SpectralLinearAlgebra` and `AutomaticDifferentiation`, and `RigidBodyDynamics`, which uses
`SpectralLinearAlgebra` for inertia solves and `LieGroupKinematics` for orientation. Copy those dependencies
along when installing a single module by hand; the Rojo project already maps everything.

### LieGroupKinematics

Rotations are unit quaternions stored as plain `{W, X, Y, Z}` tables. A pose pairs a rotation with a
translation, and the module covers the usual SO(3) and SE(3) work: composition, inverse, point and vector
transforms, exp/log maps between twists and poses, slerp, and conversion to and from `CFrame`.

```lua
local Lie = require(ReplicatedStorage:WaitForChild("VectorForge"):WaitForChild("LieGroupKinematics"))

local Turn = Lie.Quaternion.Exp(Vector3.new(0, 0, math.pi / 2))
local Pose = Lie.Pose.New(Turn, Vector3.new(2, 0, 0))
local Point = Lie.Pose.TransformPoint(Pose, Vector3.new(1, 0, 0))
-- Point is (2, 1, 0): rotated a quarter turn about Z, then translated
```

### SpectralLinearAlgebra

Matrices are arrays of row arrays, vectors are flat arrays. `Solve` runs an LU factorization with partial
pivoting and returns `nil` plus a message for a singular matrix instead of throwing, which makes it easy to
branch on failure. The module also has QR, Cholesky, SVD with a rank cutoff shared by `Rank`, symmetric eigen
decomposition, conjugate gradient variants, least squares, and a sparse matrix type.

```lua
local LinearAlgebra = require(ReplicatedStorage:WaitForChild("VectorForge"):WaitForChild("SpectralLinearAlgebra"))

local Solution = LinearAlgebra.Solve({{2, 1}, {1, 3}}, {5, 10})
-- Solution is {1, 3}
```

### BayesianStateEstimation

Two filters share one configuration shape: `new` builds an extended Kalman filter and `UKF.new` an unscented
one. You supply transition and measurement callbacks plus noise covariances; Jacobians come from finite
differences by default, or from `AutomaticDifferentiation` with `JacobianMethod = "automatic"`. Updates are
gated, so a wild observation is rejected instead of dragging the estimate with it, and `FuseEstimates`
combines independent estimates.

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
-- Estimate.State[1] is close to 10; the measurement pulled it there
```

### DifferentialPathGeometry

`Curve.new` builds a piecewise Hermite curve from points, deriving tangents by finite differences when you do
not supply them. On top of evaluation and derivatives it provides curvature, torsion, arc length by numerical
integration, arc-length sampling, parallel-transport frames (which avoid the flips Frenet frames make at
inflection points), and closest-point lookup. `Bezier`, `CatmullRom`, and `BSpline` constructors build the
same curve interface from control points.

```lua
local PathGeometry = require(ReplicatedStorage:WaitForChild("VectorForge"):WaitForChild("DifferentialPathGeometry"))

local Path = PathGeometry.new({Vector3.new(0, 0, 0), Vector3.new(1, 1, 0), Vector3.new(2, 0, 0)})
local Length = Path:ArcLength()
local Midpoint = Path:Evaluate(0.5)
-- Length is a little over 2; Midpoint sits near (1, 1, 0)
```

### AutomaticDifferentiation

Forward-mode differentiation with dual numbers: each value carries its derivative through overloaded
arithmetic, so a function written with dual-compatible operations yields exact derivatives in one pass.
`Derivative`, `Gradient`, `Jacobian`, and `Hessian` wrap that up for scalar and vector functions. Inside a
differentiated function, use the module's `Sin`, `Cos`, `Exp`, and friends instead of `math.*`, which would
drop the derivative part.

```lua
local AD = require(ReplicatedStorage:WaitForChild("VectorForge"):WaitForChild("AutomaticDifferentiation"))

local Slope = AD.Derivative(function(X) return X * X end, 3)
-- Slope is 6
```

### RigidBodyDynamics

A `Body` holds mass, an inertia tensor (a `Vector3` of principal moments or a symmetric 3x3 matrix), position,
quaternion orientation, and linear and angular velocity. `ApplyForce` at a world point also accumulates the
resulting torque; `Step(DeltaTime)` integrates velocity and position, solves for angular acceleration through
the world inertia, and advances orientation with a quaternion exponential increment. Gravity defaults to
`workspace.Gravity` and can be overridden per body.

```lua
local RigidBody = require(ReplicatedStorage:WaitForChild("VectorForge"):WaitForChild("RigidBodyDynamics"))

local Body = RigidBody.new({
    Mass = 2,
    Position = Vector3.new(0, 10, 0),
    Gravity = Vector3.new(0, -196.2, 0),
})
local State = Body:Step(1 / 60)
-- State.Position.Y is below 10; gravity pulled the body down for one step
```

### NumericalOptimization

Four minimizers over array points: `GradientDescent`, `Newton`, `BFGS`, and `LevenbergMarquardt`. Each takes
an objective function and returns the point plus a report table with a `Converged` flag. Gradients come from
`AutomaticDifferentiation` unless you pass your own; when AD cannot evaluate an objective, Newton falls back
to a finite-difference Hessian, and the line search backtracks instead of aborting when a trial point
evaluates to NaN or infinity.

```lua
local Optimization = require(ReplicatedStorage:WaitForChild("VectorForge"):WaitForChild("NumericalOptimization"))

local Point, Report = Optimization.Newton(function(P)
    return (P[1] - 1) ^ 2 + (P[2] - 2) ^ 2
end, {0, 0})
-- Report.Converged is true and Point is close to {1, 2}
```

### TrajectoryPlanning

Scalar motion profiles first: `Quintic` matches position, velocity, and acceleration at both ends,
`Trapezoidal` and `SCurve` move a distance under velocity, acceleration, and jerk limits. `TimeParameterize`
then assigns speeds and times to samples along an arc-length path, including the two-sample case, where the
duration comes from the triangular or trapezoidal profile directly.

```lua
local Trajectory = require(ReplicatedStorage:WaitForChild("VectorForge"):WaitForChild("TrajectoryPlanning"))

local Profile = Trajectory.Trapezoidal(10, 2, 1)
local Position, Velocity = Profile:Evaluate(3)
-- Position is 4 and Velocity is 2: two seconds accelerating, then cruising
```

### NumericalIntegration

ODE stepping for flat-array states, the same shape `BayesianStateEstimation` uses. `StepRK4` takes one fixed step. `Integrate` runs to an end time and adapts its step to a tolerance (Dormand-Prince RK45), which is the one to reach for unless your step size is already fixed by a physics tick. It returns the final state plus a report with step and rejection counts, or `nil` plus a message when it runs out of steps or the step underflows, so check for `nil` before reading the state. Both methods are explicit: on a stiff system (fast decay next to slow motion, like a spring with stiffness in the thousands) RK45 stays correct but takes many small steps. There is no implicit solver yet.

```lua
local Integration = require(ReplicatedStorage:WaitForChild("VectorForge"):WaitForChild("NumericalIntegration"))

local State = Integration.Integrate(function(Time, Y)
    return {Y[2], -Y[1]}
end, 0, 2 * math.pi, {1, 0}, {Tolerance = 1e-9})
-- State is {1, 0} again after one full period, within the tolerance
```

### FourierAnalysis

Frequency-domain transforms for flat-array signals. `Transform` takes the real and imaginary parts as two arrays and returns the spectrum the same way; lengths that are powers of two take a radix-2 FFT, other lengths take a direct DFT, so a length-6 signal works and costs O(N^2). `InverseTransform` returns the original signal, scaled so the round trip lands back on the input. Bin 1 is the mean. For a frequency that falls between bins, multiply by `Window("Hann", N)` first or the energy smears across the spectrum. There is no real-input shortcut yet: a real signal passes a zero imaginary array.

```lua
local Fourier = require(ReplicatedStorage:WaitForChild("VectorForge"):WaitForChild("FourierAnalysis"))

local Real = {}
local Imaginary = {}
for Index = 1, 8 do
    Real[Index] = math.cos(2 * math.pi * (Index - 1) / 8)
    Imaginary[Index] = 0
end
local Magnitudes = Fourier.MagnitudeSpectrum(Real, Imaginary)
-- Magnitudes[2] and Magnitudes[8] are 4, the rest are 0: one cosine, two bins
```

[your sentence here]

The regression cases run in CI with the rest of the core: cosine bins, Parseval, round trip, the direct path at length 6 and 499, extreme magnitude scales, phase range, windows, and failure paths.

### ControlTheory

Feedback gains for linear systems in the same matrix shape `SpectralLinearAlgebra` uses. `LQR(A, B, Q, R)` returns the gain `K` for `u = -Kx`, the Riccati solution, and a report with the iteration count and equation residual. It solves the continuous algebraic Riccati equation by matrix sign iteration, which needs no first stabilizing gain to start from; a pair that cannot be stabilized returns `nil` plus a message instead of a gain that only looks right. `IsControllable` checks the rank of the controllability matrix when a refusal needs explaining. `PIDStep` carries the integral and previous error in a state table from `NewPIDState`, and `IntegralLimit` in the gains clamps windup. There is no discrete-time LQR or pole placement yet.

```lua
local Control = require(ReplicatedStorage:WaitForChild("VectorForge"):WaitForChild("ControlTheory"))

local Gain = Control.LQR({{0, 1}, {0, 0}}, {{0}, {1}}, {{1, 0}, {0, 1}}, {{1}})
-- Gain is {{1, 1.732050808}}: the double integrator settles with poles at -0.866 +/- 0.5i
```

[your sentence here]

The regression cases run in CI with the rest of the core: LQR gains against the known double-integrator and scalar solutions, the unstabilizable refusal, controllability rank, and PID stepping with the integral clamp.

### ProbabilityDistributions

Densities, cumulative probabilities, and quantiles for the five distributions game code reaches for most. Normal, uniform, and exponential carry `Pdf`, `Cdf`, and `Quantile` functions; Poisson and binomial carry `Pmf` and `Cdf`. The normal CDF runs through the regularized incomplete gamma function, the same machinery the Poisson CDF uses, and binomial CDFs run through the regularized incomplete beta function, so the tails stay accurate where a polynomial approximation would drift. Quantiles double as inverse-transform samplers: feed one a uniform random number and the result follows the distribution. There is no seeded sampler and no beta or gamma distribution yet.

```lua
local Probability = require(ReplicatedStorage:WaitForChild("VectorForge"):WaitForChild("ProbabilityDistributions"))

local Critical = Probability.NormalQuantile(0.975)
-- Critical is 1.959963985: the two-sided 95 percent point
```

[your sentence here]

The regression cases run in CI with the rest of the core: known densities and quantiles, Poisson and binomial probability sums, CDFs against the PMF sums, and failure paths.

---

## Scientific Extensions

Alongside the core there is a separate extension layer at the repository root: fifteen domain folders, each
with `analysis/`, `models/`, and `solvers/` subfolders plus two support modules, for 330 modules in total.
They are not part of `src/VectorForge/` and the core installs without them.

| Domain folder | Covers |
|---|---|
| `fluid-dynamics/` | Flow models, momentum equations, transport |
| `control-systems/` | State-space models, feedback, observers, stability |
| `finite-element-methods/` | Element formulations, quadrature, assembly |
| `signal-processing/` | Discrete transforms, filtering, convolution, sampling |
| `tensor-calculus/` | Tensor storage, contractions, metrics |
| `differential-equations/` | Initial-value integration, boundary-value problems |
| `computational-geometry/` | Parametric curves, geometric predicates, mesh concepts |
| `optimization-methods/` | Gradient methods, line searches, least-squares objectives |
| `quantum-mechanics/` | Wavefunction representations, probability density |
| `thermodynamics/` | Equations of state, thermal properties, energy |
| `electromagnetics/` | Fields, Lorentz force, constants, field sampling |
| `orbital-mechanics/` | Two-body motion, orbital parameters |
| `rigid-body-physics/` | Inertia, angular momentum, contact settings |
| `continuum-mechanics/` | Strain measures, constitutive model foundations |
| `stochastic-processes/` | Random processes, stochastic stepping, distributions |

Domain modules load shared helpers from `VectorForgeShared` and reach core modules through
`VectorForgeShared/CoreRegistry.lua`, which a bootstrap script fills with the actual core instances; the
registry never guesses paths. Use one shared folder named `VectorForgeShared` so every module resolves the
same instance.

The shared layer is small on purpose:

| Module | Responsibility |
|---|---|
| `Constants.lua` | Shared physical and mathematical constants |
| `CoreRegistry.lua` | Explicit registration and lookup of core modules |
| `EquationCatalog.lua` | Governing equations kept as references |
| `LinearAlgebra.lua` | Basic row-array matrix operations |
| `NumericalGuards.lua` | Finite-value checks, clamping, safe division |
| `NumericalKernels.lua` | Low-level numerical kernels |
| `SimulationClock.lua` | Fixed-step simulation timing |

Registering core modules for the extension layer looks like this:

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

Register only modules that exist in the project and whose public APIs you have checked; `Require` errors on
anything unregistered instead of guessing a path.

Treat the extensions as scaffolding. Some modules are reusable routines; others are foundations that still
need a discretization, boundary conditions, and units chosen for a specific problem.
[docs/DOMAIN-IMPLEMENTATION-STATUS.md](docs/DOMAIN-IMPLEMENTATION-STATUS.md) tracks what has and has not been
validated.

![How VectorForge works — computation flow and module overview](docs/assets/How-VectorForge-Fits-Together.png)

## Examples and Supporting Folders

`examples/server/` holds five standalone demos:

| Example | Shows |
|---|---|
| `PoseInterpolation.lua` | Interpolation between rigid-body poses |
| `DifferentialPath.lua` | Curve sampling and movement along a geometric path |
| `BayesianMotionTracking.lua` | Estimation from noisy position observations |
| `LeastSquaresRegression.lua` | Polynomial fitting with the linear algebra core |
| `IntegrationDemo.lua` | The expanded module set working together |

Each demo is meant to be read on its own as a starting point, not copied as production code.

`examples/experiments/` is exploratory: celestial mechanics and orbital simulation use simplified Newtonian models (not
general relativity), the Kalman visualization is a smoothing demo rather than a complete EKF, and the
trajectory and numerical stability labs compare approaches rather than simulate production physics.

`examples/simulations/` keeps two small time-stepped models that run without a Roblox scene: `TwoBodyOrbit.lua`
(relative motion under Newtonian gravity) and `DampedOscillator.lua` (mass on a linear spring with viscous
damping). Both step with fourth-order Runge-Kutta and take the initial state and time step from the caller.
The orbit script works in SI units — metres, metres per second, seconds, and cubic metres per second squared
for the gravitational parameter; the oscillator uses metres, kilograms, seconds, newtons per metre, and
newton-seconds per metre. Neither accounts for extra bodies, drag, collisions, or relativistic effects, and
neither is a production physics engine.

`datasets/` separates reference data from algorithms so demonstrations share the same inputs: physical
constants in SI units, rounded planetary values (reference data, not precision ephemerides), and a short
synthetic sequence of timestamped 2D observations. If you add data, state its units and whether it is
measured, synthetic, or approximate.

`examples/visualizations/` turns numbers into something inspectable: `TrajectoryRenderer` connects `Vector3` points
with anchored segments and `VectorFieldRenderer` draws vector samples as direction indicators. Both build a
`Model` under the parent you pass, with anchored non-collidable parts; destroy the returned model when
finished, and keep sample counts reasonable because part counts get expensive under replication.

`benchmarks/` contains workload scripts for matrix computation, optimization, differential geometry, and state
estimation. Some still need adapters connecting their workload callbacks to the verified public APIs, and no
comprehensive benchmark results exist yet; see [docs/BENCHMARKING.md](docs/BENCHMARKING.md).

`docs/research/` holds mathematical notes on Lie groups, numerical stability, and state estimation.
`examples/advanced/` is a separate set of standalone Lua 5.4 scripts; they do not
run in Roblox without porting.

## Testing and Validation

The Studio test scripts cover quaternion operations, matrix decompositions, linear solves, eigen calculations,
optimization, EKF operations, curve properties, arc length, trajectory boundary conditions, automatic
differentiation, and rigid-body dynamics. To run them, install the modules in `ReplicatedStorage/VectorForge`,
place the test runner in `ServerScriptService`, start a Play session, and read the Output window. See
[tests/README.md](tests/README.md) — note that a green Studio run is a regression check, not a proof of
numerical correctness.

The module tree itself is checked by `tools/validate.py`:

```bash
python tools/validate.py --luau-compile /path/to/luau-compile
```

It counts modules per area (349 in total), rejects duplicate names and duplicate normalized bodies, resolves
require chains against the Rojo project tree, and, when `--luau-compile` is given, compiles every module and
runs the core regression cases in `tests/core_regressions.luau` with the `luau` binary next to the compiler.
It exits non-zero when any check fails, and the same command runs in CI on pushes to `main` and on pull
requests.

The regression cases pin down behavior that has broken before: the EKF measurement residual, two-sample time
parameterization, the SVD rank cutoff at large scale, Newton's finite-difference Hessian fallback,
line-search backtracking past non-finite trial points, and numerical integration over decay, harmonic,
tiny-interval, and failure-path cases. New core fixes are expected to add a case here that
fails without the fix.

## Performance Notes

Matrix operations allocate tables, so hot loops should reuse factorizations (`LUFactor` with `SolveMultiple`)
and preallocated buffers where the API allows it. Solver tolerances and iteration limits trade accuracy
against frame time; profile with representative workloads in Studio before tuning them, and keep authoritative
calculations on the server when clients only need the results. The library has not been comprehensively
benchmarked.

## Repository Structure

```text
VectorForge/
├── src/VectorForge/        12 core modules
├── VectorForgeShared/      7 shared utility modules
├── <15 domain folders>/    330 extension modules (analysis/, models/, solvers/)
├── examples/               Studio demonstrations
├── experiments/            exploratory visualizations
├── simulations/            standalone numerical models
├── visualizations/         3D rendering helpers
├── datasets/               reference constants and sample inputs
├── benchmarks/             workload scripts
├── research/               mathematical notes
├── computational-research/ standalone Lua 5.4 scripts
├── tests/                  Studio tests and core regressions
├── tools/                  validation and regression tooling
├── docs/                   API, architecture, and mathematics references
├── default.project.json    Rojo project
├── CHANGELOG.md
├── CONTRIBUTING.md
└── LICENSE
```

## Status

VectorForge is experimental and not production-ready; APIs, numerical behavior, and performance
characteristics may change. Modules can be used individually — `BayesianStateEstimation` and
`NumericalOptimization` need `SpectralLinearAlgebra` and `AutomaticDifferentiation`, `RigidBodyDynamics` needs
`SpectralLinearAlgebra` and `LieGroupKinematics`, and the rest stand alone. Work in progress includes
numerical integration methods for the core, more automated tests, and broader API documentation.
[docs/DOMAIN-IMPLEMENTATION-STATUS.md](docs/DOMAIN-IMPLEMENTATION-STATUS.md) has the detailed picture.

## Documentation

- [API Reference](docs/API.md) — operations, parameters, and return values
- [Architecture](docs/ARCHITECTURE.md) — module organization and design
- [Mathematics](docs/MATHEMATICS.md) — concepts and foundations
- [Numerical Validation](docs/NUMERICAL_VALIDATION.md) — validation strategies and tolerance selection
- [Benchmarking](docs/BENCHMARKING.md) — methodology and reproducibility
- [Design Decisions](docs/DESIGN_DECISIONS.md) — principles and recorded decisions
- [Glossary](docs/GLOSSARY.md) — terminology used across the project
- [Simulations](examples/simulations/README.md), [Datasets](datasets/README.md), [Visualizations](examples/visualizations/README.md) — per-folder setup and limitations

## Contributing

Bug reports and technical feedback are welcome. Include the affected module, a minimal reproducible example,
the expected mathematical behavior, what actually happened, and any Roblox Studio Output errors. See
[CONTRIBUTING.md](CONTRIBUTING.md) before submitting a pull request.

## License

VectorForge is distributed under the MIT License. See [LICENSE](LICENSE) for the complete text.
