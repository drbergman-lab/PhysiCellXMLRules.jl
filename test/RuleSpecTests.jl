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
            #! the optional <signal> is the other way to give the input, in place of the name
            write(path, _ruleSpecXML(signalXML(type, (required..., filter(!=("signal"), optional)...))))
            @test isempty(validateRulesFile(path; profile=PHYSICELL_PROFILE))
            for omitted in required
                write(path, _ruleSpecXML(signalXML(type, filter(!=(omitted), required))))
                @test_throws ArgumentError readRules(path)
            end
            #! an omitted <applies_to_dead> means false
            write(path, _ruleSpecXML(signalXML(type, required)))
            signal = only(readRules(path)[1].rules[1].mediator.increasing.aggregator.inputs)
            @test !(signal isa RawSignal ? signal : signal.input).applies_to_dead
        end
    end
end

@testset "a behavior with no signals" begin
    mktempdir() do dir
        path = joinpath(dir, "rules.xml")
        write(path, """<behavior_rulesets><behavior_ruleset name="c"><behavior name="b"><base_value>2.0</base_value></behavior></behavior_ruleset></behavior_rulesets>""")
        behavior = only((@test_logs (:warn, r"no signals") readRules(path))[1].rules)
        @test behavior.mediator.base_value == 2.0
        report = @test_logs validateRulesFile(path; profile=PHYSICELL_PROFILE)
        @test isvalid(report) && any(i -> occursin("no signals", i.message), report.issues)
    end
end

@testset "Heaviside synonyms in files" begin
    mktempdir() do dir
        path_to_xml, path_to_csv = joinpath(dir, "rules.xml"), joinpath(dir, "rules.csv")
        for type in ("step", "Switch")
            write(path_to_xml, _ruleSpecXML("""<signal name="x" type="$type"><threshold>1.0</threshold><applies_to_dead>0</applies_to_dead></signal>"""))
            @test isvalid(validateRulesFile(path_to_xml; profile=PHYSICELL_PROFILE))
            signal = only(readRules(path_to_xml)[1].rules[1].mediator.increasing.aggregator.inputs)
            @test signal isa Heaviside
            xmlToCSV(path_to_csv, path_to_xml; force=true)
            @test "c,x,increases (heaviside),b,1.0,1.0,,0" in readlines(path_to_csv)
        end
        write(path_to_csv, "c,x,increases (step),b,1.0,1.0,,0\n")
        csvToXML(path_to_xml, path_to_csv; force=true)
        @test occursin("type=\"heaviside\"", read(path_to_xml, String))
    end
end

@testset "everything BehaviorRules exports is exported here" begin
    @test all(name -> name === :BehaviorRules || Base.isexported(PhysiCellXMLRules, name), names(PhysiCellXMLRules.BehaviorRules))
    @test Linear("x", 0.0, 1.0; increasing=false) isa AbstractSignal
    @test aggregatorType(Aggregator([Linear("x", 0.0, 1.0)]; kind="Geometric Mean")) == :geometric_mean
end
