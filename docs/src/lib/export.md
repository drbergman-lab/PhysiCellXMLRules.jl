```@meta
CollapsedDocStrings = true
```

# Export

Export rules to PhysiCell's CSV format. A CSV row holds one transformer of one
named signal, so the rest of a rule is written as comments: the behavior type,
the mediator, and the aggregators. Reading the CSV back therefore gives the
same rules only when they use the default mediator and aggregators, are
setters, and are not nested.

```@docs
exportCSVRules
```

`exportCSVRules` writes the file with [`writeCSVRules`](@ref), which is
defined in [BehaviorRules.jl](https://github.com/drbergman-lab/BehaviorRules.jl)
and exported from this package as well.
