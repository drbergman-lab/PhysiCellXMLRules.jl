using LightXML

export BehaviorRuleset, parseRulesXML

"""
    BehaviorRuleset(cell_type::String, behaviors::Vector{Behavior})

The parsed representation of a single `<behavior_ruleset>` element from a
rules XML file. Returned (in a vector) by [`parseRulesXML`](@ref).
"""
struct BehaviorRuleset
    cell_type::String
    behaviors::Vector{Behavior}
end

"""
    parseRulesXML(path_to_xml::AbstractString) -> Vector{BehaviorRuleset}

Parse a PhysiCell rules XML file into the [`BehaviorRuleset`](@ref) /
[`Behavior`](@ref) / [`MediatorSignal`](@ref) / [`AggregatorSignal`](@ref) /
elementary-signal hierarchy.

The parser is strict: an unknown name, an unparseable value, or a missing
required parameter raises an error. To collect errors into a report instead,
use [`validateRulesXML`](@ref).

An omitted `<applies_to_dead>` means the signal does not apply to dead cells. A
behavior with no signals is parsed with a warning; it responds to nothing and
holds its base value.

Signal type names, mediator names, and aggregator names are matched
case-insensitively and treat space/underscore/hyphen as equivalent, so
`"PartialHill"`, `"partial_hill"`, and `"partial hill"` all parse identically.
The signal types `"step"` and `"switch"` parse as `"heaviside"`.
"""
function parseRulesXML(path_to_xml::AbstractString)
    @assert isfile(path_to_xml) "Rules XML file not found: $(path_to_xml)"
    xml_doc = parse_file(path_to_xml)
    try
        return _parseRulesRoot(root(xml_doc))
    finally
        free(xml_doc)
    end
end

function _parseRulesRoot(xml_root::XMLElement)
    name(xml_root) == "behavior_rulesets" ||
        throw(ArgumentError("Root element must be <behavior_rulesets>, got <$(name(xml_root))>"))
    rulesets = BehaviorRuleset[]
    for ruleset_e in get_elements_by_tagname(xml_root, "behavior_ruleset")
        push!(rulesets, _parseRuleset(ruleset_e))
    end
    return rulesets
end

function _parseRuleset(ruleset_e::XMLElement)
    cell_type = attribute(ruleset_e, "name")
    isnothing(cell_type) && throw(ArgumentError("<behavior_ruleset> is missing the required `name` attribute"))
    behaviors = Behavior[]
    for behavior_e in get_elements_by_tagname(ruleset_e, "behavior")
        push!(behaviors, _parseBehavior(behavior_e, cell_type))
    end
    return BehaviorRuleset(cell_type, behaviors)
end

function _parseBehavior(behavior_e::XMLElement, cell_type::AbstractString; warn::Bool=true)
    behavior_name = attribute(behavior_e, "name")
    isnothing(behavior_name) && throw(ArgumentError("<behavior> in cell_type '$cell_type' is missing the required `name` attribute"))
    where_str = "behavior '$behavior_name' (cell_type '$cell_type')"

    type_str = _childContent(behavior_e, "type", first(behaviorTypes()))
    canonical_type = canonicalBehaviorType(type_str)
    isnothing(canonical_type) && throw(ArgumentError("Unknown behavior type '$type_str' in $where_str. Expected one of $(join(behaviorTypes(), ", "))."))

    behavior_base = _parseFloatChild(behavior_e, "behavior_base")
    behavior_saturation = _parseFloatChild(behavior_e, "behavior_saturation")

    mediator = _parseMediatorBody(behavior_e, where_str)
    if warn && isempty(mediator.decreasing_signal) && isempty(mediator.increasing_signal)
        @warn "$where_str has no signals in either <decreasing_signals> or <increasing_signals>; it holds its base value"
    end
    return Behavior(behavior_name, mediator, canonical_type;
                    behavior_base=behavior_base,
                    behavior_saturation=behavior_saturation)
end

function _parseMediatorBody(parent_e::XMLElement, where_str::AbstractString)
    mediator_name = _childContent(parent_e, "mediator", first(mediators()))
    canonical = canonicalMediator(mediator_name)
    isnothing(canonical) && throw(ArgumentError("Unknown mediator '$mediator_name' in $where_str. Expected one of $(join(mediators(), ", "))."))

    base = _parseFloatChild(parent_e, "base_value")

    dec_e = find_element(parent_e, "decreasing_signals")
    inc_e = find_element(parent_e, "increasing_signals")
    dec_agg, dec_max = isnothing(dec_e) ? (AggregatorSignal(AbstractSignal[]), nothing) : _parseAggregatorBody(dec_e, "decreasing_signals in $where_str")
    inc_agg, inc_max = isnothing(inc_e) ? (AggregatorSignal(AbstractSignal[]), nothing) : _parseAggregatorBody(inc_e, "increasing_signals in $where_str")

    return MediatorSignal(dec_agg, inc_agg, dec_max, base, inc_max, canonical)
end

function _parseAggregatorBody(parent_e::XMLElement, where_str::AbstractString)
    aggregator_name = _childContent(parent_e, "aggregator", first(aggregators()))
    canonical = canonicalAggregator(aggregator_name)
    isnothing(canonical) && throw(ArgumentError("Unknown aggregator '$aggregator_name' in $where_str. Expected one of $(join(aggregators(), ", "))."))

    max_response = _parseFloatChild(parent_e, "max_response")

    signals = AbstractSignal[]
    for signal_e in get_elements_by_tagname(parent_e, "signal")
        push!(signals, _parseSignal(signal_e, where_str))
    end
    id = _parseIdAttribute(parent_e, where_str)
    return AggregatorSignal(signals, canonical; id=id), max_response
end

function _parseSignal(signal_e::XMLElement, where_str::AbstractString)
    type_attr = attribute(signal_e, "type")
    raw_type = isnothing(type_attr) ? first(elementarySignalTypes()) : type_attr
    id = _parseIdAttribute(signal_e, where_str)

    canonical_type = canonicalSignalType(raw_type)
    if canonical_type == "mediator"
        m = _parseMediatorBody(signal_e, "nested mediator signal in $where_str")
        return isnothing(id) ? m :
            MediatorSignal(m.decreasing_signal, m.increasing_signal, m.min, m.base, m.max, m.mediator; id=id)
    elseif canonical_type == "aggregator"
        agg, max_response = _parseAggregatorBody(signal_e, "nested aggregator signal in $where_str")
        # A nested <signal type="aggregator"> keeps its own <max_response> on
        # the AggregatorSignal (a mediator branch's lives on the MediatorSignal
        # instead). Re-emit with the wrapper <signal>'s id as well.
        return AggregatorSignal(agg.signals, agg.aggregator;
                                id=id, max_response=max_response)
    end

    isnothing(canonical_type) && throw(ArgumentError(
        "Unknown signal type='$raw_type' in $where_str. Expected one of $(join(signalTypes(), ", "))."))

    signal_name = attribute(signal_e, "name")
    isnothing(signal_name) && throw(ArgumentError("Elementary <signal type='$raw_type'> in $where_str is missing the required `name` attribute"))

    #! an absent or empty <applies_to_dead> means the signal does not apply to dead cells
    applies_to_dead = something(_parseBoolChild(signal_e, "applies_to_dead"), false)

    if canonical_type == "partial_hill" || canonical_type == "hill"
        half_max = _parseRequiredFloat(signal_e, "half_max", signal_name, where_str)
        hill_power = _parseRequiredFloat(signal_e, "hill_power", signal_name, where_str)
        reference = SignalReference(signal_e)
        T = canonical_type == "partial_hill" ? PartialHillSignal : HillSignal
        return T(signal_name, half_max, hill_power, applies_to_dead, reference; id=id)
    elseif canonical_type == "identity"
        reference = SignalReference(signal_e)
        return IdentitySignal(signal_name, applies_to_dead, reference; id=id)
    elseif canonical_type == "linear"
        signal_min = _parseRequiredFloat(signal_e, "signal_min", signal_name, where_str)
        signal_max = _parseRequiredFloat(signal_e, "signal_max", signal_name, where_str)
        direction = _parseDirectionChild(signal_e, signal_name, where_str)
        return LinearSignal(signal_name, signal_min, signal_max, applies_to_dead, direction; id=id)
    elseif canonical_type == "heaviside"
        threshold = _parseRequiredFloat(signal_e, "threshold", signal_name, where_str)
        direction = _parseDirectionChild(signal_e, signal_name, where_str)
        return HeavisideSignal(signal_name, threshold, applies_to_dead, direction; id=id)
    end
end

function _childContent(parent_e::XMLElement, child_name::AbstractString, default::AbstractString)
    child = find_element(parent_e, child_name)
    return isnothing(child) ? default : strip(content(child))
end

function _parseIdAttribute(e::XMLElement, where_str::AbstractString)
    raw = attribute(e, "id")
    isnothing(raw) && return nothing
    v = tryparse(Int, raw)
    (isnothing(v) || v <= 0) && throw(ArgumentError("Invalid id=\"$raw\" on <signal> in $where_str (must be a positive integer)"))
    return v
end

function _parseFloatChild(parent_e::XMLElement, child_name::AbstractString)
    child = find_element(parent_e, child_name)
    isnothing(child) && return nothing
    text = strip(content(child))
    isempty(text) && return nothing
    try
        return parse(Float64, text)
    catch
        throw(ArgumentError("Could not parse <$child_name>$(text)</$child_name> as a number"))
    end
end

function _parseRequiredFloat(parent_e::XMLElement, child_name::AbstractString, signal_name::AbstractString, where_str::AbstractString)
    v = _parseFloatChild(parent_e, child_name)
    isnothing(v) && throw(ArgumentError("Signal '$signal_name' in $where_str is missing required <$child_name>"))
    return v
end

function _parseBoolChild(parent_e::XMLElement, child_name::AbstractString)
    child = find_element(parent_e, child_name)
    isnothing(child) && return nothing
    text = strip(lowercase(content(child)))
    isempty(text) && return nothing
    text in ("1", "true") && return true
    text in ("0", "false") && return false
    throw(ArgumentError("Could not parse <$child_name>$(text)</$child_name> as a boolean (expected 0/1/true/false)"))
end

function _parseDirectionChild(parent_e::XMLElement, signal_name::AbstractString, where_str::AbstractString)
    child = find_element(parent_e, "type")
    isnothing(child) && return first(directions())
    raw = strip(content(child))
    canonical = canonicalDirection(raw)
    isnothing(canonical) && throw(ArgumentError("Signal '$signal_name' in $where_str has invalid <type>$raw</type> (expected one of $(join(directions(), ", ")))"))
    return canonical
end

# ─── writeXMLRules: inverse of parseRulesXML ───────────────────────────────
# Defined here (not in write_xml.jl) because it dispatches on BehaviorRuleset,
# which lives in this file.

"""
    writeXMLRules(path_to_xml::AbstractString, rulesets::AbstractVector{BehaviorRuleset}; force::Bool=false)

Serialise an already-parsed [`BehaviorRuleset`](@ref) tree back to a rules
XML file at `path_to_xml`. Pair with [`parseRulesXML`](@ref) to round-trip
a rules file, or use it to save modifications you've made to the typed
tree in memory.

Hierarchical sub-signals are still v2; for now this overload supports the
elementary-signal shape that the parser and explorer both produce.
"""
function writeXMLRules(path_to_xml::AbstractString, rulesets::AbstractVector{BehaviorRuleset};
                       force::Bool=false)
    @assert splitext(path_to_xml)[2] == ".xml" "The path to the XML file must end with .xml. Got $(path_to_xml)"
    @assert force || !isfile(path_to_xml) "The path to the XML file must not exist. $(path_to_xml) is a file. Use writeXMLRules(...; force=true) to overwrite it."
    xml_doc = XMLDocument()
    xml_root = create_root(xml_doc, "behavior_rulesets")
    for rs in rulesets
        for b in rs.behaviors
            addRule!(xml_root, rs.cell_type, b)
        end
    end
    save_file(xml_doc, path_to_xml)
    free(xml_doc)
    return path_to_xml
end
