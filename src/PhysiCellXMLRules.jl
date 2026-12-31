module PhysiCellXMLRules

using Reexport

#=
The rules themselves are those of BehaviorRules.jl: the names, the checks, the
formulas, the types that hold rules, the XML and CSV files, the explorer page,
and the plots. This package keeps the names PhysiCell tools call them by, what
PhysiCell accepts of the rules, and a printed summary of rules. Everything
BehaviorRules exports is exported here too, so `using PhysiCellXMLRules` is
enough to build, read, and evaluate rules.
=#
@reexport using BehaviorRules

#! BehaviorRules reads and writes CSV files only once the CSV package is loaded
import CSV

include("rules.jl")
include("csv.jl")
include("summarize.jl")

end
