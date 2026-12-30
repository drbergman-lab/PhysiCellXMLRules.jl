using LightXML

export ValidationIssue, ValidationReport, validateRulesXML
export validateElements, validateHillParameters, validateLinearParameters, validateHeavisideParameters
export validateResponseLimits, validateBehaviorEndpoints, throwOnError

"""
    ValidationIssue(severity::Symbol, where::String, message::String)

A single finding from [`validateRulesXML`](@ref) or one of the checks on parsed
values, such as [`validateHillParameters`](@ref). `severity` is `:error`
(the file is not a valid rules XML) or `:warning` (likely benign, but the
ruleset may not behave as intended).
"""
struct ValidationIssue
    severity::Symbol
    where::String
    message::String
end

"""
    ValidationReport(path::AbstractString, issues::Vector{ValidationIssue})

The result of validating a rules XML. `isvalid(report)` is `true` iff no
issues have severity `:error`. `isempty(report)` is `true` iff there are no
issues at all (errors *or* warnings). Pretty-printed by `Base.show`.
"""
struct ValidationReport
    path::String
    issues::Vector{ValidationIssue}
end

Base.isempty(r::ValidationReport) = isempty(r.issues)
Base.isvalid(r::ValidationReport) = !any(i -> i.severity == :error, r.issues)
nerrors(r::ValidationReport) = count(i -> i.severity == :error, r.issues)
nwarnings(r::ValidationReport) = count(i -> i.severity == :warning, r.issues)

function Base.show(io::IO, ::MIME"text/plain", r::ValidationReport)
    println(io, "ValidationReport for $(r.path)")
    if isempty(r.issues)
        print(io, "  ✓ no issues found")
        return
    end
    println(io, "  $(nerrors(r)) error(s), $(nwarnings(r)) warning(s)")
    for issue in r.issues
        tag = issue.severity == :error ? "ERROR" : "WARN "
        println(io, "  [$tag] $(issue.where): $(issue.message)")
    end
end

Base.show(io::IO, r::ValidationReport) = show(io, MIME("text/plain"), r)

"""
    validateRulesXML(path_to_xml::AbstractString) -> ValidationReport

Validate a PhysiCell rules XML file and return a [`ValidationReport`](@ref).
Errors per behavior are collected (one bad behavior does not stop validation
of the rest), and semantic warnings (e.g. an accumulator missing a saturation
limit) are also surfaced.

```julia
report = validateRulesXML("cell_rules.xml")
isvalid(report) || error("Rules XML has problems:\\n\$report")
```
"""
function validateRulesXML(path_to_xml::AbstractString)
    issues = ValidationIssue[]

    if !isfile(path_to_xml)
        push!(issues, ValidationIssue(:error, "<file>", "file not found: $path_to_xml"))
        return ValidationReport(path_to_xml, issues)
    end

    xml_doc = try
        parse_file(path_to_xml)
    catch err
        push!(issues, ValidationIssue(:error, "<file>", "could not parse as XML: $(sprint(showerror, err))"))
        return ValidationReport(path_to_xml, issues)
    end

    try
        xml_root = root(xml_doc)
        if name(xml_root) != "behavior_rulesets"
            push!(issues, ValidationIssue(:error, "<root>", "root element must be <behavior_rulesets>, got <$(name(xml_root))>"))
            return ValidationReport(path_to_xml, issues)
        end

        for ruleset_e in get_elements_by_tagname(xml_root, "behavior_ruleset")
            cell_type = attribute(ruleset_e, "name")
            if isnothing(cell_type)
                push!(issues, ValidationIssue(:error, "<behavior_ruleset>", "missing required `name` attribute"))
                continue
            end

            for behavior_e in get_elements_by_tagname(ruleset_e, "behavior")
                behavior_name = attribute(behavior_e, "name")
                where_str = isnothing(behavior_name) ?
                    "<behavior> in cell_type '$cell_type'" :
                    "behavior '$behavior_name' in cell_type '$cell_type'"
                if isnothing(behavior_name)
                    push!(issues, ValidationIssue(:error, where_str, "missing required `name` attribute"))
                    continue
                end

                behavior = try
                    _parseBehavior(behavior_e, cell_type)
                catch err
                    msg = err isa Exception ? sprint(showerror, err) : string(err)
                    push!(issues, ValidationIssue(:error, where_str, msg))
                    nothing
                end
                isnothing(behavior) && continue

                _redundantDirectionWarnings!(issues, behavior_e, where_str)
                _semanticChecks!(issues, behavior, where_str)
            end
        end
    finally
        free(xml_doc)
    end

    return ValidationReport(path_to_xml, issues)
end

function _semanticChecks!(issues::Vector{ValidationIssue}, behavior::Behavior, where_str::AbstractString)
    m = behavior.signal::MediatorSignal

    if behavior.type in ("accumulator", "attenuator")
        if isnothing(behavior.behavior_saturation)
            push!(issues, ValidationIssue(:warning, where_str,
                "$(behavior.type) behavior has no <behavior_saturation>; the behavior has no bound on accumulation"))
        end
        if isnothing(m.base)
            push!(issues, ValidationIssue(:warning, where_str,
                "$(behavior.type) behavior has no <base_value>; without a base rate the behavior will not relax in the absence of signals"))
        elseif m.base > 0
            push!(issues, ValidationIssue(:warning, where_str,
                "$(behavior.type) behavior has positive <base_value> ($(m.base)); typically the base rate is ≤ 0 so the behavior relaxes toward <behavior_base>"))
        end
        if !isempty(m.decreasing_signal) && !isnothing(m.min) && m.min > 0
            push!(issues, ValidationIssue(:warning, where_str,
                "$(behavior.type) behavior has positive decreasing <max_response> ($(m.min)); rates in the decreasing branch should normally be negative"))
        end
        if !isempty(m.increasing_signal) && !isnothing(m.max) && m.max < 0
            push!(issues, ValidationIssue(:warning, where_str,
                "$(behavior.type) behavior has negative increasing <max_response> ($(m.max)); rates in the increasing branch should normally be positive"))
        end
    end

    if isempty(m.decreasing_signal) && isempty(m.increasing_signal)
        push!(issues, ValidationIssue(:warning, where_str,
            "behavior has no signals in either <decreasing_signals> or <increasing_signals>"))
    end
end

function _redundantDirectionWarnings!(issues::Vector{ValidationIssue}, behavior_e::XMLElement, where_str::AbstractString)
    for signal_e in _allSignalElements(behavior_e)
        type_attr = attribute(signal_e, "type")
        raw_type = isnothing(type_attr) ? "partial_hill" : type_attr
        canonical = canonicalSignalType(raw_type)
        canonical in ("partial_hill", "hill", "identity") || continue
        dir_child = find_element(signal_e, "type")
        isnothing(dir_child) && continue
        signal_name = something(attribute(signal_e, "name"), "<unnamed>")
        push!(issues, ValidationIssue(:warning, where_str,
            "signal '$signal_name' (type=$raw_type) has a redundant <type>$(strip(content(dir_child)))</type>; only Linear/Heaviside use this element (use <reference> for direction-aware Hill/PartialHill/Identity)"))
    end
end

function _allSignalElements(parent_e::XMLElement)
    out = XMLElement[]
    _collectSignals!(out, parent_e)
    return out
end

function _collectSignals!(out::Vector{XMLElement}, parent_e::XMLElement)
    for child in child_elements(parent_e)
        if name(child) == "signal"
            push!(out, child)
        end
        _collectSignals!(out, child)
    end
end

# ─────────────────────────────────────────────────────────────────────────────
# Checks on parsed values
# ─────────────────────────────────────────────────────────────────────────────

"""
    validateElements(kind::AbstractString, names; location::AbstractString="") -> Vector{ValidationIssue}

Check the names of the child elements of one element against
[`elementNames`](@ref)`(kind)`. These are errors: an unrecognized name, a
missing required element, and a behavior or mediator with neither
`<decreasing_signals>` nor `<increasing_signals>`. A `<type>` in a
`partial_hill`, `hill`, or `identity` signal is a warning because it has no
effect.

`names` is any collection of strings. As in every check on parsed values,
`location` says where the values are from and becomes the `where` field of the
issues.

# Examples
```jldoctest
julia> issues = validateElements("heaviside", ["treshold", "applies_to_dead"]);

julia> foreach(issue -> println(issue.message), issues)
unrecognized element <treshold> in a heaviside signal; expected one of threshold, applies_to_dead, type
missing required <threshold> in a heaviside signal
```
"""
function validateElements(kind::AbstractString, names; location::AbstractString="")
    issues = ValidationIssue[]
    names = unique(names)
    required, optional = elementNames(kind)
    type = canonicalSignalType(kind)
    parent = isnothing(type) ? "<$kind>" : "a $type signal"
    for child in names
        (child in required || child in optional) && continue
        if child == "type" && type in ("partial_hill", "hill", "identity")
            push!(issues, ValidationIssue(:warning, location, "<type> has no effect in $parent"))
        else
            push!(issues, ValidationIssue(:error, location, "unrecognized element <$child> in $parent; expected one of $(join((required..., optional...), ", "))"))
        end
    end
    for child in required
        child in names || push!(issues, ValidationIssue(:error, location, "missing required <$child> in $parent"))
    end
    if (kind == "behavior" || type == "mediator") && !any(in(names), _BRANCHES)
        push!(issues, ValidationIssue(:error, location, "must have at least one of <decreasing_signals> or <increasing_signals> in $parent"))
    end
    return issues
end

"""
    validateHillParameters(half_max::Real, hill_power::Real; reference::Union{Nothing,Real}=nothing,
                           increasing::Bool=true, location::AbstractString="") -> Vector{ValidationIssue}

Check the parameters of a `partial_hill` or `hill` signal. `hill_power` must be
positive and finite. `half_max` must be positive and finite when measured from
zero or, if there is a `reference` value, from the reference in its direction:
above an `increasing` reference and below a decreasing one.
"""
function validateHillParameters(half_max::Real, hill_power::Real; reference::Union{Nothing,Real}=nothing,
                                increasing::Bool=true, location::AbstractString="")
    issues = ValidationIssue[]
    if isnothing(reference)
        _isPositiveFinite(half_max) || push!(issues, ValidationIssue(:error, location, "<half_max> must be positive and finite, got $half_max"))
    elseif !_isPositiveFinite(referenceDifference(half_max, reference; increasing=increasing))
        side = increasing ? "above an increasing" : "below a decreasing"
        push!(issues, ValidationIssue(:error, location, "<half_max> must be $side reference and finite, got half_max=$half_max and reference=$reference"))
    end
    _isPositiveFinite(hill_power) || push!(issues, ValidationIssue(:error, location, "<hill_power> must be positive and finite, got $hill_power"))
    return issues
end

_isPositiveFinite(x::Real) = x > 0 && isfinite(x)

"""
    validateLinearParameters(signal_min::Real, signal_max::Real; location::AbstractString="") -> Vector{ValidationIssue}

Check the parameters of a `linear` signal: both are finite and `signal_min`
is less than `signal_max`.
"""
function validateLinearParameters(signal_min::Real, signal_max::Real; location::AbstractString="")
    isfinite(signal_min) && isfinite(signal_max) && signal_min < signal_max && return ValidationIssue[]
    return [ValidationIssue(:error, location, "<signal_min> must be less than <signal_max> and both must be finite, got signal_min=$signal_min and signal_max=$signal_max")]
end

"""
    validateHeavisideParameters(threshold::Real; location::AbstractString="") -> Vector{ValidationIssue}

Check the parameter of a `heaviside` signal: `threshold` is finite.
"""
function validateHeavisideParameters(threshold::Real; location::AbstractString="")
    isfinite(threshold) && return ValidationIssue[]
    return [ValidationIssue(:error, location, "<threshold> must be finite, got $threshold")]
end

"""
    validateResponseLimits(b_min, b_base, b_max; location::AbstractString="") -> Vector{ValidationIssue}

Check that `b_min ≤ b_base ≤ b_max`, where `b_min` is the `<max_response>` of
the decreasing signals, `b_base` is the `<base_value>`, and `b_max` is the
`<max_response>` of the increasing signals. A value that is `nothing` is
omitted from the comparison.
"""
function validateResponseLimits(b_min::Union{Nothing,Real}, b_base::Union{Nothing,Real}, b_max::Union{Nothing,Real}; location::AbstractString="")
    limits = filter(!isnothing, [b_min, b_base, b_max])
    any(isnan, limits) || !issorted(limits) || return ValidationIssue[]
    return [ValidationIssue(:error, location, "must have decreasing <max_response> ≤ <base_value> ≤ increasing <max_response>, got $(join((something(b, "none") for b in (b_min, b_base, b_max)), ", "))")]
end

"""
    validateBehaviorEndpoints(type::AbstractString, behavior_base, behavior_saturation;
                              location::AbstractString="") -> Vector{ValidationIssue}

Check `<behavior_base>` and `<behavior_saturation>` against the behavior
`type`. The saturation of an `"accumulator"` must be at or above the base and
that of an `"attenuator"` at or below it. A `"setter"` has neither. Pass
`nothing` for a value that is not known; then the two are not compared. Throw
an `ArgumentError` if `type` is not a behavior type.
"""
function validateBehaviorEndpoints(type::AbstractString, behavior_base::Union{Nothing,Real}, behavior_saturation::Union{Nothing,Real}; location::AbstractString="")
    canonical = canonicalBehaviorType(type)
    isnothing(canonical) && throw(ArgumentError("Unknown behavior type '$type'. Expected one of $(join(_BEHAVIOR_TYPES, ", "))."))
    if canonical == "setter"
        isnothing(behavior_base) && isnothing(behavior_saturation) && return ValidationIssue[]
        return [ValidationIssue(:error, location, "<behavior_base> and <behavior_saturation> are only meaningful for an accumulator or attenuator, not a setter")]
    end
    (isnothing(behavior_base) || isnothing(behavior_saturation)) && return ValidationIssue[]
    is_accumulator = canonical == "accumulator"
    valid = is_accumulator ? behavior_saturation >= behavior_base : behavior_saturation <= behavior_base
    valid && return ValidationIssue[]
    side = is_accumulator ? "at or above" : "at or below"
    return [ValidationIssue(:error, location, "$canonical must have <behavior_saturation> $side the behavior base, got saturation=$behavior_saturation and base=$behavior_base")]
end

"""
    throwOnError(issues::AbstractVector{ValidationIssue})

Throw an `ArgumentError` listing every issue with severity `:error`. Return
`nothing` if there are none; warnings are ignored.

# Examples
```jldoctest
julia> throwOnError(validateHillParameters(0.5, 2))

julia> throwOnError(validateHillParameters(0.5, -2; location="signal 'oxygen'"))
ERROR: ArgumentError: signal 'oxygen': <hill_power> must be positive and finite, got -2
[...]
```
"""
function throwOnError(issues::AbstractVector{ValidationIssue})
    errors = filter(i -> i.severity == :error, issues)
    isempty(errors) && return nothing
    throw(ArgumentError(join((isempty(i.where) ? i.message : "$(i.where): $(i.message)" for i in errors), "\n")))
end
