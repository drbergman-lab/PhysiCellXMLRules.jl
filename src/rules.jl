export parseRulesXML, validateRulesXML, evaluateBehavior, PHYSICELL_PROFILE

#=
PhysiCell's conventions on top of BehaviorRules: a signal is one transformer of
one named signal, which is what a CSV row and the explorer can show.
=#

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

#=
A transformer of one raw signal, in the terms of a PhysiCell rule: the type,
the raw signal, and the reference if there is one. `nothing` for anything
else, such as a transformer of an aggregator.
=#
struct _Elementary
    signal::AbstractSignal
    type::String
    raw::RawSignal
    reference::Union{Nothing,Reference}
end

_elementary(s::RawSignal) = _Elementary(s, "identity", s, nothing)
_elementary(s::Reference) = s.input isa RawSignal ? _Elementary(s, "identity", s.input, s) : nothing
function _elementary(s::Union{PartialHill,Hill})
    reference = s.input isa Reference ? s.input : nothing
    raw = isnothing(reference) ? s.input : reference.input
    return raw isa RawSignal ? _Elementary(s, s isa Hill ? "hill" : "partial_hill", raw, reference) : nothing
end
_elementary(s::Linear) = s.input isa RawSignal ? _Elementary(s, "linear", s.input, nothing) : nothing
_elementary(s::Heaviside) = s.input isa RawSignal ? _Elementary(s, "heaviside", s.input, nothing) : nothing
_elementary(::AbstractSignal) = nothing

_direction(increasing::Bool) = increasing ? "increasing" : "decreasing"

#=
The elementary signals of a rule, increasing side first. A signal that is not
elementary is left out: the tools that use this show one transformer per raw
signal.
=#
function elementarySignals(rule::BehaviorRule)
    out = _Elementary[]
    for branch in (rule.mediator.increasing, rule.mediator.decreasing), input in branch.aggregator.inputs
        elementary = _elementary(input)
        isnothing(elementary) || push!(out, elementary)
    end
    return out
end

# Placeholders for a rule that leaves these to the simulator, so that it can still be explored.
const _DEFAULT_B_MIN  = 0.1
const _DEFAULT_B_BASE = 1.0
const _DEFAULT_B_MAX  = 10.0

"""
    evaluateBehavior(rule::BehaviorRules.BehaviorRule, signals::AbstractDict{<:AbstractString,<:Real};
                     b_min=nothing, b_base=nothing, b_max=nothing) -> Float64

Evaluate `rule` at the given raw signal values. For a setter the result is the
value of the behavior, and for an accumulator or attenuator it is the rate of
change of the behavior.

`signals` must have a value for every raw signal of the rule; otherwise a
`MissingSignalError` is thrown. `b_min`, `b_base`, and `b_max` replace the
decreasing max response, the base value, and the increasing max response of
the rule, to explore what it would do with others. Where the rule has none
and none is given, the placeholders `0.1`, `1.0`, and `10.0` are used; in a
simulation these come from the cell type instead, as in
`BehaviorRules.evaluateRule`.
"""
function evaluateBehavior(rule::BehaviorRule, signals::AbstractDict{<:AbstractString,<:Real};
                          b_min::Union{Nothing,Real}=nothing, b_base::Union{Nothing,Real}=nothing, b_max::Union{Nothing,Real}=nothing)
    mediator = rule.mediator
    D = evaluateSignal(mediator.decreasing.aggregator, signals)
    U = evaluateSignal(mediator.increasing.aggregator, signals)
    bm = something(b_min, mediator.decreasing.max_response, _DEFAULT_B_MIN)
    b0 = something(b_base, mediator.base_value, _DEFAULT_B_BASE)
    bM = something(b_max, mediator.increasing.max_response, _DEFAULT_B_MAX)
    isnothing(mediator.custom) || return float(mediator.custom(D, U, bm, b0, bM))
    return float(mediateResponse(Val(mediatorType(mediator)), D, U, bm, b0, bM))
end

#=
A range to vary the raw signal of an elementary signal over when plotting:
from where the transformer is off to well past where it is on.
=#
function suggestSignalRange(e::_Elementary)
    s = e.signal
    if s isa Linear
        width = s.signal_max - s.signal_min
        return (s.signal_min - 0.2width, s.signal_max + 0.2width)
    elseif s isa Heaviside
        return (s.threshold - 1, s.threshold + 1)
    end
    reference = e.reference
    if s isa Union{PartialHill,Hill}
        isnothing(reference) && return (0.0, 3.0 * s.half_max)
        distance = s.half_max_distance
        return isIncreasing(reference) ? (reference.value, reference.value + 3 * distance) : (reference.value - 3 * distance, reference.value)
    end
    base = isnothing(reference) ? 0.0 : reference.value
    return (base, base + 1.0)
end
