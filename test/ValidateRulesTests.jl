using PhysiCellXMLRules, Test

const _FIXTURE = joinpath(@__DIR__, "assets", "extended_cell_rules.xml")

@testset "validateRulesFile — fixture is valid" begin
    report = validateRulesFile(_FIXTURE; profile=PHYSICELL_PROFILE)
    @test isvalid(report)
end

@testset "validateRulesFile — missing file" begin
    report = validateRulesFile("does_not_exist.xml"; profile=PHYSICELL_PROFILE)
    @test !isvalid(report)
    @test occursin("not found", report.issues[1].message)
end

@testset "validateRulesFile — bad XML" begin
    mktemp() do path, io
        write(io, "<unfinished>")
        close(io)
        report = validateRulesFile(path; profile=PHYSICELL_PROFILE)
        @test !isvalid(report)
    end
end

@testset "validateRulesFile — wrong root" begin
    mktemp() do path, io
        write(io, "<?xml version=\"1.0\"?><wrong/>")
        close(io)
        report = validateRulesFile(path; profile=PHYSICELL_PROFILE)
        @test !isvalid(report)
        @test occursin("root element", report.issues[1].message)
    end
end

@testset "validateRulesFile — per-behavior error accumulation" begin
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
        report = validateRulesFile(path; profile=PHYSICELL_PROFILE)
        @test !isvalid(report)
        @test count(i -> i.severity == :error, report.issues) == 2
    end
end

@testset "validateRulesFile — semantic warnings" begin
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
        report = validateRulesFile(path; profile=PHYSICELL_PROFILE)
        @test isvalid(report)  # warnings only, not errors
        @test count(i -> i.severity == :warning, report.issues) >= 2
    end
end

@testset "validateRulesFile — a direction on a Hill signal has no effect" begin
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
        report = validateRulesFile(path; profile=PHYSICELL_PROFILE)
        @test isvalid(report)
        @test any(i -> i.kind == :no_effect, report.issues)
    end
end
