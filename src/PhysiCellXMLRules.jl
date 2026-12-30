module PhysiCellXMLRules

using BehaviorRules

#=
The rules themselves are those of BehaviorRules.jl: the names, the checks, the
formulas, the types that hold rules, and the XML file. This package converts
PhysiCell's CSV rules to and from them and adds tools for looking at rules.
Everything BehaviorRules exports is exported here too, so `using
PhysiCellXMLRules` is enough to build, read, and evaluate rules.
=#
for name in names(BehaviorRules)
    name === :BehaviorRules || @eval export $name
end

include("rules.jl")
include("csv.jl")
include("summarize.jl")
include("dose_response.jl")
include("html.jl")

end
