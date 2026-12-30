export exportInteractiveHTML

const _EXPLORER_TEMPLATE_PATH = joinpath(@__DIR__, "assets", "explorer.html")

"""
    exportInteractiveHTML(path_to_html::AbstractString, source; force=false, title=nothing)

Write a single self-contained HTML file at `path_to_html` for interactively
exploring the rules in `source`. `source` can be either:

- a path to a rules XML file, or
- rules already read: what [`parseRulesXML`](@ref) returns, or a vector of `BehaviorRuleset`.

The HTML loads `plotly.js` from a CDN (`https://cdn.plot.ly/`) and renders:

- a header with cell-type / behavior dropdowns,
- a sidebar with one card per elementary signal in the chosen behavior
  (with axis toggle: x / y / fixed, value or range inputs, and editable
  transformer parameters),
- a plot pane that re-renders on any change — a 1D dose-response line
  when only one signal is varied, a 2D heatmap when two are varied.

Behaviors that use a `custom` mediator/aggregator, or that contain
signals that are not one transformer of one named signal, are listed in the
dropdown but show a banner in place of the plot: the former are computed by
the simulator's own code, and the explorer's evaluator does not handle the
latter.

```julia
exportInteractiveHTML("explorer.html", "config/cell_rules.xml")
```

If `force` is `true`, an existing file at `path_to_html` is overwritten;
otherwise the function refuses to overwrite.
"""
function exportInteractiveHTML(path_to_html::AbstractString, path_to_xml::AbstractString;
                               force::Bool=false, title::Union{Nothing,AbstractString}=nothing)
    @assert splitext(path_to_html)[2] == ".html" "Output path must end with .html. Got $(path_to_html)"
    @assert force || !isfile(path_to_html) "$(path_to_html) already exists. Pass `force=true` to overwrite."
    @assert isfile(path_to_xml) "Rules XML file not found: $(path_to_xml)"
    rulesets = parseRulesXML(path_to_xml)
    return _writeExplorer(path_to_html, rulesets; title=something(title, basename(path_to_xml)), force=force)
end

exportInteractiveHTML(path_to_html::AbstractString, rules::Rules; kwargs...) = exportInteractiveHTML(path_to_html, rules.rulesets; kwargs...)

function exportInteractiveHTML(path_to_html::AbstractString, rulesets::AbstractVector{BehaviorRuleset};
                               force::Bool=false, title::Union{Nothing,AbstractString}=nothing)
    @assert splitext(path_to_html)[2] == ".html" "Output path must end with .html. Got $(path_to_html)"
    @assert force || !isfile(path_to_html) "$(path_to_html) already exists. Pass `force=true` to overwrite."
    return _writeExplorer(path_to_html, rulesets; title=something(title, "rules"), force=force)
end

function _writeExplorer(path_to_html::AbstractString, rules::Rules; kwargs...)
    return _writeExplorer(path_to_html, rules.rulesets; kwargs...)
end

function _writeExplorer(path_to_html::AbstractString, rulesets::AbstractVector{BehaviorRuleset};
                        title::AbstractString, force::Bool)
    template = read(_EXPLORER_TEMPLATE_PATH, String)
    json = _rulesToJSON(rulesets)
    html = replace(template,
                   "{{TITLE}}"      => _jsonEscape(title),
                   "{{RULES_JSON}}" => json)
    open(path_to_html, "w") do io; write(io, html); end
    return path_to_html
end

_rulesToJSON(rules::Rules) = _rulesToJSON(rules.rulesets)
function _rulesToJSON(rulesets::AbstractVector{BehaviorRuleset})
    obj = Dict{String,Any}("rulesets" => [_rulesetToJSON(rs) for rs in rulesets])
    io = IOBuffer()
    _writeJSON(io, obj)
    return String(take!(io))
end

_rulesetToJSON(rs::BehaviorRuleset) = Dict{String,Any}(
    "cell_type" => rs.cell_type,
    "behaviors" => [_ruleToJSON(rule) for rule in rs.rules],
)

function _ruleToJSON(rule::BehaviorRule)
    m = rule.mediator
    return Dict{String,Any}(
        "name"                => rule.behavior,
        "type"                => string(ruleType(rule)),
        "behavior_base"       => rule.behavior_base,
        "behavior_saturation" => rule.behavior_saturation,
        "mediator"            => Dict{String,Any}(
            "name"       => string(mediatorType(m)),
            "base_value" => m.base_value,
        ),
        "increasing" => _branchToJSON(m.increasing),
        "decreasing" => _branchToJSON(m.decreasing),
    )
end

function _branchToJSON(branch::Branch)
    inputs = branch.aggregator.inputs
    isempty(inputs) && return nothing
    #! signals that share a name are told apart in the explorer by an id, as in the XML
    names = [(e = _elementary(input); isnothing(e) ? nothing : e.raw.name) for input in inputs]
    seen = Dict{String,Int}()
    signals = map(inputs, names) do input, name
        id = nothing
        if !isnothing(name) && count(==(name), names) > 1
            id = seen[name] = get(seen, name, 0) + 1
        end
        _signalToJSON(input, id)
    end
    return Dict{String,Any}(
        "aggregator"   => string(aggregatorType(branch.aggregator)),
        "max_response" => branch.max_response,
        "signals"      => signals,
    )
end

#! what the explorer cannot evaluate is marked composite, and it shows a banner for the behavior
_signalToJSON(s::Aggregator, id) = Dict{String,Any}("kind" => "composite", "composite" => "aggregator", "aggregator" => string(aggregatorType(s)), "max_response" => nothing, "id" => id)
_signalToJSON(s::Mediator, id) = Dict{String,Any}("kind" => "composite", "composite" => "mediator", "mediator" => string(mediatorType(s)), "id" => id)
function _signalToJSON(s::AbstractSignal, id)
    e = _elementary(s)
    isnothing(e) && return Dict{String,Any}("kind" => "composite", "composite" => lowercase(string(nameof(typeof(s)))), "id" => id)
    return Dict{String,Any}(
        "kind"            => "elementary",
        "name"            => e.raw.name,
        "transformer"     => e.type,
        "params"          => _signalParams(s),
        "applies_to_dead" => e.raw.applies_to_dead,
        "reference"       => isnothing(e.reference) ? nothing : Dict{String,Any}("type" => _direction(isIncreasing(e.reference)), "value" => e.reference.value),
        "id"              => id,
    )
end

_signalParams(s::Union{PartialHill,Hill}) = Dict{String,Any}("half_max"=>s.half_max, "hill_power"=>s.hill_power)
_signalParams(::AbstractSignal)   = Dict{String,Any}()
_signalParams(s::Linear)          = Dict{String,Any}("signal_min"=>s.signal_min, "signal_max"=>s.signal_max, "direction"=>_direction(isIncreasing(s)))
_signalParams(s::Heaviside)       = Dict{String,Any}("threshold"=>s.threshold, "direction"=>_direction(isIncreasing(s)))

function _writeJSON(io::IO, v)
    if v === nothing
        print(io, "null")
    elseif v isa Bool
        print(io, v ? "true" : "false")
    elseif v isa Real
        if isfinite(v)
            print(io, v isa Integer ? v : Float64(v))
        else
            # NaN/Inf are not valid JSON; emit null and the explorer will treat as default
            print(io, "null")
        end
    elseif v isa AbstractString
        print(io, '"', _jsonEscape(v), '"')
    elseif v isa AbstractDict
        print(io, '{')
        first = true
        for (k, x) in v
            first ? (first = false) : print(io, ',')
            print(io, '"', _jsonEscape(string(k)), '"', ':')
            _writeJSON(io, x)
        end
        print(io, '}')
    elseif v isa AbstractVector
        print(io, '[')
        first = true
        for x in v
            first ? (first = false) : print(io, ',')
            _writeJSON(io, x)
        end
        print(io, ']')
    else
        _writeJSON(io, string(v))
    end
end

function _jsonEscape(s::AbstractString)
    sprint() do io
        for c in s
            if c == '"'      print(io, "\\\"")
            elseif c == '\\' print(io, "\\\\")
            elseif c == '\n' print(io, "\\n")
            elseif c == '\r' print(io, "\\r")
            elseif c == '\t' print(io, "\\t")
            elseif c < ' '   print(io, "\\u", lpad(string(UInt32(c), base=16), 4, '0'))
            else             print(io, c)
            end
        end
    end
end
