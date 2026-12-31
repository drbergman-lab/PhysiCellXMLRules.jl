module PhysiCellXMLRules

using Reexport

#=
The rules themselves are those of BehaviorRules.jl: the names, the checks, the
formulas, the types that hold rules, the XML and CSV files, and the plots. This
package converts PhysiCell's rules files between the two formats and prints
summaries of them.
Everything BehaviorRules exports is exported here too, so `using
PhysiCellXMLRules` is enough to build, read, and evaluate rules.
=#
@reexport using BehaviorRules

include("rules.jl")
include("csv.jl")
include("summarize.jl")

end
