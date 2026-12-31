```@meta
CollapsedDocStrings = true
```

# CSV to XML

Write the rules of a PhysiCell CSV file as XML. To read a CSV file into rules
without writing them, use [`readRules`](@ref). A CSV cannot say everything
the XML can:
- nested signals (a mediator or aggregator as an input)
- mediator and aggregator functions other than the defaults
- attenuator and accumulator behaviors (only setters)

```@docs
writeXMLRules
```
