using PhysiCellXMLRules, Test

@testset "canonical names" begin
    for name in ("heaviside", "Heaviside", "step", "Step", "switch", "Switch", "SWITCH")
        @test canonicalSignalType(name) == "heaviside"
    end
    for name in ("partial_hill", "partialhill", "partial hill", "PartialHill", "Partial-Hill")
        @test canonicalSignalType(name) == "partial_hill"
    end
    for name in ("hill", "linear", "identity", "mediator", "aggregator")
        @test canonicalSignalType(uppercasefirst(name)) == name
    end
    for name in ("", "stepp", "heavy", "sum")
        @test isnothing(canonicalSignalType(name))
    end

    @test canonicalAggregator("Geometric Mean") == "geometric_mean"
    @test isnothing(canonicalAggregator("average"))
    @test canonicalMediator("Increasing Dominant") == "increasing_dominant"
    @test isnothing(canonicalMediator("dominant"))
    @test canonicalBehaviorType("Accumulator") == "accumulator"
    @test isnothing(canonicalBehaviorType("accumulate"))
    @test canonicalDirection(" Decreasing ") == "decreasing"
    @test isnothing(canonicalDirection("decreases"))
    @test canonicalResponse(" Increases ") == "increases"
    @test canonicalResponse("DECREASES") == "decreases"
    for name in ("", "decrease", "increasing", "increases (hill)")
        @test isnothing(canonicalResponse(name))
    end

    @test signalTypeNames("Step") == ("heaviside", "step", "switch")
    @test signalTypeNames("hill") == ("hill",)
    @test_throws ArgumentError signalTypeNames("bogus")
end

@testset "elementNames" begin
    @test elementNames("step") == elementNames("heaviside")
    @test elementNames("PartialHill") == elementNames("hill")
    @test elementNames("decreasing_signals") == elementNames("aggregator")
    @test "behavior_saturation" in elementNames("behavior").optional
    @test_throws ArgumentError elementNames("bogus")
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
        end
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
