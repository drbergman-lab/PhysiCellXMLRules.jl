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

To read a CSV file without writing it as XML, use [`readRules`](@ref).
