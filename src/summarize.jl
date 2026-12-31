export summarizeRulesXML, summarizeRules

"""
    summarizeRulesXML([io::IO=stdout,] path_to_xml::AbstractString)

Parse the rules XML at `path_to_xml` and print a human-readable, indented
summary of every behavior to `io`. Useful for quickly understanding what an
unfamiliar rules file does without scrolling through XML.

```julia
summarizeRulesXML("config/cell_rules.xml")
```

See also: [`summarizeRules`](@ref) (operates on an already-parsed
`BehaviorRules.Rules`), [`parseRulesXML`](@ref), and
[`validateRulesXML`](@ref).
"""
summarizeRulesXML(path::AbstractString) = summarizeRulesXML(stdout, path)
summarizeRulesXML(io::IO, path::AbstractString) = summarizeRules(io, parseRulesXML(path))

"""
    summarizeRules([io::IO=stdout,] rules)

Print a summary of rules already read: a `BehaviorRules.Rules` or a vector of
`BehaviorRuleset`.
"""
summarizeRules(rules::Union{Rules,AbstractVector{BehaviorRuleset}}) = summarizeRules(stdout, rules)
summarizeRules(io::IO, rules::Rules) = summarizeRules(io, rules.rulesets)
function summarizeRules(io::IO, rulesets::AbstractVector{BehaviorRuleset})
    for (i, ruleset) in enumerate(rulesets)
        i == 1 || println(io)
        println(io, "cell_type: ", ruleset.cell_type)
        for rule in ruleset.rules
            _summarizeRule(io, rule, 1)
        end
    end
end

function _summarizeRule(io::IO, rule::BehaviorRule, depth::Int)
    extras = [string(ruleType(rule))]
    if ruleType(rule) != :setter
        isnothing(rule.behavior_base) || push!(extras, "behavior_base=$(rule.behavior_base)")
        isnothing(rule.behavior_saturation) || push!(extras, "behavior_saturation=$(rule.behavior_saturation)")
    end
    println(io, "  "^depth, "behavior \"", rule.behavior, "\"  [", join(extras, ", "), "]")
    _summarizeSignal(io, rule.mediator, depth + 1)
end

function _summarizeSignal(io::IO, m::Mediator, depth::Int)
    suffix = isnothing(m.base_value) ? "" : "  [base_value=$(m.base_value)]"
    println(io, "  "^depth, "mediator: ", mediatorType(m), suffix)
    for (branch, label) in ((m.increasing, "increasing_signals"), (m.decreasing, "decreasing_signals"))
        isempty(branch.aggregator.inputs) && continue
        extras = ["aggregator=$(aggregatorType(branch.aggregator))"]
        isnothing(branch.max_response) || push!(extras, "max_response=$(branch.max_response)")
        println(io, "  "^(depth + 1), label, "  [", join(extras, ", "), "]")
        for input in branch.aggregator.inputs
            _summarizeSignal(io, input, depth + 2)
        end
    end
end

function _summarizeSignal(io::IO, a::Aggregator, depth::Int)
    println(io, "  "^depth, "nested aggregator  [aggregator=", aggregatorType(a), "]")
    for input in a.inputs
        _summarizeSignal(io, input, depth + 1)
    end
end

_summarizeSignal(io::IO, s::ConstantSignal, depth::Int) = println(io, "  "^depth, "constant ", s.value)

function _summarizeSignal(io::IO, s::AbstractSignal, depth::Int)
    e = _elementary(s)
    if isnothing(e)
        #! a transformer of another signal: its own line, then what it transforms
        println(io, "  "^depth, _describeTransformer(s), " of")
        return _summarizeSignal(io, s.input, depth + 1)
    end
    reference = isnothing(e.reference) ? "" : ", reference=$(_direction(isIncreasing(e.reference))) from $(e.reference.value)"
    println(io, "  "^depth, "signal \"", e.raw.name, "\": ", _describeTransformer(s),
            "  [applies_to_dead=", e.raw.applies_to_dead, reference, "]")
end

_describeTransformer(s::PartialHill) = "PartialHill(half_max=$(s.half_max), hill_power=$(s.hill_power))"
_describeTransformer(s::Hill) = "Hill(half_max=$(s.half_max), hill_power=$(s.hill_power))"
_describeTransformer(::Union{RawSignal,Reference}) = "Identity"
_describeTransformer(s::Linear) = "Linear($(_direction(isIncreasing(s))), signal_min=$(s.signal_min), signal_max=$(s.signal_max))"
_describeTransformer(s::Heaviside) = "Heaviside($(_direction(isIncreasing(s))), threshold=$(s.threshold))"

#=
A transformer of one raw signal: the raw signal, and the reference if there is
one. `nothing` for anything else, such as a transformer of an aggregator.
=#
function _elementary(s::AbstractSignal)
    s isa RawSignal && return (raw=s, reference=nothing)
    s isa Union{Reference,PartialHill,Hill,Linear,Heaviside} || return nothing
    input = s.input
    input isa RawSignal && return (raw=input, reference=s isa Reference ? s : nothing)
    s isa Union{PartialHill,Hill} && input isa Reference && input.input isa RawSignal && return (raw=input.input, reference=input)
    return nothing
end

_direction(increasing::Bool) = increasing ? "increasing" : "decreasing"
