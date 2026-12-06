--!strict

local function Run(Registry: { [string]: any })
    local Failures = 0

    local function Check(Name: string, Condition: boolean, Detail: string?)
        if Condition then
            print("PASS " .. Name)
        else
            Failures += 1
            print("FAIL " .. Name .. (Detail and (" -- " .. Detail) or ""))
        end
    end

    local function Case(Name: string, Body: () -> ())
        local Success, Error = pcall(Body)
        if not Success then
            Failures += 1
            print("FAIL " .. Name .. " -- error: " .. tostring(Error))
        end
    end

    Case("ekf measurement residual", function()
        local Filter = Registry.BayesianStateEstimation.new({
            InitialState = {0},
            InitialCovariance = {{1}},
            Transition = function(State: { number })
                return {State[1]}
            end,
            Measurement = function(State: { number })
                return {State[1]}
            end,
            MeasurementNoise = {{0.01}},
            ResidualFunction = function()
                return {0}
            end,
            MeasurementResidualFunction = function(Observation: { number }, Predicted: { number })
                return {Observation[1] - Predicted[1]}
            end,
        })
        local Accepted = Filter:Update({10})
        Check("ekf measurement residual", Accepted == true and Filter.State[1] > 9, "state=" .. tostring(Filter.State[1]))
    end)

    Case("trajectory two-sample time parameterization", function()
        local Path = {}
        function Path:ArcLength()
            return 10
        end
        function Path:ParameterAtArcLength(Distance: number)
            return Distance / 10
        end
        function Path:Evaluate(Parameter: number)
            return Vector3.new(10 * Parameter, 0, 0)
        end
        function Path:Derivative(_Parameter: number, _Order: number)
            return Vector3.new(1, 0, 0)
        end
        local Trapezoidal = Registry.TrajectoryPlanning.TimeParameterize(Path, 2, 1, 2)
        Check(
            "trajectory two-sample trapezoidal duration",
            #Trapezoidal == 2 and math.abs(Trapezoidal[2].Time - 7) < 1e-9 and Trapezoidal[1].Speed == 0 and Trapezoidal[2].Speed == 0,
            "time=" .. tostring(Trapezoidal[2] and Trapezoidal[2].Time)
        )
        local Triangular = Registry.TrajectoryPlanning.TimeParameterize(Path, 10, 1, 2)
        Check(
            "trajectory two-sample triangular duration",
            #Triangular == 2 and math.abs(Triangular[2].Time - 2 * math.sqrt(10)) < 1e-9,
            "time=" .. tostring(Triangular[2] and Triangular[2].Time)
        )
        local Three = Registry.TrajectoryPlanning.TimeParameterize(Path, 2, 1, 3)
        Check(
            "trajectory three-sample behavior unchanged",
            #Three == 3 and math.abs(Three[3].Time - 10) < 1e-9 and Three[2].Speed == 2,
            "time=" .. tostring(Three[3] and Three[3].Time) .. " speed=" .. tostring(Three[2] and Three[2].Speed)
        )
    end)

    Case("svd rank threshold", function()
        local LinearAlgebra = Registry.SpectralLinearAlgebra
        local Large = {{1e8, 0}, {0, 1e-4}}
        Check("svd rank relative at large scale", LinearAlgebra.Rank(Large) == 1, "rank=" .. tostring(LinearAlgebra.Rank(Large)))
        Check("svd rank small scale unchanged", LinearAlgebra.Rank({{1, 0}, {0, 1e-12}}) == 1 and LinearAlgebra.Rank({{3, 0}, {0, 2}}) == 2)
        local U, SingularValues, V = LinearAlgebra.SVD(Large)
        local Rank = LinearAlgebra.Rank(Large)
        local Inverse = LinearAlgebra.Zeros(2, 2)
        for Index = 1, Rank do
            Inverse[Index][Index] = 1 / SingularValues[Index]
        end
        local PseudoInverse = LinearAlgebra.Multiply(LinearAlgebra.Multiply(V, Inverse), LinearAlgebra.Transpose(U))
        Check(
            "svd pseudoinverse truncation matches rank",
            math.abs(PseudoInverse[2][2]) < 1e-6 and math.abs(PseudoInverse[1][1] - 1e-8) < 1e-12,
            "pinv22=" .. tostring(PseudoInverse[2][2])
        )
    end)

    Case("newton finite-difference hessian", function()
        local Objective = function(Point: { number })
            local X, Y = Point[1], Point[2]
            local Branch = X > 0 and (X - 1) ^ 2 or (X - 1) ^ 2
            return Branch + (Y - 2) ^ 2
        end
        local Point, Report = Registry.NumericalOptimization.Newton(Objective, {0.5, 0}, {
            Gradient = function(P: { number })
                return {2 * (P[1] - 1), 2 * (P[2] - 2)}
            end,
        })
        Check(
            "newton finite-difference hessian converges",
            Report.Converged == true and math.abs(Point[1] - 1) < 1e-6 and math.abs(Point[2] - 2) < 1e-6,
            "point=" .. tostring(Point[1]) .. "," .. tostring(Point[2]) .. " converged=" .. tostring(Report.Converged)
        )
        local Rosenbrock = function(P: { number })
            return (1 - P[1]) ^ 2 + 100 * (P[2] - P[1] ^ 2) ^ 2
        end
        local RPoint, RReport = Registry.NumericalOptimization.Newton(Rosenbrock, {-1, 1})
        Check(
            "newton rosenbrock still converges",
            RReport.Converged == true and math.abs(RPoint[1] - 1) < 1e-4 and math.abs(RPoint[2] - 1) < 1e-4,
            "point=" .. tostring(RPoint[1]) .. "," .. tostring(RPoint[2]) .. " converged=" .. tostring(RReport.Converged)
        )
    end)

    Case("line search backtracks on non-finite trial", function()
        local Objective = function(Point: { number })
            local X, Y = Point[1], Point[2]
            if Y > 3 then
                return 0 / 0
            end
            return (X - 1) ^ 2 + (Y - 2) ^ 2
        end
        local Point, Report = Registry.NumericalOptimization.GradientDescent(Objective, {2.4, 0}, {Tolerance = 1e-8})
        Check(
            "line search backtracks on non-finite trial",
            Report.Converged == true and math.abs(Point[1] - 1) < 1e-5 and math.abs(Point[2] - 2) < 1e-5,
            "point=" .. tostring(Point[1]) .. "," .. tostring(Point[2]) .. " converged=" .. tostring(Report.Converged)
        )
    end)

    Case("numerical integration exponential decay", function()
        local Integration = Registry.NumericalIntegration
        local State, Report = Integration.Integrate(function(_Time: number, State: { number })
            return {-State[1]}
        end, 0, 1, {1}, {Tolerance = 1e-8})
        Check(
            "numerical integration exponential decay",
            State ~= nil and math.abs(State[1] - math.exp(-1)) < 1e-7 and Report.FinalTime == 1,
            "state=" .. tostring(State and State[1])
        )
        local Fixed = Integration.Integrate(function(_Time: number, State: { number })
            return {-State[1]}
        end, 0, 1, {1}, {Method = "RK4", StepSize = 0.01})
        Check(
            "numerical integration rk4 decay",
            Fixed ~= nil and math.abs(Fixed[1] - math.exp(-1)) < 1e-8,
            "state=" .. tostring(Fixed and Fixed[1])
        )
    end)

    Case("numerical integration harmonic period", function()
        local Integration = Registry.NumericalIntegration
        local State = Integration.Integrate(function(_Time: number, State: { number })
            return {State[2], -State[1]}
        end, 0, 2 * math.pi, {1, 0}, {Tolerance = 1e-9})
        Check(
            "numerical integration harmonic period",
            State ~= nil and math.abs(State[1] - 1) < 1e-6 and math.abs(State[2]) < 1e-6,
            "state=" .. tostring(State and State[1]) .. "," .. tostring(State and State[2])
        )
        local Logistic = Integration.Integrate(function(_Time: number, State: { number })
            return {State[1] * (1 - State[1])}
        end, 0, 2, {0.5}, {Tolerance = 1e-9})
        Check(
            "numerical integration logistic",
            Logistic ~= nil and math.abs(Logistic[1] - 1 / (1 + math.exp(-2))) < 1e-7,
            "state=" .. tostring(Logistic and Logistic[1])
        )
    end)

    Case("numerical integration tiny interval", function()
        local Integration = Registry.NumericalIntegration
        local State = Integration.Integrate(function(_Time: number, State: { number })
            return {-State[1]}
        end, 0, 1e-13, {1}, {Tolerance = 1e-9})
        Check(
            "numerical integration tiny interval",
            State ~= nil and math.abs(State[1] - 1) < 1e-12,
            "state=" .. tostring(State and State[1])
        )
    end)

    Case("numerical integration failure paths", function()
        local Integration = Registry.NumericalIntegration
        local State, Failure = Integration.Integrate(function(_Time: number, State: { number })
            return {-State[1]}
        end, 0, 10, {1}, {Tolerance = 1e-12, MaximumSteps = 3})
        Check(
            "numerical integration maximum steps",
            State == nil and type(Failure) == "string",
            "failure=" .. tostring(Failure)
        )
        local Success = pcall(function()
            Integration.StepRK4(function(_Time: number, _State: { number })
                return {1, 2}
            end, 0, {1}, 0.1)
        end)
        Check("numerical integration derivative dimension", Success == false)
    end)

    if Failures > 0 then
        error(Failures .. " core regression case(s) failed", 0)
    end
    print("All core regression cases passed")
end

return Run
