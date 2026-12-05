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

    if Failures > 0 then
        error(Failures .. " core regression case(s) failed", 0)
    end
    print("All core regression cases passed")
end

return Run
