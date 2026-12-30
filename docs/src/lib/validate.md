```@meta
CollapsedDocStrings = true
```

# Validate

Validate an XML rules file against the standard, collecting errors and
warnings into a [`ValidationReport`](@ref). Parser errors at each `<behavior>`
boundary are caught individually, and semantic warnings (e.g. an accumulator
without `<behavior_saturation>`, or a redundant `<type>` on a Hill signal)
are also surfaced.

The other checks act on values that are already parsed, for a program that
reads rules into its own types. Each returns a vector of
[`ValidationIssue`](@ref), and [`throwOnError`](@ref) turns errors into an
`ArgumentError`. `validateRulesXML` does not run them: it reports what
[`parseRulesXML`](@ref) rejects, plus its own warnings.

```@autodocs
Modules = [PhysiCellXMLRules]
Pages = ["validate.jl"]
```

## Checks on parsed values

These are defined in
[BehaviorRules.jl](https://github.com/drbergman-lab/BehaviorRules.jl) and
exported from this package as well.

```@autodocs
Modules = [BehaviorRules]
Pages = ["validate.jl"]
```
