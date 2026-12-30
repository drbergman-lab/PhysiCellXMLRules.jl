using CSV, DataFrames, LightXML

export writeXMLRules

abstract type AbstractSignal end

struct SignalReference
    value::Float64
    type::String
    function SignalReference(value::Real, type::AbstractString="increasing")
        @assert type in ["increasing", "decreasing"] "Reference type must be either 'increasing' or 'decreasing'"
        new(value, type)
    end
end

validateReference(::Nothing, ::Real) = nothing
function validateReference(reference::SignalReference, half_max::Real)
    if reference.type == "increasing"
        @assert reference.value < half_max "Reference half_max ($(half_max)) must be greater than the reference value ($(reference.value)) for an increasing reference"
    else
        @assert reference.value > half_max "Reference half_max ($(half_max)) must be less than the reference value ($(reference.value)) for a decreasing reference"
    end
    return nothing
end

function SignalReference(e::XMLElement)
    reference_element = find_element(e, "reference")
    if isnothing(reference_element)
        return nothing
    end
    reference_value = content(find_element(reference_element, "value"))
    reference_value = parse(Float64, reference_value)
    reference_type = content(find_element(reference_element, "type"))
    return SignalReference(reference_value, reference_type)
end

abstract type ElementarySignal <: AbstractSignal end
abstract type RelativeSignal <: ElementarySignal end
abstract type AbstractHillSignal <: RelativeSignal end
abstract type AbsoluteSignal <: ElementarySignal end

struct HillTypeParameters
    half_max::Float64
    hill_power::Float64
end

#=
Every signal type carries an optional positive-integer `id`. When two
sibling signals share an identity (same `name` for elementary, same
composite `type=aggregator|mediator`), the writer auto-assigns the
smallest unused positive integer at serialization time so the XML
remains unambiguous. The typed tree is never mutated by this; ids
materialise on each write.
=#
struct HillSignal <: AbstractHillSignal
    name::String
    p::HillTypeParameters
    applies_to_dead::Bool
    reference::Union{Nothing,SignalReference}
    id::Union{Nothing,Int}
    function HillSignal(name::AbstractString, half_max::Real, hill_power::Real, applies_to_dead::Bool, reference::Union{Nothing,SignalReference}=nothing; id::Union{Nothing,Integer}=nothing)
        validateReference(reference, half_max)
        p = HillTypeParameters(half_max, hill_power)
        new(name, p, applies_to_dead, reference, isnothing(id) ? nothing : Int(id))
    end
end

type(::HillSignal) = "hill"

struct PartialHillSignal <: AbstractHillSignal
    name::String
    p::HillTypeParameters
    applies_to_dead::Bool
    reference::Union{Nothing,SignalReference}
    id::Union{Nothing,Int}
    function PartialHillSignal(name::AbstractString, half_max::Real, hill_power::Real, applies_to_dead::Bool, reference::Union{Nothing,SignalReference}=nothing; id::Union{Nothing,Integer}=nothing)
        validateReference(reference, half_max)
        p = HillTypeParameters(half_max, hill_power)
        new(name, p, applies_to_dead, reference, isnothing(id) ? nothing : Int(id))
    end
end

type(::PartialHillSignal) = "partial_hill"

struct IdentitySignal <: RelativeSignal
    name::String
    applies_to_dead::Bool
    reference::Union{Nothing,SignalReference}
    id::Union{Nothing,Int}
    function IdentitySignal(name::AbstractString, applies_to_dead::Bool, reference::Union{Nothing,SignalReference}=nothing; id::Union{Nothing,Integer}=nothing)
        new(name, applies_to_dead, reference, isnothing(id) ? nothing : Int(id))
    end
end

struct LinearSignal <: AbsoluteSignal
    name::String
    applies_to_dead::Bool
    signal_min::Float64
    signal_max::Float64
    type::String
    id::Union{Nothing,Int}
    function LinearSignal(name::AbstractString, signal_min::Real, signal_max::Real, applies_to_dead::Bool, type::AbstractString="increasing"; id::Union{Nothing,Integer}=nothing)
        @assert type in ["increasing", "decreasing"] "Linear type must be either 'increasing' or 'decreasing'"
        @assert signal_min < signal_max "Linear signal_min ($signal_min) must be less than signal_max ($signal_max)"
        new(name, applies_to_dead, signal_min, signal_max, type, isnothing(id) ? nothing : Int(id))
    end
end

struct HeavisideSignal <: AbsoluteSignal
    name::String
    applies_to_dead::Bool
    threshold::Float64
    type::String
    id::Union{Nothing,Int}
    function HeavisideSignal(name::AbstractString, threshold::Real, applies_to_dead::Bool, type::AbstractString="increasing"; id::Union{Nothing,Integer}=nothing)
        @assert type in ["increasing", "decreasing"] "Heaviside type must be either 'increasing' or 'decreasing'"
        new(name, applies_to_dead, threshold, type, isnothing(id) ? nothing : Int(id))
    end
end

"""
    AggregatorSignal(signals, aggregator="multivariate_hill"; id=nothing, max_response=nothing)
    AggregatorSignal(signal; aggregator="multivariate_hill", id=nothing, max_response=nothing)

A signal that combines a vector of constituent signals into a single value.
The `aggregator` string selects the reduction.

Supported aggregators (with their formulas; `xᵢ` is the i-th constituent signal after transformation):

| Name                | Formula            |
|---------------------|--------------------|
| `multivariate_hill` | ∑xᵢ / (1 + ∑xᵢ)    |
| `sum`               | ∑xᵢ                |
| `product`           | ∏xᵢ                |
| `min`               | minᵢ xᵢ            |
| `max`               | maxᵢ xᵢ            |
| `mean`              | (1/n)∑xᵢ           |
| `median`            | median of xᵢ       |
| `geometric_mean`    | (∏xᵢ)^(1/n)        |
| `first`             | x₁                 |
| `custom`            | user-supplied in `custom.cpp` |

Names are case-insensitive and treat space/underscore as equivalent
(`multivariate hill` ≡ `multivariate_hill`).

The optional `max_response` keyword holds the `<max_response>` of a nested
`<signal type="aggregator">` so it survives a parse → write round trip. For
the aggregator that forms a mediator's `<decreasing_signals>` or
`<increasing_signals>` branch, the branch's `<max_response>` lives on the
[`MediatorSignal`](@ref) (`min` / `max`) instead, and this field stays
`nothing`.
"""
struct AggregatorSignal <: AbstractSignal
    signals::Vector{<:AbstractSignal}
    aggregator::String
    id::Union{Nothing,Int}
    max_response::Union{Nothing,Float64}
    function AggregatorSignal(signals::Vector{<:AbstractSignal}, aggregator::AbstractString="multivariate_hill"; id::Union{Nothing,Integer}=nothing, max_response::Union{Nothing,Real}=nothing)
        possible_aggregators = ["multivariate hill", "multivariate_hill", "sum", "product", "mean", "min", "max", "median", "geometric mean", "geometric_mean", "first", "custom"]
        @assert aggregator in possible_aggregators "Aggregator must be one of $(join("'" .* possible_aggregators .* "'", ", ", ", or "))"
        new(signals, aggregator, isnothing(id) ? nothing : Int(id), isnothing(max_response) ? nothing : Float64(max_response))
    end
    function AggregatorSignal(signal::AbstractSignal; aggregator::AbstractString="multivariate_hill", id::Union{Nothing,Integer}=nothing, max_response::Union{Nothing,Real}=nothing)
        return AggregatorSignal([signal], aggregator; id=id, max_response=max_response)
    end
end

Base.isempty(aggregator::AggregatorSignal) = isempty(aggregator.signals)

"""
    MediatorSignal(decreasing_signal, increasing_signal, min=nothing, base=nothing, max=nothing, mediator="decreasing_dominant")

A signal that mediates between a decreasing-signals aggregator (`D`) and an
increasing-signals aggregator (`U`). `min`, `base`, and `max` correspond to
`b\\_-` (decreasing `<max_response>`), `b₀` (`<base_value>`), and `b\\_+`
(increasing `<max_response>`) in the rules XML.

Supported mediators:

| Name                  | Formula                                              |
|-----------------------|------------------------------------------------------|
| `decreasing_dominant` | D·b\\_- + (1-D)·((1-U)·b₀ + U·b\\_+)                 |
| `increasing_dominant` | U·b\\_+ + (1-U)·((1-D)·b₀ + D·b\\_-)                 |
| `neutral`             | b₀ + D·(b\\_- - b₀) + U·(b\\_+ - b₀)                 |
| `custom`              | user-supplied in `custom.cpp`                        |

Names are case-insensitive and treat space/underscore as equivalent.
"""
struct MediatorSignal <: AbstractSignal
    decreasing_signal::AggregatorSignal
    increasing_signal::AggregatorSignal
    min::Union{Nothing,Float64}
    base::Union{Nothing,Float64}
    max::Union{Nothing,Float64}
    mediator::String
    id::Union{Nothing,Int}
    function MediatorSignal(decreasing_signal::AggregatorSignal, increasing_signal::AggregatorSignal, min::Union{Nothing,Real}=nothing, base::Union{Nothing,Real}=nothing, max::Union{Nothing,Real}=nothing, mediator::AbstractString="decreasing_dominant"; id::Union{Nothing,Integer}=nothing)
        @assert isnothing(min) || isnothing(base) || min <= base "Mediator min ($min) must be less than or equal to base ($base)"
        @assert isnothing(min) || isnothing(max) || min <= max "Mediator min ($min) must be less than or equal to max ($max)"
        @assert isnothing(base) || isnothing(max) || base <= max "Mediator base ($base) must be less than or equal to max ($max)"
        @assert mediator in ["decreasing_dominant", "decreasing dominant", "increasing_dominant", "increasing dominant", "neutral", "custom"] "Mediator must be one of 'decreasing_dominant', 'increasing_dominant', 'neutral', or 'custom'"
        new(decreasing_signal, increasing_signal, min, base, max, mediator, isnothing(id) ? nothing : Int(id))
    end
    function MediatorSignal(decreasing_signals::AbstractVector{<:AbstractSignal}, increasing_signals::AbstractVector{<:AbstractSignal}, min::Union{Nothing,Real}=nothing, base::Union{Nothing,Real}=nothing, max::Union{Nothing,Real}=nothing, mediator::AbstractString="decreasing_dominant"; id::Union{Nothing,Integer}=nothing)
        return MediatorSignal(AggregatorSignal(decreasing_signals), AggregatorSignal(increasing_signals), min, base, max, mediator; id=id)
    end
end

"""
    Behavior(name, signal, type="setter"; behavior_base=nothing, behavior_saturation=nothing)

A rule for one cell behavior. The top-level `signal` must be a [`MediatorSignal`](@ref).

`type` is one of:

- `"setter"` (default): the mediator output is the behavior value `b'`. `<base_value>` is `b₀`.
- `"accumulator"` / `"attenuator"`: the mediator output is the rate of change `r`.
  `<base_value>` is the base rate `r₀`; `behavior_base` overrides the
  cell-type default base behavior `b₀` (what the behavior converges toward
  when the rate is negative); `behavior_saturation` is the saturation `bₛ`
  (what the behavior converges toward when the rate is positive).

`behavior_base` and `behavior_saturation` are meaningful only for
`"accumulator"` and `"attenuator"` behaviors — for a setter, the behavior
is set directly and has no rate of change for these endpoints to control.
"""
struct Behavior
    name::String
    signal::AbstractSignal
    type::String
    behavior_base::Union{Nothing,Float64}
    behavior_saturation::Union{Nothing,Float64}
    function Behavior(name::AbstractString, signal::MediatorSignal, type::AbstractString="setter";
                      behavior_base::Union{Nothing,Real}=nothing,
                      behavior_saturation::Union{Nothing,Real}=nothing)
        @assert type in ["setter", "attenuator", "accumulator"] "Behavior type must be either 'setter', 'attenuator', or 'accumulator'"
        if type == "setter"
            @assert isnothing(behavior_base) "behavior_base is only meaningful for 'accumulator' or 'attenuator' behaviors, not 'setter' (it controls what the rate-of-change drives the behavior toward when the rate is negative)"
            @assert isnothing(behavior_saturation) "behavior_saturation is only meaningful for 'accumulator' or 'attenuator' behaviors, not 'setter' (it controls what the rate-of-change drives the behavior toward when the rate is positive)"
        end
        new(name, signal, type, behavior_base, behavior_saturation)
    end
    function Behavior(name::AbstractString, signal::AbstractSignal, type::AbstractString="setter"; kwargs...)
        throw(ArgumentError("The signal must be a MediatorSignal. Got $(typeof(signal)) for behavior $(name)"))
    end
end

"""
    writeXMLRules(path_to_xml::AbstractString, path_to_csv::AbstractString; force::Bool=false)

Write the rules from the CSV file at `path_to_csv` to the XML file at `path_to_xml`.

If `force` is set to `true`, the function will overwrite the existing XML file at `path_to_xml` if it exists.
Note: this is not the inverse of [`exportCSVRules`](@ref) as `writeXMLRules` discards comments in the original CSV and `exportCSVRules` adds comments to the exported CSV file.
"""
function writeXMLRules(path_to_xml::AbstractString, path_to_csv::AbstractString; force::Bool=false)
    @assert splitext(path_to_xml)[2] == ".xml" "The path to the XML file must end with .xml. Got $(path_to_xml)"
    @assert force || !isfile(path_to_xml) "The path to the XML file must not exist. $(path_to_xml) is a file. Use writeXMLRules(...; force=true) to overwrite it."
    xml_doc = XMLDocument()
    writeXMLRules!(xml_doc, path_to_csv)
    save_file(xml_doc, path_to_xml)
    free(xml_doc)
    return
end

function writeXMLRules!(xml_doc::XMLDocument, path_to_csv::AbstractString)
    xml_root = create_root(xml_doc, "behavior_rulesets")
    addRules!(xml_root, path_to_csv)
    return
end

function addRules!(xml_root::XMLElement, path_to_csv::AbstractString)
    @assert splitext(path_to_csv)[2] == ".csv" "The path to the CSV file must end with .csv. Got $(path_to_csv)"
    @assert isfile(path_to_csv) "The path to the CSV file must be a file. $(path_to_csv) is not a file."
    header = [:cell_type, :signal, :response, :behavior, :max_response, :p₁, :p₂, :applies_to_dead]
    types = [String, String, String, String, Float64, Float64, Float64, Bool]
    df = CSV.read(path_to_csv, DataFrame; header=header, types=types, comment="//",
                  truestrings=["true", "True", "TRUE", "1"], falsestrings=["false", "False", "FALSE", "0"])
    if isempty(df)
        return
    end
    addRules!(xml_root, df)
    return
end

function addRules!(xml_root::XMLElement, df::DataFrame)
    for row in eachrow(df)
        cell_type = row[:cell_type]
        signal_name, reference, reference_type = row[:signal] |> parseSignal
        response, signal_type = row[:response] |> parseResponse
        behavior_name = row[:behavior]

        max_response = row[:max_response]
        par_1 = row[:p₁]
        par_2 = row[:p₂]
        applies_to_dead = row[:applies_to_dead]
        @assert !ismissing(applies_to_dead) "The following CSV row is missing applies_to_dead. The row is likely missing a column:\n\t$(join(row, ","))"

        signal_is_relative = signal_type <: RelativeSignal
        @assert signal_is_relative || signal_type <: AbsoluteSignal "signal type must be either a PartialHillSignal, HillSignal, IdentitySignal, LinearSignal, or HeavisideSignal. Found $(signal_type) for cell_type $(cell_type) and signal name $(signal_name)"
        @assert isnothing(reference) || signal_is_relative "signal type must be a RelativeSignal if a reference is provided"
        if signal_type <: AbstractHillSignal
            signal = signal_type(signal_name, par_1, par_2, applies_to_dead, reference)
        elseif signal_type == IdentitySignal
            @assert ismissing(par_1) "Identity signal does not take any parameters. Found p₁=$(par_1)."
            @assert ismissing(par_2) "Identity signal does not take any parameters. Found p₂=$(par_2)."
            signal = signal_type(signal_name, applies_to_dead, reference)
        elseif signal_type == LinearSignal
            signal = signal_type(signal_name, par_1, par_2, applies_to_dead, reference_type)
        elseif signal_type == HeavisideSignal
            @assert ismissing(par_2) "Found a second parameter for a Heaviside signal. Only one parameter (threshold) is allowed. Found threshold=$(par_1) and p₂=$(par_2)"
            signal = signal_type(signal_name, par_1, applies_to_dead, reference_type)
        end
        increasing_signals = AbstractSignal[]
        decreasing_signals = AbstractSignal[]
        base = nothing
        @assert response in ["increases", "decreases"] "response must be either 'increases' or 'decreases'"
        if response == "decreases"
            push!(decreasing_signals, signal)
            min = max_response
            max = nothing
        else
            push!(increasing_signals, signal)
            min = nothing
            max = max_response
        end
        
        mediator = MediatorSignal(decreasing_signals, increasing_signals, min, base, max)
        behavior = Behavior(behavior_name, mediator)
        addRule!(xml_root, cell_type, behavior)
    end
    return
end

function parseSignal(signal::String)
    if startswith(signal, "(")
        parenthesis_ind = findfirst(")", signal)[1]
        reference_type = signal[2:parenthesis_ind-1]
        signal = signal[parenthesis_ind+2:end]
    else
        reference_type = "increasing"
    end

    if endswith(signal, ")")
        parenthesis_ind = findlast("(", signal)[1]
        signal_name = signal[1:parenthesis_ind-2]
        _, reference_value = split(signal[parenthesis_ind+1:end-1])
        reference_value = parse(Float64, reference_value)
        reference = SignalReference(reference_value, reference_type)
    else
        signal_name = signal
        reference = nothing
    end
    return signal_name, reference, reference_type
end

function parseResponse(response::String)
    if response in ["increases", "decreases"]
        return response, PartialHillSignal
    end
    response, signal_type = split(response, " (")
    @assert signal_type[end] == ')' "signal type must be in parentheses. Found '($(signal_type)'. And end is '$(signal_type[end])'. Whether is it ): $(signal_type[end] == ")")"
    signal_type = signal_type[1:end-1]
    signal_type = parseSignalType(signal_type)
    return response, signal_type
end

const _SIGNAL_TYPES = Dict("partial_hill" => PartialHillSignal, "hill" => HillSignal, "linear" => LinearSignal,
                           "heaviside" => HeavisideSignal, "identity" => IdentitySignal,
                           "mediator" => MediatorSignal, "aggregator" => AggregatorSignal)

function parseSignalType(signal_type::AbstractString)
    canonical = canonicalSignalType(signal_type)
    isnothing(canonical) && throw(ArgumentError("Unknown signal type '$signal_type'. Expected one of $(join(signalTypes(), ", "))."))
    return _SIGNAL_TYPES[canonical]
end

function addRule!(xml_root::XMLElement, cell_type::String, behavior::Behavior)
    behavior_element = getBehaviorElement(xml_root, cell_type, behavior.name)
    validateOrWriteElement!(behavior_element, "type", behavior.type)
    isnothing(behavior.behavior_base) || validateOrWriteElement!(behavior_element, "behavior_base", behavior.behavior_base)
    isnothing(behavior.behavior_saturation) || validateOrWriteElement!(behavior_element, "behavior_saturation", behavior.behavior_saturation)
    fillSignalElement!(behavior_element, behavior.signal)
end

function getBehaviorElement(xml_root::XMLElement, cell_type::String, behavior_name::String)
    behavior_ruleset_element = getOrCreateElementByAttribute(xml_root, "behavior_ruleset", "name", cell_type)
    behavior_element = getOrCreateElementByAttribute(behavior_ruleset_element, "behavior", "name", behavior_name)
    return behavior_element
end
 
function addSignalElement!(e::XMLElement, signal::MediatorSignal)
    id = _resolveSignalId(e, _isCompositeSibling("mediator"), signal.id)
    signal_element = createElementByAttribute(e, "signal", "type", "mediator"; require_new=false)
    isnothing(id) || set_attribute(signal_element, "id", string(id))
    fillSignalElement!(signal_element, signal)
    return
end

function addSignalElement!(e::XMLElement, signal::AggregatorSignal)
    id = _resolveSignalId(e, _isCompositeSibling("aggregator"), signal.id)
    signal_element = createElementByAttribute(e, "signal", "type", "aggregator"; require_new=false)
    isnothing(id) || set_attribute(signal_element, "id", string(id))
    fillSignalElement!(signal_element, signal)
    return
end

function addSignalElement!(e::XMLElement, signal::ElementarySignal)
    # A behavior may legitimately carry multiple elementary signals sharing
    # a name (e.g. mean_aggregator's four "time" Heavisides at different
    # thresholds). When that happens we auto-assign positive integer `id`
    # attributes for disambiguation. _resolveSignalId is called BEFORE the
    # new element exists so the "did this name collide with a prior sibling"
    # check is unambiguous.
    id = _resolveSignalId(e, _isElementarySibling(signal.name), signal.id)
    signal_element = createElementByAttribute(e, "signal", "name", signal.name; require_new=false)
    isnothing(id) || set_attribute(signal_element, "id", string(id))
    validateOrWriteElement!(signal_element, "applies_to_dead", signal.applies_to_dead)
    fillSignalElement!(signal_element, signal)
    return
end

# Predicates: a `<signal>` already in `parent` shares an identity with the
# about-to-be-added signal (and therefore counts toward an id collision).
_isElementarySibling(name::AbstractString) = el ->
    attribute(el, "name") == name &&
    !(attribute(el, "type") in ("aggregator", "mediator"))
_isCompositeSibling(t::AbstractString) = el -> attribute(el, "type") == t

#=
Resolve the `id` attribute for an about-to-be-added <signal>:

- If `explicit_id` is given, return it verbatim.
- Else, find prior siblings matching `is_sibling`. If there are none,
  return `nothing` (no id needed). If there are some, retroactively
  assign positive-integer ids to any of them that are missing one
  (smallest unused first), then return the next unused id for the new
  signal.

Called BEFORE the new <signal> element is appended to `parent` so that
the sibling lookup is unambiguous (LightXML doesn't preserve object
identity across get_elements_by_tagname calls).
=#
function _resolveSignalId(parent::XMLElement, is_sibling::Function,
                          explicit_id::Union{Nothing,Int})
    isnothing(explicit_id) || return explicit_id
    prior = XMLElement[]
    for el in get_elements_by_tagname(parent, "signal")
        is_sibling(el) && push!(prior, el)
    end
    isempty(prior) && return nothing
    used = Set{Int}()
    needs_id = XMLElement[]
    for el in prior
        a = attribute(el, "id")
        if isnothing(a)
            push!(needs_id, el)
        else
            v = tryparse(Int, a)
            isnothing(v) || push!(used, v)
        end
    end
    next = 0
    function next_unused()
        next += 1
        while next in used; next += 1; end
        push!(used, next)
        return next
    end
    for el in needs_id
        set_attribute(el, "id", string(next_unused()))
    end
    return next_unused()
end

function fillSignalElement!(e::XMLElement, signal::MediatorSignal)
    validateOrWriteElement!(e, "mediator", signal.mediator)
    isnothing(signal.base) || validateOrWriteElement!(e, "base_value", signal.base)

    if !isempty(signal.decreasing_signal)
        decreasing_signals_element = getOrCreateElement(e, "decreasing_signals")
        fillSignalElement!(decreasing_signals_element, signal.decreasing_signal, signal.min)
    end
    
    if !isempty(signal.increasing_signal)
        increasing_signals_element = getOrCreateElement(e, "increasing_signals")
        fillSignalElement!(increasing_signals_element, signal.increasing_signal, signal.max)
    end
    return
end

function fillSignalElement!(e::XMLElement, signal::AggregatorSignal, max_response::Union{Nothing,Float64}=nothing)
    validateOrWriteElement!(e, "aggregator", signal.aggregator)
    #! a mediator branch passes its min/max in; a nested aggregator carries its own
    max_response = something(max_response, signal.max_response, Some(nothing))
    isnothing(max_response) || validateOrWriteElement!(e, "max_response", max_response)
    for signal in signal.signals
        addSignalElement!(e, signal)
    end
    return
end
  
function fillSignalElement!(e::XMLElement, signal::RelativeSignal)
    addSignalReference!(e, signal.reference)
    finishFillSignalElement!(e, signal)
    return
end

fillSignalElement!(e::XMLElement, signal::AbsoluteSignal) = finishFillSignalElement!(e, signal)

function finishFillSignalElement!(e::XMLElement, signal::AbstractHillSignal)
    validateOrWriteAttribute!(e, "type", type(signal))
    validateOrWriteElement!(e, "half_max", signal.p.half_max)
    validateOrWriteElement!(e, "hill_power", signal.p.hill_power)
    return
end

function finishFillSignalElement!(e::XMLElement, signal::IdentitySignal)
    validateOrWriteAttribute!(e, "type", "identity")
    return
end

function finishFillSignalElement!(e::XMLElement, signal::LinearSignal)
    validateOrWriteAttribute!(e, "type", "linear")
    validateOrWriteElement!(e, "type", signal.type)
    validateOrWriteElement!(e, "signal_min", signal.signal_min)
    validateOrWriteElement!(e, "signal_max", signal.signal_max)
    return
end

function finishFillSignalElement!(e::XMLElement, signal::HeavisideSignal)
    validateOrWriteAttribute!(e, "type", "heaviside")
    validateOrWriteElement!(e, "type", signal.type)
    validateOrWriteElement!(e, "threshold", signal.threshold)
    return
end

addSignalReference!(::XMLElement, ::Nothing) = nothing

function addSignalReference!(e::XMLElement, reference::SignalReference)
    reference_element = getOrCreateElement(e, "reference")
    validateOrWriteElement!(reference_element, "type", reference.type)
    validateOrWriteElement!(reference_element, "value", reference.value)
    return
end

function validateOrWriteElement!(e::XMLElement, element_name::AbstractString, value::T) where {T}
    sub_e = find_element(e, element_name)
    if isnothing(sub_e)
        sub_e = new_child(e, element_name)
    end
    if !isnothing(value)
        parse_fn = T == String ? identity : x -> parse(T, x)
        @assert content(sub_e) == "" || parse_fn(content(sub_e)) == value "$(element_name) value ($(value)) does not match the $(element_name) in the XML ($(content(sub_e)))"
        value_str = (T == Bool ? _booleanToBinary(value) : value) |> string
        set_content(sub_e, value_str)
    end
end

function validateOrWriteAttribute!(e::XMLElement, attribute_name::AbstractString, value)
    if has_attribute(e, attribute_name)
        @assert attribute(e, attribute_name) == value "$(attribute_name) value ($(value)) does not match the $(attribute_name) in the XML ($(attribute(e, attribute_name)))"
    else
        set_attribute(e, attribute_name, value)
    end
end