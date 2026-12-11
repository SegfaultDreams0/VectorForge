local ProbabilityDistributions = {}

local SQRT_TWO_PI = math.sqrt(2 * math.pi)
local GAMMA_ITERATIONS = 200
local GAMMA_EPSILON = 3e-12
local TINY = 1e-300

local function IsFinite(Value)
    return type(Value) == "number" and Value == Value and Value > -math.huge and Value < math.huge
end

local function ValidateProbability(P, Label)
    assert(IsFinite(P) and P >= 0 and P <= 1, (Label or "Probability") .. " must lie in [0, 1]")
end

local function ValidateCount(K, Label)
    assert(type(K) == "number" and K >= 0 and K % 1 == 0, (Label or "Count") .. " must be a nonnegative integer")
end

local function LogGamma(X)
    local Coefficients = {76.18009172947146, -86.50532032941677, 24.01409824083091, -1.231739572450155, 0.001208650973866179, -0.000005395239384953}
    local Y = X
    local Temporary = X + 5.5
    Temporary -= (X + 0.5) * math.log(Temporary)
    local Series = 1.000000000190015
    for Index = 1, 6 do
        Y += 1
        Series += Coefficients[Index] / Y
    end
    return -Temporary + math.log(2.5066282746310005 * Series / X)
end

local function GammaSeries(A, X)
    local Sum = 1 / A
    local Term = Sum
    for _ = 1, GAMMA_ITERATIONS do
        Term *= X / (A + _)
        Sum += Term
        if math.abs(Term) < math.abs(Sum) * GAMMA_EPSILON then
            break
        end
    end
    return Sum * math.exp(-X + A * math.log(X) - LogGamma(A))
end

local function GammaContinuedFraction(A, X)
    local B = X + 1 - A
    local C = 1 / TINY
    local D = 1 / B
    local H = D
    for Index = 1, GAMMA_ITERATIONS do
        local An = -Index * (Index - A)
        B += 2
        D = An * D + B
        if math.abs(D) < TINY then
            D = TINY
        end
        C = B + An / C
        if math.abs(C) < TINY then
            C = TINY
        end
        D = 1 / D
        local Delta = D * C
        H *= Delta
        if math.abs(Delta - 1) < GAMMA_EPSILON then
            break
        end
    end
    return math.exp(-X + A * math.log(X) - LogGamma(A)) * H
end

local function RegularizedGammaP(A, X)
    if X == 0 then
        return 0
    end
    if X < A + 1 then
        return GammaSeries(A, X)
    end
    return 1 - GammaContinuedFraction(A, X)
end

local function BetaContinuedFraction(A, B, X)
    local Qab = A + B
    local Qap = A + 1
    local Qam = A - 1
    local C = 1
    local D = 1 - Qab * X / Qap
    if math.abs(D) < TINY then
        D = TINY
    end
    D = 1 / D
    local H = D
    for Index = 1, GAMMA_ITERATIONS do
        local M2 = 2 * Index
        local Aa = Index * (B - Index) * X / ((Qam + M2) * (A + M2))
        D = 1 + Aa * D
        if math.abs(D) < TINY then
            D = TINY
        end
        C = 1 + Aa / C
        if math.abs(C) < TINY then
            C = TINY
        end
        D = 1 / D
        H *= D * C
        Aa = -(A + Index) * (Qab + Index) * X / ((A + M2) * (Qap + M2))
        D = 1 + Aa * D
        if math.abs(D) < TINY then
            D = TINY
        end
        C = 1 + Aa / C
        if math.abs(C) < TINY then
            C = TINY
        end
        D = 1 / D
        local Delta = D * C
        H *= Delta
        if math.abs(Delta - 1) < GAMMA_EPSILON then
            break
        end
    end
    return H
end

local function RegularizedBeta(X, A, B)
    if X == 0 then
        return 0
    end
    if X == 1 then
        return 1
    end
    local Front = math.exp(LogGamma(A + B) - LogGamma(A) - LogGamma(B) + A * math.log(X) + B * math.log(1 - X))
    if X < (A + 1) / (A + B + 2) then
        return Front * BetaContinuedFraction(A, B, X) / A
    end
    return 1 - Front * BetaContinuedFraction(B, A, 1 - X) / B
end

local function StandardNormalCdf(X)
    local Gamma = RegularizedGammaP(0.5, X * X / 2)
    if X >= 0 then
        return 0.5 * (1 + Gamma)
    end
    return 0.5 * (1 - Gamma)
end

local function StandardNormalQuantile(P)
    local A = {-3.969683028665376e1, 2.209460984245205e2, -2.759285984469534e2, 1.383577518672690e2, -3.066479806614716e1, 2.506628277459239e0}
    local B = {-5.447609879822406e1, 1.615858368580409e2, -1.556989798598866e2, 6.680131188771972e1, -1.328068155288572e1}
    local C = {-7.784894002430293e-3, -3.223964580411365e-1, -2.400758277161838e0, -2.549732539343734e0, 4.374664141464968e0, 2.938163982698783e0}
    local D = {7.784695709041462e-3, 3.224671290700398e-1, 2.445134137142996e0, 3.754408661907416e0}
    local Low = 0.02425
    local X
    if P < Low then
        local Q = math.sqrt(-2 * math.log(P))
        X = (((((C[1] * Q + C[2]) * Q + C[3]) * Q + C[4]) * Q + C[5]) * Q + C[6]) / ((((D[1] * Q + D[2]) * Q + D[3]) * Q + D[4]) * Q + 1)
    elseif P <= 1 - Low then
        local Q = P - 0.5
        local R = Q * Q
        X = (((((A[1] * R + A[2]) * R + A[3]) * R + A[4]) * R + A[5]) * R + A[6]) * Q / (((((B[1] * R + B[2]) * R + B[3]) * R + B[4]) * R + B[5]) * R + 1)
    else
        local Q = math.sqrt(-2 * math.log(1 - P))
        X = -(((((C[1] * Q + C[2]) * Q + C[3]) * Q + C[4]) * Q + C[5]) * Q + C[6]) / ((((D[1] * Q + D[2]) * Q + D[3]) * Q + D[4]) * Q + 1)
    end
    local Error = StandardNormalCdf(X) - P
    local Density = math.exp(-X * X / 2) / SQRT_TWO_PI
    if Density > 0 then
        X -= Error / Density
    end
    return X
end

local function NormalParameters(Mean, Deviation)
    Mean = Mean or 0
    Deviation = Deviation or 1
    assert(IsFinite(Mean), "Mean must be finite")
    assert(IsFinite(Deviation) and Deviation > 0, "Deviation must be finite and positive")
    return Mean, Deviation
end

function ProbabilityDistributions.NormalPdf(X, Mean, Deviation)
    assert(IsFinite(X), "X must be finite")
    local Mu, Sigma = NormalParameters(Mean, Deviation)
    local Z = (X - Mu) / Sigma
    return math.exp(-Z * Z / 2) / (Sigma * SQRT_TWO_PI)
end

function ProbabilityDistributions.NormalCdf(X, Mean, Deviation)
    assert(IsFinite(X), "X must be finite")
    local Mu, Sigma = NormalParameters(Mean, Deviation)
    return StandardNormalCdf((X - Mu) / Sigma)
end

function ProbabilityDistributions.NormalQuantile(P, Mean, Deviation)
    ValidateProbability(P, "P")
    assert(P > 0 and P < 1, "P must lie strictly inside (0, 1) for a finite quantile")
    local Mu, Sigma = NormalParameters(Mean, Deviation)
    return Mu + Sigma * StandardNormalQuantile(P)
end

local function UniformParameters(Minimum, Maximum)
    assert(IsFinite(Minimum) and IsFinite(Maximum) and Maximum > Minimum, "Uniform bounds must be finite with Maximum above Minimum")
    return Minimum, Maximum
end

function ProbabilityDistributions.UniformPdf(X, Minimum, Maximum)
    assert(IsFinite(X), "X must be finite")
    local Low, High = UniformParameters(Minimum, Maximum)
    if X < Low or X > High then
        return 0
    end
    return 1 / (High - Low)
end

function ProbabilityDistributions.UniformCdf(X, Minimum, Maximum)
    assert(IsFinite(X), "X must be finite")
    local Low, High = UniformParameters(Minimum, Maximum)
    if X <= Low then
        return 0
    end
    if X >= High then
        return 1
    end
    return (X - Low) / (High - Low)
end

function ProbabilityDistributions.UniformQuantile(P, Minimum, Maximum)
    ValidateProbability(P, "P")
    local Low, High = UniformParameters(Minimum, Maximum)
    return Low + P * (High - Low)
end

local function ValidateRate(Rate)
    assert(IsFinite(Rate) and Rate > 0, "Rate must be finite and positive")
    return Rate
end

function ProbabilityDistributions.ExponentialPdf(X, Rate)
    assert(IsFinite(X), "X must be finite")
    ValidateRate(Rate)
    if X < 0 then
        return 0
    end
    return Rate * math.exp(-Rate * X)
end

function ProbabilityDistributions.ExponentialCdf(X, Rate)
    assert(IsFinite(X), "X must be finite")
    ValidateRate(Rate)
    if X <= 0 then
        return 0
    end
    return 1 - math.exp(-Rate * X)
end

function ProbabilityDistributions.ExponentialQuantile(P, Rate)
    ValidateProbability(P, "P")
    assert(P < 1, "P must lie below 1 for a finite quantile")
    ValidateRate(Rate)
    return -math.log(1 - P) / Rate
end

local function ValidateLambda(Lambda)
    assert(IsFinite(Lambda) and Lambda > 0, "Lambda must be finite and positive")
    return Lambda
end

function ProbabilityDistributions.PoissonPmf(K, Lambda)
    ValidateCount(K, "K")
    ValidateLambda(Lambda)
    return math.exp(K * math.log(Lambda) - Lambda - LogGamma(K + 1))
end

function ProbabilityDistributions.PoissonCdf(K, Lambda)
    ValidateCount(K, "K")
    ValidateLambda(Lambda)
    return 1 - RegularizedGammaP(K + 1, Lambda)
end

local function ValidateBinomial(Trials, Probability)
    ValidateCount(Trials, "Trials")
    ValidateProbability(Probability, "Probability")
    return Trials, Probability
end

function ProbabilityDistributions.BinomialPmf(K, Trials, Probability)
    ValidateCount(K, "K")
    ValidateBinomial(Trials, Probability)
    if K > Trials then
        return 0
    end
    if Probability == 0 then
        return K == 0 and 1 or 0
    end
    if Probability == 1 then
        return K == Trials and 1 or 0
    end
    return math.exp(LogGamma(Trials + 1) - LogGamma(K + 1) - LogGamma(Trials - K + 1) + K * math.log(Probability) + (Trials - K) * math.log(1 - Probability))
end

function ProbabilityDistributions.BinomialCdf(K, Trials, Probability)
    ValidateCount(K, "K")
    ValidateBinomial(Trials, Probability)
    if K >= Trials then
        return 1
    end
    if Probability == 0 then
        return 1
    end
    if Probability == 1 then
        return 0
    end
    return RegularizedBeta(1 - Probability, Trials - K, K + 1)
end

ProbabilityDistributions.Version = "0.2.0-alpha"

return ProbabilityDistributions
