```@meta
CollapsedDocStrings = true
```

# Validate

Check an XML rules file against the standard, collecting errors and
warnings into a [`ValidationReport`](@ref). Every error in the file is
reported, not only the first, along with warnings such as an accumulator
without `<behavior_saturation>` or a `<type>` on a Hill signal, where it has
no effect.

[`validateRulesFile`](@ref) checks against everything in the standard by
default; pass `profile=PHYSICELL_PROFILE` to check against what PhysiCell reads.

```@docs
PHYSICELL_PROFILE
```

## Checks on parsed values

These are defined in
[BehaviorRules.jl](https://github.com/drbergman-lab/BehaviorRules.jl) and
exported from this package as well.

```@autodocs
Modules = [BehaviorRules]
Pages = ["validate.jl"]
```
