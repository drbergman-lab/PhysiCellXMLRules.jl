```@meta
CollapsedDocStrings = true
```

# Response formulas

The transformers, aggregators, and mediators of the rules standard as
functions of plain numbers.

[`evaluateBehavior`](@ref) gives the same values except at these inputs:

| Input                                                | `evaluateBehavior`                                       | Response formulas              |
|------------------------------------------------------|----------------------------------------------------------|--------------------------------|
| negative signal, `partial_hill` or `hill`            | uses the negative value; a `DomainError` if `hill_power` is not an integer | `0`            |
| partial Hill response or sum too large to represent  | `NaN` for `hill` and `multivariate_hill`                 | `1`                            |
| positive signal with `half_max = 0`                  | `0`                                                      | `Inf` (`partial_hill`), `1` (`hill`) |

These functions are defined in
[BehaviorRules.jl](https://github.com/drbergman-lab/BehaviorRules.jl) and
exported from this package as well.

```@autodocs
Modules = [BehaviorRules]
Pages = ["formulas.jl", "errors.jl"]
```
