export PHYSICELL_PROFILE

"""
    PHYSICELL_PROFILE

The `BehaviorRules.RuleProfile` of rules that PhysiCell reads: no constant
signals and no transformer of another signal. Pass it to
`BehaviorRules.validateRulesFile` or `BehaviorRules.validateRules` to check
rules against what PhysiCell accepts:

```julia
report = validateRulesFile("cell_rules.xml"; profile=PHYSICELL_PROFILE)
isvalid(report) || error("Rules XML has problems:\\n\$report")
```
"""
const PHYSICELL_PROFILE = RuleProfile(; name="PhysiCell", signal_types=collect(elementarySignalTypes()), composition=false)
