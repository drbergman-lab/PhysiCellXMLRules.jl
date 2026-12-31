```@meta
CollapsedDocStrings = true
```

# Read CSV, write XML

Read PhysiCell's CSV rules and write rules as XML. A CSV cannot say everything
the XML can:
- nested signals (a mediator or aggregator as an input)
- mediator and aggregator functions other than the defaults
- attenuator and accumulator behaviors (only setters)

```@docs
writeXMLRules
```

## CSV files

These are defined in
[BehaviorRules.jl](https://github.com/drbergman-lab/BehaviorRules.jl) and
exported from this package as well, which loads the CSV package that
[`readCSVRules`](@ref) needs.

```@autodocs
Modules = [BehaviorRules]
Pages = ["csv.jl"]
```
