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

    if Failures > 0 then
        error(Failures .. " core regression case(s) failed", 0)
    end
    print("All core regression cases passed")
end

return Run
