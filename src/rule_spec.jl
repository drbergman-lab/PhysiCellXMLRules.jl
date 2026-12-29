export canonicalSignalType, canonicalAggregator, canonicalMediator
export canonicalBehaviorType, canonicalDirection, canonicalResponse
export signalTypeNames, elementNames

#=
Canonical names emitted by this package. Inputs are matched against these
after normalisation (lowercase, with separators stripped) so that
`partial_hill`, `partial hill`, and `PartialHill` are all equivalent.
=#
const _ELEMENTARY_TYPES = ("partial_hill", "hill", "linear", "heaviside", "identity")
const _COMPOSITE_TYPES = ("mediator", "aggregator")
const _MEDIATORS = ("decreasing_dominant", "increasing_dominant", "neutral", "custom")
const _AGGREGATORS = ("multivariate_hill", "sum", "product", "mean", "min", "max", "median", "geometric_mean", "first", "custom")
const _BEHAVIOR_TYPES = ("setter", "accumulator", "attenuator")
const _DIRECTIONS = ("increasing", "decreasing")
const _RESPONSES = ("increases", "decreases")

# Synonyms that are more than a respelling of the canonical signal type.
const _SIGNAL_TYPE_SYNONYMS = (heaviside=("step", "switch"),)

const _BRANCHES = ("decreasing_signals", "increasing_signals")

# Child elements by kind of element: (required, optional).
const _ELEMENTS = (
    behavior     = (required=(), optional=("type", "base_value", "behavior_base", "behavior_saturation", "mediator", _BRANCHES...)),
    mediator     = (required=(), optional=("base_value", "mediator", _BRANCHES...)),
    aggregator   = (required=(), optional=("aggregator", "max_response", "signal")),
    partial_hill = (required=("half_max", "hill_power", "applies_to_dead"), optional=("reference",)),
    hill         = (required=("half_max", "hill_power", "applies_to_dead"), optional=("reference",)),
    linear       = (required=("signal_min", "signal_max", "applies_to_dead"), optional=("type",)),
    heaviside    = (required=("threshold", "applies_to_dead"), optional=("type",)),
    identity     = (required=("applies_to_dead",), optional=("reference",)),
)

_normalize(s::AbstractString) = replace(lowercase(s), r"[_\s\-]" => "")

function _match(s::AbstractString, candidates)
    ns = _normalize(s)
    for c in candidates
        _normalize(c) == ns && return c
    end
    return nothing
end

"""
    canonicalSignalType(name::AbstractString) -> Union{String,Nothing}

Return the canonical form of a `<signal>` element's `type` attribute, or
`nothing` if `name` is not a signal type. The canonical elementary types are
`"partial_hill"`, `"hill"`, `"linear"`, `"heaviside"`, and `"identity"`; the
composite types are `"mediator"` and `"aggregator"`. `"step"` and `"switch"`
are synonyms of `"heaviside"`.

As for all the `canonical*` functions, matching is case-insensitive and
ignores spaces, underscores, and hyphens.

# Examples
```jldoctest
julia> canonicalSignalType("PartialHill")
"partial_hill"

julia> canonicalSignalType("Step")
"heaviside"

julia> isnothing(canonicalSignalType("sigmoid"))
true
```
"""
function canonicalSignalType(name::AbstractString)
    canonical = _match(name, (_ELEMENTARY_TYPES..., _COMPOSITE_TYPES...))
    isnothing(canonical) || return canonical
    for (type, synonyms) in pairs(_SIGNAL_TYPE_SYNONYMS)
        isnothing(_match(name, synonyms)) || return String(type)
    end
    return nothing
end

"""
    canonicalAggregator(name::AbstractString) -> Union{String,Nothing}

Return the canonical form of an `<aggregator>` name (e.g.
`"multivariate_hill"` for `"Multivariate Hill"`), or `nothing` if it is not
recognized. See [`aggregateResponse`](@ref) for the names and their formulas.
"""
canonicalAggregator(name::AbstractString) = _match(name, _AGGREGATORS)

"""
    canonicalMediator(name::AbstractString) -> Union{String,Nothing}

Return the canonical form of a `<mediator>` name (e.g.
`"decreasing_dominant"` for `"Decreasing Dominant"`), or `nothing` if it is
not recognized. See [`mediateResponse`](@ref) for the names and their formulas.
"""
canonicalMediator(name::AbstractString) = _match(name, _MEDIATORS)

"""
    canonicalBehaviorType(name::AbstractString) -> Union{String,Nothing}

Return `"setter"`, `"accumulator"`, or `"attenuator"` for the `<type>` of a
`<behavior>`, or `nothing` if it is not recognized.
"""
canonicalBehaviorType(name::AbstractString) = _match(name, _BEHAVIOR_TYPES)

"""
    canonicalDirection(name::AbstractString) -> Union{String,Nothing}

Return `"increasing"` or `"decreasing"` for the `<type>` of a linear signal, a
Heaviside signal, or a `<reference>`, or `nothing` if it is not recognized.
"""
canonicalDirection(name::AbstractString) = _match(name, _DIRECTIONS)

"""
    canonicalResponse(name::AbstractString) -> Union{String,Nothing}

Return `"increases"` or `"decreases"` for the response column of a CSV rule,
or `nothing` if it is not recognized. `name` must not include a transformer
suffix such as `" (hill)"`.
"""
canonicalResponse(name::AbstractString) = _match(name, _RESPONSES)

"""
    signalTypeNames(type::AbstractString) -> Tuple{Vararg{String}}

Return the names accepted for a signal type, canonical name first. Respellings
that differ only in case or separators are not listed. Throw an
`ArgumentError` if `type` is not a signal type.

# Examples
```jldoctest
julia> signalTypeNames("heaviside")
("heaviside", "step", "switch")
```
"""
function signalTypeNames(type::AbstractString)
    canonical = canonicalSignalType(type)
    isnothing(canonical) && throw(ArgumentError(_unknownSignalType(type)))
    return (canonical, get(_SIGNAL_TYPE_SYNONYMS, Symbol(canonical), ())...)
end

_unknownSignalType(type::AbstractString) =
    "Unknown signal type='$type'. Expected one of $(join((_ELEMENTARY_TYPES..., _COMPOSITE_TYPES...), ", "))."

"""
    elementNames(kind::AbstractString) -> NamedTuple{(:required, :optional)}

Return the names of the child elements of one kind of element. `kind` is
`"behavior"`, `"decreasing_signals"`, `"increasing_signals"`, or any signal
type accepted by [`canonicalSignalType`](@ref). Throw an `ArgumentError` for
any other `kind`. To check a list of names, use [`validateElements`](@ref).

# Examples
```jldoctest
julia> elementNames("linear")
(required = ("signal_min", "signal_max", "applies_to_dead"), optional = ("type",))
```
"""
function elementNames(kind::AbstractString)
    kind == "behavior" && return _ELEMENTS.behavior
    kind in _BRANCHES && return _ELEMENTS.aggregator
    canonical = canonicalSignalType(kind)
    isnothing(canonical) && throw(ArgumentError(_unknownSignalType(kind)))
    return _ELEMENTS[Symbol(canonical)]
end
