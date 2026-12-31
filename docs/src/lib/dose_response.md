```@meta
CollapsedDocStrings = true
```

# Dose-response helpers

Internal helpers for sweeping a `BehaviorRule` over one or two raw
signals and collecting `evaluateBehavior` outputs. Used by the
`RecipesBase` Plots recipe; not part of the exported public API but
documented here for users building their own visualisations on top of
[`evaluateBehavior`](@ref).

These functions are defined in
[BehaviorRules.jl](https://github.com/drbergman-lab/BehaviorRules.jl).

```@autodocs
Modules = [BehaviorRules]
Pages = ["dose_response.jl"]
```
