```@meta
CollapsedDocStrings = true
```

# Rule types

The types that hold rules, the handling of dead cells, profiles, and reading
and writing rules files are defined in [BehaviorRules.jl](https://github.com/drbergman-lab/BehaviorRules.jl) and
exported from this package as well, so `using PhysiCellXMLRules` is enough to
build, read, and evaluate rules. [`readRules`](@ref) and [`writeRules`](@ref)
go by the extension of the file: a `.csv` file is CSV, and any other is XML.

```@autodocs
Modules = [BehaviorRules]
Pages = ["signals.jl", "rules.jl", "tree_support.jl", "bind.jl", "dead_cells.jl", "profiles.jl", "files.jl", "xml.jl"]
```
