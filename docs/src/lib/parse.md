```@meta
CollapsedDocStrings = true
```

# Parse

Read an XML rules file into the rule types of [BehaviorRules.jl](https://github.com/drbergman-lab/BehaviorRules.jl): a `Rules`
holding one `BehaviorRuleset` per cell type, each holding a `BehaviorRule`
per behavior. See [Rule types](rules.md) for the types.

The parser throws one `ArgumentError` listing every error in the file; see
[Validate](validate.md) to get the findings as a report instead.

```@docs
parseRulesXML
```
