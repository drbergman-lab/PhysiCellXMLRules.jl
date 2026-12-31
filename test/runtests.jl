using PhysiCellXMLRules
using Test
import CSV #! BehaviorRules reads and writes CSV rules files once CSV is loaded

# A PhysiCell CSV rules file as XML, and back.
csvToXML(path_to_xml, path_to_csv; kwargs...) = writeRules(path_to_xml, readRules(path_to_csv); kwargs...)
xmlToCSV(path_to_csv, path_to_xml; kwargs...) = writeRules(path_to_csv, readRules(path_to_xml); kwargs...)

# Clean leftover artifacts from prior test runs (xml/csv files generated
# directly in test/; assets/ is preserved).
for f in readdir(@__DIR__; join=true)
    isfile(f) && endswith(lowercase(f), r"\.(xml|csv|html)$") && rm(f; force=true)
end

@testset "PhysiCellXMLRules.jl" begin
    include("./WriteRulesTests.jl")
    include("./ExportRulesTests.jl")
    include("./RuleSpecTests.jl")
    include("./ParseRulesTests.jl")
    include("./ValidateRulesTests.jl")
    include("./RoundTripTests.jl")
    include("./SchemaTests.jl")
end
