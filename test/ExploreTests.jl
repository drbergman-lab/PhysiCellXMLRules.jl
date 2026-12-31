using PhysiCellXMLRules, RecipesBase, Test

const _MULTI_FIXTURE = joinpath(@__DIR__, "assets", "multi_signal_rules.xml")

@testset "evaluateBehavior, exportInteractiveHTML, and the plot recipe" begin
    rules = parseRulesXML(_MULTI_FIXTURE)
    @test isvalid(validateRulesXML(_MULTI_FIXTURE))
    rule = only(filter(ruleset -> ruleset.cell_type == "oxygen_and_low_pressure", rules.rulesets)).rules[1]
    @test evaluateBehavior(rule, Dict("oxygen" => 40.0, "pressure" => 0.0)) > 0.9
    mktempdir() do dir
        path = joinpath(dir, "explorer.html")
        exportInteractiveHTML(path, _MULTI_FIXTURE)
        @test occursin("oxygen_and_low_pressure", read(path, String))
        @test_throws AssertionError exportInteractiveHTML(path, rules)
        exportInteractiveHTML(path, rules; force=true)
        @test occursin("oxygen_and_low_pressure", read(path, String))
    end
    @test hasmethod(RecipesBase.apply_recipe, Tuple{AbstractDict{Symbol,Any}, BehaviorRule})
end
