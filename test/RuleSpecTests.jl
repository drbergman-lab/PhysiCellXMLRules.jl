using PhysiCellXMLRules, Test
import BehaviorRules

@testset "names from BehaviorRules are exported" begin
    for name in (:canonicalSignalType, :canonicalAggregator, :canonicalMediator, :canonicalBehaviorType, :canonicalDirection,
                 :canonicalResponse, :signalTypeNames, :elementNames, :ValidationIssue, :validateElements,
                 :validateHillParameters, :validateLinearParameters, :validateHeavisideParameters, :validateResponseLimits,
                 :validateBehaviorEndpoints, :throwOnError, :partialHillResponse, :saturatingResponse, :hillResponse,
                 :linearResponse, :heavisideResponse, :referenceDifference, :aggregateResponse, :mediateResponse,
                 :UnsupportedRuleError)
        @test Base.isexported(PhysiCellXMLRules, name)
        @test getfield(PhysiCellXMLRules, name) === getfield(BehaviorRules, name)
    end
end

_ruleSpecXML(signal) = """
<behavior_rulesets><behavior_ruleset name="c"><behavior name="b"><increasing_signals>
<max_response>1.0</max_response>$signal</increasing_signals></behavior></behavior_ruleset></behavior_rulesets>
"""

@testset "elementNames match the parser" begin
    values = Dict("half_max" => "2", "hill_power" => "2", "signal_min" => "1", "signal_max" => "2",
                  "threshold" => "1", "applies_to_dead" => "0", "type" => "decreasing",
                  "reference" => "<type>increasing</type><value>1</value>")
    signalXML(type, names) = """<signal name="x" type="$type">$(join("<$n>$(values[n])</$n>" for n in names))</signal>"""
    mktempdir() do dir
        path = joinpath(dir, "rules.xml")
        for type in ("partial_hill", "hill", "linear", "heaviside", "identity")
            required, optional = elementNames(type)
            write(path, _ruleSpecXML(signalXML(type, (required..., optional...))))
            @test isempty(validateRulesXML(path))
            for omitted in required
                write(path, _ruleSpecXML(signalXML(type, filter(!=(omitted), required))))
                @test_throws ArgumentError parseRulesXML(path)
            end
            #! an omitted <applies_to_dead> means false
            write(path, _ruleSpecXML(signalXML(type, required)))
            @test !only(parseRulesXML(path)[1].behaviors[1].signal.increasing_signal.signals).applies_to_dead
        end
    end
end

@testset "a behavior with no signals" begin
    mktempdir() do dir
        path = joinpath(dir, "rules.xml")
        write(path, """<behavior_rulesets><behavior_ruleset name="c"><behavior name="b"><base_value>2.0</base_value></behavior></behavior_ruleset></behavior_rulesets>""")
        behavior = only((@test_logs (:warn, r"has no signals") parseRulesXML(path))[1].behaviors)
        @test behavior.signal.base == 2.0
        report = @test_logs validateRulesXML(path)
        @test isvalid(report) && any(i -> occursin("no signals", i.message), report.issues)
    end
end

@testset "Heaviside synonyms in files" begin
    mktempdir() do dir
        path_to_xml, path_to_csv = joinpath(dir, "rules.xml"), joinpath(dir, "rules.csv")
        for type in ("step", "Switch")
            write(path_to_xml, _ruleSpecXML("""<signal name="x" type="$type"><threshold>1.0</threshold><applies_to_dead>0</applies_to_dead></signal>"""))
            @test isvalid(validateRulesXML(path_to_xml))
            signal = only(parseRulesXML(path_to_xml)[1].behaviors[1].signal.increasing_signal.signals)
            @test signal isa PhysiCellXMLRules.HeavisideSignal
            exportCSVRules(path_to_csv, path_to_xml; force=true)
            @test "c,x,increases (heaviside),b,1.0,1.0,,0" in readlines(path_to_csv)
        end
        write(path_to_csv, "c,x,increases (step),b,1.0,1.0,,0\n")
        writeXMLRules(path_to_xml, path_to_csv; force=true)
        @test occursin("type=\"heaviside\"", read(path_to_xml, String))
    end
end

@testset "tree constructors store canonical names" begin
    P = PhysiCellXMLRules
    signal = P.LinearSignal("x", 0.0, 1.0, false, "Decreasing")
    @test signal.type == "decreasing"
    aggregator = P.AggregatorSignal(P.AbstractSignal[signal], "Geometric Mean")
    @test aggregator.aggregator == "geometric_mean"
    mediator = P.MediatorSignal(aggregator, P.AggregatorSignal(P.AbstractSignal[]), nothing, nothing, nothing, "increasing dominant")
    @test mediator.mediator == "increasing_dominant"
    @test P.Behavior("b", mediator, "Accumulator").type == "accumulator"
    @test_throws AssertionError P.AggregatorSignal(P.AbstractSignal[signal], "bogus")
end
