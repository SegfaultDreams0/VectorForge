local NumericalIntegration = {}

local function IsFinite(Value)
    return type(Value) == "number" and Value == Value and Value ~= math.huge and Value ~= -math.huge
end

local function ValidateState(State, Label)
    assert(type(State) == "table" and #State > 0, Label .. " must be a non-empty array")
    for Index = 1, #State do
        assert(IsFinite(State[Index]), Label .. " values must be finite numbers")
    end
    return #State
end

local function ValidateInputs(Derivative, Time, State, StepSize)
    assert(type(Derivative) == "function", "Derivative must be a function")
    assert(IsFinite(Time), "Time must be a finite number")
    local Dimension = ValidateState(State, "State")
    assert(IsFinite(StepSize) and StepSize ~= 0, "StepSize must be a finite non-zero number")
    return Dimension
end

local function DerivativeAt(Derivative, Time, State, Dimension)
    local Result = Derivative(Time, State)
    assert(type(Result) == "table" and #Result == Dimension, "Derivative must return an array with the state dimension")
    for Index = 1, Dimension do
        assert(IsFinite(Result[Index]), "Derivative values must be finite numbers")
    end
    return Result
end

local function Shifted(State, StepSize, Stages, Weights)
    local Result = {}
    for Index = 1, #State do
        local Sum = State[Index]
        for Stage = 1, #Weights do
            if Weights[Stage] ~= 0 then
                Sum += StepSize * Weights[Stage] * Stages[Stage][Index]
            end
        end
        Result[Index] = Sum
    end
    return Result
end

local function StepRK4(Derivative, Time, State, StepSize)
    local Dimension = ValidateInputs(Derivative, Time, State, StepSize)
    local First = DerivativeAt(Derivative, Time, State, Dimension)
    local Second = DerivativeAt(Derivative, Time + StepSize / 2, Shifted(State, StepSize, {First}, {1 / 2}), Dimension)
    local Third = DerivativeAt(Derivative, Time + StepSize / 2, Shifted(State, StepSize, {Second}, {1 / 2}), Dimension)
    local Fourth = DerivativeAt(Derivative, Time + StepSize, Shifted(State, StepSize, {Third}, {1}), Dimension)
    local Result = {}
    for Index = 1, Dimension do
        Result[Index] = State[Index] + StepSize / 6 * (First[Index] + 2 * Second[Index] + 2 * Third[Index] + Fourth[Index])
    end
    ValidateState(Result, "State")
    return Result
end

local function StepRK45(Derivative, Time, State, StepSize, Tolerance)
    local Dimension = ValidateInputs(Derivative, Time, State, StepSize)
    Tolerance = Tolerance or 1e-6
    assert(IsFinite(Tolerance) and Tolerance > 0, "Tolerance must be a finite positive number")
    local Stages = {}
    Stages[1] = DerivativeAt(Derivative, Time, State, Dimension)
    Stages[2] = DerivativeAt(Derivative, Time + StepSize * (1 / 5), Shifted(State, StepSize, Stages, {1 / 5}), Dimension)
    Stages[3] = DerivativeAt(Derivative, Time + StepSize * (3 / 10), Shifted(State, StepSize, Stages, {3 / 40, 9 / 40}), Dimension)
    Stages[4] = DerivativeAt(Derivative, Time + StepSize * (4 / 5), Shifted(State, StepSize, Stages, {44 / 45, -56 / 15, 32 / 9}), Dimension)
    Stages[5] = DerivativeAt(Derivative, Time + StepSize * (8 / 9), Shifted(State, StepSize, Stages, {19372 / 6561, -25360 / 2187, 64448 / 6561, -212 / 729}), Dimension)
    Stages[6] = DerivativeAt(Derivative, Time + StepSize, Shifted(State, StepSize, Stages, {9017 / 3168, -355 / 33, 46732 / 5247, 49 / 176, -5103 / 18656}), Dimension)
    local Result = Shifted(State, StepSize, Stages, {35 / 384, 0, 500 / 1113, 125 / 192, -2187 / 6784, 11 / 84})
    Stages[7] = DerivativeAt(Derivative, Time + StepSize, Result, Dimension)
    local ErrorWeights = {71 / 57600, 0, -71 / 16695, 71 / 1920, -17253 / 339200, 22 / 525, -1 / 40}
    local ErrorSquares = 0
    for Index = 1, Dimension do
        local Error = 0
        for Stage = 1, 7 do
            Error += ErrorWeights[Stage] * Stages[Stage][Index]
        end
        Error *= StepSize
        local Scale = Tolerance * (1 + math.abs(Result[Index]))
        ErrorSquares += (Error / Scale) ^ 2
    end
    local ErrorNorm = math.sqrt(ErrorSquares / Dimension)
    local Factor = 5
    if ErrorNorm > 0 then
        Factor = math.clamp(0.9 * ErrorNorm ^ (-1 / 5), 1 / 5, 5)
    end
    ValidateState(Result, "State")
    return Result, ErrorNorm, StepSize * Factor
end

local function Integrate(Derivative, StartTime, EndTime, InitialState, Configuration)
    assert(type(Derivative) == "function", "Derivative must be a function")
    assert(IsFinite(StartTime) and IsFinite(EndTime), "StartTime and EndTime must be finite numbers")
    assert(StartTime ~= EndTime, "StartTime and EndTime must differ")
    ValidateState(InitialState, "InitialState")
    Configuration = Configuration or {}
    assert(type(Configuration) == "table", "Configuration must be a table")
    local Direction = EndTime > StartTime and 1 or -1
    local StepSize = Configuration.StepSize or (EndTime - StartTime) / 100
    assert(IsFinite(StepSize) and StepSize ~= 0, "StepSize must be a finite non-zero number")
    StepSize = math.abs(StepSize) * Direction
    local Tolerance = Configuration.Tolerance or 1e-6
    assert(IsFinite(Tolerance) and Tolerance > 0, "Tolerance must be a finite positive number")
    local MaximumSteps = Configuration.MaximumSteps or 10000
    assert(type(MaximumSteps) == "number" and MaximumSteps > 0 and MaximumSteps % 1 == 0, "MaximumSteps must be a positive integer")
    local Method = Configuration.Method or "RK45"
    assert(Method == "RK45" or Method == "RK4", "Method must be RK45 or RK4")
    local Time = StartTime
    local State = {}
    for Index = 1, #InitialState do
        State[Index] = InitialState[Index]
    end
    local Steps = 0
    local RejectedSteps = 0
    local Evaluations = 0
    local CountedDerivative = function(AtTime, AtState)
        Evaluations += 1
        return Derivative(AtTime, AtState)
    end
    while (EndTime - Time) * Direction > 0 do
        if Steps + RejectedSteps >= MaximumSteps then
            return nil, "Maximum steps exceeded before reaching EndTime"
        end
        if (Time + StepSize - EndTime) * Direction > 0 then
            StepSize = EndTime - Time
        end
        if Time + StepSize == Time then
            return nil, "Step size underflow before reaching EndTime"
        end
        if Method == "RK4" then
            State = StepRK4(CountedDerivative, Time, State, StepSize)
            Time += StepSize
            Steps += 1
        else
            local Candidate, ErrorNorm, NextStepSize = StepRK45(CountedDerivative, Time, State, StepSize, Tolerance)
            if ErrorNorm <= 1 then
                State = Candidate
                Time += StepSize
                Steps += 1
            else
                RejectedSteps += 1
            end
            StepSize = NextStepSize
        end
    end
    return State, {
        Steps = Steps,
        RejectedSteps = RejectedSteps,
        Evaluations = Evaluations,
        FinalTime = Time,
        FinalStepSize = StepSize,
    }
end

NumericalIntegration.StepRK4 = StepRK4
NumericalIntegration.StepRK45 = StepRK45
NumericalIntegration.Integrate = Integrate
NumericalIntegration.Version = "0.2.0-alpha"

return NumericalIntegration
