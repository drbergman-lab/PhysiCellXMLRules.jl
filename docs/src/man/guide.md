# [Guide](@id Guide)

## Getting started
### Download julia
See [here](https://julialang.org/downloads/) for more options:
```sh
$ curl -fsSL https://install.julialang.org | sh
```
Note: this command also installs the [JuliaUp](https://github.com/JuliaLang/juliaup) installation manager, which will automatically install julia and help keep it up to date.

### Add the BergmanLabRegistry
Launch julia by running `julia` in a shell.
Then, enter the Pkg REPL by pressing `]`.
Finally, add the BergmanLabRegistry by running:
```
pkg> registry add https://github.com/drbergman-lab/BergmanLabRegistry
```

### Install PhysiCellXMLRules
Still in the Pkg REPL, run:
```
pkg> add PhysiCellXMLRules
```

## What this package does
PhysiCellXMLRules is the Julia-side reference implementation of the rules XML
standard consumed by the extended PhysiCell rules grammar. The package
exposes these workflows on top of that standard:

| Function                                  | Purpose                                                                     |
|-------------------------------------------|-----------------------------------------------------------------------------|
| [`writeXMLRules`](@ref)                   | CSV → XML, or rules built in Julia → XML.                                   |
| [`exportCSVRules`](@ref)                  | Export a (possibly hierarchical) XML rules file to an annotated CSV.        |
| [`parseRulesXML`](@ref)                   | Read an XML rules file into a `Rules`, one `BehaviorRuleset` per cell type. |
| [`readCSVRules`](@ref)                    | Read a CSV rules file into the same types.                                  |
| [`validateRulesXML`](@ref)                | Validate an XML rules file and return a [`ValidationReport`](@ref).         |
| [`summarizeRulesXML`](@ref)               | Print a human-readable, indented summary of every behavior in a rules XML.  |
| [`evaluateBehavior`](@ref)                | Compute the rule's output at given raw signal values.                       |
| [`exportInteractiveHTML`](@ref)           | Write a single self-contained HTML for browsing the rules in a browser.     |
| Plots recipe                              | `plot(behavior; vary=…)` for 1D/2D dose-response (loaded with `Plots`).     |

The full list of XML elements, attributes, and acceptable values is on the
[Features](@ref Features) page; worked rulesets are on the
[Examples](@ref Examples) page.

## Converting CSV ↔ XML

```julia
using PhysiCellXMLRules
writeXMLRules("rules.xml", "rules.csv")     # CSV → XML
exportCSVRules("rules.csv", "rules.xml")    # XML → annotated CSV
```

`exportCSVRules` adds a comment header and a per-cell-type / per-behavior tree
of comments above each row, so the CSV doubles as a human-readable
description of the XML. The CSV format is a strict subset of the XML format,
so the conversion can be lossy when the XML contains hierarchical signals,
custom mediators or aggregators, or accumulator/attenuator behaviors.

## Parsing, validating, and summarising an XML rules file

```julia
using PhysiCellXMLRules

# Validate first — collects multiple errors and warnings into one report.
report = validateRulesXML("config/cell_rules.xml")
isvalid(report) || error("rules XML has problems:\n", report)

# Read the rules.
rulesets = parseRulesXML("config/cell_rules.xml")

# Inspect a specific behavior.
ruleset = rulesets[1]
rule = ruleset.rules[1]
kind(rule.mediator)                        # e.g. :decreasing_dominant
kind(rule.mediator.increasing.aggregator)  # e.g. :multivariate_hill
rule.mediator.increasing.max_response

# Or print a tree view of the whole file.
summarizeRulesXML("config/cell_rules.xml")
```

[`parseRulesXML`](@ref) throws one error listing everything wrong with the
file. When you want the findings as a report instead, use
[`validateRulesXML`](@ref), which also includes warnings (e.g. an accumulator
with no `<behavior_saturation>`).

The types are those of
[BehaviorRules.jl](https://github.com/drbergman-lab/BehaviorRules.jl), listed
under [Rule types](../lib/rules.md). A file that does not say how its rules
apply to dead cells is read with PhysiCell's policy, `zero_response`.

## Saving an edited rules tree back to XML

`writeXMLRules` takes either a CSV path or rules: what `parseRulesXML`
returns, or a vector of `BehaviorRuleset`. The rule types are immutable, so
an edit builds a new rule from the parts of the old one:

```julia
rules = parseRulesXML("config/cell_rules.xml")
ruleset = rules[1]
old = ruleset.rules[1]
new = BehaviorRule(old.behavior, Mediator(; kind=:neutral, decreasing=old.mediator.decreasing,
                                            increasing=old.mediator.increasing, base_value=old.mediator.base_value))
edited = [BehaviorRuleset(ruleset.cell_type, [new; ruleset.rules[2:end]]); rules[2:end]]
writeXMLRules("config/cell_rules.modified.xml", edited; force=true)
```

The writer assigns `id` attributes when sibling signals share a name
or a composite type, so the XML is unambiguous and reads back as the same
rules.

## Evaluating a rule at chosen signal values

```julia
rule = rulesets[1].rules[1]
evaluateBehavior(rule, Dict("time" => 25.0))            # b' for a setter
evaluateBehavior(rule, Dict("oxygen" => 7, "pressure" => 0.3))
```

For accumulator/attenuator behaviors the returned value is the rate of
change `r` rather than a behavior value. You can replace the rule's
decreasing max response, base value, and increasing max response per call
(`b_min=`, `b_base=`, `b_max=`) to explore "what would happen if …" without
building a new rule.

## Using the standard in a simulator

A program that reads rules into its own types can take the names, checks, and
formulas of the standard from this package. All of them act on plain strings
and numbers.

```julia
canonicalSignalType("Step")                      # "heaviside"
elementNames("linear").required                  # ("signal_min", "signal_max", "applies_to_dead")

issues = validateHillParameters(0.5, 4; location="signal 'pressure'")
throwOnError(issues)                             # ArgumentError if any issue is an error

x = partialHillResponse(0.7, 0.5, 4)
U = aggregateResponse(Val(:multivariate_hill), (x,))
mediateResponse(Val(:decreasing_dominant), 0.0, U, 0.0, 1.0, 5.0)
```

`aggregateResponse` and `mediateResponse` also accept a name as a string. The
`Val` form selects the formula at compile time, for use in inner loops.

[`evaluateBehavior`](@ref) uses the same formulas: see
[Response formulas](../lib/formulas.md).

## Dose-response plots (Plots.jl recipe)

Load `Plots` and a `BehaviorRule` becomes plottable directly:

```julia
using Plots, PhysiCellXMLRules
rulesets = parseRulesXML("config/cell_rules.xml")
b = rulesets[1].rules[1]

plot(b; vary="time")                       # 1D dose-response line
plot(b; vary=("oxygen", "pressure"))       # 2D heatmap
plot(b; vary="time",
       signal_ranges=Dict("time" => (0, 60)),
       fixed=Dict("damage" => 0.2))
```

`RecipesBase` is a *weak* dependency — no plotting deps for users who
don't need them. The recipe is for the Plots ecosystem; Makie uses a
different recipe system and is not currently supported.

## Interactive HTML explorer

For a richer, mouseable view, generate a self-contained HTML file:

```julia
exportInteractiveHTML("explorer.html", "config/cell_rules.xml"; force=true)
```

Open the file in any browser. The explorer has cell-type / behavior
dropdowns, a sidebar of signal cards (axis selector x / y / fixed, value
or range inputs, transformer parameter inputs, direction toggles for
Linear/Heaviside), a plot pane that re-renders on any change, and a
"Save XML" button that downloads the (possibly edited) tree back as XML.
Plotly is pulled from a CDN at view time, so no Julia runtime is required
to use the file.

See the [Examples](@ref Examples) page for screenshots and walked-through
behaviors from the bundled test fixtures.
