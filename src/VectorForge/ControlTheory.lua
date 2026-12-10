local LinearAlgebra = require(script.Parent:WaitForChild("SpectralLinearAlgebra"))

local ControlTheory = {}

local DEFAULT_TOLERANCE = 1e-10
local DEFAULT_MAXIMUM_ITERATIONS = 100

local function IsFinite(Value)
    return type(Value) == "number" and Value == Value and Value > -math.huge and Value < math.huge
end

local function ValidateSquare(A, Label)
    local Rows, Columns = LinearAlgebra.Dimensions(A)
    assert(Rows == Columns, Label .. " must be square")
    return Rows
end

local function ValidateSymmetric(A, Label)
    local Size = ValidateSquare(A, Label)
    for Row = 1, Size do
        for Column = Row + 1, Size do
            assert(math.abs(A[Row][Column] - A[Column][Row]) <= 1e-7, Label .. " must be symmetric")
        end
    end
    return Size
end

local function BlockMatrix(TopLeft, TopRight, BottomLeft, BottomRight)
    local N = #TopLeft
    local Result = LinearAlgebra.Zeros(2 * N, 2 * N)
    for Row = 1, N do
        for Column = 1, N do
            Result[Row][Column] = TopLeft[Row][Column]
            Result[Row][N + Column] = TopRight[Row][Column]
            Result[N + Row][Column] = BottomLeft[Row][Column]
            Result[N + Row][N + Column] = BottomRight[Row][Column]
        end
    end
    return Result
end

local function BottomLeftBlock(A, N)
    local Result = LinearAlgebra.Zeros(N, N)
    for Row = 1, N do
        for Column = 1, N do
            Result[Row][Column] = A[N + Row][Column]
        end
    end
    return Result
end

local function TopLeftBlock(A, N)
    local Result = LinearAlgebra.Zeros(N, N)
    for Row = 1, N do
        for Column = 1, N do
            Result[Row][Column] = A[Row][Column]
        end
    end
    return Result
end

function ControlTheory.LQR(A, B, Q, R, Options)
    local N = ValidateSquare(A, "A")
    local BRows, M = LinearAlgebra.Dimensions(B)
    assert(BRows == N, "B must have one row per state")
    assert(ValidateSymmetric(Q, "Q") == N, "Q must match the state dimension")
    assert(ValidateSymmetric(R, "R") == M, "R must match the input dimension")
    Options = Options or {}
    local Tolerance = Options.Tolerance or DEFAULT_TOLERANCE
    local MaximumIterations = Options.MaximumIterations or DEFAULT_MAXIMUM_ITERATIONS
    assert(IsFinite(Tolerance) and Tolerance > 0, "Tolerance must be finite and positive")
    assert(type(MaximumIterations) == "number" and MaximumIterations >= 1 and MaximumIterations % 1 == 0, "MaximumIterations must be a positive integer")

    local RInverse, RFailure = LinearAlgebra.Inverse(R)
    assert(RInverse ~= nil, "R must be invertible: " .. tostring(RFailure))
    local Cholesky = LinearAlgebra.Cholesky(R)
    assert(Cholesky ~= nil, "R must be positive definite")

    local S = LinearAlgebra.Multiply(LinearAlgebra.Multiply(B, RInverse), LinearAlgebra.Transpose(B))
    local Hamiltonian = BlockMatrix(A, LinearAlgebra.Scale(S, -1), LinearAlgebra.Scale(Q, -1), LinearAlgebra.Scale(LinearAlgebra.Transpose(A), -1))

    local Z = Hamiltonian
    local Converged = false
    local Iterations = 0
    for Iteration = 1, MaximumIterations do
        Iterations = Iteration
        local ZInverse, ZFailure = LinearAlgebra.Inverse(Z)
        if not ZInverse then
            return nil, "lqr sign iteration hit a singular matrix: " .. tostring(ZFailure)
        end
        local ScaleFactor = math.sqrt(LinearAlgebra.FrobeniusNorm(ZInverse) / LinearAlgebra.FrobeniusNorm(Z))
        local Scaled = LinearAlgebra.Scale(Z, ScaleFactor)
        local ScaledInverse, ScaledFailure = LinearAlgebra.Inverse(Scaled)
        if not ScaledInverse then
            return nil, "lqr sign iteration hit a singular matrix: " .. tostring(ScaledFailure)
        end
        local Next = LinearAlgebra.Scale(LinearAlgebra.Add(Scaled, ScaledInverse), 0.5)
        local Change = LinearAlgebra.FrobeniusNorm(LinearAlgebra.Subtract(Next, Z))
        Z = Next
        if Change <= Tolerance * LinearAlgebra.FrobeniusNorm(Z) then
            Converged = true
            break
        end
    end
    if not Converged then
        return nil, "lqr sign iteration did not converge in " .. MaximumIterations .. " iterations"
    end

    local TopLeft = TopLeftBlock(Z, N)
    local BottomLeft = BottomLeftBlock(Z, N)
    local Difference = LinearAlgebra.Subtract(LinearAlgebra.Identity(N), TopLeft)
    local DifferenceInverse, DifferenceFailure = LinearAlgebra.Inverse(Difference)
    if not DifferenceInverse then
        return nil, "lqr found no stabilizing solution, the pair is not stabilizable: " .. tostring(DifferenceFailure)
    end
    local Solution = LinearAlgebra.Symmetrize(LinearAlgebra.Scale(LinearAlgebra.Multiply(BottomLeft, DifferenceInverse), -1))

    local ResidualMatrix = LinearAlgebra.Add(
        LinearAlgebra.Subtract(LinearAlgebra.Add(LinearAlgebra.Multiply(LinearAlgebra.Transpose(A), Solution), LinearAlgebra.Multiply(Solution, A)), LinearAlgebra.Multiply(LinearAlgebra.Multiply(Solution, S), Solution)),
        Q
    )
    local Residual = LinearAlgebra.FrobeniusNorm(ResidualMatrix)
    local Scale = 1 + LinearAlgebra.FrobeniusNorm(Q)
    if Residual > 1e-6 * Scale then
        return nil, "lqr residual " .. Residual .. " is too large for a stabilizing solution"
    end

    local Eigenvalues = LinearAlgebra.SymmetricEigen(Solution)
    local MinimumEigenvalue = Eigenvalues[1]
    for Index = 2, #Eigenvalues do
        MinimumEigenvalue = math.min(MinimumEigenvalue, Eigenvalues[Index])
    end
    if MinimumEigenvalue < -1e-7 * Scale then
        return nil, "lqr solution is not positive semidefinite, the pair is not stabilizable"
    end

    local Gain = LinearAlgebra.Multiply(LinearAlgebra.Multiply(RInverse, LinearAlgebra.Transpose(B)), Solution)
    return Gain, Solution, {Iterations = Iterations, Residual = Residual}
end

function ControlTheory.ControllabilityMatrix(A, B)
    local N = ValidateSquare(A, "A")
    local BRows, M = LinearAlgebra.Dimensions(B)
    assert(BRows == N, "B must have one row per state")
    local Result = LinearAlgebra.Zeros(N, N * M)
    local Power = LinearAlgebra.Identity(N)
    for Block = 0, N - 1 do
        local BlockMatrixValue = LinearAlgebra.Multiply(Power, B)
        for Row = 1, N do
            for Column = 1, M do
                Result[Row][Block * M + Column] = BlockMatrixValue[Row][Column]
            end
        end
        Power = LinearAlgebra.Multiply(A, Power)
    end
    return Result
end

function ControlTheory.IsControllable(A, B)
    local N = ValidateSquare(A, "A")
    return LinearAlgebra.Rank(ControlTheory.ControllabilityMatrix(A, B)) == N
end

function ControlTheory.NewPIDState()
    return {Integral = 0, PreviousError = nil}
end

function ControlTheory.PIDStep(State, Error, DeltaTime, Gains)
    assert(type(State) == "table" and IsFinite(State.Integral), "State must come from NewPIDState")
    assert(IsFinite(Error), "Error must be finite")
    assert(IsFinite(DeltaTime) and DeltaTime > 0, "DeltaTime must be finite and positive")
    assert(type(Gains) == "table" and IsFinite(Gains.Proportional) and IsFinite(Gains.Integral) and IsFinite(Gains.Derivative), "Gains must carry finite Proportional, Integral, and Derivative")
    local IntegralLimit = Gains.IntegralLimit
    assert(IntegralLimit == nil or (IsFinite(IntegralLimit) and IntegralLimit > 0), "IntegralLimit must be finite and positive")

    local Integral = State.Integral + Error * DeltaTime
    if IntegralLimit then
        Integral = math.clamp(Integral, -IntegralLimit, IntegralLimit)
    end
    local Derivative = 0
    if State.PreviousError ~= nil then
        Derivative = (Error - State.PreviousError) / DeltaTime
    end
    local Output = Gains.Proportional * Error + Gains.Integral * Integral + Gains.Derivative * Derivative
    return Output, {Integral = Integral, PreviousError = Error}
end

ControlTheory.Version = "0.2.0-alpha"

return ControlTheory
