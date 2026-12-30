using CSV, DataFrames

export readCSVRules, writeXMLRules, exportCSVRules

#=
PhysiCell's CSV rules. A row is one elementary signal acting on one behavior:

    cell_type,(s₁) signal (s₂),response (s₃),behavior,max_response,p₁,p₂,applies_to_dead

Rows for the same cell type and behavior make one rule: the signals of the rows
that say `increases` are its increasing signals and those of the rows that say
`decreases` its decreasing ones.
=#

struct UnsupportedSignalTypeError <: Exception
    cell_type::String
    behavior_name::String
    signal_name::String
    signal_type::String
end

function Base.showerror(io::IO, err::UnsupportedSignalTypeError)
    println(io, """
    Signal `$(err.signal_name)` of type `$(err.signal_type)` for cell type $(err.cell_type) in behavior $(err.behavior_name) cannot be written as a CSV row.
    A CSV row holds one of $(join(elementarySignalTypes(), ", ")) of one named signal.
    """)
end

# The signals and max response of one side of a rule, as the rows give them.
mutable struct _CSVBranch
    inputs::Vector{AbstractSignal}
    max_response::Union{Nothing,Float64}
end
_CSVBranch() = _CSVBranch(AbstractSignal[], nothing)

"""
    readCSVRules(path_to_csv::AbstractString) -> BehaviorRules.Rules

Read a PhysiCell CSV rules file into the rule types of BehaviorRules.jl. Lines
that start with `//` are comments. The rules use PhysiCell's policy for dead
cells, `zero_response`.
"""
function readCSVRules(path_to_csv::AbstractString)
    @assert splitext(path_to_csv)[2] == ".csv" "The path to the CSV file must end with .csv. Got $(path_to_csv)"
    @assert isfile(path_to_csv) "The path to the CSV file must be a file. $(path_to_csv) is not a file."
    header = [:cell_type, :signal, :response, :behavior, :max_response, :p₁, :p₂, :applies_to_dead]
    types = [String, String, String, String, Float64, Float64, Float64, Bool]
    df = CSV.read(path_to_csv, DataFrame; header=header, types=types, comment="//",
                  truestrings=["true", "True", "TRUE", "1"], falsestrings=["false", "False", "FALSE", "0"])
    return _rulesFromRows(df)
end

function _rulesFromRows(df::DataFrame)
    #! cell types and behaviors keep the order they first appear in
    cell_types = String[]
    behaviors = Dict{String,Vector{String}}()
    branches = Dict{Tuple{String,String},NTuple{2,_CSVBranch}}()
    for row in eachrow(df)
        cell_type, behavior = row[:cell_type], row[:behavior]
        @assert !ismissing(row[:applies_to_dead]) "The following CSV row is missing applies_to_dead. The row is likely missing a column:\n\t$(join(row, ","))"
        response, signal = _signalFromRow(row)
        if !haskey(behaviors, cell_type)
            push!(cell_types, cell_type)
            behaviors[cell_type] = String[]
        end
        decreasing, increasing = get!(branches, (cell_type, behavior)) do
            push!(behaviors[cell_type], behavior)
            (_CSVBranch(), _CSVBranch())
        end
        branch = response == "decreases" ? decreasing : increasing
        max_response = row[:max_response]
        @assert isnothing(branch.max_response) || branch.max_response == max_response "The rows for cell type $(cell_type) and behavior $(behavior) give two max responses for '$(response)': $(branch.max_response) and $(max_response)."
        branch.max_response = max_response
        push!(branch.inputs, signal)
    end
    rulesets = map(cell_types) do cell_type
        rules = map(behaviors[cell_type]) do behavior
            decreasing, increasing = branches[(cell_type, behavior)]
            mediator = Mediator(; decreasing=Branch(decreasing.inputs, decreasing.max_response),
                                  increasing=Branch(increasing.inputs, increasing.max_response))
            BehaviorRule(behavior, mediator)
        end
        BehaviorRuleset(cell_type, rules)
    end
    return Rules(rulesets; dead_cells=_DEAD_CELLS)
end

function _signalFromRow(row)
    name, reference, increasing = _parseSignalColumn(row[:signal])
    response, type = _parseResponseColumn(row[:response])
    p₁, p₂ = row[:p₁], row[:p₂]
    raw = RawSignal(name, row[:applies_to_dead])
    @assert isnothing(reference) || type in ("partial_hill", "hill", "identity") "A signal 'from' a value must be a partial_hill, hill, or identity signal. Found $(type) for signal $(name)."
    input = isnothing(reference) ? raw : Reference(raw, reference; increasing=increasing)
    if type in ("partial_hill", "hill")
        half_max = p₁
        if !isnothing(reference)
            throwOnError(validateHillParameters(half_max, p₂; reference=reference, increasing=increasing))
            half_max = referenceDifference(half_max, reference; increasing=increasing)
        end
        return response, (type == "hill" ? Hill(input, half_max, p₂) : PartialHill(input, half_max, p₂))
    elseif type == "identity"
        @assert ismissing(p₁) "Identity signal does not take any parameters. Found p₁=$(p₁)."
        @assert ismissing(p₂) "Identity signal does not take any parameters. Found p₂=$(p₂)."
        return response, input
    elseif type == "linear"
        return response, Linear(raw, p₁, p₂; increasing=increasing)
    end
    @assert ismissing(p₂) "Found a second parameter for a Heaviside signal. Only one parameter (threshold) is allowed. Found threshold=$(p₁) and p₂=$(p₂)"
    return response, Heaviside(raw, p₁; increasing=increasing)
end

# "(decreasing) oxygen (from 5.0)" -> ("oxygen", 5.0, false)
function _parseSignalColumn(signal::AbstractString)
    increasing = true
    if startswith(signal, "(")
        close = findfirst(')', signal)
        direction = canonicalDirection(signal[2:prevind(signal, close)])
        isnothing(direction) && throw(ArgumentError("Unknown direction '$(signal[2:prevind(signal, close)])' in signal '$signal'. Expected one of $(join(directions(), ", "))."))
        increasing = direction == "increasing"
        signal = lstrip(signal[nextind(signal, close):end])
    end
    reference = nothing
    if endswith(signal, ")")
        open = findlast('(', signal)
        _, value = split(signal[nextind(signal, open):prevind(signal, lastindex(signal))])
        reference = parse(Float64, value)
        signal = rstrip(signal[1:prevind(signal, open)])
    end
    return String(signal), reference, increasing
end

# "increases (hill)" -> ("increases", "hill")
function _parseResponseColumn(response::AbstractString)
    type = first(elementarySignalTypes())
    if endswith(response, ")")
        open = findlast('(', response)
        name = response[nextind(response, open):prevind(response, lastindex(response))]
        type = canonicalSignalType(name)
        (isnothing(type) || !(type in elementarySignalTypes())) &&
            throw(ArgumentError("Unknown signal type '$name'. Expected one of $(join(elementarySignalTypes(), ", "))."))
        response = rstrip(response[1:prevind(response, open)])
    end
    @assert response in ("increases", "decreases") "response must be either 'increases' or 'decreases'. Found '$response'."
    return String(response), type
end

"""
    writeXMLRules(path_to_xml::AbstractString, path_to_csv::AbstractString; force::Bool=false)
    writeXMLRules(path_to_xml::AbstractString, rules; force::Bool=false)

Write the rules of the CSV file at `path_to_csv` to the XML file at
`path_to_xml`. `rules` given in place of a CSV file is a `BehaviorRules.Rules`
or a vector of `BehaviorRuleset`, which is written with PhysiCell's policy for
dead cells.

If `force` is `true`, an existing file at `path_to_xml` is overwritten.
Note: this is not the inverse of [`exportCSVRules`](@ref) as `writeXMLRules` discards comments in the original CSV and `exportCSVRules` adds comments to the exported CSV file.
"""
writeXMLRules(path_to_xml::AbstractString, path_to_csv::AbstractString; force::Bool=false) =
    writeXMLRules(path_to_xml, readCSVRules(path_to_csv); force=force)

writeXMLRules(path_to_xml::AbstractString, rulesets::AbstractVector{BehaviorRuleset}; force::Bool=false) =
    writeXMLRules(path_to_xml, Rules(rulesets; dead_cells=_DEAD_CELLS); force=force)

function writeXMLRules(path_to_xml::AbstractString, rules::Rules; force::Bool=false)
    @assert splitext(path_to_xml)[2] == ".xml" "The path to the XML file must end with .xml. Got $(path_to_xml)"
    @assert force || !isfile(path_to_xml) "The path to the XML file must not exist. $(path_to_xml) is a file. Use writeXMLRules(...; force=true) to overwrite it."
    writeRules(path_to_xml, rules; force=true)
    return
end

"""
    exportCSVRules(path_to_csv::AbstractString, path_to_xml::AbstractString; force::Bool=false)
    exportCSVRules(path_to_csv::AbstractString, rules::BehaviorRules.Rules; force::Bool=false)

Export the rules of the XML file at `path_to_xml` to the CSV file at `path_to_csv`.

A CSV row holds one elementary signal, so what a CSV cannot say is written as
comments: the behavior type, the mediator, and the aggregators. A signal that
is not one transformer of one named signal throws an `UnsupportedSignalTypeError`.

If `force` is `true`, an existing file at `path_to_csv` is overwritten.
Note: this is not the inverse of [`writeXMLRules`](@ref) as `writeXMLRules` discards comments in the original CSV and `exportCSVRules` adds comments to the exported CSV file.
"""
function exportCSVRules(path_to_csv::AbstractString, path_to_xml::AbstractString; force::Bool=false)
    @assert splitext(path_to_xml)[2] == ".xml" "The path to the XML file must have a .xml extension. Got $(path_to_xml)"
    @assert isfile(path_to_xml) "The path to the XML file must exist. $(path_to_xml) is not a file."
    _checkCSVPath(path_to_csv, force)
    return exportCSVRules(path_to_csv, parseRulesXML(path_to_xml); force=force)
end

function exportCSVRules(path_to_csv::AbstractString, rules::Rules; force::Bool=false)
    _checkCSVPath(path_to_csv, force)
    #! build the text first so that a rule that cannot be exported leaves no partial file
    text = sprint(_exportCSV, rules)
    write(path_to_csv, text)
    return
end

function _checkCSVPath(path_to_csv::AbstractString, force::Bool)
    @assert splitext(path_to_csv)[2] == ".csv" "The path to the CSV file must have a .csv extension. Got $(path_to_csv)"
    @assert force || !isfile(path_to_csv) "The file $(path_to_csv) already exists. Use exportCSVRules(...; force=true) to overwrite it."
end

function _exportCSV(io::IO, rules::Rules)
    println(io, "// XML Rules Export\n")
    println(io, "// This file was generated by PhysiCellXMLRules.jl\n")
    println(io, "// README:")
    println(io, "/" ^ 130)
    println(io, "// cell_type,(s₁) signal (s₂),response (s₃),behavior,max_response,p₁,p₂,applies_to_dead")
    println(io, "// s₁: if 'decreasing', then as the signal decreases, the behavior <response>; (s₁) omitted if 'increasing'")
    println(io, "// s₂: if 'from <value>', then the signal affects the behavior from <value> onwards (depending on s₁); omitted implies 'from 0.0'")
    println(io, "// s₃: the type of function (one of 'partial_hill', 'hill', 'identity', 'linear', 'heaviside'); (s₃) omitted if 'partial_hill'")
    println(io, "// pᵢ: the parameters for the function:")
    println(io, "//   - half_max and hill_power for partial_hill and hill")
    println(io, "//   - none for identity; leave both empty, i.e. '<max_response>,,,<applies_to_dead>'")
    println(io, "//   - signal_min and signal_max for linear")
    println(io, "//   - threshold for heaviside; leave p₂ empty, i.e. '...,<threshold>,,<applies_to_dead>'")
    println(io, "/" ^ 130 * "\n\n")
    for ruleset in rules.rulesets
        println(io, "// $(ruleset.cell_type)")
        for rule in ruleset.rules
            println(io, "// └─$(rule.behavior)")
            _exportMediator(io, ruleset.cell_type, rule.behavior, rule.mediator, 2, nothing; type=rule.type)
        end
        println(io, "")
    end
end

#=
`max_response` is the one of the side of the rule this mediator is in, which a
side of a nested mediator uses if it has none of its own. `type` is the
behavior type, for the mediator of the rule itself.
=#
function _exportMediator(io::IO, cell_type, behavior, mediator::Mediator, indent::Int, max_response; type=nothing)
    if isnothing(type)
        println(io, "// $("  " ^ indent)└─mediate using a $(mediator.kind) mediator")
        indent += 1
    else
        base = isnothing(mediator.base_value) ? "" : " with base value $(mediator.base_value)"
        println(io, "// $("  " ^ (indent - 1))└─$(type)$(base) using a $(mediator.kind) mediator")
    end
    for (branch, direction, response) in ((mediator.decreasing, "decreasing", :decreases), (mediator.increasing, "increasing", :increases))
        isempty(branch.aggregator.inputs) && continue
        branch_max = something(branch.max_response, max_response, Some(nothing))
        to = isnothing(branch_max) ? "" : " to $(branch_max)"
        println(io, "// $("  " ^ indent)└─$(direction)$(to) using a $(branch.aggregator.kind) aggregator")
        if isnothing(branch_max)
            @info """
            The XML-based rules can omit a top-level max response, using the base parameter value as the max response instead. However, the CSV export format requires a max_response for each row, so this row will be exported with an empty max_response value.
            See warnings below for specific instances.
            """ maxlog=1
            @warn "An aggregator for cell type $(cell_type) in behavior $(behavior) with response $(response) has no max_response specified. See info message above for details."
        end
        _exportAggregator(io, cell_type, behavior, branch.aggregator, response, indent + 1, branch_max)
    end
end

function _exportAggregator(io::IO, cell_type, behavior, aggregator::Aggregator, response::Symbol, indent::Int, max_response)
    for input in aggregator.inputs
        #! a composite signal is one entry in this aggregator, not the end of it:
        #! recurse into it and carry on with its siblings
        if input isa Mediator
            _exportMediator(io, cell_type, behavior, input, indent, max_response)
        elseif input isa Aggregator
            _exportAggregator(io, cell_type, behavior, input, response, indent, max_response)
        else
            println(io, _csvRow(cell_type, behavior, input, response, max_response))
        end
    end
end

function _csvRow(cell_type, behavior, signal::AbstractSignal, response::Symbol, max_response)
    e = _elementary(signal)
    isnothing(e) && throw(UnsupportedSignalTypeError(cell_type, behavior, join(rawSignalNames(signal), ", "), lowercase(string(nameof(typeof(signal))))))
    s = e.signal
    name = e.raw.name
    if !isnothing(e.reference)
        name = (e.reference.increasing ? "" : "(decreasing) ") * "$(name) (from $(e.reference.value))"
    elseif s isa Union{Linear,Heaviside} && !s.increasing
        name = "(decreasing) $(name)"
    end
    p₁, p₂ = if s isa Union{PartialHill,Hill}
        (halfMax(s), s.hill_power)
    elseif s isa Linear
        (s.signal_min, s.signal_max)
    elseif s isa Heaviside
        (s.threshold, "")
    else
        ("", "")
    end
    type = e.type == first(elementarySignalTypes()) ? "" : " ($(e.type))"
    return join((cell_type, name, "$(response)$(type)", behavior, something(max_response, ""), p₁, p₂, e.raw.applies_to_dead ? 1 : 0), ",")
end
