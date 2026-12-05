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

    if Failures > 0 then
        error(Failures .. " core regression case(s) failed", 0)
    end
    print("All core regression cases passed")
end

return Run
