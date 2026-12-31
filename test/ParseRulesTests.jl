using PhysiCellXMLRules, Test

const _FIXTURE = joinpath(@__DIR__, "assets", "extended_cell_rules.xml")

@testset "parseRulesXML — extended_cell_rules.xml" begin
    rulesets = parseRulesXML(_FIXTURE)
    @test length(rulesets) > 0
    @test all(rs -> rs isa BehaviorRuleset, rulesets)

    # All behaviors in the fixture target "custom:sample".
    @test rulesets isa Rules
    @test all(rs -> all(b -> b.behavior == "custom:sample", rs.rules), rulesets)

    by_cell = Dict(rs.cell_type => rs.rules[1] for rs in rulesets)
    @test haskey(by_cell, "increasing_partial_hill")
    @test haskey(by_cell, "accumulator")
    @test haskey(by_cell, "custom_mediator")

    # Accumulator carries behavior_saturation / behavior_base on the rule,
    # base_value on the mediator.
    acc = by_cell["accumulator"]
    @test ruleType(acc) == :accumulator
    @test acc.behavior_saturation == 1.0
    @test acc.mediator.base_value == -0.05

    # Custom mediator survives parsing.
    cm = by_cell["custom_mediator"]
    @test mediatorType(cm.mediator) == :custom

    # Custom aggregator survives parsing.
    ca = by_cell["custom_aggregator"]
    @test aggregatorType(ca.mediator.increasing.aggregator) == :custom

    # PartialHill reference round-trips.
    dec = by_cell["decreasing_partial_hill"]
    sig = dec.mediator.increasing.aggregator.inputs[1]
    @test sig isa PartialHill
    @test sig.input isa Reference
    @test !isIncreasing(sig.input)
    @test sig.input.value == 60.0
end

@testset "parseRulesXML — name normalisation" begin
    # CamelCase, snake_case, and space-separated names should all parse.
    mktemp() do path, io
        write(io, """
        <?xml version="1.0" encoding="UTF-8"?>
        <behavior_rulesets>
          <behavior_ruleset name="cell">
            <behavior name="b">
              <mediator>Decreasing Dominant</mediator>
              <increasing_signals>
                <aggregator>multivariate hill</aggregator>
                <max_response>1.0</max_response>
                <signal name="oxygen" type="PartialHill">
                  <half_max>0.5</half_max>
                  <hill_power>2</hill_power>
                  <applies_to_dead>0</applies_to_dead>
                </signal>
              </increasing_signals>
            </behavior>
          </behavior_ruleset>
        </behavior_rulesets>
        """)
        close(io)
        rulesets = parseRulesXML(path)
        @test mediatorType(rulesets[1].rules[1].mediator) == :decreasing_dominant
        @test aggregatorType(rulesets[1].rules[1].mediator.increasing.aggregator) == :multivariate_hill
    end
end

@testset "parseRulesXML — <max_response> in a nested aggregator is ignored with a warning" begin
    mktemp() do path, io
        write(io, """
        <behavior_rulesets><behavior_ruleset name="c"><behavior name="b">
        <increasing_signals><max_response>1.0</max_response>
        <signal type="aggregator"><aggregator>sum</aggregator><max_response>0.5</max_response>
        <signal name="x" type="identity"><applies_to_dead>0</applies_to_dead></signal>
        </signal></increasing_signals>
        </behavior></behavior_ruleset></behavior_rulesets>
        """)
        close(io)
        m = (@test_logs (:warn, r"<max_response> has no effect") parseRulesXML(path))[1].rules[1].mediator
        @test m.increasing.max_response == 1.0
        nested = m.increasing.aggregator.inputs[1]
        @test nested isa Aggregator
        @test aggregatorType(nested) == :sum
        @test any(i -> i.kind == :no_effect, validateRulesXML(path).issues)
    end
end

@testset "parseRulesXML — errors" begin
    # Unknown signal type
    mktemp() do path, io
        write(io, """
        <behavior_rulesets><behavior_ruleset name="c"><behavior name="b">
        <increasing_signals><signal name="x" type="bogus">
        <applies_to_dead>0</applies_to_dead></signal></increasing_signals>
        </behavior></behavior_ruleset></behavior_rulesets>
        """)
        close(io)
        @test_throws ArgumentError parseRulesXML(path)
    end

    # Missing required half_max
    mktemp() do path, io
        write(io, """
        <behavior_rulesets><behavior_ruleset name="c"><behavior name="b">
        <increasing_signals><signal name="x" type="partial_hill">
        <hill_power>2</hill_power>
        <applies_to_dead>0</applies_to_dead></signal></increasing_signals>
        </behavior></behavior_ruleset></behavior_rulesets>
        """)
        close(io)
        @test_throws ArgumentError parseRulesXML(path)
    end
end
