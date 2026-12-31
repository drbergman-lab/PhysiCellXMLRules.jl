module PhysiCellXMLRules

using Reexport

#=
The rules themselves are those of BehaviorRules.jl: the names, the checks, the
formulas, the types that hold rules, the XML and CSV files, the summary, the
explorer page, and the plots. Everything BehaviorRules exports is exported here
too. What this package adds is what PhysiCell accepts of the rules, and the
names its XML reader and validator have had here.
=#
@reexport using BehaviorRules

include("rules.jl")

end
