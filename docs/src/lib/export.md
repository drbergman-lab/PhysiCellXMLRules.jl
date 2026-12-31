```@meta
CollapsedDocStrings = true
```

# Export

Export rules to PhysiCell's CSV format. A CSV row holds one transformer of one
named signal, so the rest of a rule is written as comments: the behavior type,
the mediator, and the aggregators. Reading the CSV back therefore gives the
same rules only when they use the default mediator and aggregators, are
setters, and are not nested.

Every row must give a max response, so a rule that leaves one to the simulator
cannot be exported: it throws an `ArgumentError`.

```@docs
exportCSVRules
```
