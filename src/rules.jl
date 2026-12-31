export parseRulesXML, validateRulesXML, PHYSICELL_PROFILE

"""
    PHYSICELL_PROFILE

The `BehaviorRules.RuleProfile` of rules that PhysiCell reads: no constant
signals and no transformer of another signal. It is the default profile of
[`validateRulesXML`](@ref).
"""
const PHYSICELL_PROFILE = RuleProfile(; name="PhysiCell", signal_types=collect(elementarySignalTypes()), composition=false)

"""
    parseRulesXML(path_to_xml::AbstractString) -> BehaviorRules.Rules

Read a PhysiCell rules XML file into the rule types of BehaviorRules.jl. This
is `BehaviorRules.readRules`.

Every error in the file is thrown as one `ArgumentError`. An element that is
not part of the format and a behavior with no signals are logged as warnings.
To collect the findings in a report instead, use [`validateRulesXML`](@ref).

Signal type, mediator, and aggregator names are matched without regard to
case, spaces, underscores, or hyphens, and the signal types `"step"` and
`"switch"` are read as `"heaviside"`.
"""
function parseRulesXML(path_to_xml::AbstractString)
    @assert isfile(path_to_xml) "Rules XML file not found: $(path_to_xml)"
    return readRules(path_to_xml)
end

"""
    validateRulesXML(path_to_xml::AbstractString; profile=PHYSICELL_PROFILE) -> ValidationReport

Check a PhysiCell rules XML file and return a `ValidationReport`. The errors
of every behavior are collected, so one bad behavior does not stop the others
from being checked, and warnings are included, such as an accumulator with no
saturation. `profile` is the part of the rules standard to check against; the
default is what PhysiCell reads.

```julia
report = validateRulesXML("cell_rules.xml")
isvalid(report) || error("Rules XML has problems:\\n\$report")
```
"""
validateRulesXML(path_to_xml::AbstractString; profile::RuleProfile=PHYSICELL_PROFILE) =
    validateRulesFile(path_to_xml; profile=profile)
