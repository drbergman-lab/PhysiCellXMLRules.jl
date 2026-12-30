export partialHillResponse, saturatingResponse, hillResponse
export linearResponse, heavisideResponse, referenceDifference
export aggregateResponse, mediateResponse

#=
The formulas of the rules grammar as functions of plain numbers. They do not
validate their parameters: see the validate*Parameters functions for that.
=#

"""
    partialHillResponse(signal::Real, half_max::Real, hill_power::Real)

Return `(signal / half_max)^hill_power`, the `partial_hill` transformer, for
`half_max ≥ 0` and `hill_power > 0`.

- A signal at or below zero gives `0`, even when `half_max` is zero.
- A positive signal with `half_max = 0` gives `Inf`.
- A `NaN` signal gives `NaN`.

# Examples
```jldoctest
julia> partialHillResponse(4.0, 2.0, 3)
8.0

julia> partialHillResponse(-4.0, 2.0, 3)
0.0
```
"""
@inline function partialHillResponse(signal::Real, half_max::Real, hill_power::Real)
    ratio = float(signal / half_max)
    ratio = signal <= 0 ? zero(ratio) : ratio #! also replaces the NaN of 0 / 0 when half_max = 0
    return ratio^hill_power
end

"""
    saturatingResponse(x::Real)

Return `x / (1 + x)` for `x ≥ 0`, with the limit `1` when `x` is infinite.
This maps a partial Hill response, or a sum of them, onto `[0, 1]`.
"""
@inline saturatingResponse(x::Real) = x == Inf ? one(float(x)) : x / (1 + x)

"""
    hillResponse(signal::Real, half_max::Real, hill_power::Real)

Return the `hill` transformer: [`saturatingResponse`](@ref) of
[`partialHillResponse`](@ref). The result is `0.5` at `half_max`, and `1` when
the partial Hill response is too large to represent.
"""
@inline hillResponse(signal::Real, half_max::Real, hill_power::Real) =
    saturatingResponse(partialHillResponse(signal, half_max, hill_power))

"""
    linearResponse(signal::Real, signal_min::Real, signal_max::Real; increasing::Bool=true)

Return the `linear` transformer for `signal_min < signal_max`: it goes from
`0` at `signal_min` to `1` at `signal_max` (from `1` to `0` if not
`increasing`) and is constant outside that range.
"""
@inline function linearResponse(signal::Real, signal_min::Real, signal_max::Real; increasing::Bool=true)
    difference = increasing ? signal - signal_min : signal_max - signal
    return clamp(difference / (signal_max - signal_min), 0.0, 1.0)
end

"""
    heavisideResponse(signal::Real, threshold::Real; increasing::Bool=true)

Return the `heaviside` transformer: `1` if `signal` is at or above `threshold`
(at or below it if not `increasing`), otherwise `0`. The response at the
threshold is `1` in both directions. A `NaN` signal gives `0`.
"""
@inline heavisideResponse(signal::Real, threshold::Real; increasing::Bool=true) =
    (increasing ? signal >= threshold : signal <= threshold) ? 1.0 : 0.0

"""
    referenceDifference(signal::Real, reference::Real; increasing::Bool=true)

Return the distance of `signal` above `reference` (below it if not
`increasing`), or `0` if it is on the other side. This is what a signal with a
`<reference>` passes to its transformer. A Hill half-max is measured from the
reference in the same way.
"""
@inline referenceDifference(signal::Real, reference::Real; increasing::Bool=true) =
    max(increasing ? signal - reference : reference - signal, 0.0)

"""
    aggregateResponse(aggregator, xs)

Combine the transformed signals `xs` (a vector or tuple) with the named
aggregator. No signals give `0`. `aggregator` is a name accepted by
[`canonicalAggregator`](@ref), or `Val(:name)` with a canonical name to select
the formula at compile time. See [`AggregatorSignal`](@ref) for the formulas.

An infinite sum in `multivariate_hill` gives `1`. The `custom` aggregator
throws an [`UnsupportedRuleError`](@ref).

# Examples
```jldoctest
julia> aggregateResponse("multivariate hill", (1.0, 2.0))
0.75

julia> aggregateResponse(Val(:sum), [1.0, 2.0])
3.0
```
"""
function aggregateResponse(aggregator::AbstractString, xs)
    canonical = canonicalAggregator(aggregator)
    isnothing(canonical) && throw(ArgumentError("Unknown aggregator '$aggregator'. Expected one of $(join(_AGGREGATORS, ", "))."))
    return aggregateResponse(Val(Symbol(canonical)), xs)
end
aggregateResponse(aggregator::Val, xs) = isempty(xs) ? 0.0 : _reduce(aggregator, xs)

_reduce(::Val{:multivariate_hill}, xs) = saturatingResponse(sum(xs))
_reduce(::Val{:sum},               xs) = sum(xs)
_reduce(::Val{:product},           xs) = prod(xs)
_reduce(::Val{:min},               xs) = minimum(xs)
_reduce(::Val{:max},               xs) = maximum(xs)
_reduce(::Val{:mean},              xs) = mean(xs)
_reduce(::Val{:median},            xs) = median(xs)
_reduce(::Val{:geometric_mean},    xs) = prod(xs)^(1 / length(xs))
_reduce(::Val{:first},             xs) = first(xs)
_reduce(::Val{:custom},            xs) = throw(UnsupportedRuleError("custom aggregator: cannot evaluate in Julia (delegated to custom.cpp in PhysiCell)"))

"""
    mediateResponse(mediator, D::Real, U::Real, b_min::Real, b_base::Real, b_max::Real)

Combine the decreasing response `D` and the increasing response `U` with the
named mediator. `mediator` is a name accepted by [`canonicalMediator`](@ref),
or `Val(:name)` with a canonical name to select the formula at compile time.
See [`MediatorSignal`](@ref) for the formulas. The `custom` mediator throws an
[`UnsupportedRuleError`](@ref).

# Examples
```jldoctest
julia> mediateResponse("decreasing_dominant", 1.0, 1.0, 0.0, 1.0, 5.0)
0.0

julia> mediateResponse("neutral", 1.0, 1.0, 0.0, 1.0, 5.0)
4.0
```
"""
function mediateResponse(mediator::AbstractString, D::Real, U::Real, b_min::Real, b_base::Real, b_max::Real)
    canonical = canonicalMediator(mediator)
    isnothing(canonical) && throw(ArgumentError("Unknown mediator '$mediator'. Expected one of $(join(_MEDIATORS, ", "))."))
    return mediateResponse(Val(Symbol(canonical)), D, U, b_min, b_base, b_max)
end
mediateResponse(::Val{:decreasing_dominant}, D::Real, U::Real, b_min::Real, b_base::Real, b_max::Real) = D * b_min + (1 - D) * ((1 - U) * b_base + U * b_max)
mediateResponse(::Val{:increasing_dominant}, D::Real, U::Real, b_min::Real, b_base::Real, b_max::Real) = U * b_max + (1 - U) * ((1 - D) * b_base + D * b_min)
mediateResponse(::Val{:neutral},             D::Real, U::Real, b_min::Real, b_base::Real, b_max::Real) = b_base + D * (b_min - b_base) + U * (b_max - b_base)
mediateResponse(::Val{:custom},              D::Real, U::Real, b_min::Real, b_base::Real, b_max::Real) = throw(UnsupportedRuleError("custom mediator: cannot evaluate in Julia (delegated to custom.cpp in PhysiCell)"))
