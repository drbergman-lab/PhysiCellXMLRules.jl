module PhysiCellXMLRules

using BehaviorRules

# The rule names, parameter checks, and response formulas are those of BehaviorRules.jl.
export canonicalSignalType, canonicalAggregator, canonicalMediator
export canonicalBehaviorType, canonicalDirection, canonicalResponse
export signalTypeNames, elementNames
export ValidationIssue
export validateElements, validateHillParameters, validateLinearParameters, validateHeavisideParameters
export validateResponseLimits, validateBehaviorEndpoints, throwOnError
export partialHillResponse, saturatingResponse, hillResponse
export linearResponse, heavisideResponse, referenceDifference
export aggregateResponse, mediateResponse
export UnsupportedRuleError

include("helpers.jl")
include("write_xml.jl")
include("parse_xml.jl")
include("validate.jl")
include("summarize.jl")
include("evaluate.jl")
include("dose_response.jl")
include("html.jl")
include("export.jl")

end
