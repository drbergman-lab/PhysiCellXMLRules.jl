using PhysiCellXMLRules, Test

const _RT_FIXTURES = [
    joinpath(@__DIR__, "assets", "extended_cell_rules.xml"),
    joinpath(@__DIR__, "assets", "multi_signal_rules.xml"),
]

@testset "writeXMLRules(rulesets) — parse → write → parse round-trip" begin
    for src in _RT_FIXTURES
        rulesets = parseRulesXML(src)
        out = joinpath(@__DIR__, "roundtrip_$(basename(src))")
        writeXMLRules(out, rulesets; force=true)
        round = parseRulesXML(out)
        @test round == rulesets
    end
end

@testset "id attributes — auto-assigned on sibling collision" begin
    # mean_aggregator carries four same-named "time" Heaviside signals.
    # On write, the writer must auto-assign ids 1..4 so the XML is
    # unambiguous and re-parses to four distinct signals.
    src = joinpath(@__DIR__, "assets", "extended_cell_rules.xml")
    rulesets = parseRulesXML(src)
    out = joinpath(@__DIR__, "roundtrip_ids_extended.xml")
    writeXMLRules(out, rulesets; force=true)

    xml_text = read(out, String)
    @test occursin("id=\"1\"", xml_text)
    @test occursin("id=\"4\"", xml_text)

    # A signal whose name is unique among its siblings gets no id, and the
    # four same-named signals read back as four.
    @test count("id=", xml_text) == count(r"id=\"[1-4]\"", xml_text)
    round = parseRulesXML(out)
    @test round == rulesets
    by = Dict(rs.cell_type => rs for rs in round)
    @test length(by["mean_aggregator"].rules[1].mediator.increasing.aggregator.inputs) == 4
end

@testset "id attributes — ids in a file are not kept" begin
    # An id only tells same-named siblings apart in a file, so the writer numbers them afresh.
    mktempdir() do dir
        src = joinpath(dir, "ids.xml")
        write(src, """<behavior_rulesets><behavior_ruleset name="custom_cell"><behavior name="custom:sample">
        <base_value>0.0</base_value><increasing_signals><aggregator>sum</aggregator><max_response>1.0</max_response>
        <signal name="time" type="heaviside" id="7"><threshold>10.0</threshold></signal>
        <signal name="time" type="heaviside" id="12"><threshold>20.0</threshold></signal>
        </increasing_signals></behavior></behavior_ruleset></behavior_rulesets>""")
        rules = parseRulesXML(src)
        @test [s.threshold for s in rules[1].rules[1].mediator.increasing.aggregator.inputs] == [10.0, 20.0]
        out = joinpath(dir, "ids_out.xml")
        writeXMLRules(out, rules)
        xml_text = read(out, String)
        @test occursin("id=\"1\"", xml_text) && occursin("id=\"2\"", xml_text)
        @test !occursin("id=\"7\"", xml_text)
        @test parseRulesXML(out) == rules
    end
end

@testset "nested aggregator <max_response> — ignored, then gone" begin
    xml = """
    <?xml version="1.0" encoding="UTF-8"?>
    <behavior_rulesets>
      <behavior_ruleset name="cell">
        <behavior name="cycle entry">
          <base_value>0.0</base_value>
          <increasing_signals>
            <aggregator>sum</aggregator>
            <max_response>1.0</max_response>
            <signal type="aggregator">
              <aggregator>max</aggregator>
              <max_response>0.25</max_response>
              <signal name="oxygen" type="partial_hill">
                <half_max>5.0</half_max>
                <hill_power>2.0</hill_power>
                <applies_to_dead>0</applies_to_dead>
              </signal>
            </signal>
            <signal type="aggregator">
              <aggregator>min</aggregator>
              <signal name="pressure" type="identity">
                <applies_to_dead>0</applies_to_dead>
              </signal>
            </signal>
          </increasing_signals>
        </behavior>
      </behavior_ruleset>
    </behavior_rulesets>
    """
    mktempdir() do dir
        src = joinpath(dir, "nested_max_response.xml")
        write(src, xml)

        #! the <max_response> of the nested aggregator has no effect and is not kept
        rules = @test_logs (:warn, r"<max_response> has no effect") parseRulesXML(src)
        branch = rules[1].rules[1].mediator.increasing
        @test branch.max_response == 1.0
        @test [aggregatorType(s) for s in branch.aggregator.inputs] == [:max, :min]

        out = joinpath(dir, "nested_max_response_roundtrip.xml")
        writeXMLRules(out, rules; force=true)
        @test (@test_logs parseRulesXML(out)) == rules
        @test count("<max_response>", read(out, String)) == 1

        io = IOBuffer()
        summarizeRulesXML(io, out)
        @test occursin("nested aggregator  [aggregator=max]", String(take!(io)))

        html_path = joinpath(dir, "nested_max_response.html")
        exportInteractiveHTML(html_path, out)
        @test occursin("\"composite\":\"aggregator\"", read(html_path, String))
    end
end
