```@meta
CollapsedDocStrings = true
```

# Evaluate

Evaluate a rule at raw signal values you choose. [`evaluateBehavior`](@ref)
is for exploring a rule: it fills in placeholder limits where the rule leaves
them to the simulator, and lets you replace them per call. It applies the
formulas of [BehaviorRules.jl](https://github.com/drbergman-lab/BehaviorRules.jl), and [`evaluateRule`](@ref) and
[`evaluateSignal`](@ref) from that package evaluate a rule as a simulator
does.

A `custom` mediator or aggregator throws an [`UnsupportedRuleError`](@ref),
because its formula is the simulator's own.

```@docs
evaluateBehavior
```
