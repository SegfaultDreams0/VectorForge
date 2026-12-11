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

    Case("fourier cosine bins", function()
        local Fourier = Registry.FourierAnalysis
        local Real = {}
        local Imaginary = {}
        for Index = 1, 8 do
            Real[Index] = math.cos(2 * math.pi * (Index - 1) / 8)
            Imaginary[Index] = 0
        end
        local Magnitudes = Fourier.MagnitudeSpectrum(Real, Imaginary)
        local WorstOther = 0
        for Index = 1, 8 do
            if Index ~= 2 and Index ~= 8 then
                WorstOther = math.max(WorstOther, Magnitudes[Index])
            end
        end
        Check(
            "fourier cosine bins",
            math.abs(Magnitudes[2] - 4) < 1e-9 and math.abs(Magnitudes[8] - 4) < 1e-9 and WorstOther < 1e-9,
            "bin2=" .. tostring(Magnitudes[2]) .. ",bin8=" .. tostring(Magnitudes[8]) .. ",other=" .. tostring(WorstOther)
        )
        local DeltaMagnitudes = Fourier.MagnitudeSpectrum({1, 0, 0, 0, 0, 0, 0, 0}, Imaginary)
        local WorstDelta = 0
        for Index = 1, 8 do
            WorstDelta = math.max(WorstDelta, math.abs(DeltaMagnitudes[Index] - 1))
        end
        Check(
            "fourier delta flat spectrum",
            WorstDelta < 1e-9,
            "worst=" .. tostring(WorstDelta)
        )
    end)

    Case("fourier parseval and round trip", function()
        local Fourier = Registry.FourierAnalysis
        local Real = {0.3, -1.2, 0.7, 2.0, -0.5, 0.9, 1.4, -0.1}
        local Imaginary = {0.0, 0.4, -0.6, 0.2, 1.1, -0.3, 0.0, 0.8}
        local SpectrumReal, SpectrumImaginary = Fourier.Transform(Real, Imaginary)
        local TimeEnergy = 0
        local FrequencyEnergy = 0
        for Index = 1, 8 do
            TimeEnergy += Real[Index] ^ 2 + Imaginary[Index] ^ 2
            FrequencyEnergy += SpectrumReal[Index] ^ 2 + SpectrumImaginary[Index] ^ 2
        end
        Check(
            "fourier parseval",
            math.abs(TimeEnergy - FrequencyEnergy / 8) < 1e-9,
            "time=" .. tostring(TimeEnergy) .. ",frequency=" .. tostring(FrequencyEnergy / 8)
        )
        local BackReal, BackImaginary = Fourier.InverseTransform(SpectrumReal, SpectrumImaginary)
        local Worst = 0
        for Index = 1, 8 do
            Worst = math.max(Worst, math.abs(BackReal[Index] - Real[Index]), math.abs(BackImaginary[Index] - Imaginary[Index]))
        end
        Check(
            "fourier round trip",
            Worst < 1e-12,
            "worst=" .. tostring(Worst)
        )
    end)

    Case("fourier direct path and phase", function()
        local Fourier = Registry.FourierAnalysis
        local Real = {}
        local Imaginary = {}
        for Index = 1, 6 do
            Real[Index] = math.cos(2 * math.pi * (Index - 1) / 6)
            Imaginary[Index] = 0
        end
        local Magnitudes = Fourier.MagnitudeSpectrum(Real, Imaginary)
        Check(
            "fourier length six",
            math.abs(Magnitudes[2] - 3) < 1e-9 and math.abs(Magnitudes[6] - 3) < 1e-9 and Magnitudes[1] < 1e-9,
            "bin2=" .. tostring(Magnitudes[2]) .. ",bin6=" .. tostring(Magnitudes[6])
        )
        local Shifted = {}
        local Zeros = {}
        for Index = 1, 8 do
            Shifted[Index] = math.cos(2 * math.pi * (Index - 1) / 8 + math.pi / 2)
            Zeros[Index] = 0
        end
        local Phases = Fourier.PhaseSpectrum(Shifted, Zeros)
        Check(
            "fourier phase spectrum",
            math.abs(Phases[2] - math.pi / 2) < 1e-9,
            "phase=" .. tostring(Phases[2])
        )
        local OneReal, OneImaginary = Fourier.Transform({5}, {-2})
        local BackReal, BackImaginary = Fourier.InverseTransform(OneReal, OneImaginary)
        Check(
            "fourier length one",
            OneReal[1] == 5 and OneImaginary[1] == -2 and BackReal[1] == 5 and BackImaginary[1] == -2,
            "forward=" .. tostring(OneReal[1]) .. ",back=" .. tostring(BackReal[1])
        )
    end)

    Case("fourier magnitude scale and phase range", function()
        local Fourier = Registry.FourierAnalysis
        local Big = Fourier.MagnitudeSpectrum({1e200, 1e200}, {0, 0})
        local Tiny = Fourier.MagnitudeSpectrum({3e-200}, {4e-200})
        Check(
            "fourier magnitude extreme scales",
            Big[1] ~= math.huge and math.abs(Big[1] / 2e200 - 1) < 1e-12
                and Tiny[1] > 0 and math.abs(Tiny[1] / 5e-200 - 1) < 1e-12,
            "big=" .. tostring(Big[1]) .. ",tiny=" .. tostring(Tiny[1])
        )
        local NegativeZero = -0
        local Phases = Fourier.PhaseSpectrum({-1}, {NegativeZero})
        Check(
            "fourier phase range",
            Phases[1] == math.pi,
            "phase=" .. tostring(Phases[1])
        )
        local Real = {}
        local Imaginary = {}
        for Index = 1, 499 do
            Real[Index] = math.cos(2 * math.pi * (Index - 1) / 499)
            Imaginary[Index] = 0
        end
        local Magnitudes = Fourier.MagnitudeSpectrum(Real, Imaginary)
        local WorstOther = 0
        for Index = 1, 499 do
            if Index ~= 2 and Index ~= 499 then
                WorstOther = math.max(WorstOther, Magnitudes[Index])
            end
        end
        Check(
            "fourier direct angle reduction",
            math.abs(Magnitudes[2] - 249.5) < 1e-9 and WorstOther < 1e-12,
            "bin2=" .. tostring(Magnitudes[2]) .. ",other=" .. tostring(WorstOther)
        )
    end)

    Case("fourier windows and failure paths", function()
        local Fourier = Registry.FourierAnalysis
        local Hann = Fourier.Window("Hann", 4)
        local Hamming = Fourier.Window("Hamming", 4)
        local Blackman = Fourier.Window("Blackman", 4)
        Check(
            "fourier windows",
            math.abs(Hann[1]) < 1e-12 and math.abs(Hann[3] - 1) < 1e-12
                and math.abs(Hamming[1] - 0.08) < 1e-12 and math.abs(Hamming[3] - 1) < 1e-12
                and math.abs(Blackman[2] - 0.34) < 1e-12 and math.abs(Blackman[3] - 1) < 1e-12,
            "hann=" .. tostring(Hann[2]) .. ",blackman=" .. tostring(Blackman[2])
        )
        local Mismatched = pcall(function()
            Fourier.Transform({1, 2}, {0})
        end)
        local Empty = pcall(function()
            Fourier.Transform({}, {})
        end)
        local UnknownWindow = pcall(function()
            Fourier.Window("Kaiser", 4)
        end)
        Check(
            "fourier failure paths",
            not Mismatched and not Empty and not UnknownWindow,
            "mismatched=" .. tostring(Mismatched) .. ",empty=" .. tostring(Empty) .. ",window=" .. tostring(UnknownWindow)
        )
    end)

    Case("control lqr double integrator", function()
        local Control = Registry.ControlTheory
        local Gain, Solution, Report = Control.LQR({{0, 1}, {0, 0}}, {{0}, {1}}, {{1, 0}, {0, 1}}, {{1}})
        Check(
            "control lqr gain",
            Gain ~= nil and math.abs(Gain[1][1] - 1) < 1e-6 and math.abs(Gain[1][2] - 1.732050808) < 1e-6,
            "gain=" .. tostring(Gain and Gain[1][1]) .. "," .. tostring(Gain and Gain[1][2])
        )
        Check(
            "control lqr solution",
            Solution ~= nil and math.abs(Solution[1][1] - 1.732050808) < 1e-6 and math.abs(Solution[1][2] - 1) < 1e-6,
            "solution=" .. tostring(Solution and Solution[1][1])
        )
        Check("control lqr residual", Report ~= nil and Report.Residual < 1e-9, "residual=" .. tostring(Report and Report.Residual))
        local ScalarGain = Control.LQR({{-1}}, {{1}}, {{1}}, {{1}})
        Check("control lqr scalar", ScalarGain ~= nil and math.abs(ScalarGain[1][1] - 0.414213562) < 1e-6, "gain=" .. tostring(ScalarGain and ScalarGain[1][1]))
        local HeavyGain = Control.LQR({{0, 1}, {0, 0}}, {{0}, {1}}, {{1, 0}, {0, 1}}, {{100}})
        Check("control lqr input penalty", HeavyGain ~= nil and HeavyGain[1][1] > 0 and HeavyGain[1][1] < 0.2, "gain=" .. tostring(HeavyGain and HeavyGain[1][1]))
    end)

    Case("control lqr refuses unstabilizable pair", function()
        local Control = Registry.ControlTheory
        local Gain, Failure = Control.LQR({{1, 0}, {0, -1}}, {{0}, {1}}, {{1, 0}, {0, 1}}, {{1}})
        Check("control lqr unstabilizable", Gain == nil and type(Failure) == "string", "failure=" .. tostring(Failure))
        local Success = pcall(function()
            Control.LQR({{0, 1}, {0, 0}}, {{0}, {1}}, {{1, 0}, {0, 1}}, {{0}})
        end)
        Check("control lqr zero R asserts", Success == false)
    end)

    Case("control controllability", function()
        local Control = Registry.ControlTheory
        Check("control controllable", Control.IsControllable({{0, 1}, {0, 0}}, {{0}, {1}}) == true)
        Check("control uncontrollable", Control.IsControllable({{1, 0}, {0, -1}}, {{0}, {1}}) == false)
        local Matrix = Control.ControllabilityMatrix({{0, 1}, {0, 0}}, {{0}, {1}})
        Check("control controllability matrix", #Matrix == 2 and Matrix[1][2] == 1 and Matrix[2][1] == 1)
    end)

    Case("control pid step", function()
        local Control = Registry.ControlTheory
        local Gains = {Proportional = 2, Integral = 0.5, Derivative = 0.1}
        local State = Control.NewPIDState()
        local Output
        Output, State = Control.PIDStep(State, 10, 0.1, Gains)
        Check("control pid first step", math.abs(Output - 20.5) < 1e-9, "output=" .. tostring(Output))
        Output, State = Control.PIDStep(State, 8, 0.1, Gains)
        Check("control pid second step", math.abs(Output - 14.9) < 1e-9, "output=" .. tostring(Output))
        local ClampState = Control.NewPIDState()
        local ClampGains = {Proportional = 0, Integral = 1, Derivative = 0, IntegralLimit = 0.5}
        local Clamped
        for _ = 1, 100 do
            Clamped, ClampState = Control.PIDStep(ClampState, 10, 0.1, ClampGains)
        end
        Check("control pid integral clamp", math.abs(Clamped - 0.5) < 1e-9, "output=" .. tostring(Clamped))
        local Success = pcall(function()
            Control.PIDStep(Control.NewPIDState(), 1, 0, Gains)
        end)
        Check("control pid zero delta time asserts", Success == false)
    end)

    Case("probability normal distribution", function()
        local Probability = Registry.ProbabilityDistributions
        Check("probability normal pdf", math.abs(Probability.NormalPdf(0) - 0.3989422804014327) < 1e-9, "pdf=" .. tostring(Probability.NormalPdf(0)))
        Check("probability normal cdf", math.abs(Probability.NormalCdf(1.96) - 0.9750021048517795) < 1e-6, "cdf=" .. tostring(Probability.NormalCdf(1.96)))
        Check("probability normal symmetry", math.abs(Probability.NormalCdf(-1.5) + Probability.NormalCdf(1.5) - 1) < 1e-9)
        Check("probability normal quantile", math.abs(Probability.NormalQuantile(0.975) - 1.959963984540054) < 1e-6, "quantile=" .. tostring(Probability.NormalQuantile(0.975)))
        Check("probability normal round trip", math.abs(Probability.NormalCdf(Probability.NormalQuantile(0.01)) - 0.01) < 1e-9)
    end)

    Case("probability uniform and exponential", function()
        local Probability = Registry.ProbabilityDistributions
        Check("probability uniform cdf", math.abs(Probability.UniformCdf(0.5, 0, 2) - 0.25) < 1e-12)
        Check("probability uniform quantile", math.abs(Probability.UniformQuantile(0.25, 0, 2) - 0.5) < 1e-12)
        Check("probability exponential cdf", math.abs(Probability.ExponentialCdf(1, 2) - 0.8646647167633873) < 1e-9, "cdf=" .. tostring(Probability.ExponentialCdf(1, 2)))
        Check("probability exponential median", math.abs(Probability.ExponentialQuantile(0.5, 2) - math.log(2) / 2) < 1e-12)
    end)

    Case("probability poisson distribution", function()
        local Probability = Registry.ProbabilityDistributions
        Check("probability poisson pmf", math.abs(Probability.PoissonPmf(2, 3) - 0.22404180765538775) < 1e-9, "pmf=" .. tostring(Probability.PoissonPmf(2, 3)))
        Check("probability poisson cdf", math.abs(Probability.PoissonCdf(2, 3) - 0.42319008112684364) < 1e-9, "cdf=" .. tostring(Probability.PoissonCdf(2, 3)))
        Check("probability poisson cdf tail", math.abs(Probability.PoissonCdf(10, 5) - 0.9863047314016171) < 1e-9, "cdf=" .. tostring(Probability.PoissonCdf(10, 5)))
        local Sum = 0
        for K = 0, 40 do
            Sum += Probability.PoissonPmf(K, 5)
        end
        Check("probability poisson sums to one", math.abs(Sum - 1) < 1e-9, "sum=" .. tostring(Sum))
    end)

    Case("probability binomial distribution", function()
        local Probability = Registry.ProbabilityDistributions
        Check("probability binomial pmf", math.abs(Probability.BinomialPmf(3, 10, 0.3) - 0.26682793199999977) < 1e-9, "pmf=" .. tostring(Probability.BinomialPmf(3, 10, 0.3)))
        Check("probability binomial cdf", math.abs(Probability.BinomialCdf(2, 10, 0.3) - 0.3827827863999998) < 1e-9, "cdf=" .. tostring(Probability.BinomialCdf(2, 10, 0.3)))
        Check("probability binomial cdf large", math.abs(Probability.BinomialCdf(50, 100, 0.5) - 0.5397946186935895) < 1e-9, "cdf=" .. tostring(Probability.BinomialCdf(50, 100, 0.5)))
        local Sum = 0
        for K = 0, 7 do
            Sum += Probability.BinomialPmf(K, 20, 0.4)
        end
        Check("probability binomial cdf matches pmf", math.abs(Probability.BinomialCdf(7, 20, 0.4) - Sum) < 1e-9)
    end)

    Case("probability failure paths", function()
        local Probability = Registry.ProbabilityDistributions
        local Success = pcall(function()
            Probability.NormalQuantile(1)
        end)
        Check("probability quantile endpoint asserts", Success == false)
        local CountSuccess = pcall(function()
            Probability.PoissonPmf(-1, 3)
        end)
        Check("probability negative count asserts", CountSuccess == false)
        local ProbabilitySuccess = pcall(function()
            Probability.BinomialCdf(1, 10, 1.5)
        end)
        Check("probability above one asserts", ProbabilitySuccess == false)
    end)

    if Failures > 0 then
        error(Failures .. " core regression case(s) failed", 0)
    end
    print("All core regression cases passed")
end

return Run
