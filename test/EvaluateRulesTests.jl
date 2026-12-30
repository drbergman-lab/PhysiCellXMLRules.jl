using PhysiCellXMLRules, Test
# Internal helpers (not part of the public API) pulled in for white-box tests:
using PhysiCellXMLRules: elementarySignals, suggestSignalRange

function _writeRule(signal::AbstractString)
    path = joinpath(mktempdir(), "rule.xml")
    write(path, """<behavior_rulesets><behavior_ruleset name="c"><behavior name="b">
    <increasing_signals><max_response>1.0</max_response>$signal</increasing_signals>
    </behavior></behavior_ruleset></behavior_rulesets>""")
    return path
end

const _FIXTURE = joinpath(@__DIR__, "assets", "extended_cell_rules.xml")

@testset "evaluateBehavior — reference shifts" begin
    # In a file the half-max is a value of the signal; from the reference it is 10 away.
    rule(direction, reference) = parseRulesXML(_writeRule("""<signal name="x" type="partial_hill">
        <reference><type>$direction</type><value>$reference</value></reference>
        <half_max>30.0</half_max><hill_power>2.0</hill_power></signal>"""))[1].rules[1]
    value(r, x) = evaluateBehavior(r, Dict("x" => x); b_base=0.0, b_max=1.0)
    saturating(x) = x / (1 + x)
    increasing = rule("increasing", 20.0)
    @test value(increasing, 10.0) ≈ 0.0  # below the reference
    @test value(increasing, 30.0) ≈ 0.5  # at half_max
    @test value(increasing, 40.0) ≈ saturating(((40 - 20) / (30 - 20))^2)
    decreasing = rule("decreasing", 60.0)
    @test value(decreasing, 70.0) ≈ 0.0
    @test value(decreasing, 30.0) ≈ 0.5
end

@testset "evaluateBehavior — known formulas" begin
    # Use sum aggregators so a single Heaviside passes through cleanly.
    mediator(kind) = Mediator(; kind=kind, decreasing=Branch([Heaviside("a", 0.5)], 0.0; kind=:sum),
                                increasing=Branch([Heaviside("b", 0.5)], 5.0; kind=:sum), base_value=1.0)
    b = BehaviorRule("b", mediator(:decreasing_dominant))
    @test evaluateBehavior(b, Dict("a"=>0.0,"b"=>0.0)) ≈ 1.0  # D=0, U=0: the base
    @test evaluateBehavior(b, Dict("a"=>0.0,"b"=>1.0)) ≈ 5.0  # D=0, U=1: the increasing max
    @test evaluateBehavior(b, Dict("a"=>1.0,"b"=>1.0)) ≈ 0.0  # D=1: the decreasing max

    # Neutral: b0 + D·(bm - b0) + U·(bM - b0)
    bn = BehaviorRule("b", mediator(:neutral))
    @test evaluateBehavior(bn, Dict("a"=>1.0,"b"=>1.0)) ≈ 1.0 + 1.0*(0.0-1.0) + 1.0*(5.0-1.0)
end

@testset "evaluateBehavior — keyword overrides and placeholders" begin
    b = BehaviorRule("b", Mediator(; increasing=Branch([Heaviside("x", 0.5)], 5.0; kind=:sum)))
    @test evaluateBehavior(b, Dict("x"=>1.0)) ≈ 5.0
    @test evaluateBehavior(b, Dict("x"=>1.0); b_max=10.0) ≈ 10.0
    @test evaluateBehavior(b, Dict("x"=>0.0)) ≈ 1.0            # placeholder base
    @test evaluateBehavior(b, Dict("x"=>0.0); b_base=3.0) ≈ 3.0
    #! with no max response in the rule the placeholder is used
    open_ended = BehaviorRule("b", Mediator(; increasing=Branch([Heaviside("x", 0.5)]; kind=:sum)))
    @test evaluateBehavior(open_ended, Dict("x"=>1.0)) ≈ 10.0
end

@testset "evaluateBehavior — a transformer of another signal" begin
    b = BehaviorRule("b", Mediator(; increasing=Branch([Linear(Aggregator(["x", "y"]; kind=:sum), 0.0, 4.0)], 1.0; kind=:sum), base_value=0.0))
    @test evaluateBehavior(b, Dict("x"=>1.0, "y"=>1.0)) ≈ 0.5
    @test isempty(PhysiCellXMLRules.elementarySignals(b))
end

@testset "evaluateBehavior — fixture rulesets" begin
    rulesets = parseRulesXML(_FIXTURE)
    by_name = Dict(rs.cell_type => rs for rs in rulesets)

    # increasing_partial_hill: at time=30 (half_max), partial_hill→1,
    # multivariate_hill agg→0.5, decreasing_dominant with D=0, U=0.5, b0=0, bM=1 → 0.5.
    b_inc = by_name["increasing_partial_hill"].rules[1]
    @test evaluateBehavior(b_inc, Dict("time"=>0.0); b_base=0.0) ≈ 0.0
    @test evaluateBehavior(b_inc, Dict("time"=>30.0); b_base=0.0) ≈ 0.5

    # heaviside ruleset: heaviside→{0,1}; sum agg passes it through; D=0, U∈{0,1}.
    b_hv = by_name["heaviside"].rules[1]
    @test evaluateBehavior(b_hv, Dict("time"=>29.9); b_base=0.0) ≈ 0.0
    @test evaluateBehavior(b_hv, Dict("time"=>30.0); b_base=0.0) ≈ 1.0

    # tent: at time=0 both branches give 0 → base. At t=20 inc=1, dec=0 → bM. At t=45,
    # inc=1 (clamped past 20), dec=linear(45,40→50,incr)=0.5; sum aggs both;
    # decreasing_dominant: 0.5·0 + 0.5·((1-1)·0 + 1·1) = 0.5.
    b_tent = by_name["tent"].rules[1]
    @test evaluateBehavior(b_tent, Dict("time"=>0.0);  b_base=0.0) ≈ 0.0
    @test evaluateBehavior(b_tent, Dict("time"=>20.0); b_base=0.0) ≈ 1.0
    @test evaluateBehavior(b_tent, Dict("time"=>45.0); b_base=0.0) ≈ 0.5
end

@testset "evaluateBehavior — missing signal raises" begin
    rulesets = parseRulesXML(_FIXTURE)
    b = rulesets[1].rules[1]
    @test_throws MissingSignalError evaluateBehavior(b, Dict("not_time"=>5.0))
end

@testset "evaluateBehavior — a custom mediator and aggregator with their functions" begin
    side = Branch(Aggregator(:custom, ["x", "y"], xs -> 2 * sum(xs)), 5.0)
    mediator = Mediator(:custom, Branch(), side, 1.0, (D, U, b_min, b_base, b_max) -> b_base + U * b_max)
    b = BehaviorRule("b", mediator)
    @test evaluateBehavior(b, Dict("x"=>1.0, "y"=>2.0)) ≈ 31.0
    @test evaluateBehavior(b, Dict("x"=>1.0, "y"=>2.0); b_base=0.0, b_max=1.0) ≈ 6.0
end

@testset "evaluateBehavior — custom raises UnsupportedRuleError" begin
    rulesets = parseRulesXML(_FIXTURE)
    by_name = Dict(rs.cell_type => rs for rs in rulesets)
    b_cm = by_name["custom_mediator"].rules[1]
    @test_throws UnsupportedRuleError evaluateBehavior(b_cm, Dict("time"=>5.0))

    b_ca = by_name["custom_aggregator"].rules[1]
    @test_throws UnsupportedRuleError evaluateBehavior(b_ca, Dict("time"=>5.0))
end

@testset "elementarySignals and suggestSignalRange" begin
    rulesets = parseRulesXML(_FIXTURE)
    by_name = Dict(rs.cell_type => rs for rs in rulesets)

    b_tent = by_name["tent"].rules[1]
    es = PhysiCellXMLRules.elementarySignals(b_tent)
    @test length(es) == 2
    @test all(s -> s.raw.name == "time", es)

    s = es[1]
    lo, hi = PhysiCellXMLRules.suggestSignalRange(s)
    @test lo < hi
end

@testset "evaluateBehavior — matches the response formulas in range" begin
    partial = PartialHill("x", 2.0, 1.5)
    hill = Hill("y", 0.5, 4.0)
    b = BehaviorRule("b", Mediator(; decreasing=Branch([partial], 0.0), increasing=Branch([partial, hill], 5.0), base_value=1.0))
    for x in (0.0, 0.3, 2.0, 50.0), y in (0.0, 0.5, 3.0)
        D = aggregateResponse("multivariate_hill", (partialHillResponse(x, 2.0, 1.5),))
        U = aggregateResponse("multivariate_hill", (partialHillResponse(x, 2.0, 1.5), hillResponse(y, 0.5, 4.0)))
        @test evaluateBehavior(b, Dict("x"=>x, "y"=>y)) ≈ mediateResponse("decreasing_dominant", D, U, 0.0, 1.0, 5.0)
    end
end
