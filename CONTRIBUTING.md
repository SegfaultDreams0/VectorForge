# Contributing

Thank you for your interest in VectorForge. Reproducible bug reports, documentation improvements, tests, and carefully scoped contributions are welcome.

## Before contributing

- Read the README and relevant documents in `docs/`.
- Check whether the issue has already been reported.
- Keep changes focused.
- Do not claim numerical guarantees that have not been tested.

## Development setup

The toolchain is pinned in `aftman.toml` (Rojo, Luau, StyLua, Selene):

```bash
aftman install
rojo build default.project.json
python tools/validate.py --luau-compile /path/to/luau-compile
```

`tools/validate.py` counts the modules, rejects duplicate names and bodies, resolves require chains against the Rojo tree, and compiles every module. It must pass before a pull request is opened; CI runs the same check. Studio runtime behaviour still needs a Play session check, since static validation cannot prove in-Studio behaviour.

## Commit style

- One change per commit, with a short `type(scope): summary` message, for example `fix(trajectory): support two-sample time parameterization`.
- The matching README or CHANGELOG line goes in the same commit as its change.
- A mathematical fix needs a regression test that fails before the fix and passes after it.
- Format changed Luau files with StyLua and check them with Selene.

## Bug reports

Include the Roblox Studio version, module and function, minimal reproducible input, expected result, actual result, and relevant Output errors or numerical values. For numerical issues, include tolerances and explain how the expected value was obtained.

## Pull requests

- Explain the problem being solved.
- Describe the mathematical approach.
- Include deterministic tests for new behaviour.
- Add or update examples when public usage changes.
- Update API documentation and changelog entries.
- Avoid unrelated refactoring.
- Work on a branch and open a pull request against `main`; the maintainer reviews and merges. Do not push directly to `main`.
- Keep the pull request description short: summary, changes, and the tests actually run.

## Numerical implementation guidelines

- State matrix dimensions and preconditions clearly.
- Prefer stable numerical methods.
- Handle singular and degenerate inputs deliberately.
- Use tolerances appropriate to the problem scale.
- Test residuals, reconstruction error, orthogonality, and boundary conditions where relevant.
- Avoid expensive work in per-frame loops when results can be cached.

## Style

Use clear Luau names and consistent formatting. Keep mathematical responsibilities separate from Roblox presentation code. Avoid unnecessary dependencies.

## Project direction

VectorForge is not yet a finished product. Contributions should improve correctness, clarity, usability, or test coverage without overstating project maturity.
