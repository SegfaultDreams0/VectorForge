local FourierAnalysis = {}

local function IsFinite(Value)
    return type(Value) == "number" and Value == Value and Value ~= math.huge and Value ~= -math.huge
end

local function ValidateSignal(Real, Imaginary)
    assert(type(Real) == "table" and #Real > 0, "Real must be a non-empty array")
    assert(type(Imaginary) == "table" and #Imaginary == #Real, "Imaginary must have the same length as Real")
    for Index = 1, #Real do
        assert(IsFinite(Real[Index]), "Real values must be finite numbers")
        assert(IsFinite(Imaginary[Index]), "Imaginary values must be finite numbers")
    end
    return #Real
end

local function PowerOfTwoExponent(Count)
    local Exponent = 0
    local Remaining = Count
    while Remaining > 1 do
        if Remaining % 2 ~= 0 then
            return nil
        end
        Remaining /= 2
        Exponent += 1
    end
    return Exponent
end

local function ReverseBits(Index, Exponent)
    local Reversed = 0
    local Remaining = Index
    for _ = 1, Exponent do
        Reversed = Reversed * 2 + Remaining % 2
        Remaining = math.floor(Remaining / 2)
    end
    return Reversed
end

local function TransformRadix2(Real, Imaginary, Count, Exponent, Sign)
    local ResultReal = {}
    local ResultImaginary = {}
    for Index = 0, Count - 1 do
        local Reversed = ReverseBits(Index, Exponent)
        ResultReal[Index + 1] = Real[Reversed + 1]
        ResultImaginary[Index + 1] = Imaginary[Reversed + 1]
    end
    local Size = 2
    while Size <= Count do
        local HalfSize = Size / 2
        local Angle = Sign * 2 * math.pi / Size
        local StepReal = math.cos(Angle)
        local StepImaginary = math.sin(Angle)
        for Start = 0, Count - 1, Size do
            local TwiddleReal = 1
            local TwiddleImaginary = 0
            for Offset = 0, HalfSize - 1 do
                local EvenIndex = Start + Offset + 1
                local OddIndex = Start + Offset + HalfSize + 1
                local OddReal = ResultReal[OddIndex] * TwiddleReal - ResultImaginary[OddIndex] * TwiddleImaginary
                local OddImaginary = ResultReal[OddIndex] * TwiddleImaginary + ResultImaginary[OddIndex] * TwiddleReal
                ResultReal[OddIndex] = ResultReal[EvenIndex] - OddReal
                ResultImaginary[OddIndex] = ResultImaginary[EvenIndex] - OddImaginary
                ResultReal[EvenIndex] += OddReal
                ResultImaginary[EvenIndex] += OddImaginary
                local NextTwiddleReal = TwiddleReal * StepReal - TwiddleImaginary * StepImaginary
                TwiddleImaginary = TwiddleReal * StepImaginary + TwiddleImaginary * StepReal
                TwiddleReal = NextTwiddleReal
            end
        end
        Size *= 2
    end
    return ResultReal, ResultImaginary
end

local function TransformDirect(Real, Imaginary, Count, Sign)
    local ResultReal = {}
    local ResultImaginary = {}
    for Bin = 0, Count - 1 do
        local SumReal = 0
        local SumImaginary = 0
        for Index = 0, Count - 1 do
            local Angle = Sign * 2 * math.pi * ((Bin * Index) % Count) / Count
            local Cosine = math.cos(Angle)
            local Sine = math.sin(Angle)
            SumReal += Real[Index + 1] * Cosine - Imaginary[Index + 1] * Sine
            SumImaginary += Real[Index + 1] * Sine + Imaginary[Index + 1] * Cosine
        end
        ResultReal[Bin + 1] = SumReal
        ResultImaginary[Bin + 1] = SumImaginary
    end
    return ResultReal, ResultImaginary
end

local function ComputeTransform(Real, Imaginary, Sign)
    local Count = ValidateSignal(Real, Imaginary)
    local Exponent = PowerOfTwoExponent(Count)
    if Exponent then
        return TransformRadix2(Real, Imaginary, Count, Exponent, Sign)
    end
    return TransformDirect(Real, Imaginary, Count, Sign)
end

local function Transform(Real, Imaginary)
    return ComputeTransform(Real, Imaginary, -1)
end

local function InverseTransform(Real, Imaginary)
    local ResultReal, ResultImaginary = ComputeTransform(Real, Imaginary, 1)
    local Count = #ResultReal
    for Index = 1, Count do
        ResultReal[Index] /= Count
        ResultImaginary[Index] /= Count
    end
    return ResultReal, ResultImaginary
end

local function MagnitudeSpectrum(Real, Imaginary)
    local SpectrumReal, SpectrumImaginary = Transform(Real, Imaginary)
    local Result = {}
    for Index = 1, #SpectrumReal do
        local Scale = math.max(math.abs(SpectrumReal[Index]), math.abs(SpectrumImaginary[Index]))
        if Scale == 0 then
            Result[Index] = 0
        else
            local ScaledReal = SpectrumReal[Index] / Scale
            local ScaledImaginary = SpectrumImaginary[Index] / Scale
            Result[Index] = Scale * math.sqrt(ScaledReal ^ 2 + ScaledImaginary ^ 2)
        end
    end
    return Result
end

local function PhaseSpectrum(Real, Imaginary)
    local SpectrumReal, SpectrumImaginary = Transform(Real, Imaginary)
    local Result = {}
    for Index = 1, #SpectrumReal do
        local Phase = math.atan2(SpectrumImaginary[Index], SpectrumReal[Index])
        if Phase == -math.pi then
            Phase = math.pi
        end
        Result[Index] = Phase
    end
    return Result
end

local function Window(Name, Length)
    assert(type(Length) == "number" and Length >= 1 and Length % 1 == 0, "Length must be a positive integer")
    assert(Name == "Hann" or Name == "Hamming" or Name == "Blackman", "Name must be Hann, Hamming, or Blackman")
    local Result = {}
    if Length == 1 then
        Result[1] = 1
        return Result
    end
    for Index = 0, Length - 1 do
        local Angle = 2 * math.pi * Index / Length
        if Name == "Hann" then
            Result[Index + 1] = 0.5 - 0.5 * math.cos(Angle)
        elseif Name == "Hamming" then
            Result[Index + 1] = 0.54 - 0.46 * math.cos(Angle)
        else
            Result[Index + 1] = 0.42 - 0.5 * math.cos(Angle) + 0.08 * math.cos(2 * Angle)
        end
    end
    return Result
end

FourierAnalysis.Transform = Transform
FourierAnalysis.InverseTransform = InverseTransform
FourierAnalysis.MagnitudeSpectrum = MagnitudeSpectrum
FourierAnalysis.PhaseSpectrum = PhaseSpectrum
FourierAnalysis.Window = Window
FourierAnalysis.Version = "0.2.0-alpha"

return FourierAnalysis
