export writeXMLRules, exportCSVRules

#=
The names PhysiCell tools convert rules files by. The CSV format itself, and
reading and writing it, are in BehaviorRules: `readRules` and `writeRules` of a
`.csv` file.
=#

function _readCSVRules(path_to_csv::AbstractString)
    @assert splitext(path_to_csv)[2] == ".csv" "The path to the CSV file must end with .csv. Got $(path_to_csv)"
    @assert isfile(path_to_csv) "The path to the CSV file must be a file. $(path_to_csv) is not a file."
    return readRules(path_to_csv)
end

"""
    writeXMLRules(path_to_xml::AbstractString, path_to_csv::AbstractString; force::Bool=false)
    writeXMLRules(path_to_xml::AbstractString, rules; force::Bool=false)

Write the rules of the CSV file at `path_to_csv` to the XML file at
`path_to_xml`. `rules` given in place of a CSV file is a `BehaviorRules.Rules`
or a vector of `BehaviorRuleset`.

If `force` is `true`, an existing file at `path_to_xml` is overwritten.
Note: this is not the inverse of [`exportCSVRules`](@ref) as `writeXMLRules` discards comments in the original CSV and `exportCSVRules` adds comments to the exported CSV file.
"""
writeXMLRules(path_to_xml::AbstractString, path_to_csv::AbstractString; force::Bool=false) =
    writeXMLRules(path_to_xml, _readCSVRules(path_to_csv); force=force)

writeXMLRules(path_to_xml::AbstractString, rulesets::AbstractVector{BehaviorRuleset}; force::Bool=false) =
    writeXMLRules(path_to_xml, Rules(rulesets); force=force)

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

This is `BehaviorRules.writeRules` to a `.csv` file. A CSV row holds one
elementary signal, so what a CSV cannot say is written as comments: the
behavior type, the mediator, and the aggregators. A signal that is not one
transformer of one named signal throws an `UnsupportedSignalTypeError`, and a
rule with no max response throws an `ArgumentError`.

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
    writeRules(path_to_csv, rules; force=true)
    return
end

function _checkCSVPath(path_to_csv::AbstractString, force::Bool)
    @assert splitext(path_to_csv)[2] == ".csv" "The path to the CSV file must have a .csv extension. Got $(path_to_csv)"
    @assert force || !isfile(path_to_csv) "The file $(path_to_csv) already exists. Use exportCSVRules(...; force=true) to overwrite it."
end
