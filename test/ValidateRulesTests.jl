using PhysiCellXMLRules, Test

const _FIXTURE = joinpath(@__DIR__, "assets", "extended_cell_rules.xml")

@testset "validateRulesXML — fixture is valid" begin
    report = validateRulesXML(_FIXTURE)
    @test isvalid(report)
end

@testset "validateRulesXML — missing file" begin
    report = validateRulesXML("does_not_exist.xml")
    @test !isvalid(report)
    @test occursin("not found", report.issues[1].message)
end

@testset "validateRulesXML — bad XML" begin
    mktemp() do path, io
        write(io, "<unfinished>")
        close(io)
        report = validateRulesXML(path)
        @test !isvalid(report)
    end
end

@testset "validateRulesXML — wrong root" begin
    mktemp() do path, io
        write(io, "<?xml version=\"1.0\"?><wrong/>")
        close(io)
        report = validateRulesXML(path)
        @test !isvalid(report)
        @test occursin("root element", report.issues[1].message)
    end
end

@testset "validateRulesXML — per-behavior error accumulation" begin
    # Two bad behaviors in one file: both should be reported.
    mktemp() do path, io
        write(io, """
        <behavior_rulesets>
          <behavior_ruleset name="c">
            <behavior name="bad1">
              <increasing_signals><signal name="x" type="bogus">
                <applies_to_dead>0</applies_to_dead></signal></increasing_signals>
            </behavior>
            <behavior name="bad2">
              <increasing_signals><signal name="y" type="hill">
                <hill_power>2</hill_power>
                <applies_to_dead>0</applies_to_dead></signal></increasing_signals>
            </behavior>
          </behavior_ruleset>
        </behavior_rulesets>
        """)
        close(io)
        report = validateRulesXML(path)
        @test !isvalid(report)
        @test PhysiCellXMLRules.nerrors(report) == 2
    end
end

@testset "validateRulesXML — semantic warnings" begin
    # Accumulator without behavior_saturation and with positive base_value
    mktemp() do path, io
        write(io, """
        <behavior_rulesets><behavior_ruleset name="c">
          <behavior name="b">
            <type>accumulator</type>
            <base_value>0.05</base_value>
            <increasing_signals>
              <max_response>0.2</max_response>
              <signal name="x" type="heaviside">
                <threshold>1</threshold>
                <applies_to_dead>0</applies_to_dead>
              </signal>
            </increasing_signals>
          </behavior>
        </behavior_ruleset></behavior_rulesets>
        """)
        close(io)
        report = validateRulesXML(path)
        @test isvalid(report)  # warnings only, not errors
        @test PhysiCellXMLRules.nwarnings(report) >= 2
    end
end

@testset "validateRulesXML — redundant direction on Hill" begin
    mktemp() do path, io
        write(io, """
        <behavior_rulesets><behavior_ruleset name="c"><behavior name="b">
          <increasing_signals><signal name="x" type="hill">
            <type>increasing</type>
            <half_max>1</half_max><hill_power>2</hill_power>
            <applies_to_dead>0</applies_to_dead>
          </signal></increasing_signals>
        </behavior></behavior_ruleset></behavior_rulesets>
        """)
        close(io)
        report = validateRulesXML(path)
        @test isvalid(report)
        @test any(i -> occursin("redundant", i.message), report.issues)
    end
end

@testset "validateElements" begin
    messages(issues) = [i.message for i in issues]
    @test isempty(validateElements("hill", ["half_max", "hill_power", "applies_to_dead", "reference"]))
    @test isempty(validateElements("behavior", (n for n in ("type", "increasing_signals"))))
    @test isempty(validateElements("increasing_signals", ["signal", "signal"]))

    issues = validateElements("Step", ["threshhold", "threshhold", "applies_to_dead"]; location="here")
    @test length(issues) == 2
    @test all(i -> i.severity == :error && i.where == "here", issues)
    @test occursin("<threshhold>", issues[1].message)
    @test occursin("missing required <threshold>", issues[2].message)

    issue = only(validateElements("identity", ["type", "applies_to_dead"]))
    @test issue.severity == :warning
    for kind in ("behavior", "mediator")
        @test occursin("at least one", only(messages(validateElements(kind, ["base_value"]))))
    end
    @test_throws ArgumentError validateElements("bogus", String[])
end

@testset "parameter checks" begin
    isok(issues) = isempty(issues)
    iserror(issues) = !isempty(issues) && all(i -> i.severity == :error, issues)

    @test isok(validateHillParameters(0.5, 4))
    for bad in (0.0, -1.0, NaN, Inf)
        @test iserror(validateHillParameters(bad, 4))
        @test iserror(validateHillParameters(0.5, bad))
        @test length(validateHillParameters(bad, bad)) == 2
    end
    @test isok(validateHillParameters(30, 2; reference=20))
    @test iserror(validateHillParameters(20, 2; reference=20))
    @test isok(validateHillParameters(0, 2; reference=20, increasing=false))
    @test iserror(validateHillParameters(30, 2; reference=20, increasing=false))

    @test isok(validateLinearParameters(1, 2))
    for (lo, hi) in ((2, 2), (3, 2), (NaN, 2), (1, Inf))
        @test iserror(validateLinearParameters(lo, hi))
    end
    @test isok(validateHeavisideParameters(-3))
    @test iserror(validateHeavisideParameters(NaN))
    @test only(validateHeavisideParameters(Inf; location="here")).where == "here"

    for limits in ((0, 1, 2), (1, 1, 1), (nothing, 1, 2), (0, nothing, 2), (nothing, nothing, nothing))
        @test isok(validateResponseLimits(limits...))
    end
    for limits in ((2, 1, 3), (0, 1, 0.5), (2, nothing, 1), (0, NaN, 1))
        @test iserror(validateResponseLimits(limits...))
    end

    for (type, above, below) in (("accumulator", isok, iserror), ("Attenuator", iserror, isok))
        @test above(validateBehaviorEndpoints(type, 1, 2))
        @test below(validateBehaviorEndpoints(type, 2, 1))
        @test isok(validateBehaviorEndpoints(type, 1, 1))
        @test isok(validateBehaviorEndpoints(type, nothing, 1))
        @test iserror(validateBehaviorEndpoints(type, 1, NaN))
    end
    @test isok(validateBehaviorEndpoints("setter", nothing, nothing))
    @test iserror(validateBehaviorEndpoints("setter", nothing, 1))
    @test_throws ArgumentError validateBehaviorEndpoints("bogus", 1, 2)
end

@testset "throwOnError" begin
    warning = ValidationIssue(:warning, "", "benign")
    @test isnothing(throwOnError(ValidationIssue[]))
    @test isnothing(throwOnError([warning]))
    issues = [warning; validateHillParameters(-1, -2; location="signal 'x'")]
    err = try throwOnError(issues) catch e; e end
    @test err isa ArgumentError
    @test occursin("signal 'x': <half_max>", err.msg)
    @test occursin("<hill_power>", err.msg)
    @test !occursin("benign", err.msg)
end
