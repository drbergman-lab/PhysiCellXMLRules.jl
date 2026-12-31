```@meta
CurrentModule = PhysiCellXMLRules
```

# PhysiCellXMLRules

Documentation for [PhysiCellXMLRules](https://github.com/drbergman-lab/PhysiCellXMLRules.jl).

PhysiCellXMLRules defines, parses, validates, and converts the XML rules
format consumed by the [extended PhysiCell rules
grammar](https://github.com/drbergman/PhysiCell/). The package lets you:

- [`readRules`](@ref) and [`writeRules`](@ref) — read a rules file into the
  rule types of
  [BehaviorRules.jl](https://github.com/drbergman-lab/BehaviorRules.jl)
  (`Rules` → `BehaviorRuleset` → `BehaviorRule` → `Mediator` →
  `Aggregator` → signals) and write it back, as XML or as PhysiCell's CSV
  (with the CSV package loaded), which converts one to the other
- [`validateRulesFile`](@ref) — check that a rules XML file conforms to the
  standard, or with `profile=PHYSICELL_PROFILE` to what PhysiCell reads, and
  surface common modelling pitfalls
- [`summarizeRules`](@ref) — print a human-readable tree view of every
  behavior in a rules XML file
- [`evaluateBehavior`](@ref) — compute the rule's output (behavior value
  for setters, rate of change for accumulator/attenuator) at a given set
  of raw signal values
- Use the rules standard from another program: accepted names
  ([Rule specification](lib/rule_spec.md)), checks on parsed values
  ([Validate](lib/validate.md)), and response formulas
  ([Response formulas](lib/formulas.md))
- [`exportInteractiveHTML`](@ref) — write a single self-contained HTML
  file for exploring the rules in the browser (1D dose-response and 2D
  heatmaps, live parameter editing, save back to XML)
- A Plots.jl recipe (loaded automatically when `RecipesBase` /
  `Plots` is present): `plot(behavior; vary="oxygen")` for 1D
  dose-response or `plot(behavior; vary=("oxygen","pressure"))` for 2D

See the [Guide](@ref Guide) for installation and a quick tour, the
[Features](@ref Features) page for the full list of supported transformers /
aggregators / mediators / behavior types / `id` attribute semantics, and
the [Examples](@ref Examples) page for worked rulesets including the
interactive explorer.

```@index
```

```@autodocs
Modules = [PhysiCellXMLRules]
Pages = ["PhysiCellXMLRules.jl"]
```
