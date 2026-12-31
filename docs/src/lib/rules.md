```@meta
CollapsedDocStrings = true
```

# Rule types

The types that hold rules, their evaluation, the handling of dead cells,
profiles, and the rules files are defined in [BehaviorRules.jl](https://github.com/drbergman-lab/BehaviorRules.jl) and
exported from this package as well, so `using PhysiCellXMLRules` is enough to
build, read, and evaluate rules.

```@autodocs
Modules = [BehaviorRules]
Pages = ["signals.jl", "rules.jl", "tree_support.jl", "evaluate.jl", "bind.jl", "dead_cells.jl", "profiles.jl", "files.jl", "xml.jl"]
```
