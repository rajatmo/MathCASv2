#! mathcas 2
# Calculus library: functions written in MathCAS itself, evaluated after the prelude and the
# language library, defined in every session. Helper functions are prefixed `calc_` (`sr_` for power series) and not part of the interface.

# calc_real(x): whether x has a real numerical value (inf excluded)
fn calc_real(x) = is_real(n(x)) === true

# calc_range(r): whether r is a pair [min, max] of a wave's range
fn calc_range(r) = is_list(r) and length(r) == 2

# calc_total(xs): the sum of the elements of the list xs (0 for the empty list)
fn calc_total(xs) = fold((a, b) => a + b, 0, xs)

# --- periodic waves (period 1): sawtooth_wave, square_wave, triangle_wave ---

# sawtooth_wave(x): x - floor(x), rising from 0 to 1 on each unit interval; sawtooth_wave([a, b], x) the same
# wave between a and b; element-wise on lists
rule sawtooth_wave(x_) := map(sawtooth_wave, x) when is_list(x)
rule sawtooth_wave(x_) := x - floor(x) when calc_real(x)
rule sawtooth_wave(r_, x_) := map(t => sawtooth_wave(r, t), x) when calc_range(r) and is_list(x)
rule sawtooth_wave(r_, x_) := r[1] + (r[2] - r[1])*sawtooth_wave(x) when calc_range(r) and calc_real(x)

# square_wave(x): 1 on the first half of each unit interval, -1 on the second; square_wave([a, b], x) b and a
rule square_wave(x_) := map(square_wave, x) when is_list(x)
rule square_wave(x_) := (if x - floor(x) < 1/2 then 1 else -1) when calc_real(x)
rule square_wave(r_, x_) := map(t => square_wave(r, t), x) when calc_range(r) and is_list(x)
rule square_wave(r_, x_) := (if x - floor(x) < 1/2 then r[2] else r[1]) when calc_range(r) and calc_real(x)

# triangle_wave(x): the triangle wave 0 at 0, 1 at 1/4, 0 at 1/2, -1 at 3/4; triangle_wave([a, b], x) between a
# and b
rule triangle_wave(x_) := map(triangle_wave, x) when is_list(x)
rule triangle_wave(x_) := 1 - 4*abs(sawtooth_wave(x + 1/4) - 1/2) when calc_real(x)
rule triangle_wave(r_, x_) := map(t => triangle_wave(r, t), x) when calc_range(r) and is_list(x)
rule triangle_wave(r_, x_) := (r[1] + r[2])/2 + (r[2] - r[1])/2*triangle_wave(x) when calc_range(r) and calc_real(x)

# the waves between a and b as affine images of the unit waves (identities for every x): the function properties
# take them in that form (the coefficient's sign from the assumptions)
fn calc_wave_aff(f) = rewrite(f, [
  sawtooth_wave(r_, u_) :> (if calc_range(r) then r[1] + (r[2] - r[1])*sawtooth_wave(u) else sawtooth_wave(r, u)),
  square_wave(r_, u_) :> (if calc_range(r) then (r[1] + r[2])/2 + (r[2] - r[1])/2*square_wave(u) else square_wave(r, u)),
  triangle_wave(r_, u_) :> (if calc_range(r) then (r[1] + r[2])/2 + (r[2] - r[1])/2*triangle_wave(u) else triangle_wave(r, u))])
fn calc_ranged_wave(f) = not (calc_wave_aff(f) === f)
rule function_injective(f_, rest___) := apply(function_injective, join([calc_wave_aff(f)], rest)) when calc_ranged_wave(f)
# sin(a x + b) and cos(a x + b) on the integers, a != 0 and b rational: sin u = sin v exactly when u - v or u + v - pi
# is a multiple of 2 pi (sin u - sin v = 2 cos((u + v)/2) sin((u - v)/2)); for integers m != n, a (m - n) and a (m + n) + 2 b - pi are rational and,
# pi being irrational, nonzero multiples of pi only if 0, so sin is injective. cos u = cos v when u - v or u + v is a
# multiple of 2 pi: a (m + n) + 2 b = 0 has integer solutions m != n exactly when -2 b/a is an integer
fn calc_inj_trig_int(f, x) = {
  let g = f[1]
  let a = if not is_atom(g) and length(g) == 1 and (head(g) === sin or head(g) === cos) and is_polynomial(g[1], x) and exponent(g[1], x) == 1 then coefficient(g[1], x, 1) else null
  let b = if a === null then null else expand(g[1] - a*x)
  if a === null or not is_rational(a) or not is_rational(b) or a == 0 then null else if head(g) === sin then true else not is_integer(-2*b/a)
}
rule function_injective(f_, x_) := calc_inj_trig_int(f, x) when is_symbol(x) and is_list(f) and length(f) == 2 and f[2] === element(x, integers) and not (calc_inj_trig_int(f, x) === null)
# the periods of the twelve Jacobi functions pq(a z + b, m) for a real parameter m other than 0 and 1 (DLMF 22.4.3):
# sn, cd, dc, ns have 4K and 2iK'; cn, sd, ds, nc have 4K and 2K + 2iK'; dn, cs, sc, nd have 2K and 4iK', with
# K = elliptic_k(m), K' = elliptic_k(1 - m). For m > 1 the reciprocal-modulus transformation (DLMF 22.17.2-4:
# sn(u, k) = sn(k u, 1/k)/k, cn(u, k) = dn(k u, 1/k), dn(u, k) = cn(k u, 1/k)) exchanges the letters c and d, so
# pq at m has the periods of the exchanged function at 1/m divided by sqrt(m), with K'(1/m)/sqrt(m) = elliptic_k(1 -
# m) (DLMF 19.7.5). Over the reals the first period; over the complexes both, divided by a.
fn calc_jac_class(nm) = if member([jacobi_sn, jacobi_cd, jacobi_dc, jacobi_ns], nm) then 1 else if member([jacobi_cn, jacobi_sd, jacobi_ds, jacobi_nc], nm) then 2 else if member([jacobi_dn, jacobi_cs, jacobi_sc, jacobi_nd], nm) then 3 else 0
fn calc_jac_swap(nm) = rewrite(nm, [jacobi_cn -> jacobi_dn, jacobi_dn -> jacobi_cn, jacobi_cd -> jacobi_dc, jacobi_dc -> jacobi_cd, jacobi_nc -> jacobi_nd, jacobi_nd -> jacobi_nc, jacobi_sc -> jacobi_sd, jacobi_sd -> jacobi_sc, jacobi_cs -> jacobi_ds, jacobi_ds -> jacobi_cs])
fn calc_jac_periods(f, z) = {
  let ok = not is_atom(f) and length(f) == 2 and is_symbol(head(f)) and calc_jac_class(head(f)) > 0 and is_numeric(f[2]) and is_real(f[2]) and not (f[2] == 0) and not (f[2] == 1) and is_polynomial(f[1], z) and exponent(f[1], z) == 1 and is_numeric(coefficient(f[1], z, 1))
  if not ok then null else {
    let m = f[2]
    let a = coefficient(f[1], z, 1)
    let cl = if m < 1 then calc_jac_class(head(f)) else calc_jac_class(calc_jac_swap(head(f)))
    let k = if m < 1 then elliptic_k(m) else elliptic_k(1/m)/sqrt(m)
    let kp = elliptic_k(1 - m)
    let pr = if cl == 1 then [4*k, 2*im*kp] else if cl == 2 then [4*k, 2*k + 2*im*kp] else [2*k, 4*im*kp]
    [a, pr]
  }
}
rule function_period(f_, z_, dom_) := (calc_jac_periods(f, z)[2]/calc_jac_periods(f, z)[1]) when dom === complexes and is_symbol(z) and not (calc_jac_periods(f, z) === null)
rule function_period(f_, z_) := calc_jac_periods(f, z)[2][1]/abs(calc_jac_periods(f, z)[1]) when is_symbol(z) and not (calc_jac_periods(f, z) === null) and is_real(calc_jac_periods(f, z)[1])
rule function_convexity(f_, rest___) := apply(function_convexity, join([calc_wave_aff(f)], rest)) when calc_ranged_wave(f)
rule function_monotonicity(f_, rest___) := apply(function_monotonicity, join([calc_wave_aff(f)], rest)) when calc_ranged_wave(f)
rule function_sign(f_, rest___) := apply(function_sign, join([calc_wave_aff(f)], rest)) when calc_ranged_wave(f)

# a definite integral of a wave of x over real bounds: the integral of its piecewise expansion (floor of linear
# functions of x), which integrate takes cell by cell
fn calc_wave_call(w, x) = not is_atom(w) and (head(w) === sawtooth_wave or head(w) === square_wave or head(w) === triangle_wave) and not free_of(w, x)
rule integrate(w_, s_) := integrate(piecewise_expand(w), s) when is_list(s) and length(s) == 3 and is_symbol(s[1]) and calc_wave_call(w, s[1]) and calc_real(s[2]) and calc_real(s[3]) and free_of(piecewise_expand(w), head(w))

# --- Heaviside shapes: heaviside_lambda, heaviside_pi ---

# heaviside_lambda(x): the triangle 1 - |x| for |x| < 1, else 0; heaviside_lambda(x, y, ...) the product
rule heaviside_lambda(x_) := map(heaviside_lambda, x) when is_list(x)
rule heaviside_lambda(xs__) := {
  let ys = xs
  let vals = map(x => if abs(x) < 1 then 1 - abs(x) else 0, ys)
  if some(ys, is_inexact) and every(vals, v => v == 0) then 0.0 else product(vals)
} when every(xs, calc_real)

# heaviside_pi(x): 1 for |x| < 1/2, 0 for |x| > 1/2, undefined at |x| = 1/2; heaviside_pi(x, y, ...) the product
rule heaviside_pi(x_) := map(heaviside_pi, x) when is_list(x)
rule heaviside_pi(x_) := heaviside_pi(-x) when calc_real(x) and x === -1/2
# both shapes are even: the form with the negated argument is the one without the sign
rule heaviside_pi(-x_) := heaviside_pi(x)
rule heaviside_lambda(-x_) := heaviside_lambda(x)
rule heaviside_pi(xs__) := {
  let ys = xs
  if some(ys, x => abs(x) > 1/2) then 0 else if every(ys, x => abs(x) < 1/2) then 1 else apply(heaviside_pi, select(ys, x => abs(x) == 1/2))
} when every(xs, calc_real) and some(xs, x => abs(x) != 1/2)
# a number with an uncertainty, around(c, r): the shape where the whole interval [c - r, c + r] lies on one smooth
# piece of it (heaviside_pi 1 inside |x| < 1/2 and 0 outside; heaviside_lambda 1 - |x| on (0, 1) or (-1, 0), 0 for
# |x| >= 1); an interval over a break or a corner stays unevaluated
fn calc_hv_around(x) = not is_atom(x) and head(x) === around and length(x) == 2 and calc_real(x[1]) and calc_real(x[2]) and x[2] >= 0
fn calc_hv_lo(x) = x[1] - x[2]
fn calc_hv_hi(x) = x[1] + x[2]
rule heaviside_pi(x_) := (if calc_hv_lo(x) > -1/2 and calc_hv_hi(x) < 1/2 then 1 else 0) when calc_hv_around(x) and ((calc_hv_lo(x) > -1/2 and calc_hv_hi(x) < 1/2) or calc_hv_hi(x) < -1/2 or calc_hv_lo(x) > 1/2)
rule heaviside_lambda(x_) := (if calc_hv_hi(x) <= -1 or calc_hv_lo(x) >= 1 then 0 else if calc_hv_lo(x) >= 0 then 1 - x else 1 + x) when calc_hv_around(x) and (calc_hv_hi(x) <= -1 or calc_hv_lo(x) >= 1 or (calc_hv_lo(x) >= 0 and calc_hv_hi(x) <= 1) or (calc_hv_lo(x) >= -1 and calc_hv_hi(x) <= 0))

# --- harmonic-type numbers: alternating_harmonic_number, alternating_factorial, hyper_harmonic_number,
# multiple_harmonic_number ---

# calc_count(m): whether m is an exact non-negative integer
fn calc_count(m) = is_integer(m) and m >= 0

# calc_inexact(xs): whether every element of xs is a number and one of them is inexact
fn calc_inexact(xs) = every(xs, is_numeric) and some(xs, is_inexact)

# calc_ivl_args(xs): numbers, intervals and centered intervals, at least one of them an interval
fn calc_ivl(x) = head(x) === interval or head(x) === centered_interval
fn calc_ivl_args(xs) = every(xs, x => is_numeric(x) or calc_ivl(x)) and some(xs, calc_ivl)

# calc_around(g, a): g at around(c, u) to first order, around(g(c), |g'(c)| u), with g'(c) the central difference of
# g at the exact c +- 10^-15 evaluated at 45 digits (error about 10^-30 for an analytic g); a complex g'(c) gives the
# uncertainties of the real and imaginary parts, |re g'(c)| u + |im_part g'(c)| u im
fn calc_around(g, a) = {
  let c = rationalize(a[1], 0)
  let h = 10^-15
  let dv = n((n(g(c + h), 45) - n(g(c - h), 45))/(2*h))
  let u = a[2]
  around(n(g(a[1])), if im_part(dv) == 0 then abs(re(dv))*u else abs(re(dv))*u + abs(im_part(dv))*u*im)
}

fn calc_around_ok(g, a) = {
  let v = n(g(a[1]))
  is_numeric(v) and not (v === indeterminate) and abs(v) < inf
}

# calc_ivl_lohi(x): [lower, upper] of a one-piece real interval, a real centered interval or a real number; else null
fn calc_ivl_lohi(x) = if head(x) === interval and length(x) == 1 then x[1] else if head(x) === centered_interval and is_real(x[1]) and is_real(x[2]) then [x[1] - x[2], x[1] + x[2]] else if is_real(x) then [x, x] else null
# the arguments of alternating_harmonic_number(m, r) keep away from the poles: m > -1 and 1 not in r
fn calc_ahn_ivl_ok(m, r) = {
  let bm = calc_ivl_lohi(m)
  let br = calc_ivl_lohi(r)
  not (bm === null) and not (br === null) and bm[1] > -1 and (br[2] < 1 or br[1] > 1)
}
# the arguments of hyper_harmonic_number(r, m) keep away from the poles: r > 0, m + 1 > 0 and m + r > 0 (r an integer
# >= 1: m + r > 0)
fn calc_hhn_ivl_ok(r, m) = {
  let bm = calc_ivl_lohi(m)
  let br = calc_ivl_lohi(r)
  not (bm === null) and not (br === null) and (if is_integer(r) and r >= 1 then bm[1] + r > 0 else br[1] > 0 and bm[1] > -1 and bm[1] + br[1] > 0)
}

# calc_ivl_pieces(g, x): g on an interval of several pieces, piece by piece (the arithmetic on the whole union pairs
# values of different pieces), the union of the results
fn calc_ivl_pieces(g, x) = apply(interval_union, map(i => g(interval(x[i])), range(length(x))))

# alternating_harmonic_number(m), (m, r), (m, r, s): the sum of (-1)^(k + 1) s^k/k^r for k = 1, ..., m (r = 1 and
# s = 1 by default); m = inf gives log(2), the Dirichlet eta function (1 - 2^(1 - r)) zeta(r) and -polylog(r, -s);
# inexact m by the Hurwitz zeta (digamma, Lerch) form of the tail
rule alternating_harmonic_number(m_) := alternating_harmonic_number(m, 1)
rule alternating_harmonic_number(m_, r_) := calc_total(map(k => (-1)^(k + 1)/k^r, range(m))) when calc_count(m)
rule alternating_harmonic_number(m_, r_) := (if r === 1 then log(2) else (1 - 2^(1 - r))*zeta(r)) when m === inf
rule alternating_harmonic_number(m_, r_) := {
  if r == 1 then log(2) - (-1)^m/2*(digamma((m + 2)/2) - digamma((m + 1)/2))
  else (1 - 2^(1 - r))*zeta(r) - (-1)^m*2^(-r)*(zeta(r, (m + 1)/2) - zeta(r, (m + 2)/2))
} when calc_inexact([m, r])
# an interval or centered_interval argument: the same Hurwitz zeta form in interval (ball) arithmetic, an enclosure of
# the values; an around argument: first-order propagation (calc_around)
rule alternating_harmonic_number(m_, r_) := calc_ivl_pieces(x => alternating_harmonic_number(x, r), m) when head(m) === interval and length(m) > 1 and is_numeric(r) and every(range(length(m)), i => calc_ahn_ivl_ok(interval(m[i]), r))
rule alternating_harmonic_number(m_, r_) := calc_ivl_pieces(x => alternating_harmonic_number(m, x), r) when head(r) === interval and length(r) > 1 and is_numeric(m) and every(range(length(r)), i => calc_ahn_ivl_ok(m, interval(r[i])))
rule alternating_harmonic_number(m_, r_) := (1 - 2^(1 - r))*zeta(r) - (-1)^m*2^(-r)*(zeta(r, (m + 1)/2) - zeta(r, (m + 2)/2)) when calc_ivl_args([m, r]) and calc_ahn_ivl_ok(m, r)
rule alternating_harmonic_number(m_, r_) := calc_around(x => alternating_harmonic_number(m, x), r) when head(r) === around and is_numeric(m) and is_real(r[1]) and calc_around_ok(x => alternating_harmonic_number(m, x), r)
rule alternating_harmonic_number(m_, r_) := calc_around(x => alternating_harmonic_number(x, r), m) when head(m) === around and is_numeric(r) and is_real(m[1]) and calc_around_ok(x => alternating_harmonic_number(x, r), m)
rule alternating_harmonic_number(m_, r_, s_) := calc_total(map(k => (-1)^(k + 1)*s^k/k^r, range(m))) when calc_count(m)
rule alternating_harmonic_number(m_, r_, s_) := -polylog(r, -s) when m === inf
rule alternating_harmonic_number(m_, r_, s_) := -polylog(r, -s) - (-1)^m*s^(m + 1)*lerch_phi(-s, r, m + 1) when calc_inexact([m, r, s])

# harmonic_number(m, r, s): the sum of s^k/k^r for k = 1, ..., m; m = inf gives polylog(r, s); inexact m the
# polylogarithm less the Lerch tail s^(m + 1) lerch_phi(s, r, m + 1); lists of m thread
rule harmonic_number(m_, r_, s_) := map(k => harmonic_number(k, r, s), m) when is_list(m)
rule harmonic_number(m_, r_, s_) := calc_total(map(k => s^k/k^r, range(m))) when calc_count(m)
rule harmonic_number(m_, r_, s_) := polylog(r, s) when m === inf
# an integer r <= 0 and a symbolic m: sum k^(-r) s^k, a polynomial times s^m plus a constant (s != 1) or a Faulhaber
# polynomial (s = 1), by sum
fn calc_hn_neg(m, r, s) = {
  let v = sum(calc_hn_k^(-r)*s^calc_hn_k, [calc_hn_k, 1, m])
  if free_of(v, sum) and free_of(v, calc_hn_k) then v else null
}
rule harmonic_number(m_, r_, s_) := calc_hn_neg(m, r, s) when is_integer(r) and r <= 0 and not is_numeric(m) and not is_list(m) and not (m === inf) and not (calc_hn_neg(m, r, s) === null)
rule harmonic_number(m_, r_, s_) := polylog(r, s) - s^(m + 1)*lerch_phi(s, r, m + 1) when calc_inexact([m, r, s])

# alternating_factorial(m): m! - (m - 1)! + ... +- 1!, the sum of (-1)^(m - k) k! for k = 1, ..., m; at inexact m
# the continuation e gamma(m + 2) gamma(-m - 1, 1) - cos(pi m) (1 + e exp_integral_ei(-1))
rule alternating_factorial(m_) := map(alternating_factorial, m) when is_list(m)
# exact m by a(k) = k! - a(k - 1) with a running factorial: one product and one difference a step (each factorial
# afresh took 3.7 s at m = 10^4); Re m < -1 by Gamma(m + 2) Gamma(-m - 1) = pi/sin(pi m) (DLMF 5.5.3), so that
# e gamma(m + 2) gamma(-m - 1, 1) = e pi Q(-m - 1, 1)/sin(pi m): the product of an underflowing and an overflowing
# factor gave indeterminate at m = -1000.5 (the value is -e pi Q(999.5, 1) = -8.5397...)
rule alternating_factorial(m_) := {
  var a = 0
  var f = 1
  for k in range(m) {
    f = f*k
    a = f - a
  }
  a
} when calc_count(m)
rule alternating_factorial(m_) := e*pi*gamma_regularized(-m - 1, 1)/sin(pi*m) - cos(pi*m)*(1 + e*exp_integral_ei(-1)) when calc_inexact([m]) and re(m) < -1
rule alternating_factorial(m_) := e*gamma(m + 2)*gamma(-m - 1, 1) - cos(pi*m)*(1 + e*exp_integral_ei(-1)) when calc_inexact([m])
# an interval or a centered interval: the continuation evaluated in interval (ball) arithmetic, an enclosure of the
# range; around(c, u): the value at c with the uncertainty |a'(c)| u propagated to first order, where e gamma(m +
# 2) gamma(-m - 1, 1) = integrate(exp(-t) t^(m + 1)/(1 + t), [t, 0, inf]) for re(m) > -2 (the Borel sum of the
# alternating tail), so a'(c) = pi sin(pi c) (1 + e exp_integral_ei(-1)) + integrate(exp(-t) t^(c + 1) log(t)/(1 +
# t), [t, 0, inf])
# the sign for z > 0: a(z) = I(z) - c cos(pi z) with I(z) = integrate(exp(-t) t^(z + 1)/(1 + t), [t, 0, inf]) and c =
# I(0) = 1 + e exp_integral_ei(-1) > 0; I'' > 0, so I' increases from I'(0) = integrate(exp(-t) t log(t)/(1 + t), [t, 0,
# inf]) = 0.03297... > 0, hence I(z) > c >= c cos(pi z) for z > 0: positive wherever the conditions give z > 0
# function_sign((-1)^p, vars, integers) for a polynomial p with integer coefficients: the parity of p(v) depends only
# on v modulo 2, so the residues {0, 1}^n decide it: 1 when every residue gives an even exponent, -1 when every one
# gives an odd one, indeterminate when both occur
fn calc_sign_parity(f, vs) = {
  let p = expand(f[2])
  if not (f[1] === -1) or not is_polynomial(p, vs) or not every(flatten([coefficient_list(p, vs)]), is_integer) then null else {
    let vals = map(t => mod(rewrite(p, map_thread((v, a) => v -> a, [vs, t])), 2), tuples([0, 1], length(vs)))
    if every(vals, v => v == 0) then 1 else if every(vals, v => v == 1) then -1 else indeterminate
  }
}
# function_sign(f or [f, cond], vars, integers) for a polynomial f and polynomial conditions: whether an integer point
# has f < 0 (or f > 0) is decided when the real set {f <= 0 and closure of cond} is bounded: its box (minimize and
# maximize of each variable over it, by the cylindrical decomposition) holds every integer point with f < 0, and the
# points of the box are tested exactly. No such point gives 1 (f >= 0 at every integer point), none with f > 0 gives
# -1, points of both kinds give indeterminate; an unbounded set leaves the question open
fn calc_sign_close(c) = rewrite(c, [less(a_, b_) :> a <= b, greater(a_, b_) :> a >= b, unequal(a_, b_) :> true])
fn calc_sign_int_side(f, c, vs, s) = {
  let reg = calc_sign_close(c) and s*f <= 0
  let lo = map(v => check(minimize([v, reg], vs), null), vs)
  let hi = map(v => check(maximize([v, reg], vs), null), vs)
  let ok = every(join(lo, hi), r => is_list(r) and length(r) == 2 and is_numeric(r[1]) and is_real(r[1]) and not (abs(r[1]) === inf))
  # an unbounded set: a witness among the small integer points still proves that such a point exists
  let hit = p => {
    let rs = map_thread((v, a) => v -> a, [vs, p])
    rewrite(s*f, rs) < 0 and rewrite(c, rs) === true
  }
  if not ok then (if length(vs) <= 3 and some(tuples(map(v => range(-4, 4), vs)), hit) then true else null) else {
    let box = map(i => [ceiling(lo[i][1]), floor(hi[i][1])], range(length(vs)))
    let size = fold((a, b) => a*b, 1, map(bx => max(0, bx[2] - bx[1] + 1), box))
    if size > 20000 then null else {
      let pts = if size == 0 then [] else tuples(map(bx => range(bx[1], bx[2]), box))
      some(pts, hit)
    }
  }
}
fn calc_sign_int(fc, vs) = {
  let f = if is_list(fc) then fc[1] else fc
  let c = if is_list(fc) then fc[2] else true
  if not is_polynomial(f, vs) or length(vs) < 2 then null else {
    let neg = calc_sign_int_side(f, c, vs, 1)
    let pos = if neg === false then null else calc_sign_int_side(f, c, vs, -1)
    if neg === false then 1 else if pos === false then -1 else if neg === true and pos === true then indeterminate else null
  }
}
rule function_sign(fc_, vs_, dom_) := calc_sign_int(fc, vs) when dom === integers and is_list(vs) and every(vs, is_symbol) and (not is_list(fc) or length(fc) == 2) and not (calc_sign_int(fc, vs) === null)
rule function_sign(f_, vs_, dom_) := calc_sign_parity(f, if is_list(vs) then vs else [vs]) when dom === integers and not is_atom(f) and head(f) === pow and (is_symbol(vs) or is_list(vs) and every(vs, is_symbol)) and not (calc_sign_parity(f, if is_list(vs) then vs else [vs]) === null)
rule function_sign(fc_, z_) := 1 when is_list(fc) and length(fc) == 2 and fc[1] === alternating_factorial(z) and is_symbol(z) and reduce(fc[2] and z <= 0, z) === false
rule alternating_factorial(m_) := e*gamma(m + 2)*gamma(-m - 1, 1) - cos(pi*m)*(1 + e*exp_integral_ei(-1)) when head(m) === interval or head(m) === centered_interval
rule alternating_factorial(m_) := around(alternating_factorial(m[1]), abs(n(pi*sin(pi*m[1])*(1 + e*exp_integral_ei(-1))) + n_integrate(exp(-calc_af_t)*calc_af_t^(m[1] + 1)*log(calc_af_t)/(1 + calc_af_t), [calc_af_t, 0, inf]))*m[2]) when head(m) === around and is_real(m[1]) and m[1] > -2

# hyper_harmonic_number(r, m): the hyperharmonic number, H(0, m) = 1/m and H(r, m) = H(r - 1, 1) + ... +
# H(r - 1, m), which is binomial(m + r - 1, r - 1) (H(m + r - 1) - H(r - 1)) and at inexact arguments
# gamma(m + r)/(gamma(m + 1) gamma(r)) (digamma(m + r) - digamma(r)); hyper_harmonic_number(r, m, s): from
# H(0, m) = 1/m^s
rule hyper_harmonic_number(r_, m_) := (if r == 0 then 1/m else binomial(m + r - 1, r - 1)*(harmonic_number(m + r - 1) - harmonic_number(r - 1))) when calc_count(r) and calc_count(m) and not (r == 0 and m == 0)
# machine numbers with |m| or |r| above 150: gamma(m + r) and gamma(m + 1) overflow machine numbers (gamma(171.6) >
# 10^308) although their quotient does not, so the gamma form is evaluated at 30 digits at the exact values of the
# machine numbers and rounded back
rule hyper_harmonic_number(r_, m_) := {
  let rx = rationalize(r, 0)
  let mx = rationalize(m, 0)
  set_precision(n(gamma(mx + rx)/(gamma(mx + 1)*gamma(rx))*(digamma(mx + rx) - digamma(rx)), 30), machine_precision)
} when calc_inexact([r, m]) and every([r, m], u => is_real(u) and (is_exact(u) or precision(u) === machine_precision)) and (abs(m) > 150 or abs(r) > 150)
rule hyper_harmonic_number(r_, m_) := gamma(m + r)/(gamma(m + 1)*gamma(r))*(digamma(m + r) - digamma(r)) when calc_inexact([r, m])
# an interval or centered_interval argument: in interval (ball) arithmetic, for an integer order r >= 1 by (m + 1) ...
# (m + r - 1)/(r - 1)! (psi(m + r) - psi(r)) (one occurrence of m in each factor, so an interval of m > -1 gives the
# exact range), else by the gamma form; an around argument: first-order propagation (calc_around)
rule hyper_harmonic_number(r_, m_) := calc_ivl_pieces(x => hyper_harmonic_number(r, x), m) when head(m) === interval and length(m) > 1 and is_numeric(r) and every(range(length(m)), i => calc_hhn_ivl_ok(r, interval(m[i])))
rule hyper_harmonic_number(r_, m_) := calc_ivl_pieces(x => hyper_harmonic_number(x, m), r) when head(r) === interval and length(r) > 1 and is_numeric(m) and every(range(length(r)), i => calc_hhn_ivl_ok(interval(r[i]), m))
rule hyper_harmonic_number(r_, m_) := product(map(i => m + i, range(r - 1)))/factorial(r - 1)*(digamma(m + r) - digamma(r)) when is_integer(r) and r >= 1 and calc_ivl(m) and calc_hhn_ivl_ok(r, m)
rule hyper_harmonic_number(r_, m_) := gamma(m + r)/(gamma(m + 1)*gamma(r))*(digamma(m + r) - digamma(r)) when calc_ivl_args([r, m]) and calc_hhn_ivl_ok(r, m)
rule hyper_harmonic_number(r_, m_) := calc_around(x => hyper_harmonic_number(r, x), m) when head(m) === around and is_numeric(r) and is_real(m[1]) and calc_around_ok(x => hyper_harmonic_number(r, x), m)
rule hyper_harmonic_number(r_, m_) := calc_around(x => hyper_harmonic_number(x, m), r) when head(r) === around and is_numeric(m) and is_real(r[1]) and calc_around_ok(x => hyper_harmonic_number(x, m), r)
# the empty running sum: H(r, 0) = 0 (also the value of the gamma form for r not an integer <= 0)
rule hyper_harmonic_number(r_, m_) := 0 when m === 0 and not (is_integer(r) and r <= 0) and not calc_inexact([r])
# the series at m -> inf (x = m, an order k): the gamma form, whose quotient gamma(m + r)/gamma(m + 1) Stirling's
# series expands (calc_st_expand: m^(r - 1) times powers of 1/m, DLMF 5.11.13, |ph m| < pi) and whose digamma(m + r)
# its expansion log(m) - ... (DLMF 5.15.8); the terms m^-p log(m)^j with p <= k
fn calc_hhn_inf(r, x, k) = {
  let st = calc_st_expand(gamma(x + r)/(gamma(x + 1)*gamma(r))*(digamma(x + r) - digamma(r)), x, k + 2, "all", 0)
  if st === null then null else {
    let pw = v => calc_st_pow(rewrite(v, log(x) -> calc_hhn_l), x)
    let kept = select(st[2], v => is_numeric(pw(v)) and pw(v) + st[3] >= -k)
    if length(kept) == 0 or not free_of(kept, series) then null else expand(st[1]*total(kept))
  }
}
rule series(h_, x_, x0_, k_) := calc_hhn_inf(h[1], x, k) when not is_atom(h) and head(h) === hyper_harmonic_number and length(h) == 2 and h[2] === x and is_symbol(x) and x0 === inf and is_numeric(h[1]) and is_real(h[1]) and h[1] > 0 and not is_integer(h[1]) and is_integer(k) and not (calc_hhn_inf(h[1], x, k) === null)
rule hyper_harmonic_number(r_, m_, s_) := harmonic_number(m, s) when r === 1
rule hyper_harmonic_number(r_, m_, s_) := {
  var c = map(k => 1/k^s, range(m))
  for j in range(r) {
    c = accumulate(c)
  }
  if m == 0 then 0 else last(c)
} when calc_count(r) and r >= 2 and calc_count(m)

# multiple_harmonic_number(m, [r1, ..., rk]), (m, [r1, ..., rk], [s1, ..., sk]): the sum over m >= n1 > n2 > ... >
# nk >= 1 of the products s1^n1/n1^r1 ... sk^nk/nk^rk (all si = 1 by default), by running sums from the innermost
# index outward
rule multiple_harmonic_number(m_, rs_) := multiple_harmonic_number(m, rs, constant_array(1, length(rs))) when is_list(rs)
rule multiple_harmonic_number(m_, rs_, ss_) := {
  var c = constant_array(1, m + 1)
  for j in reverse(range(length(rs))) {
    let a = map(t => ss[j]^t/t^rs[j]*c[t], range(m))
    c = join([0], accumulate(a))
  }
  c[m + 1]
} when calc_count(m) and is_list(rs) and is_list(ss) and length(rs) == length(ss) and length(rs) > 0
rule multiple_harmonic_number(m_, rs_, ss_) := harmonic_number(m, rs[1]) when is_list(rs) and length(rs) == 1 and ss === [1]
# depth 2 at a symbolic m, in harmonic numbers H(r) = harmonic_number(m, r): the quasi-shuffle (stuffle) product
# H(a) H(b) = S(a, b) + S(b, a) + H(a + b) gives S(a, a) = (H(a)^2 - H(2 a))/2; and S(a, 0) = sum (n - 1)/n^a =
# H(a - 1) - H(a), S(0, b) = sum (m - n)/n^b = m H(b) - H(b - 1) (Hoffman, Multiple harmonic series, Pacific J.
# Math. 152 (1992), section 2)
rule multiple_harmonic_number(m_, rs_, ss_) := {
  let a = rs[1]
  let b2 = rs[2]
  let hn = r => if r === 1 then harmonic_number(m) else harmonic_number(m, r)
  if a === b2 then (hn(a)^2 - hn(2*a))/2
  else if b2 === 0 then hn(a - 1) - hn(a)
  else m*hn(b2) - hn(b2 - 1)
} when not calc_count(m) and is_list(rs) and length(rs) == 2 and ss === [1, 1] and every(rs, r => is_integer(r) and r >= 0) and (rs[1] === rs[2] or rs[1] === 0 or rs[2] === 0)

# --- asymptotic relations at a point: asymptotic_less_equal, asymptotic_equal, asymptotic_greater_equal,
# asymptotic_equivalent, asymptotic_greater, asymptotic_less ---
# Decided by limits of the ratio q = f/g at the point (Landau's symbols, de Bruijn, Asymptotic Methods in Analysis,
# ch. 1): f = O(g) when limsup |q| < inf, f = o(g) when lim |q| = 0, f ~ g when lim q = 1, f and g of the same order
# when both f = O(g) and g = O(f). An undecided limit gives failure(undecided, name).

# calc_limit(kind, e, spec, dir, assm): limit, max_limit or min_limit of e at spec, with the direction and the
# assumptions unless automatic
fn calc_limit(kind, e, spec, dir, assm) = {
  let f = if kind === max then max_limit else if kind === min then min_limit else limit
  if dir === automatic and assm === automatic then f(e, spec)
  else if assm === automatic then f(e, spec, direction: dir)
  else if dir === automatic then assuming(assm, f(e, spec))
  else assuming(assm, f(e, spec, direction: dir))
}

# calc_lim(kind, e, spec, dir, assm): calc_limit, calc_failed in place of a failure (a failure cannot be passed on)
fn calc_lim(kind, e, spec, dir, assm) = if is_failure(calc_limit(kind, e, spec, dir, assm)) then calc_failed else calc_limit(kind, e, spec, dir, assm)

# calc_bounded(v): true when v is a finite real number, false when it is inf or a failure (a quotient by a function
# that vanishes on the side approached), null otherwise
fn calc_bounded_old(v) = if calc_real(v) then true else if v === inf or v === calc_failed then false else null

fn calc_held_limit(v) = not is_atom(v) and (head(v) === max_limit or head(v) === min_limit or head(v) === limit)
fn calc_bounded(v) = if calc_held_limit(v) then null else calc_bounded_old(v)
# calc_order1(kind, f, g, spec, dir, assm): the relation kind (o_big, o_small, theta, equivalent) of f to g along one
# real direction, or null
fn calc_order1(kind, f, g, spec, dir, assm) = {
  let z = if is_symbol(spec[1]) and calc_real(spec[2]) and (dir === from_above or dir === from_below) then calc_side_zero(kind, f, g, spec[1], spec[2], dir) else null
  if z === null then calc_order1b(kind, f, g, spec, dir, assm) else z
}
# calc_side_zero(kind, f, g, x, a, dir): the relation when f or g is identically 0 on the side (x = a + t or a - t,
# t > 0, refined: unit_step(x) for x < 0): f = 0 is O(g) and o(g) of a g that is not, neither of the same order nor
# equivalent; a g = 0 bounds no f that is not 0; null when neither is 0 or both are
fn calc_side_zero(kind, f, g, x, a, dir) = {
  let t = calc_order_t
  let side = h => assuming(t > 0, refine(rewrite(h, x -> a + (if dir === from_above then t else -t))))
  let fz = side(f) === 0
  let gz = side(g) === 0
  if fz === gz then null
  else if fz then (kind === o_big or kind === o_small)
  else false
}
fn calc_order1b(kind, f, g, spec, dir, assm) = {
  let r = calc_order1a(kind, f, g, spec, dir, assm, false)
  let r2 = if r === null and is_symbol(spec[1]) and calc_real(spec[2]) and (dir === from_above or dir === from_below) then calc_series_order(kind, f/g, spec[1], spec[2], dir, assm) else r
  if r2 === null then calc_order1a(kind, f, g, spec, dir, assm, true) else r2
}
# calc_series_order(kind, q, x, a, dir, assm): the relation from the leading term c (x - a)^e of the series of q = f/g
# (taken in t = |x - a| on the side dir): bounded when e >= 0, o(1) when e > 0, of the order 1 when e = 0, ~ 1 when
# e = 0 and c = 1; null when the series is not found
fn calc_series_order(kind, q, x, a, dir, assm) = {
  let t = calc_order_t
  # a power whose base is on the negative real axis there is written with its principal branch (calc_branch)
  let sq = calc_branch(rewrite(q, x -> a + (if dir === from_above then t else -t)), t)
  # t > 0 in the assumptions: a step function on a jump (fractional_part(x^2) at x = 2) is expanded on its side
  let lead0 = if assm === automatic then assuming(t > 0, cb_lead(sq, t, 0)) else assuming(assm and t > 0, cb_lead(sq, t, 0))
  # a leading term that comes with its order term: the term alone
  let lead = if not is_failure(lead0) and not free_of(lead0, O) then normal(lead0) else lead0
  if is_failure(lead) or head(lead) === add then null
  else if lead === 0 or not free_of(lead, series) then null else {
    let e = simplify(t*d(lead, t)/lead)
    let c = simplify(lead/t^e)
    if not calc_real(e) or not free_of([e, c], t) then null
    else if kind === o_big then e >= 0
    else if kind === o_small then e > 0
    else if kind === theta then e == 0
    else e == 0 and simplify(c) == 1
  }
}
fn calc_order1a(kind, f, g, spec, dir, assm, legacy) = {
  let q = f/g
  let calc_bd = v => if legacy then calc_bounded_old(v) else calc_bounded(v)
  if kind === o_big then calc_bd(calc_lim(max, abs(q), spec, dir, assm))
  else if kind === o_small then {
    let v = calc_lim(max, abs(q), spec, dir, assm)
    # a limit left unevaluated decides nothing (its numerical value is not the limit)
    if calc_held_limit(v) then null else if calc_real(v) then v == 0 else if v === inf or v === calc_failed then false else null
  } else if kind === theta then {
    let hi = calc_bd(calc_lim(max, abs(q), spec, dir, assm))
    let lo = calc_bd(calc_lim(max, abs(1/q), spec, dir, assm))
    if hi === false or lo === false then false else if hi === true and lo === true then true else null
  } else {
    let v = calc_lim(none, q, spec, dir, assm)
    if calc_held_limit(v) then null else if v === calc_failed then false else if is_numeric(v) then v == 1 else if v === inf or v === -inf or v === complex_infinity then false else null
  }
}

# calc_all(vs): true when every value is true, false when one is false, null otherwise
fn calc_all(vs) = if some(vs, v => v === false) then false else if every(vs, v => v === true) then true else null

# calc_branch(e, t): e with every non-integer power b^p whose base is a negative real number at t = 0 and has a
# non-real first-order term written with the branch of the principal power on that side of the cut: b = exp(i pi s)
# (-b) with s the sign of the imaginary part of b (t > 0), so b^p = exp(i pi s p) (-b)^p and the series of the
# power can be taken at a base with positive real part
fn calc_branch(e, t) =
  if is_atom(e) then e
  else if head(e) === pow and length(e) == 2 and is_rational(e[2]) and not is_integer(e[2]) then {
    let b = calc_branch(e[1], t)
    let b0 = rewrite(b, t -> 0)
    let c1 = rewrite(d(b, t), t -> 0)
    if is_numeric(b0) and is_real(b0) and b0 < 0 and is_numeric(c1) and not is_real(c1) then exp(im*pi*sign(im_part(c1))*e[2])*(-b)^e[2]
    # a base that stays on the negative real axis (a rational function of t with real coefficients, negative at t =
    # 0): the principal power there is exp(i pi p) (-b)^p
    else if is_numeric(b0) and is_real(b0) and b0 < 0 and free_of(b, im) and calc_real_rational(b, t) then exp(im*pi*e[2])*(-b)^e[2]
    else b^e[2]
  }
  else apply(head(e), map(u => calc_branch(u, t), apply(list, e)))

fn calc_real_rational(b, t) = {
  let tb = together(b)
  is_polynomial_expression(numerator(tb), [t]) and is_polynomial_expression(denominator(tb), [t]) and every(coefficient_list(expand(numerator(tb)), t), c => is_numeric(c) and is_real(c)) and every(coefficient_list(expand(denominator(tb)), t), c => is_numeric(c) and is_real(c))
}

# calc_order(kind, f, g, spec, dir, assm): at a finite point a two-sided (or reals) relation holds when it holds from
# both sides (the two-sided limits decide when the sides do not), complexes when also along the imaginary directions; a complex direction d approaches along a - d t,
# t -> 0 from above
fn calc_order(kind, f, g, spec, dir, assm) = if is_list(spec[1]) then calc_order_multi(kind, f, g, spec, assm) else {
  let x = spec[1]
  let a = spec[2]
  let finite = not (a === inf or a === -inf or a === complex_infinity)
  if finite and (dir === automatic or dir === two_sided or dir === reals) then {
    let sides = calc_all(map(dd => calc_order(kind, f, g, spec, dd, assm), [from_above, from_below]))
    if sides === null then calc_order1(kind, f, g, spec, dir, assm) else sides
  }
  else if finite and dir === complexes then calc_all(map(dd => calc_order(kind, f, g, spec, dd, assm), [from_above, from_below, im, -im]))
  else if finite and is_number(dir) and not is_real(dir) then {
    let sub = h => calc_branch(rewrite(h, x -> a - dir*calc_order_t), calc_order_t)
    calc_order1(kind, sub(f), sub(g), calc_order_t -> 0, from_above, assm)
  }
  else calc_order1(kind, f, g, spec, dir, assm)
}

# calc_order_multi(kind, f, g, spec, assm): the relation when all the variables of spec = [[x1, ..., xn] -> inf] grow
# together, tested along the curves x_i = c_i t^k_i (t -> inf; exponents 1/2, 1, 2 and coefficients 1, 3): a counter
# example along one curve decides false, agreement along all of them gives true (a sampled, not a proved, answer)
fn calc_curves(n) = if n == 0 then [[]] else flat_map(rest_c => flat_map(k => map(c => join([[c, k]], rest_c), [1, 3]), [1/2, 1, 2]), calc_curves(n - 1))
fn calc_order_multi(kind, f, g, spec, assm) = {
  let sep = calc_order_sep(kind, f, g, spec, assm)
  let allinf = spec[2] === inf or is_list(spec[2]) and length(spec[2]) == length(spec[1]) and every(spec[2], a => a === inf)
  let dom = if sep === null and allinf then calc_order_dom(kind, f, g, spec[1]) else null
  if not (sep === null) then sep else if not (dom === null) then dom else calc_order_curves(kind, f, g, spec, assm)
}
# calc_order_dom(kind, f, g, vs): a proof at [x1, ..., xn] -> inf (every variable growing) for f/g = N/D with
# polynomials N, D and D of positive coefficients only. A monomial x^a of N is dominated by a monomial x^b of D when
# b >= a in every variable; then |c x^a|/D <= |c| x^a/(d x^b) = (|c|/d)/x^(b - a) for x_i > 0, which tends to 0 when
# b != a and stays bounded when b = a. So N/D -> 0 when every monomial of N is strictly dominated, N/D is bounded
# when every one is dominated, and N/D -> 1 when every monomial of N - D is strictly dominated. Only true is
# answered (null otherwise): the curves then decide
fn calc_dom_by(a, b, strict) = every(range(length(a)), i => b[i] >= a[i]) and (not strict or some(range(length(a)), i => b[i] > a[i]))
fn calc_order_dom(kind, f, g, vs) = {
  let q = together(f/g)
  let nn = expand(numerator(q))
  let dd = expand(denominator(q))
  if not (is_polynomial_expression(nn, vs) and is_polynomial_expression(dd, vs)) then null else {
    let dm = coefficient_rules(dd, vs)
    if not every(dm, r => is_numeric(r[2]) and is_real(r[2]) and r[2] > 0) then null else {
      let dexp = map(r => r[1], dm)
      let dominated = (p, strict) => p === 0 or every(coefficient_rules(p, vs), r => is_numeric(r[2]) and some(dexp, b => calc_dom_by(r[1], b, strict)))
      if kind === o_small then (if dominated(nn, true) then true else null)
      else if kind === o_big then (if dominated(nn, false) then true else null)
      else if kind === equivalent then (if dominated(expand(nn - dd), true) then true else null)
      else null
    }
  }
}

# calc_order_sep(kind, f, g, spec, assm): the relation at [x1, ..., xn] -> [a1, ..., an] (or -> a for all) when the
# ratio q = f/g is a product c h1(x1) ... hn(xn) of factors in one variable each. Near the point the factors vary
# independently, so q -> 0 when every h_i is bounded and one tends to 0; q is bounded when every h_i is; |q| is
# bounded below when every |h_i| is; q is unbounded (or not bounded below) when one factor is and every other is
# bounded below (above); q -> 1 when every h_i has a finite limit whose product with c is 1. The one-variable
# relations of h_i to 1 are taken two-sided at a finite point (calc_order); null when a factor depends on two
# variables or a relation is undecided
fn calc_sep_rel(k, h, x, a, assm) = if free_of(h, x) then (if k === o_small then false else true) else calc_order(k, h, 1, x -> a, automatic, assm)
fn calc_order_sep(kind, f, g, spec, assm) = {
  let vs = spec[1]
  let pts = if is_list(spec[2]) then spec[2] else map(v => spec[2], vs)
  let q = factor(together(f/g))
  let fs = calc_factors(q)
  let c = product(select(fs, u => every(vs, v => free_of(u, v))))
  let groups = map(v => product(select(fs, u => not free_of(u, v))), vs)
  let mixed = some(fs, u => length(select(vs, v => not free_of(u, v))) > 1)
  if not (length(pts) == length(vs)) or mixed or not is_numeric(c) or c == 0 or not is_numeric(abs(c)) then null
  else {
    let n = length(vs)
    let big = map(i => calc_sep_rel(o_big, groups[i], vs[i], pts[i], assm), range(n))
    let low = map(i => calc_sep_rel(o_big, 1/groups[i], vs[i], pts[i], assm), range(n))
    let small = map(i => calc_sep_rel(o_small, groups[i], vs[i], pts[i], assm), range(n))
    let others = (i, xs) => every(range(n), j => j == i or xs[j] === true)
    let unbounded = some(range(n), i => big[i] === false and others(i, low))
    let tozero = every(big, b => b === true) and some(small, s => s === true)
    let awayzero = every(low, b => b === true)
    let notlow = some(range(n), i => low[i] === false and others(i, big))
    if kind === o_small then (if tozero then true else if awayzero or unbounded then false else null)
    else if kind === o_big then (if every(big, b => b === true) then true else if unbounded then false else null)
    else if kind === theta then (if every(big, b => b === true) and awayzero then true else if unbounded or notlow then false else null)
    else if tozero or unbounded then false
    else {
      let ls = map(i => calc_lim(none, groups[i], vs[i] -> pts[i], automatic, assm), range(n))
      if every(ls, l => is_numeric(l)) then simplify(c*product(ls)) == 1 else null
    }
  }
}

fn calc_order_curves(kind, f, g, spec, assm) = {
  let vs = spec[1]
  if not (spec[2] === inf) or length(vs) > 3 then null
  else {
    let t = calc_order_t
    let curves = calc_curves(length(vs))
    let one = cv => {
      let rules = map(i => vs[i] -> cv[i][1]*t^cv[i][2], range(length(vs)))
      calc_order1(kind, rewrite(f, rules), rewrite(g, rules), t -> inf, automatic, assm)
    }
    calc_all(map(one, curves))
  }
}

# calc_relation(name, kind, f, g, spec, dir, assm): calc_order under the assumptions (whose context also simplifies the
# ratio); when that is undecided and f, g have parameters, the relation on a region of the parameters (calc_param); a
# failure when undecided
fn calc_relation(name, kind, f, g, spec, dir, assm) = {
  let pv = calc_param_values(kind, f, g, spec, dir, assm)
  if not (pv === null) then pv else calc_relation0(name, kind, f, g, spec, dir, assm)
}
fn calc_relation0(name, kind, f, g, spec, dir, assm) = {
  let v0 = calc_relation1(kind, f, g, spec, dir, assm)
  let v = if v0 === true or v0 === false then v0 else calc_relation_split(kind, f, g, spec, dir, assm)
  let w = if v === true or v === false then v else calc_param(name, kind, f, g, spec, dir, assm)
  if w === null then failure(undecided, name, "the limits of the ratio are not decided") else w
}

# --- one parameter entering analytically: the limit of the ratio as a rational function of it ---
# At a finite point, with one parameter p that occurs in no exponent, the limit L(p) of q = f/g (taken with p
# symbolic) decides where L is finite and nonzero: q -> L gives f = O(g), not f = o(g), the same order, and f ~ g
# exactly when L == 1. At a zero or pole of L (the values where the leading behaviour can change: sinh(p t) is 0 at
# p = 0) the relation is decided again with p replaced by the value; a function undefined there (sinh(t/p) at
# p = 0) is in no relation. The answer is the condition on p; null when L is not a rational function of p or a
# special value is undecided.
fn calc_pow_free(e, p) = if is_atom(e) then true else if head(e) === pow and not free_of(e[2], p) then false else if head(e) === exp and not free_of(e, p) then false else every(apply(list, e), u => calc_pow_free(u, p))
fn calc_undefined(e) = not free_of(e, complex_infinity) or not free_of(e, indeterminate)
fn calc_param_values(kind, f, g, spec, dir, assm) = {
  let x = spec[1]
  let a = spec[2]
  let ps = if is_symbol(x) then select(calc_syms([f, g]), s => not (s === x)) else []
  if not (assm === automatic) or length(ps) != 1 or not calc_real(a) or not (dir === automatic or dir === two_sided or dir === reals or dir === from_above or dir === from_below) then null
  else if not (calc_pow_free(f, ps[1]) and calc_pow_free(g, ps[1])) then null else {
    let p = ps[1]
    let l0 = calc_limit(none, f/g, spec, dir, assm)
    let l = if is_failure(l0) then l0 else together(l0)
    if is_failure(l) or not free_of(l, x) or calc_held_limit(l) or calc_undefined(l) or not is_polynomial_expression(numerator(l), [p]) or not is_polynomial_expression(denominator(l), [p]) or free_of(l, p) then null
    else {
      let generic = if kind === o_big or kind === theta then true else if kind === o_small then false else l == 1
      let roots = q => if free_of(q, p) then [] else map(r => r[1][2], solve(q == 0, p, reals))
      let special = join(roots(numerator(l)), roots(denominator(l)))
      let at = map(c =>
        if is_failure(rewrite(f, p -> c)) or is_failure(rewrite(g, p -> c)) then false
        else if calc_undefined(rewrite(f, p -> c)) or calc_undefined(rewrite(g, p -> c)) then false
        else calc_relation1(kind, rewrite(f, p -> c), rewrite(g, p -> c), spec, dir, assm), special)
      if some(at, v => not (v === true or v === false)) or not (generic === true or generic === false) and not calc_is_eq(generic) then null
      else {
        let outside = fold((u, c) => u and p != c, generic, special)
        let r = fold((u, i) => if at[i] === true then u or p == special[i] else u, outside, range(length(special)))
        if r === true or r === false then r else reduce(r, p, reals)
      }
    }
  }
}
fn calc_is_eq(e) = not is_atom(e) and head(e) === equal

# --- the relations with parameters: conditional_expression(value, region) ---
# The leading terms of f and g are found with the exponents as expressions in the parameters: c t^e at a finite point
# (t = |x - a| on each side, cb_lead), c x^k exp(b x) at inf (the terms of f and g written with exp, the dominant one
# under the condition that its b, then its k, exceeds the others'). With the sizes s = -e (at a point), b or k (at inf)
# of f and g, q = f/g -> 0 where s_f < s_g and |q| -> inf where s_f > s_g (de Bruijn, Asymptotic Methods in Analysis,
# 1.2-1.4; the comparison of exp-power terms as in Hardy fields, Rosenlicht, Hardy fields, J. Math. Anal. Appl. 93
# (1983)). The answer is the value of the relation on one such region (reduced in the parameters, intersected with the
# assumptions), a sufficient condition: nothing is claimed outside it. The region taken: q -> 0 when q is a single
# power c t^e; otherwise first the one where f lies between g and 1 (both vanish and f more slowly, or both grow and f
# more slowly), then q -> 0, then |q| -> inf. A leading coefficient that can vanish adds c > 0. When the sizes agree,
# asymptotic_equivalent is the equation c_f/c_g == 1 (on the region of the dominant terms). Products over [x, y] -> [a,
# b] whose factors are in one variable each reduce to the one variable whose part of q has no finite nonzero limit.

# calc_pm_lead(h, x, a, s): [e, c] with h ~ c t^e, x = a + s t, t -> 0+; null when not found
fn calc_pm_lead(h, x, a, s) = {
  let t = calc_order_t
  let l0 = assuming(t > 0, cb_lead(calc_branch(rewrite(h, x -> a + s*t), t), t, 0))
  let l = if not is_failure(l0) and not free_of(l0, O) then normal(l0) else l0
  if is_failure(l) or l === 0 or head(l) === add or not free_of(l, series) then null else {
    let e = simplify(t*d(l, t)/l)
    let c = simplify(l/t^e)
    if free_of(e, t) and free_of(e, im) then [e, c] else null
  }
}
# calc_pm_terms(h, x): the terms c x^k exp(b x) of h (trig_to_exp, expanded) as [b, k, c]; null when one is not of
# that form with real b and k
fn calc_pm_term(u, x) = {
  let w = simplify(x*d(u, x)/u)
  let b = simplify(d(w, x))
  let k = simplify(w - b*x)
  let c = simplify(u/(x^k*exp(b*x)))
  if free_of([b, k, c], x) and free_of([b, k], im) then [b, k, c] else null
}
fn calc_pm_terms(h, x) = {
  let s = expand(trig_to_exp(h))
  let ts = map(u => calc_pm_term(u, x), if head(s) === add then apply(list, s) else [s])
  if some(ts, v => v === null) then null else ts
}
# calc_pm_dominant(ts, ps): [term, condition that it outgrows every other term]; first those whose condition holds
# with every parameter 1
fn calc_pm_gt(u, v) = if simplify(u[1] - v[1]) === 0 then simplify(u[2] - v[2]) > 0 else simplify(u[1] - v[1]) > 0
fn calc_pm_at1(c, ps) = rewrite(c, map(p => p -> 1, ps)) === true
fn calc_pm_dominant(ts, ps) = {
  let nt = length(ts)
  let cs = map(i => [ts[i], fold((a, b) => a and b, true, map(j => calc_pm_gt(ts[i], ts[j]), select(range(nt), j => j != i)))], range(nt))
  let oks = select(cs, c => not (c[2] === false))
  join(select(oks, c => calc_pm_at1(c[2], ps)), select(oks, c => not calc_pm_at1(c[2], ps)))
}
# calc_pm_nonzero(c, ps): the condition on the parameters for a leading coefficient c to be nonzero
fn calc_pm_nonzero(c, ps) = if is_numeric(c) then c != 0 else if reduce(c == 0, ps, reals) === false then true else c > 0
fn calc_pm_ok(r) = not is_failure(r) and not (r === false) and (is_atom(r) or not (head(r) === reduce))
# calc_pm_first(cands, ps, assm): the first [region, sense] whose region (with the assumptions) is not empty
fn calc_pm_first(cands, ps, assm) = if length(cands) == 0 then null else {
  let c = if assm === automatic then cands[1][1] else cands[1][1] and assm
  let r = reduce(c, ps, reals)
  if calc_pm_ok(r) then [r, cands[1][2]] else calc_pm_first(rest(cands), ps, assm)
}
# calc_pm_decide(sf, sg, mono, cs, rats, cond0, ps, assm): [region, sense, ratio]: sense 0 (q -> 0), inf (|q| -> inf)
# or 1 (q -> ratio, the sizes equal)
fn calc_pm_decide(sf, sg, mono, cs, rats, cond0, ps, assm) = {
  let extra = fold((u, c) => u and calc_pm_nonzero(c, ps), cond0, cs)
  let dd = simplify(sf - sg)
  if dd === 0 then (if every(rats, r => simplify(r - rats[1]) === 0) then calc_pm_equal(extra, rats[1], ps, assm) else null)
  else {
    let cands = if mono then [[extra and dd < 0, 0], [extra and dd > 0, inf]] else [[extra and sf < 0 and sg < 0 and dd > 0, inf], [extra and sf > 0 and sg > 0 and dd < 0, 0], [extra and dd < 0, 0], [extra and dd > 0, inf]]
    let r = calc_pm_first(cands, ps, assm)
    if r === null then null else [r[1], r[2], 0]
  }
}
fn calc_pm_equal(extra, rat, ps, assm) = {
  let r = calc_pm_first([[extra, 1]], ps, assm)
  if r === null then null else [r[1], 1, rat]
}
# calc_pm_point(f, g, x, a, dir, ps, assm): at a finite real point, from the sides of dir (the exponents must agree)
fn calc_pm_point(f, g, x, a, dir, ps, assm) = {
  let sds = if dir === from_above then [1] else if dir === from_below then [-1] else [1, -1]
  let lf = map(s => calc_pm_lead(f, x, a, s), sds)
  let lg = map(s => calc_pm_lead(g, x, a, s), sds)
  if some(join(lf, lg), v => v === null) then null
  else if not every(range(length(sds)), i => simplify(lf[i][1] - lf[1][1]) === 0 and simplify(lg[i][1] - lg[1][1]) === 0) then null
  else {
    let t = calc_order_t
    let e = simplify(lf[1][1] - lg[1][1])
    let mono = free_of(simplify(calc_branch(rewrite(f/g, x -> a + sds[1]*t), t)/t^e), t)
    let rats = map(i => simplify(lf[i][2]/lg[i][2]), range(length(sds)))
    calc_pm_decide(-lf[1][1], -lg[1][1], mono, [lf[1][2], lg[1][2]], rats, true, ps, assm)
  }
}
# calc_pm_infinity(f, g, x, ps, assm): at inf, over the pairs of dominant terms of f and g
fn calc_pm_pairs(us, vs, ps, assm) = if length(us) == 0 then null else {
  let r = calc_pm_pairs1(us[1], vs, ps, assm)
  if r === null then calc_pm_pairs(rest(us), vs, ps, assm) else r
}
fn calc_pm_pairs1(u, vs, ps, assm) = if length(vs) == 0 then null else {
  let v = vs[1]
  let eqb = simplify(u[1][1] - v[1][1]) === 0
  let r = calc_pm_decide(if eqb then u[1][2] else u[1][1], if eqb then v[1][2] else v[1][1], false, [u[1][3], v[1][3]], [simplify(u[1][3]/v[1][3])], u[2] and v[2], ps, assm)
  if r === null then calc_pm_pairs1(u, rest(vs), ps, assm) else r
}
fn calc_pm_infinity(f, g, x, ps, assm) = {
  let tf = calc_pm_terms(f, x)
  let tg = calc_pm_terms(g, x)
  if tf === null or tg === null then null else calc_pm_pairs(calc_pm_dominant(tf, ps), calc_pm_dominant(tg, ps), ps, assm)
}
fn calc_pm_one(f, g, x, a, dir, ps, assm) =
  if a === inf then (if dir === automatic or dir === from_below then calc_pm_infinity(f, g, x, ps, assm) else null)
  else if calc_real(a) then calc_pm_point(f, g, x, a, dir, ps, assm) else null
# calc_pm_multi(f, g, spec, ps, assm): products of factors in one variable each; every variable but one has a finite
# nonzero limit of its part of f/g
fn calc_pm_multi(f, g, spec, ps, assm) = {
  let vs = spec[1]
  let nv = length(vs)
  let pts = if is_list(spec[2]) then spec[2] else map(v => spec[2], vs)
  let ff = calc_factors(f)
  let fg = calc_factors(g)
  let pmpart = (fs, v) => product(select(fs, u => not free_of(u, v)))
  let pmconst = fs => product(select(fs, u => every(vs, v => free_of(u, v))))
  if length(pts) != nv or some(join(ff, fg), u => length(select(vs, v => not free_of(u, v))) > 1) then null else {
    let lims = map(i => calc_lim(none, pmpart(ff, vs[i])/pmpart(fg, vs[i]), vs[i] -> pts[i], automatic, assm), range(nv))
    let fin = map(l => is_numeric(l) and calc_real(abs(l)) and not (abs(l) == 0), lims)
    let act = select(range(nv), i => not fin[i])
    if length(act) != 1 then null else {
      let i = act[1]
      let r = calc_pm_one(pmconst(ff)*pmpart(ff, vs[i]), pmconst(fg)*pmpart(fg, vs[i]), vs[i], pts[i], automatic, ps, assm)
      if r === null or not (r[2] === 1) then r else [r[1], 1, r[3]*product(map(j => lims[j], select(range(nv), j => j != i)))]
    }
  }
}
# calc_pm_value(kind, swap, sense): the relation where q = f/g -> 0 or |q| -> inf (swap: g o(f) or O(f) is asked)
fn calc_pm_value(kind, swap, sense) = if swap then sense === inf else if sense === 0 then (kind === o_big or kind === o_small) else false
# calc_pm_cond(r): a single comparison written with the parameter first (1 < a as a > 1; q < p as p > q)
fn calc_pm_cond(r) =
  if not is_atom(r) and length(r) == 2 and (head(r) === less or head(r) === greater) and not is_numeric(r[2]) and (is_numeric(r[1]) or (is_symbol(r[1]) and is_symbol(r[2]) and sort([r[1], r[2]])[1] === r[2]))
  then (if head(r) === less then r[2] > r[1] else r[2] < r[1])
  else r
# calc_param(name, kind, f, g, spec, dir, assm): conditional_expression(value, region), a decided value when the
# region is all of the assumptions, an equation for asymptotic_equivalent, or null. f, g are as calc_relation has them
# (swapped for asymptotic_greater and asymptotic_greater_equal); the region is that of the user's f/g
fn calc_param(name, kind, f0, g0, spec, dir, assm) = {
  let swap = name === asymptotic_greater or name === asymptotic_greater_equal
  let f = if swap then g0 else f0
  let g = if swap then f0 else g0
  let vars = if is_list(spec[1]) then spec[1] else [spec[1]]
  let ps = select(calc_syms([f, g]), s => every(vars, v => not (s === v)))
  if length(ps) == 0 or not (dir === automatic or dir === two_sided or dir === reals or dir === from_above or dir === from_below) then null else {
    let r = if is_list(spec[1]) then calc_pm_multi(f, g, spec, ps, assm) else calc_pm_one(f, g, spec[1], spec[2], dir, ps, assm)
    if r === null then null else {
      let v = if r[2] === 1 then (if kind === equivalent and not swap then simplify(r[3]) == 1 else null) else calc_pm_value(kind, swap, r[2])
      if v === null then null else if r[1] === true then v else conditional_expression(v, calc_pm_cond(r[1]))
    }
  }
}
fn calc_relation1(kind, f, g, spec, dir, assm) = if assm === automatic then calc_order(kind, f, g, spec, dir, assm) else assuming(assm, calc_order(kind, f, g, spec, dir, assm))
# an assumption p >= c (or p <= c) on a parameter p, c a number: the relation decided at p = c and under p > c (p < c)
# separately, and the same verdict for both is the verdict (x^a at a = 0 is a constant, for a > 0 it tends to 0)
fn calc_relation_split(kind, f, g, spec, dir, assm) = {
  let parts = if assm === automatic then [] else calc_conj_list(assm)
  let weak = select(parts, q => not is_atom(q) and (head(q) === greater_equal or head(q) === less_equal) and length(q) == 2 and is_symbol(q[1]) and is_numeric(q[2]) and not (q[1] === spec[1]))
  if length(weak) != 1 then null else {
    let q = weak[1]
    let more = select(parts, u => not (u === q))
    let others = if length(more) == 0 then automatic else fold((a, b) => a and b, more[1], rest(more))
    let open = if head(q) === greater_equal then q[1] > q[2] else q[1] < q[2]
    let at = calc_relation1(kind, rewrite(f, q[1] -> q[2]), rewrite(g, q[1] -> q[2]), spec, dir, others)
    let inside = calc_relation1(kind, f, g, spec, dir, if others === automatic then open else others and open)
    if (at === true or at === false) and at === inside then at else null
  }
}

fn asymptotic_less_equal(f, g, spec; direction = automatic, assumptions = automatic) when is_match(spec, _ -> _) =
  calc_relation(asymptotic_less_equal, o_big, f, g, spec, direction, assumptions)
fn asymptotic_greater_equal(f, g, spec; direction = automatic, assumptions = automatic) when is_match(spec, _ -> _) =
  calc_relation(asymptotic_greater_equal, o_big, g, f, spec, direction, assumptions)
fn asymptotic_less(f, g, spec; direction = automatic, assumptions = automatic) when is_match(spec, _ -> _) =
  calc_relation(asymptotic_less, o_small, f, g, spec, direction, assumptions)
fn asymptotic_greater(f, g, spec; direction = automatic, assumptions = automatic) when is_match(spec, _ -> _) =
  calc_relation(asymptotic_greater, o_small, g, f, spec, direction, assumptions)
fn asymptotic_equal(f, g, spec; direction = automatic, assumptions = automatic) when is_match(spec, _ -> _) =
  calc_relation(asymptotic_equal, theta, f, g, spec, direction, assumptions)
fn asymptotic_equivalent(f, g, spec; direction = automatic, assumptions = automatic) when is_match(spec, _ -> _) =
  calc_relation(asymptotic_equivalent, equivalent, f, g, spec, direction, assumptions)

# --- difference quotients, Wronskians and Casoratians, implicit derivatives ---

# calc_dq(f, spec): one difference quotient: [x, h] gives (f(x + h) - f(x))/h, [x, k, h] the k-th forward difference
# sum((-1)^(k - j) binomial(k, j) f(x + j h), j = 0..k)/h^k
fn calc_dq(f, spec) = {
  let x = spec[1]
  let k = if length(spec) == 3 then spec[2] else 1
  let h = last(spec)
  let num0 = calc_total(map(j => (-1)^(k - j)*binomial(k, j)*rewrite(f, x -> x + j*h), range(0, k)))
  # an integer step: the functions with a recurrence in their argument written at the unshifted argument, so that
  # the differences telescope to finite sums
  let num = if is_integer(h) and h > 0 and h*k <= 32 and not free_of(num0, x) then rewrite(num0, calc_shift_rules(), strategy: fixed_point) else num0
  # the telescoped sums are kept as sums
  if num === num0 then cancel(num/h^k) else if k == 1 then num/h^k else expand(num)/h^k
}
# psi(u + m) = psi(u) + sum 1/(u + j), psi^(n)(u + m) = psi^(n)(u) + (-1)^n n! sum (u + j)^(-n - 1) (DLMF 5.15.5),
# H(u + m, r) = H(u, r) + sum (u + j)^-r, zeta(s, u + m) = zeta(s, u) - sum (u + j)^-s (DLMF 25.11.4), m a natural number
fn calc_shift_rules() = [
  digamma(u_ + m_) when is_integer(m) and m > 0 and not is_number(u) :> digamma(u) + sum((u + j)^-1, [j, 0, m - 1]),
  polygamma(n_, u_ + m_) when is_integer(n) and n >= 0 and is_integer(m) and m > 0 and not is_number(u) :> polygamma(n, u) + (-1)^n*factorial(n)*sum((u + j)^(-n - 1), [j, 0, m - 1]),
  harmonic_number(u_ + m_) when is_integer(m) and m > 0 and not is_number(u) :> harmonic_number(u) + sum((u + j)^-1, [j, 1, m]),
  harmonic_number(u_ + m_, r_) when is_integer(m) and m > 0 and not is_number(u) :> harmonic_number(u, r) + sum((u + j)^-r, [j, 1, m]),
  zeta(s_, u_ + m_) when is_integer(m) and m > 0 and not is_number(u) and s !== 1 :> zeta(s, u) - sum((u + j)^-s, [j, 0, m - 1])
]

# difference_quotient(f, [x, h]), (f, [x, k, h]), (f, spec1, spec2, ...): the difference quotient of f in x with step
# h (the k-th one), applied for each specification in turn; lists of functions element-wise
fn difference_quotient(f, specs...; assumptions = automatic) when length(specs) > 0 and every(specs, s => is_list(s) and (length(s) == 2 or length(s) == 3)) =
  if assumptions !== automatic then assuming(assumptions, refine(apply(difference_quotient, join([f], specs))))
  else if is_list(f) then map(g => apply(difference_quotient, join([g], specs)), f) else fold(calc_dq, f, specs)

# wronskian([f1, ..., fk], x): the determinant of the matrix of the derivatives d(fi, [x, j]), j = 0..k - 1;
# wronskian(eq, y, x) for a linear ordinary differential equation a_k y^(k) + a_(k - 1) y^(k - 1) + ... = r: Abel's
# identity exp(-integrate(a_(k - 1)/a_k, x)) (the Wronskian of the fundamental system normalised to 1 at a point)
# the Wronskians of the classical pairs of solutions (Abramowitz and Stegun 9.1.16, 9.1.15, 10.1.6, 10.2.?, 9.2.8)
rule wronskian([airy_ai(x_), airy_bi(x_)], x_) := 1/pi
rule wronskian([bessel_j(n_, x_), bessel_y(n_, x_)], x_) := 2/(pi*x)
rule wronskian([bessel_i(n_, x_), bessel_k(n_, x_)], x_) := -1/x
fn wronskian(fs, x) when is_list(fs) and length(fs) > 0 = {
  let k = length(fs)
  simplify(det(map(j => map(f => d(f, [x, j]), fs), range(0, k - 1))))
}
# wronskian([y1'(x) == ..., ...], [y1, ..., yk], x) for a linear first-order system y' = A(x) y + r: Liouville's
# formula exp(integrate(trace(A), x)) (the Wronskian of the fundamental matrix that is the identity at a point;
# Coddington and Levinson, Theory of Ordinary Differential Equations, ch. 1, theorem 7.3)
fn calc_wr_system(eqs, ys, x) = {
  let dys = map(y => derivative(1)(y)(x), ys)
  let sol = solve(eqs, dys)
  if not is_list(sol) or length(sol) != 1 then null else {
    let rhs = rewrite(dys, sol[1])
    let vals = map(y => y(x), ys)
    let lin1 = r => {
      let er = expand(r)
      let cs = map(v => coefficient(er, v), vals)
      every(cs, c => every(vals, v => free_of(c, v))) and every(vals, v => free_of(expand(er - calc_total(map(i => cs[i]*vals[i], range(length(vals))))), v)) and free_of(r, dys)
    }
    let lin = every(rhs, lin1)
    if not lin then null else simplify(exp(integrate(calc_total(map(i => coefficient(expand(rhs[i]), vals[i]), range(length(ys)))), x)))
  }
}
fn wronskian(eqs, ys, x) when is_list(eqs) and is_list(ys) and length(eqs) == length(ys) and length(ys) > 0 and every(eqs, e => head(e) === equal) and every(ys, is_symbol) and not (calc_wr_system(eqs, ys, x) === null) =
  calc_wr_system(eqs, ys, x)
fn wronskian(eq, y, x) when head(eq) === equal = {
  let e = expand(eq[1] - eq[2])
  let ders = select(range(1, 20), j => not free_of(e, derivative(j)(y)(x)))
  let k = if length(ders) == 0 then 0 else max(ders)
  let ak = coefficient(e, derivative(k)(y)(x))
  let low = if k == 1 then y(x) else derivative(k - 1)(y)(x)
  let a1 = coefficient(e, low)
  simplify(exp(-integrate(a1/ak, x)))
}

# casoratian([f1, ..., fk], m): the determinant of the matrix of the shifted values fi(m + j), j = 0..k - 1
# the Fibonacci and Lucas sequences: F(m) L(m + 1) - F(m + 1) L(m) = -2 (-1)^m
rule casoratian([fibonacci(m_), lucas_l(m_)], m_) := -2*(-1)^m
fn casoratian(fs, m) when is_list(fs) and length(fs) > 0 = {
  let k = length(fs)
  simplify(det(map(j => map(f => rewrite(f, m -> m + j), fs), range(0, k - 1))))
}

# casoratian(eq, y, n): the Casoratian of the fundamental set of the linear homogeneous difference equation eq of
# order k (a_k(n) y(n + k) + ... + a_0(n) y(n) == 0) with the standard initial values y_i(j) = kronecker_delta(i,
# j), j = 0..k - 1, so C(0) = 1. By Abel's lemma C(n + 1) = (-1)^k a_0(n)/a_k(n) C(n) (Elaydi, An Introduction to
# Difference Equations, 3rd ed., 2005, Lemma 2.13), so C(n) is the product of (-1)^k a_0(j)/a_k(j) over j = 0..n -
# 1. Another fundamental set has a constant multiple of it. The product is taken in closed form: factors free of j
# as powers, gamma(j + c) and factorial(j + c) by the Barnes G-function (G(z + 1) = gamma(z) G(z), DLMF 5.17.1),
# a factor periodic in j (n only inside mod(j, p), or f(j + p) = f(j) for p <= 12) as P^floor(n/p) times the partial
# product over the last mod(n, p) values, the rest by product. Declines when a_0 or a_k vanishes at one of
# j = 0..30 (the standard set is then not fundamental from 0), or the product has no closed form.
fn calc_cas_eq(eq, y, n) = {
  let e = expand(if head(eq) === equal then eq[1] - eq[2] else eq)
  let us = unique(cases([e], y(u_) :> u, inf))
  let sh = map(u => simplify(u - n), us)
  if length(us) < 2 or not every(sh, t => is_integer(t)) then null else {
    let lo = min(sh)
    let k = max(sh) - lo
    let cs = map(j => coefficient(e, y(n + lo + j)), range(0, k))
    let lin = every(cs, c => free_of(c, y)) and simplify(e - calc_total(map(j => cs[j + 1]*y(n + lo + j), range(0, k)))) === 0
    let a0 = rewrite(cs[1], n -> n - lo)
    let ak = rewrite(cs[k + 1], n -> n - lo)
    # the first index j0 from which a_0 and a_k do not vanish (zeros only among the first five indices): the standard
    # set is taken at j0, C(j0) = 1, and C(n) for n >= j0 is the product over j = j0..n - 1
    let zs = if not lin or a0 === 0 or ak === 0 then null else select(range(0, 35), j => simplify(rewrite(a0, n -> j)) === 0 or simplify(rewrite(ak, n -> j)) === 0)
    let j0 = if zs === null then null else if length(zs) == 0 then 0 else if last(zs) < 5 then last(zs) + 1 else null
    let f = if j0 === null then null else simplify((-1)^k*a0/ak)
    let p = if j0 === null then null else calc_cas_prod(rewrite(f, n -> n + j0), n)
    if p === null then null else simplify(rewrite(p, n -> n - j0))
  }
}
# the product of f(j) over j = 0..n - 1 (f given in n), or null
fn calc_cas_prod(f, n) = {
  let j = calc_cas_j
  let fs = flatten(map(g => calc_cas_linear(g, j), calc_factors(calc_cas_gammas(rewrite(f, n -> j), j))))
  # gamma(j + c)^e (e an integer, c rational) and b^(u j + v) (b, u, v free of j)
  let gbase = g => if head(g) === pow and is_integer(g[2]) then g[1] else g
  let gexp = g => if head(g) === pow and is_integer(g[2]) then g[2] else 1
  let gam = g => head(gbase(g)) === gamma and is_rational(simplify(gbase(g)[1] - j))
  let lin = g => head(g) === pow and free_of(g[1], j) and not free_of(g[2], j) and is_polynomial(g[2], j) and exponent(g[2], j) == 1
  let poch = g => head(gbase(g)) === calc_cas_poch
  let gs = select(fs, g => gam(g))
  let es = select(fs, g => not gam(g) and lin(g))
  let ps = select(fs, g => poch(g))
  let rest = product(select(fs, g => not gam(g) and not lin(g) and not poch(g)))
  let pp = product(map(g => (if gbase(g)[1] === 1 then factorial(n) else pochhammer(gbase(g)[1], n))^gexp(g), ps))
  # the product of gamma(j + c) over j = 0..n - 1 is G(n + c)/G(c) (G(z + 1) = gamma(z) G(z))
  let gp = product(map(g => (barnes_g(n + simplify(gbase(g)[1] - j))/barnes_g(simplify(gbase(g)[1] - j)))^gexp(g), gs))
  # the product of b^(u j + v) is b^(u n (n - 1)/2 + v n)
  let ep = product(map(g => g[1]^(coefficient(g[2], j, 1)*n*(n - 1)/2 + coefficient(g[2], j, 0)*n), es))
  let rp = if free_of(rest, j) then rest^n else calc_cas_periodic(rest, j, n)
  if rp === null or not free_of(rp, product) or not free_of(rp, j) or not free_of(gp, j) then null else simplify(rp*gp*ep*pp)
}
# binomials and factorials of arguments a j + b (integers a, b) as gamma values, and gamma(a j + c) with an integer
# a >= 2 by Gauss's multiplication formula gamma(a z) = (2 pi)^((1 - a)/2) a^(a z - 1/2) prod_(i < a) gamma(z + i/a)
# (DLMF 5.5.6)
# a factor (u j + v)^e (u, v rational, u != 0, e an integer) as u^e calc_cas_poch(v/u)^e, whose product over j =
# 0..n - 1 is the rising factorial (c)_n = gamma(n + c)/gamma(c); any other factor as itself
fn calc_cas_linear(g, j) = {
  let b = if head(g) === pow and is_integer(g[2]) then g[1] else g
  let e = if head(g) === pow and is_integer(g[2]) then g[2] else 1
  let ok = not free_of(b, j) and is_polynomial(b, j) and exponent(b, j) == 1 and is_rational(coefficient(b, j, 1)) and is_rational(coefficient(b, j, 0))
  if not ok then [g] else [coefficient(b, j, 1)^e, calc_cas_poch(coefficient(b, j, 0)/coefficient(b, j, 1))^e]
}
fn calc_cas_ilin(u, j) =is_polynomial(u, j) and exponent(u, j) <= 1 and is_integer(coefficient(u, j, 1)) and is_rational(coefficient(u, j, 0))
fn calc_cas_gmul(a, c, j) = (2*pi)^((1 - a)/2)*a^(a*j + c - 1/2)*product(map(i => gamma(j + (c + i)/a), range(0, a - 1)))
fn calc_cas_gammas(f, j) = {
  let g1 = rewrite(f, [binomial(u_, v_) when calc_cas_ilin(u, j) and calc_cas_ilin(v, j) and not free_of([u, v], j) :> gamma(u + 1)/(gamma(v + 1)*gamma(u - v + 1)),
    factorial(u_) when calc_cas_ilin(u, j) and not free_of(u, j) :> gamma(u + 1)])
  rewrite(g1, gamma(u_) when calc_cas_ilin(u, j) and coefficient(u, j, 1) >= 2 :> calc_cas_gmul(coefficient(u, j, 1), coefficient(u, j, 0), j))
}
# f(j) depending on j only through sin(a j + b) and cos(a j + b) with a/pi rational: periodic with p the least common
# multiple of the denominators of a/(2 pi) (each argument then moves by a multiple of 2 pi), or null
fn calc_cas_trigper(f, j) = {
  let us = select(join(cases([f], sin(u_) :> u, inf), cases([f], cos(u_) :> u, inf)), u => not free_of(u, j))
  let ok = length(us) > 0 and every(us, u => is_polynomial(u, j) and exponent(u, j) == 1 and is_rational(simplify(coefficient(u, j, 1)/pi)))
  let rest = if ok then rewrite(f, [sin(u_) when not free_of(u, j) :> calc_cas_r, cos(u_) when not free_of(u, j) :> calc_cas_r]) else j
  let p = if not ok or not free_of(rest, j) then null else apply(lcm, map(u => denominator(simplify(coefficient(u, j, 1)/(2*pi))), us))
  if p === null or p > 24 then null else p
}
# a periodic f(j): its period p (mod(j, p) the only occurrence of j, or f(j + p) = f(j) for p <= 12) and the product
# over j = 0..n - 1 as P^floor(n/p) times the partial product over the remaining mod(n, p) values; else product
fn calc_cas_periodic(f, j, n) = {
  let ms = unique(cases([f], mod(u_, m_) :> [u, m], inf))
  let p1 = if length(ms) == 1 and ms[1][1] === j and is_integer(ms[1][2]) and ms[1][2] > 0 and free_of(rewrite(f, mod(j, ms[1][2]) -> calc_cas_r), j) then ms[1][2] else null
  let p3 = if p1 === null then calc_cas_trigper(f, j) else p1
  let p2 = if p3 === null and free_of(f, mod) then first(select(range(1, 12), p => simplify(rewrite(f, j -> j + p) - f) === 0), null) else p3
  if p2 === null then product(f, [j, 0, n - 1]) else {
    let vals = map(r => simplify(rewrite(f, j -> r)), range(0, p2 - 1))
    let pp = simplify(product(vals))
    let heads = map(r => product(take(vals, r)), range(0, p2 - 1))
    let pieces = map(r => [heads[r + 1], mod(n, p2) == r], range(0, p2 - 2))
    if pp === 0 then null else simplify(pp^floor(n/p2)*apply(piecewise, [pieces, heads[p2]]))
  }
}
fn casoratian(eq, y, n) when not is_list(eq) and is_symbol(n) and not (calc_cas_eq(eq, y, n) === null) = calc_cas_eq(eq, y, n)

# calc_implicit(eqs, ys, t): the derivatives of the dependent variables ys in t defined by the equations eqs (each
# lhs == rhs): the solution of the linear system J y' = -F_t with J the Jacobian of F = lhs - rhs in ys
fn calc_implicit(eqs, ys, t) = {
  let fs = map(e => e[1] - e[2], eqs)
  let jac = map(f => map(y => d(f, y), ys), fs)
  let ft = map(f => -d(f, t), fs)
  linear_solve(jac, ft)
}

# implicit_d(f, eqs, ys, x), (f, eqs, ys, [x, k]), (f, eqs, ys, x1, x2, ...): the derivative of f in x when the
# variables ys are functions of x defined implicitly by the equations eqs (a single equation and variable need no
# list); implicit_d(eq, y, x): the derivative of y itself; a variable list [[x1, x2, ...]] gives the list of derivatives
# (for a list f, the list of each element's derivatives)
fn implicit_d(eq, y, x) when head(eq) === equal and not is_list(y) = implicit_d(y, eq, y, x)
fn implicit_d(f, eqs, ys, specs...) when length(specs) == 1 and is_list(specs[1]) and length(specs[1]) == 1 and is_list(specs[1][1]) =
  if is_list(f) then map(g => implicit_d(g, eqs, ys, specs[1]), f) else map(v => implicit_d(f, eqs, ys, v), specs[1][1])
fn implicit_d(f, eqs, ys, specs...) when length(specs) > 0 = {
  let es = if is_list(eqs) then eqs else [eqs]
  let vs = if is_list(ys) then ys else [ys]
  var g = f
  for s in specs {
    let t = if is_list(s) then s[1] else s
    let k = if is_list(s) then s[2] else 1
    let yd = map(simplify, calc_implicit(es, vs, t))
    for i in range(k) {
      g = simplify(d(g, t) + calc_total(map(j => d(g, vs[j])*yd[j], range(length(vs)))))
    }
  }
  g
}

# alternating_factorial(-1) = 0! - alternating_factorial(0) = 1, from a(m) + a(m - 1) = m!
rule alternating_factorial(m_) := 1 when m === -1


# --- series coefficients ---

# calc_series_coeff(s, k): the coefficient of (x - x0)^k in the series s = series_data(x, x0, cs, nmin, nmax): 0 below
# nmin, indeterminate from nmax on (the order is not known there)
fn calc_series_coeff(s, k) = {
  let cs = s[3]
  if k < s[4] then 0 else if k >= s[5] then indeterminate else if k - s[4] + 1 > length(cs) then 0 else cs[k - s[4] + 1]
}

# series_coefficient(s, k), (s, [k1, k2, ...]): the coefficient of order k of the series s (nested for series in
# several variables); series_coefficient(f, [x, x0, k]), (f, [x, x0, k], [y, y0, j], ...): the coefficient of
# (x - x0)^k in the expansion of f (an exact integer k), in each variable in turn
rule series_coefficient(s_, k_) := calc_series_coeff(s, k) when head(s) === series_data and is_integer(k)
rule series_coefficient(s_, ks_) := fold((t, k) => if head(t) === series_data then calc_series_coeff(t, k) else (if k == 0 then t else 0), s, ks) when head(s) === series_data and is_list(ks) and every(ks, is_integer)
rule series_coefficient(f_, specs__) := fold((g, sp) => {
  let s = series(g, sp[1], sp[2], sp[3])
  if head(s) === series_data then calc_series_coeff(s, sp[3]) else coefficient(normal(s), sp[1] - sp[2], sp[3])
}, f, specs) when not (head(f) === series_data) and every(specs, sp => is_list(sp) and length(sp) == 3 and is_integer(sp[3]) and not (sp[2] === inf))

# series_coefficient(f, [x, x0, n]) with a symbolic n: the general coefficient of (x - x0)^n for a sum of terms
# c x^m h(x) with h one of exp(a x), sin(a x), cos(a x), sinh(a x), cosh(a x) and (u + v x)^p (the Taylor series of
# these: DLMF 4.6, 4.15, 15.4 and the binomial series); valid for the integers n >= m
fn calc_sc_h(h, x, k) = {
  # coefficient of x^k in h (a function of x), k symbolic >= 0; null when unknown
  if head(h) === pow and h[1] === e and not free_of(h[2], x) and simplify(d(h[2], x, x)) === 0 then exp(rewrite(h[2], x -> 0))*simplify(d(h[2], x))^k/factorial(k)
  else if head(h) === pow and free_of(h[2], x) and not free_of(h[1], x) then {
    let b = h[1]
    let u = rewrite(b, x -> 0)
    let v = simplify(d(b, x))
    if not free_of(v, x) or not free_of(simplify(b - u - v*x), x) or simplify(b - u - v*x) != 0 or u === 0 then null
    else u^h[2]*(if is_integer(h[2]) and h[2] < 0 then (-1)^k*binomial(k - h[2] - 1, k) else binomial(h[2], k))*(v/u)^k
  }
  else if head(h) === exp and free_of(simplify(d(h[1], x, x)), x) and simplify(d(h[1], x, x)) === 0 then exp(rewrite(h[1], x -> 0))*simplify(d(h[1], x))^k/factorial(k)
  else if (head(h) === sin or head(h) === cos or head(h) === sinh or head(h) === cosh) and simplify(d(h[1], x, x)) === 0 and rewrite(h[1], x -> 0) === 0 then {
    let a = simplify(d(h[1], x))
    if head(h) === sin then a^k*sin(k*pi/2)/factorial(k)
    else if head(h) === cos then a^k*cos(k*pi/2)/factorial(k)
    else if head(h) === sinh then a^k*(1 - (-1)^k)/(2*factorial(k))
    else a^k*(1 + (-1)^k)/(2*factorial(k))
  }
  else calc_sc_h2(h, x, k)
}
# calc_sc_h with two more methods (Wilf, generatingfunctionology, 1994, section 2.2: the coefficient of x^n in
# G(x^q) is that of y^(n/q) in G(y) when q divides n, else 0):
# - logarithms: log(u + v x) with u > 0 is log(u) + sum_(k >= 1) -(-v/u)^k/k x^k, and log(B^p) = p log(B) when B(0) > 0
#   (B stays near B(0) > 0, so the power and the logarithm keep their principal branches);
# - substitution: h(x) = G(x^q) for q = 2, 3, 4 (G read off by x -> y^(1/q)), and h(x) = G(x^(1/2)) for an even G
#   (cos(sqrt(x)): the coefficient of x^n is that of y^(2n) in G(y)); one level only (G by calc_sc_hb)
fn calc_sc_hb(h, x, k) = {
  let r = calc_sc_h(h, x, k)
  if r === null and head(h) === log and length(h) == 1 then calc_sc_log(h[1], x, k) else r
}
fn calc_sc_hx(h, x, k) = {
  let r = calc_sc_hb(h, x, k)
  if r === null then calc_sc_sub(h, x, k) else r
}
fn calc_sc_pos0(b, x) = {
  let u = rewrite(b, x -> 0)
  is_numeric(u) and im_part(u) == 0 and u > 0
}
fn calc_sc_log(b, x, k) =
  if head(b) === pow and free_of(b[2], x) and not free_of(b[1], x) and calc_sc_pos0(b[1], x) then {
    let r = calc_sc_hx(log(b[1]), x, k)
    if r === null then null else b[2]*r
  }
  else if calc_sc_pos0(b, x) and calc_sc_lin(b - rewrite(b, x -> 0), x) !== null then {
    let u = rewrite(b, x -> 0)
    let v = calc_sc_lin(b - u, x)
    piecewise([[log(u), k == 0], [-(-v/u)^k/k, k >= 1]], 0)
  }
  else null
# factorial(u) with u not an integer combination of k (k/2 for the coefficient of G(x^2)) as gamma(u + 1)
fn calc_sc_gamma(t, k) = rewrite(t, factorial(z_) :> (if every(variables(k), v => is_integer(coefficient(z, v, 1))) then factorial(z) else gamma(together(z + 1))))
fn calc_sc_sub(h, x, k) = {
  let found = select(map(q => {
    let g = rewrite(h, x -> calc_sc_y^(1/q))
    let r = if free_of(g, x) then calc_sc_hb(g, calc_sc_y, calc_sc_j) else null
    if r === null then null else piecewise([[calc_sc_gamma(rewrite(r, calc_sc_j -> k/q), k), mod(k, q) == 0]], 0)
  }, [2, 3, 4]), r => r !== null)
  if length(found) > 0 then found[1] else {
    let g = power_expand(rewrite(h, x -> calc_sc_y^2))
    if not free_of(g, x) or simplify(g - rewrite(g, calc_sc_y -> -calc_sc_y)) !== 0 then null else {
      let r = calc_sc_hb(g, calc_sc_y, calc_sc_j)
      if r === null then null else rewrite(r, calc_sc_j -> 2*k)
    }
  }
}
# more series with a known general term, h of a x (a free of x): polylog(s, a x) =
# sum a^k k^-s x^k (k >= 1, DLMF 25.12.10); the hypergeometric series pFq(as; bs; a x) = sum prod (as)_k/prod (bs)_k
# a^k/k! x^k (DLMF 16.2.1); bessel_i(nu, a x) and bessel_j(nu, a x) for an integer nu >= 0: the term
# ((a/2)^(2 j + nu)/(j! (j + nu)!)) x^(2 j + nu), times (-1)^j for J (DLMF 10.2.2, 10.25.2), so the coefficient of
# x^k is 0 unless k - nu is even and >= 0
fn calc_sc_lin(u, x) = {
  let a = simplify(d(u, x))
  if free_of(a, x) and simplify(u - a*x) === 0 then a else null
}
fn calc_sc_h2(h, x, k) = {
  let hd = head(h)
  if hd === polylog and length(h) == 2 and free_of(h[1], x) and not (calc_sc_lin(h[2], x) === null) then {
    let a = calc_sc_lin(h[2], x)
    piecewise([[a^k*k^(-h[1]), k >= 1]], 0)
  }
  else if (hd === hypergeometric_pfq and length(h) == 3 and is_list(h[1]) and is_list(h[2])) and free_of([h[1], h[2]], x) and not (calc_sc_lin(h[3], x) === null) then {
    let a = calc_sc_lin(h[3], x)
    product(map(p => pochhammer(p, k), h[1]))/product(map(q => pochhammer(q, k), h[2]))*a^k/factorial(k)
  }
  else if hd === chebyshev_t or hd === cos then calc_sc_cheb(h, x, k)
  else if (hd === bessel_i or hd === bessel_j) and length(h) == 2 and is_integer(h[1]) and h[1] >= 0 and not (calc_sc_lin(h[2], x) === null) then {
    let a = calc_sc_lin(h[2], x)
    let nu = h[1]
    let j = (k - nu)/2
    piecewise([[(if hd === bessel_j then (-1)^j else 1)*(a/2)^k/(factorial(j)*factorial(j + nu)), mod(k - nu, 2) == 0 and k >= nu]], 0)
  }
  else null
}
fn calc_sc_term(t, x, n) = {
  let fs = calc_factors(t)
  let cs = select(fs, f => free_of(f, x))
  let xs = select(fs, f => f === x or (head(f) === pow and f[1] === x and is_integer(f[2])))
  let hs = select(fs, f => not free_of(f, x) and not some(xs, g => g === f))
  let m = calc_total(map(f => if f === x then 1 else f[2], xs))
  let c = product(cs)
  if length(hs) == 0 then null
  else if length(hs) == 1 and m >= 1 and calc_sc_bern(hs[1], x) !== null then {
    # x^m/(exp(a x) - 1) = x^(m - 1) (1/a) sum bernoulli_b(j) (a x)^j/j! (DLMF 24.2.1)
    let a = calc_sc_bern(hs[1], x)
    c*piecewise([[bernoulli_b(n - m + 1)*a^(n - m)/factorial(n - m + 1), n >= m - 1]], 0)
  }
  else if length(hs) == 2 and some(hs, h => calc_sc_geo(h, x) !== null) then calc_sc_geo_prod(c, m, hs, x, n)
  else if length(hs) > 1 then null
  else {
    let r = calc_sc_hx(hs[1], x, n - m)
    # the formulas hold for the orders n >= m; below, the coefficient is 0 (x/(x - 5) has no constant term)
    if r === null then null
    else if head(r) === piecewise and length(r) == 2 and r[2] === 0 then c*piecewise(map(pc => [pc[1], pc[2] and n >= m], r[1]), 0)
    else c*piecewise([[r, n >= m]], 0)
  }
}
# a in h = (exp(a x) - 1)^-1, or null
fn calc_sc_bern(h, x) =
  if head(h) === pow and h[2] === -1 then {
    let g = simplify(h[1] + 1)
    let u = if head(g) === exp then g[1] else if head(g) === pow and g[1] === e then g[2] else null
    if u === null then null else calc_sc_lin(u, x)
  } else null
# b in h = (1 - b x)^-1, or null
fn calc_sc_geo(h, x) =
  if head(h) === pow and h[2] === -1 and rewrite(h[1], x -> 0) === 1 then {
    let b = calc_sc_lin(simplify(1 - h[1]), x)
    if b === null or b === 0 then null else b
  } else null
# c x^m g(x)/(1 - b x): the Cauchy product, the coefficient of x^k in g/(1 - b x) is sum(g_j b^(k - j), [j, 0, k]);
# for g = exp(a x) it is b^k exp(a/b) gamma(k + 1, a/b)/k! (gamma(k + 1, z) = k! exp(-z) sum(z^j/j!, [j, 0, k]),
# DLMF 8.4.8); otherwise the sum when it has a closed form
fn calc_sc_geo_prod(c, m, hs, x, n) = {
  let gi = first(select(range(1, 2), i => calc_sc_geo(hs[i], x) !== null), null)
  let b = calc_sc_geo(hs[gi], x)
  let g = hs[3 - gi]
  let k = n - m
  let ea = if head(g) === exp then calc_sc_lin(g[1], x) else if head(g) === pow and g[1] === e then calc_sc_lin(g[2], x) else null
  let v = if ea !== null then b^k*exp(ea/b)*gamma(k + 1, ea/b)/factorial(k) else {
    let cj = calc_sc_hx(g, x, calc_sc_k)
    let s = if cj === null then null else sum(cj*b^(k - calc_sc_k), [calc_sc_k, 0, k])
    if s === null or not free_of(s, sum) then null else s
  }
  if v === null then null else c*piecewise([[v, n >= m]], 0)
}
# chebyshev_t(k, a x): T_k(x) = cos(k pi/2) cos(k asin(x)) + sin(k pi/2) sin(k asin(x)) with cos(k asin x) =
# 2F1(-k/2, k/2; 1/2; x^2) and sin(k asin x) = k x 2F1((1 - k)/2, (1 + k)/2; 3/2; x^2) (DLMF 15.4.12, 15.4.16),
# for every k
fn calc_sc_cheb(h, x, n) = {
  # chebyshev_t(k, a x), or cos(k acos(a x)) (its value for a k that is not an integer)
  let ac = if head(h) === cos then unique(cases([h[1]], acos(u_) :> u, inf)) else []
  let kc = if length(ac) == 1 then simplify(h[1]/acos(ac[1])) else null
  let ch = head(h) === chebyshev_t and length(h) == 2 and free_of(h[1], x)
  let a = if ch then calc_sc_lin(h[2], x) else if kc !== null and free_of(kc, x) then calc_sc_lin(ac[1], x) else null
  if a === null then null else {
    let k = if ch then h[1] else kc
    let ev = cos(k*pi/2)*pochhammer(-k/2, n/2)*pochhammer(k/2, n/2)/(pochhammer(1/2, n/2)*factorial(n/2))
    let od = k*sin(k*pi/2)*pochhammer((1 - k)/2, (n - 1)/2)*pochhammer((1 + k)/2, (n - 1)/2)/(pochhammer(3/2, (n - 1)/2)*factorial((n - 1)/2))
    piecewise([[a^n*ev, mod(n, 2) == 0 and n >= 0], [a^n*od, mod(n, 2) == 1 and n >= 0]], 0)
  }
}
# a rational function: on its partial fractions over the complex numbers (calc_hb_pf), the
# coefficient of x^n in (x - z)^-k is (-1)^k binomial(n + k - 1, k - 1) z^(-n - k) (n >= 0, the binomial series),
# and the polynomial part adds its coefficients at the orders 0..d: piecewise in n, the orders up to d by value
fn calc_sc_rat(f, x, n) = {
  let pf = calc_hb_pf(f, x)
  if pf === null or length(pf[2]) == 0 then null
  else {
    let gen = calc_total(map(p => p[3]*(-1)^p[2]*binomial(n + p[2] - 1, p[2] - 1)*p[1]^(-n - p[2]), pf[2]))
    let d = if pf[1] === 0 then -1 else degree(pf[1], x)
    let low = map(j => [simplify(coefficient(pf[1], x, j) + rewrite(gen, n -> j)), n == j], range(0, d))
    let pieces = select(low, pc => not (pc[1] === 0))
    piecewise(join(pieces, [[gen, if d < 0 then n >= 0 else n > d]]), 0)
  }
}
fn calc_sc_sym(f, x, n) = if head(f) === piecewise and length(f) == 2 and free_of(map(pc => pc[2], f[1]), x) then {
    let vs = map(pc => calc_sc_sym(pc[1], x, n), f[1])
    let dflt = if f[2] === 0 then 0 else calc_sc_sym(f[2], x, n)
    let pcs = map(j => [vs[j], f[1][j][2]], range(1, length(vs)))
    if some(vs, v => v === null) or dflt === null then null else piecewise(pcs, dflt)
  } else if free_of(f, x) then piecewise([[f, n == 0]], 0) else calc_sc_sym1(f, x, n)
fn calc_sc_sym1(f, x, n) = {
  let r = together(f)
  # a polynomial: its coefficients by value
  if is_polynomial_expression(f, x) then {
    let pe = expand(f)
    let pcs = select(map(j => [coefficient(pe, x, j), n == j], range(0, degree(pe, x))), pc => not (pc[1] === 0))
    if length(pcs) == 0 then 0 else piecewise(pcs, 0)
  }
  else if is_polynomial_expression(numerator(r), x) and is_polynomial_expression(denominator(r), x) and not free_of(denominator(r), x) then calc_sc_rat(f, x, n)
  else {
    let ts = calc_terms(expand(f))
    let rs = map(t => calc_sc_term(t, x, n), ts)
    if some(rs, r => r === null) then null else calc_total(rs)
  }
}
rule series_coefficient(f_, [x_, x0_, n_], options(assumptions -> a_)) := simplify(calc_sc_flat(simplify(assuming(a, refine(calc_sc_sym(if x0 === 0 then f else rewrite(f, x -> x + x0), x, n))))), element(n, integers) and a) when is_symbol(x) and is_symbol(n) and is_numeric(x0) and not (x0 === inf) and not (calc_sc_sym(if x0 === 0 then f else rewrite(f, x -> x + x0), x, n) === null)
# calc_sc_tidy(p): nested piecewise values with the default 0 merged into one piecewise, pieces of value 0 dropped
fn calc_sc_tidy(p) = calc_sc_tidy(p, true)
# values and conditions simplified piece by piece; a condition whose simplified form only reorders its conjuncts
# keeps the order in which it was built (the conditions of the first variable first)
fn calc_sc_tidy(p, asm) = {
  let f = calc_sc_flat(calc_sc_ev(p))
  if not is_atom(f) and head(f) === piecewise and length(f) == 2 and f[2] === 0 then {
    let pcs = map(pc => [simplify(pc[1], asm), calc_sc_cond(pc[2], asm)], f[1])
    let nz = select(pcs, pc => not (pc[1] === 0) and not (pc[2] === false))
    if length(nz) == 0 then 0 else piecewise(nz, 0)
  } else simplify(f, asm)
}
# z evaluated once more (the parts of a held piecewise, built from map(...), come back unevaluated)
fn calc_sc_id(z) = z
# p with the pieces of its (held) piecewise parts evaluated, the conditions in the order they were built
fn calc_sc_ev(p) = if is_atom(p) then p
  else if head(p) === piecewise and length(p) == 2 then {
    let pcs = map(pc => [calc_sc_ev(pc[1]), pc[2]], calc_sc_id(p[1]))
    let dflt = calc_sc_ev(calc_sc_id(p[2]))
    piecewise(pcs, dflt)
  }
  else if head(p) === mul then apply(mul, map(calc_sc_ev, apply(list, p)))
  else p
fn calc_sc_cond(c, asm) = {
  let c2 = simplify(c, asm)
  if not is_atom(c) and not is_atom(c2) and head(c) === `and` and head(c2) === `and` and sort(apply(list, c)) === sort(apply(list, c2)) then c else c2
}
fn calc_sc_flat(p) = if not is_atom(p) and head(p) === piecewise and length(p) == 2 and p[2] === 0 then {
    let ps = flatten(map(pc => {
      let v = calc_sc_pull(calc_sc_flat(pc[1]))
      if not is_atom(v) and head(v) === piecewise and length(v) == 2 and v[2] === 0 then map(qc => [qc[1], pc[2] and qc[2]], v[1]) else [[v, pc[2]]]
    }, p[1]), 1)
    let nz = select(ps, pc => not (pc[1] === 0))
    if length(nz) == 0 then 0 else piecewise(nz, 0)
  }
  else if not is_atom(p) and head(p) === mul then calc_sc_pull(apply(mul, map(calc_sc_flat, apply(list, p))))
  else p
# c piecewise([[v1, c1], ...], 0) as piecewise([[c v1, c1], ...], 0) (one such factor)
fn calc_sc_pull(v) = if is_atom(v) or not (head(v) === mul) then v else {
    let pws = select(apply(list, v), t => not is_atom(t) and head(t) === piecewise and length(t) == 2 and t[2] === 0)
    if length(pws) != 1 then v else {
      let c = v/pws[1]
      let pcs = map(pc => [c*pc[1], pc[2]], pws[1][1])
      piecewise(pcs, 0)
    }
  }
rule series_coefficient(f_, [x_, x0_, n_]) := calc_sc_tidy(calc_sc_sym(if x0 === 0 then f else rewrite(f, x -> x + x0), x, n), element(n, integers)) when is_symbol(x) and is_symbol(n) and is_numeric(x0) and not (x0 === inf) and not (calc_sc_sym(if x0 === 0 then f else rewrite(f, x -> x + x0), x, n) === null)
# exp(r) with r rational in x and analytic at 0: f = exp(r) satisfies Q f' = P f for r' = P/Q (polynomials), so the
# coefficients c_j of f satisfy sum_i q_i (j + 1 - i) c_(j+1-i) = sum_i p_i c_(j-i) at every order j >= 0: with
# D = max(deg Q - 1, deg P) the recurrence sum_(o=0..D+1) (q_(D+1-o) (n + o) - p_(D-o)) y(n + o) = 0 of order D + 1, whose
# leading coefficient q_0 (n + D + 1) is not 0 (Q(0) != 0), with the initial values c_0 ... c_D: the holonomic description
# of f (Stanley, Differentiably finite power series, European J. Combin. 1 (1980) 175-188) as a difference_root. When r is
# even, f = G(x^2) and the coefficient of x^n is that of G at n/2 for even n, 0 for odd n
fn calc_sc_exparg(f) = if is_atom(f) then null else if head(f) === pow and f[1] === e then f[2] else if head(f) === exp then f[1] else null
fn calc_sc_exprat(f, x, n) = {
  let r0 = calc_sc_exparg(f)
  if r0 === null or free_of(r0, x) then null else {
    let r = together(r0)
    if not (is_polynomial(numerator(r), x) and is_polynomial(denominator(r), x)) or rewrite(denominator(r), x -> 0) == 0 then null else {
      let even = together(r - rewrite(r, x -> -x)) === 0
      let v = if even then calc_sc_ht else x
      let g = if even then together(rewrite(r, x -> calc_sc_ht^(1/2))) else r
      let dg = together(d(g, v))
      let p = coefficient_list(expand(numerator(dg)), v)
      let q = coefficient_list(expand(denominator(dg)), v)
      let cf = (l, i) => if i < 0 or i >= length(l) then 0 else l[i + 1]
      let dd = max(length(q) - 2, length(p) - 1)
      let eq = calc_total(map(o => expand(cf(q, dd + 1 - o)*(FormalN + o) - cf(p, dd - o))*FormalY(FormalN + o), range(0, dd + 1))) == 0
      let ivs = map(j => FormalY(j) == series_coefficient(exp(g), [v, 0, j]), range(0, dd))
      let dr = cb_lambda([FormalY, FormalN], join([eq], ivs))
      if even then piecewise([[difference_root(dr)(n/2), mod(n, 2) == 0 and n >= 0]], 0) else piecewise([[difference_root(dr)(n), n >= 0]], 0)
    }
  }
}
rule series_coefficient(f_, [x_, x0_, n_]) := calc_sc_exprat(f, x, n) when is_symbol(x) and is_symbol(n) and x0 === 0 and calc_sc_sym(f, x, n) === null and not (calc_sc_exprat(f, x, n) === null)
# method: the general term derived here is the same for every method; the option is accepted and has no effect
rule series_coefficient(f_, [x_, x0_, n_], options(method -> mm_)) := series_coefficient(f, [x, x0, n]) when is_symbol(n)
# several variables in turn, an order symbolic: the coefficient in the first, then in the others (its conditions are
# free of the later variables)
fn calc_sc_spec(sp) = is_list(sp) and length(sp) == 3 and is_symbol(sp[1]) and is_numeric(sp[2]) and not (sp[2] === inf) and (is_symbol(sp[3]) or is_integer(sp[3]))
fn calc_sc_multi(f, sps) = {
  let s = fold((g, sp) => if g === null then null else {
    let r = series_coefficient(g, sp)
    if free_of(r, series_coefficient) then r else null
  }, f, sps)
  if s === null then calc_sc_separable(f, sps) else s
}
# a sum of products of functions of one variable each: exp of a sum split into a product, sin, cos, sinh, cosh of an
# argument in several of the variables written with exponentials (identities); then each term's coefficient is the
# product of the one-variable coefficients (the Cauchy product of series in independent variables), the piecewise
# factors joined into one piecewise
fn calc_sc_separable(f, sps) = {
  let vs = map(sp => sp[1], sps)
  let multi = u => length(select(vs, v => not free_of(u, v))) > 1
  let g0 = rewrite(f, [sin(u_) :> (if multi(u) then (exp(im*u) - exp(-im*u))/(2*im) else sin(u)),
    cos(u_) :> (if multi(u) then (exp(im*u) + exp(-im*u))/2 else cos(u)),
    sinh(u_) :> (if multi(u) then (exp(u) - exp(-u))/2 else sinh(u)),
    cosh(u_) :> (if multi(u) then (exp(u) + exp(-u))/2 else cosh(u))])
  let terms = calc_terms(expand(g0))
  # the factors of a term, an exponential of a sum taken apart (exp(x) exp(y^2) would be joined again as a product)
  let pieces = u => if not is_atom(u) and head(u) === pow and u[1] === e and multi(u) then map(exp, calc_terms(expand(u[2]))) else [u]
  let split = t => {
    let fs = flatten(map(pieces, calc_factors(t)), 1)
    if some(fs, multi) then null else map(v => fold((a, b) => a*b, 1, select(fs, u => not free_of(u, v))), vs)
  }
  let parts = map(split, terms)
  if some(parts, p => p === null) then null else {
    let one = (t, p) => {
      let c = fold((a, b) => a*b, 1, select(flatten(map(pieces, calc_factors(t)), 1), u => every(vs, v => free_of(u, v))))
      let rs = map(i => series_coefficient(p[i], sps[i]), range(length(vs)))
      if some(rs, r => not free_of(r, series_coefficient)) or some(vs, v => not free_of(c, v)) then null else piecewise_expand(c*fold((a, b) => a*b, 1, rs))
    }
    let ts = map(i => one(terms[i], parts[i]), range(length(terms)))
    if some(ts, r => r === null) then null else calc_total(ts)
  }
}
rule series_coefficient(f_, specs__) := calc_sc_tidy(calc_sc_multi(f, specs)) when not (head(f) === series_data) and length(specs) >= 2 and every(specs, calc_sc_spec) and some(specs, sp => is_symbol(sp[3])) and calc_sc_multi(f, specs) !== null

# --- polynomial structure: factor_list, factor_terms, exponent, collect, cyclotomic, polynomial_reduce,
# polynomial_mod, partial_fractions, is_polynomial_expression, is_possible_zero ---

# calc_terms(e), calc_factors(e): the summands of e, the factors of e (a one-element list when e is not a sum, a
# product)
fn calc_terms(e) = if head(e) === add then apply(list, e) else [e]
fn calc_factors(e) = if head(e) === mul then apply(list, e) else [e]

# calc_num_part(t): the product of the numeric factors of the term t; calc_xexp(t, x): the exponent of x in t
fn calc_num_part(t) = product(select(calc_factors(t), is_number))
fn calc_xexp(t, x) = calc_total(map(f => if f === x then 1 else if head(f) === pow and f[1] === x then f[2] else 0, calc_factors(t)))

# factor_list(p): [[c, 1], [f1, e1], [f2, e2], ...], the numeric factor c and the irreducible factors fi with their
# multiplicities ei of factor(p); the factors of the denominator of a rational function have negative multiplicities
# to_rules(cond): the equations x == v of a condition (as reduce writes it) as rules: a conjunction gives one list of
# rules, a disjunction (after logical_expand) a list of them, one per case (no sequence is spliced)
fn calc_rules_conj(c) =
  if not is_atom(c) and head(c) === `and` then flatten(map(calc_rules_conj, apply(list, c)))
  else if not is_atom(c) and head(c) === equal and length(c) == 2 then [c[1] -> c[2]]
  else []
rule to_rules(e_) := {
  let d = logical_expand(e)
  if not is_atom(d) and head(d) === `or` then map(calc_rules_conj, apply(list, d)) else calc_rules_conj(d)
} when not is_atom(e) and (head(e) === equal or head(e) === `and` or head(e) === `or`)

# over a finite field the constant factor is a field element (a constant finite_field_element is a constant)
fn calc_is_constant(f) = is_number(f) or (not is_atom(f) and head(f) === finite_field_element)
fn calc_factor_pairs(p) = {
  let fs = calc_factors(factor(p))
  let pairs = map(f => if head(f) === pow and is_integer(f[2]) then [f[1], f[2]] else [f, 1], fs)
  [product(map(q => q[1]^q[2], select(pairs, q => calc_is_constant(q[1])))), select(pairs, q => not calc_is_constant(q[1]))]
}
fn calc_field_one(p) = {
  let es = cases([p], finite_field_element(_, _), inf)
  if length(es) == 0 then 1 else es[1]/es[1]
}
fn factor_list(p) when not is_list(p) = {
  let r = together(p)
  let a = calc_factor_pairs(numerator(r))
  let b = calc_factor_pairs(denominator(r))
  let c = a[1]/b[1]
  join([[if is_number(c) then c*calc_field_one(p) else c, 1]], sort(a[2]), map(q => [q[1], -q[2]], sort(b[2])))
}

# factor_terms(p): the numerical content of p pulled out (c (p/c) with c the gcd of the numeric coefficients);
# factor_terms(p, x), (p, [x1, ...]): also the factors free of the variables (the polynomial gcd of the
# coefficients in x, then in the next variable, ...); element-wise on lists
fn calc_content(p) = {
  let ts = calc_terms(expand(p))
  let cs = map(calc_num_part, ts)
  if length(cs) > 0 and every(cs, is_integer) then apply(gcd, cs)
  else if length(cs) > 0 and every(cs, calc_is_gaussian) and some(cs, c => not is_real(c)) then calc_gauss_content(p, cs)
  else 1
}
# Gaussian integers: the gcd by Euclid's algorithm with the nearest Gaussian quotient (the norm decreases), up to a
# unit; the content of a polynomial with such coefficients is that gcd times the unit that puts the quotient of the
# leading coefficient (the highest power of the first variable) in the quadrant re > 0, im >= 0 (5 im x^2 + 20 im x
# + 10 is 5 im (x^2 + 4 x - 2 im))
fn calc_is_gaussian(c) = is_number(c) and is_integer(re(c)) and is_integer(im_part(c))
fn calc_ggcd(a, b) = if b == 0 then a else calc_ggcd(b, expand(a - b*(round(re(a/b)) + im*round(im_part(a/b)))))
fn calc_gauss_content(p, cs) = {
  let g = fold(calc_ggcd, 0, cs)
  let vs = variables(p)
  let lc = if length(vs) == 0 then g else calc_num_part(last(calc_terms(expand(coefficient(p, vs[1], exponent(p, vs[1]))))))
  let us = select([1, im, -1, -im], w => re(lc/(g*w)) > 0 and im_part(lc/(g*w)) >= 0)
  if length(us) == 0 then g else g*us[1]
}
# with variables x1, x2, ...: each factor so far is split into its part free of x1 (the gcd of its coefficients in
# x1) and the rest, then each of those by x2, ...; a part is one expanded polynomial, not factored further, its
# numerical content joining the content outside: factor_terms(p, x) is 2 (y + a y) (-3 + 2 a y + x^2), with [x, y]
# 2 (1 + a) y (-3 + 2 a y + x^2)
fn calc_ft_split(b, v) = {
  let g = fold((a, q) => polynomial_gcd(a, q), 0, coefficient_list(b, v))
  if free_of(b, v) or g === 0 or is_number(g) then [b] else [g, cancel(b/g)]
}
fn calc_factor_terms(p, vs) = {
  var c = calc_content(p)
  var blocks = [expand(p/c)]
  for v in vs {
    blocks = flat_map(b => calc_ft_split(b, v), blocks)
  }
  let ks = map(calc_content, blocks)
  c = c*product(ks)
  let bs = map(i => expand(blocks[i]/ks[i]), range(length(blocks)))
  if length(bs) == 1 and c === 1 then p else product(join([c], bs))
}
# the same modulo an integer m (factor_terms(p, modulus: m)): the coefficients reduced, then the leading coefficient
# pulled out when it is invertible (2 x^2 + 2 modulo 3 is 2 (x^2 + 1))
fn calc_factor_terms_mod(p, m) = {
  let q = polynomial_mod(p, m)
  let vs = variables(q)
  if length(vs) == 0 then q else {
    let lc = calc_num_part(coefficient(q, vs[1], degree(q, vs[1])))
    if not is_integer(lc) or lc == 1 or gcd(lc, m) != 1 then q
    else product([lc, polynomial_mod(expand(q*power_mod(lc, -1, m)), m)])
  }
}
fn factor_terms(p; modulus = 0, trig = false) =
  if trig === true then factor_terms(trig_reduce(p), modulus: modulus)
  else if modulus != 0 and is_integer(modulus) then (if is_list(p) then map(q => calc_factor_terms_mod(q, modulus), p) else calc_factor_terms_mod(p, modulus))
  else if is_list(p) then map(factor_terms, p) else if calc_ft_structural(p) then apply(head(p), map(factor_terms, apply(list, p))) else calc_factor_terms(p, [])
# relations and logical connectives map over their parts
fn calc_ft_structural(p) = not is_atom(p) and member_of([less, equal, greater, less_equal, greater_equal, unequal, head(cb_p and cb_q), head(cb_p or cb_q), head(not cb_p)], head(p))
fn factor_terms(p, v) = if is_list(p) then map(q => factor_terms(q, v), p) else calc_factor_terms(p, if is_list(v) then v else [v])

# exponent(e, x), (e, x, h): the largest power of x in the expanded e (h(all powers) for another function h, such
# as min or list; -inf for e = 0)
# (e, x, modulus: m): of e with its coefficients reduced modulo m; (e, x, trig: true): of e with tan, cot, sec and
# csc written by sin and cos (tan(x) has exponent -1 in cos(x))
fn calc_exponents(e, x) = sort(unique(map(t => calc_xexp(t, x), calc_terms(expand(e)))))
fn calc_sin_cos(e) = rewrite(e, [tan(u_) -> sin(u)/cos(u), cot(u_) -> cos(u)/sin(u), sec(u_) -> 1/cos(u), csc(u_) -> 1/sin(u)])
fn calc_exponent_form(e, modulus, trig) = {
  let f = if trig === true then calc_sin_cos(e) else e
  if is_integer(modulus) and modulus != 0 then polynomial_mod(expand(f), modulus) else f
}
fn exponent(e, x; modulus = 0, trig = false) = {
  let f = calc_exponent_form(e, modulus, trig)
  if f === 0 then -inf else apply(max, calc_exponents(f, x))
}
fn exponent(e, x, h) = if e === 0 then -inf else apply(h, calc_exponents(e, x))

# collect(e, x), (e, x, h), (e, [x1, x2, ...]): e expanded and its terms gathered by powers of x, the coefficient of
# each power (h applied to it) in front; several variables recursively in order
fn calc_collect(e, xs, h) = {
  if length(xs) == 0 then h(e) else {
    let x = xs[1]
    let ts = calc_terms(expand(e))
    let ks = sort(unique(map(t => calc_xexp(t, x), ts)))
    calc_total(map(k => calc_collect(calc_total(map(t => t/x^k, select(ts, t => calc_xexp(t, x) === k))), rest(xs), h)*x^k, ks))
  }
}
# (e, x, modulus: m): e expanded with its coefficients reduced modulo m, then collected
# x a pattern (_: Head[cos]): every distinct subexpression of e it matches is a variable, in order of appearance
fn calc_collect_pat(x) = member([any, typed, condition, alternatives, seq1, seq0], head(x))
fn calc_collect_vars(e, x) = if is_list(x) then x else if calc_collect_pat(x) then unique(cases(expand(e), x, inf)) else [x]
fn collect(e, x; modulus = 0) =
  if is_list(e) then map(t => collect(t, x, modulus: modulus), e)
  else {
    let f = if is_integer(modulus) and modulus != 0 then polynomial_mod(expand(e), modulus) else e
    calc_collect(f, calc_collect_vars(f, x), t => t)
  }
fn collect(e, x, h) = if is_list(e) then map(t => collect(t, x, h), e) else calc_collect(e, calc_collect_vars(e, x), h)

# cyclotomic(k, x): the k-th cyclotomic polynomial, the product of (x^d - 1)^moebius_mu(k/d) over the divisors d of k
fn calc_cyclotomic(k, x) = expand(cancel(product(map(dd => (x^dd - 1)^moebius_mu(k/dd), divisors(k)))))
fn cyclotomic(k, x) when is_integer(k) and k >= 1 = if is_symbol(x) then calc_cyclotomic(k, x) else rewrite(calc_cyclotomic(k, calc_cyclotomic_var), calc_cyclotomic_var -> x)
fn cyclotomic(k, x) when is_integer(k) and k == 0 = 1

# polynomial_mod(p, m): p with its numeric coefficients reduced modulo the integer m, or the remainder of p on
# division by the polynomial m (in its first variable); polynomial_mod(p, [m1, m2, ...]): each modulus in turn
fn calc_coeff_mod(p, m) = calc_total(map(t => {
  let c = calc_num_part(t)
  let r = if is_integer(c) then mod(c, m) else if is_rational(c) and gcd(denominator(c), m) == 1 then mod(numerator(c)*power_mod(denominator(c), -1, m), m) else c
  # the zero polynomial is its own reduction (t/c would divide by zero)
  if c === 0 then 0 else r*(t/c)
}, calc_terms(expand(p))))
# coefficient_domain: integers: a polynomial modulus divides only where the quotient has integer coefficients (x^2
# modulo 2 x - 1 stays x^2)
fn polynomial_mod(p, m; modulus = 0, coefficient_domain = rationals) = {
  if not (coefficient_domain === rationals or coefficient_domain === integers) then failure(argument, polynomial_mod, "the coefficient domain is rationals or integers")
  else if is_list(m) then fold((a, b) => polynomial_mod(a, b, modulus: modulus, coefficient_domain: coefficient_domain), p, m)
  else if coefficient_domain === integers and not is_integer(m) and length(variables(m)) > 0 then polynomial_reduce(p, [m], reverse(union(variables(p), variables(m))), coefficient_domain: integers)[2]
  else if is_integer(m) then calc_coeff_mod(p, m)
  # modulus: a prime: the remainder in F_prime[x] of the polynomial in one variable
  else if is_integer(modulus) and modulus > 1 then {
    let vs = union(variables(p), variables(m))
    if length(vs) == 1 then polynomial_remainder(p, m, vs[1], modulus: modulus) else failure(argument, polynomial_mod, "with modulus: p the polynomials must have one variable")
  }
  else {
    let vs = variables(m)
    let common = select(variables(p), v => count(vs, v) > 0)
    let all = union(variables(p), vs)
    # several variables: the remainder of the multivariate division (a polynomial: x^2 y mod x y - 1 is x, not 1/y),
    # in the lexicographic order with the later variables larger (x before a in a x - 1); one variable: the univariate remainder
    if length(vs) == 0 then p
    else if length(all) > 1 then polynomial_reduce(p, [m], reverse(all))[2]
    else expand(polynomial_remainder(p, m, if length(common) > 0 then common[1] else vs[1]))
  }
}

# partial_fractions(f, x): the partial fraction decomposition of the rational function f over the complex numbers
# (the polynomial part plus residue/(x - a) for each simple root a of the denominator; apart's rational form when
# the denominator has repeated roots or roots solve cannot give); extension: reals keeps irreducible real factors
fn calc_pf_complex(f, x) = {
  let r = together(f)
  let num = numerator(r)
  let den = denominator(r)
  let dd = d(den, x)
  let sq = degree(polynomial_gcd(den, dd), x) == 0
  let sols = if sq then solve(den == 0, x) else []
  if not sq or not is_list(sols) or length(sols) != degree(den, x) then calc_pf_dist(apart(f, x)) else {
    let q = polynomial_quotient(num, den, x)
    let rm = polynomial_remainder(num, den, x)
    q + calc_total(map(s => {
      let a = rewrite(x, s)
      simplify(rewrite(rm, s)/rewrite(dd, s))/(x - a)
    }, sols))
  }
}
# partial_fractions writes apart's fractions with the numerical factor in the numerator: (-2/13 + (5/13) x)/(4 + x^2)
fn calc_pf_dist1(t) = {
  let d = denominator(t)
  let k = if not is_atom(d) and head(d) === mul and is_number(d[1]) then d[1] else 1
  if d === 1 then t else expand(numerator(t)/k)/(d/k)
}
fn calc_pf_dist(e) = if not is_atom(e) and head(e) === add then calc_total(map(calc_pf_dist1, apply(list, e))) else calc_pf_dist1(e)
fn partial_fractions(f, x; extension = automatic) = if extension === reals then calc_pf_dist(apart(f, x)) else calc_pf_complex(f, x)

# polynomial_reduce(p, [g1, ..., gk], [x1, ..., xm]): [[q1, ..., qk], r] with p = q1 g1 + ... + qk gk + r and no term
# of r divisible by a leading term of the gi, by the multivariate division algorithm in the lexicographic order of
# the variables (Cox, Little and O'Shea, Ideals, Varieties, and Algorithms, 2.3)
fn calc_expvec(t, xs) = map(x => calc_xexp(t, x), xs)
fn calc_lex_greater(a, b) = {
  var res = null
  for i in range(length(a)) {
    if res === null and a[i] != b[i] then res = a[i] > b[i]
  }
  res === true
}
fn calc_lead(p, xs) = fold((best, t) => if best === null or calc_lex_greater(calc_expvec(t, xs), calc_expvec(best, xs)) then t else best, null, calc_terms(expand(p)))
# the same in a monomial order of groebner_basis: lexicographic, degree_lexicographic, degree_reverse_lexicographic
# (total degree first; ties by lex, or by the reverse of the last variable's exponent)
fn calc_order_greater(a, b, o) =
  if o === lexicographic then calc_lex_greater(a, b)
  else if total(a) != total(b) then total(a) > total(b)
  else if o === degree_lexicographic then calc_lex_greater(a, b)
  else calc_lex_greater(reverse(b), reverse(a))
fn calc_lead_in(p, xs, o) = if o === lexicographic then calc_lead(p, xs) else fold((best, t) => if best === null or calc_order_greater(calc_expvec(t, xs), calc_expvec(best, xs), o) then t else best, null, calc_terms(expand(p)))
fn calc_divides(a, b) = every(range(length(a)), i => a[i] <= b[i])
# options: monomial_order (lexicographic, degree_lexicographic, degree_reverse_lexicographic) and
# coefficient_domain: rationals and rational_functions (the symbols other than xs are in the coefficients either
# way) or integers (a term is divided only when the quotient has integer coefficients in every symbol, so the qi
# are integer polynomials when p and the gi are)
fn polynomial_reduce(p, gs, xs; monomial_order = lexicographic, coefficient_domain = rationals) =
  if not (coefficient_domain === rationals or coefficient_domain === rational_functions or coefficient_domain === integers) then failure(argument, polynomial_reduce, "the coefficient domain is rationals, rational_functions or integers")
  else if not (monomial_order === lexicographic or monomial_order === degree_lexicographic or monomial_order === degree_reverse_lexicographic) then failure(argument, polynomial_reduce, "unknown monomial order")
  else calc_preduce(p, gs, xs, monomial_order, coefficient_domain === integers)
fn calc_preduce(p, gs, xs, o, over_z) = {
  let g = if is_list(gs) then gs else [gs]
  let vs = if is_list(xs) then xs else [xs]
  var qs = constant_array(0, length(g))
  var r = 0
  var h = expand(p)
  var steps = 0
  while not (h === 0) and steps < 10000 {
    steps = steps + 1
    let lt = calc_lead_in(h, vs, o)
    let ev = calc_expvec(lt, vs)
    var done = false
    for i in range(length(g)) {
      if not done then {
        let lg = calc_lead_in(g[i], vs, o)
        if calc_divides(calc_expvec(lg, vs), ev) and (not over_z or denominator(cancel(lt/lg)) === 1) then {
          let m = cancel(lt/lg)
          qs = replace_part(qs, i -> expand(qs[i] + m))
          h = expand(h - m*g[i])
          done = true
        }
      }
    }
    if not done then {
      r = r + lt
      h = expand(h - lt)
    }
  }
  [qs, r]
}

# is_polynomial_expression(e, x), (e, [x1, ...]), (e, xs, test): whether e is built from the variables and from
# expressions free of them (each passing test) by sums, products and non-negative integer powers
fn calc_poly_expr(e, xs, test) = {
  if some(xs, x => e === x) then true
  else if every(xs, x => free_of(e, x)) then (test === automatic or test(e) === true)
  else if head(e) === add or head(e) === mul then every(apply(list, e), t => calc_poly_expr(t, xs, test))
  else if head(e) === pow and is_integer(e[2]) and e[2] >= 0 then calc_poly_expr(e[1], xs, test)
  else false
}
fn is_polynomial_expression(e, x) = calc_poly_expr(e, if is_list(x) then x else [x], automatic)
fn is_polynomial_expression(e, x, test) = calc_poly_expr(e, if is_list(x) then x else [x], test)

# is_polynomial(e, x), (e, [x1, ...]): whether e is a polynomial in the variables: built by sums, products and
# non-negative integer powers from the variables and from coefficients that contain no symbol of the variables
# (so sec(x) is no coefficient of cos(x)); a power b^p is the power (b^q)^(p/q) of a variable b^q when p/q is a
# non-negative integer (x^(3/2) is the cube of sqrt(x)); is_polynomial(e) takes the variables of e
fn sr_poly_power(e, xs) = {
  let b = if head(e) === pow then e[1] else e
  let p = if head(e) === pow then e[2] else 1
  some(xs, x => not is_atom(x) and head(x) === pow and x[1] === b and is_rational(x[2]) and is_rational(p) and is_integer(p/x[2]) and p/x[2] >= 0)
}
fn sr_is_poly(e, xs, syms) = {
  if some(xs, x => e === x) then true
  else if every(syms, s => free_of(e, s)) then true
  else if sr_poly_power(e, xs) then true
  else if head(e) === add or head(e) === mul then every(apply(list, e), t => sr_is_poly(t, xs, syms))
  else if head(e) === pow and is_integer(e[2]) and e[2] >= 0 then sr_is_poly(e[1], xs, syms)
  else false
}
fn is_polynomial(e, x) = {
  let xs = if is_list(x) then x else [x]
  sr_is_poly(e, xs, unique(flat_map(calc_syms, xs)))
}
fn is_polynomial(e) = is_polynomial(e, variables(e))

# solve_always(eqs, vars): the values of the other symbols for which the polynomial (or rational) equations hold
# for every value of the variables: every coefficient of the numerator of lhs - rhs, as a polynomial in the
# variables, vanishes; solved by solve for the symbols of those coefficients (for the first of them in the canonical
# order when there are more symbols than equations)
fn sr_always_parts(eq, xs) = {
  let ex = if not is_atom(eq) and head(eq) === equal then eq[1] - eq[2] else eq
  let num = numerator(together(ex))
  if is_polynomial_expression(num, xs) then map(r => r[2], coefficient_rules(expand(num), xs)) else null
}
fn sr_solve_always(eqs, x) = {
  let xs = if is_list(x) then x else [x]
  let es = if is_list(eqs) then eqs else [eqs]
  let parts = map(q => sr_always_parts(q, xs), es)
  if some(parts, p => p === null) then null
  else {
    let cs = select(catenate(parts), c => not (c === 0))
    let unknowns = sort(select(unique(flat_map(calc_syms, cs)), s => not member(xs, s)))
    let eqs2 = map(c => c == 0, cs)
    # more symbols than coefficient equations: the first ones in the canonical order are solved for, in terms of
    # the others, when that system has solutions
    let first = if length(unknowns) > length(cs) then solve(eqs2, take(unknowns, length(cs))) else []
    if length(cs) == 0 then [[]]
    else if length(unknowns) == 0 then (if every(cs, c => is_possible_zero(c)) then [[]] else [])
    else if is_list(first) and length(first) >= 1 then first
    else solve(eqs2, unknowns)
  }
}
fn solve_always(eqs, x) when sr_solve_always(eqs, x) !== null = sr_solve_always(eqs, x)

# --- compose_series, inverse_series ---
# Power series as series_data(x, x0, [c_n0, ...], n0, n1) (the sum of c_k (x - x0)^k for n0 <= k < n1, plus
# O((x - x0)^n1)); a sum of terms and an O term stands for the series it truncates. The composition f(g) is the sum of
# the terms of f at g - x0 in the series arithmetic, which carries the orders (Knuth, The art of computer programming
# 2, 4.7); the reversion solves y = s(x) for x by the fixed-point iteration x = (u - (b_2 x^2 + ...))/b_1, one more
# correct coefficient a step (Knuth, 4.7, algorithm L in its simplest form; Henrici, Applied and computational complex
# analysis 1, 1.9), after (s/b_v)^(1/v) for a leading term b_v (x - x0)^v with v > 1 (a Puiseux series in
# (y - y0)^(1/v)).

# sr_order_of(t): [variable, point, order] of an O term O((x - a)^k) or O(x - a)^k, else null
fn sr_order_of(t) = {
  let k = if head(t) === pow and not is_atom(t[1]) and head(t[1]) === O then t[2] else 1
  let o = if head(t) === pow and not is_atom(t[1]) and head(t[1]) === O then t[1] else t
  if is_atom(o) or not (head(o) === O) then null
  else {
    let u = o[1]
    let bas = if not is_atom(u) and head(u) === pow then u[1] else u
    let kk = k*(if not is_atom(u) and head(u) === pow then u[2] else 1)
    let vs = calc_syms(bas)
    if length(vs) != 1 or not is_integer(kk) then null
    else {
      let x = vs[1]
      let a = x - bas
      if free_of(a, x) then [x, a, kk] else null
    }
  }
}
# sr_series(s): s as series_data, or null
fn sr_series(s) =
  if not is_atom(s) and head(s) === series_data then s
  else if not is_atom(s) and head(s) === add then {
    let ts = apply(list, s)
    let os = select(ts, t => sr_order_of(t) !== null)
    if length(os) != 1 then null else {
      let o = sr_order_of(os[1])
      let p = total(select(ts, t => sr_order_of(t) === null))
      if free_of(p, o[1]) then series_data(o[1], o[2], [p], 0, o[3])
      else {
        let r = series(p, [o[1], o[2], o[3] - 1])
        if not is_atom(r) and head(r) === series_data and r[5] >= o[3] then series_data(r[1], r[2], take(r[3], max(0, min(length(r[3]), o[3] - r[4]))), r[4], o[3]) else null
      }
    }
  }
  else null
# sr_coef(s, k): the coefficient of (x - x0)^k in the series_data s
fn sr_coef(s, k) = if k >= s[4] and k - s[4] < length(s[3]) then s[3][k - s[4] + 1] else 0
# sr_valuation(s, from): the least k >= from below the order with a non-zero coefficient, or null
fn sr_valuation(s, from) = {
  let ks = select(range(max(from, s[4]), s[5] - 1), k => not is_possible_zero(sr_coef(s, k)))
  if length(ks) == 0 then null else ks[1]
}
fn sr_compose(f, g) = {
  let x0 = f[2]
  let h = g - x0
  let hs = sr_series(h)
  let v = if hs === null then null else sr_valuation(hs, 0)
  if hs === null or v === null or v < 1 or not is_possible_zero(sr_coef(hs, 0)) then null
  else {
    let terms = map(k => sr_coef(f, k)*h^k, range(f[4], f[5] - 1))
    total(terms) + O((g[1] - g[2])^(v*f[5]))
  }
}
fn sr_compose_series(f, g) = {
  let fs = sr_series(f)
  let gs = sr_series(g)
  if fs === null or gs === null then null else sr_compose(fs, gs)
}
# a composition that does not exist (g - x0 of positive valuation is needed) stays unevaluated
fn compose_series(f, g) when sr_compose_series(f, g) !== null = sr_compose_series(f, g)
fn compose_series(f, g, h) = compose_series(compose_series(f, g), h)
fn compose_series(f, g, h, k) = compose_series(compose_series(compose_series(f, g), h), k)

fn sr_invert_unit(s, b1, n1, y, c0) = {
  # s: the series of valuation 1 at 0 in its variable; returns the series of x in u = y - c0 to O(u^n1)
  let u = series_data(y, c0, [1], 1, n1)
  var xs = u/b1
  for i in range(n1) {
    xs = (u - total(map(k => sr_coef(s, k)*xs^k, range(2, n1 - 1))))/b1
  }
  xs
}
fn inverse_series(s) when sr_series(s) !== null = inverse_series(s, sr_series(s)[1])
fn inverse_series(s) when sr_series(s) === null and sr_puiseux(s) !== null = inverse_series(s, sr_puiseux(s)[1])
# sr_puiseux(s): a sum of terms c x^p (rational p) and one O(x^q) at 0 as [x, v, the series_data in t = x^(1/v)],
# v the common denominator of the exponents; null otherwise
fn sr_puiseux(s) =
  if is_atom(s) or not (head(s) === add) then null
  else {
    let ts = apply(list, s)
    let os = select(ts, t => not is_atom(t) and head(t) === O)
    let u = if length(os) == 1 then os[1][1] else null
    let o = if u === null then null else if is_symbol(u) then [u, 1] else if not is_atom(u) and head(u) === pow and is_symbol(u[1]) then [u[1], u[2]] else null
    if o === null or not is_rational(o[2]) then null else {
      let x = o[1]
      let rest = select(ts, t => not (t === os[1]))
      let ps = map(t => exponent(t, x), rest)
      let cs = map(i => cancel(rest[i]/x^ps[i]), range(length(rest)))
      if not every(ps, p => is_rational(p)) or not every(cs, c => free_of(c, x)) then null else {
        let v = apply(lcm, map(denominator, join(ps, [o[2]])))
        let ks = map(p => p*v, ps)
        let lo = min(join(ks, [o[2]*v]))
        let hi = o[2]*v
        [x, v, series_data(sr_t, 0, map(k => total(map(i => if ks[i] == k then cs[i] else 0, range(length(ks)))), range(lo, hi - 1)), lo, hi)]
      }
    }
  }
fn sr_inverse_series(s, y) = {
  let ss = sr_series(s)
  let pu = if ss === null then sr_puiseux(s) else null
  if pu !== null then {
    # a Puiseux series in t = x^(1/v): invert in t, then x = t^v in the series arithmetic
    let ti = sr_inverse_series(pu[3], y)
    if ti !== null and not is_atom(ti) and head(ti) === series_data then ti^pu[2] else null
  }
  else if ss === null or ss[4] < 0 then null else {
    let x0 = ss[2]
    let c0 = sr_coef(ss, 0)
    let n1 = ss[5]
    let v = sr_valuation(ss, 1)
    if v === null then null
    else if v == 1 then x0 + sr_invert_unit(ss, sr_coef(ss, 1), n1, y, c0)
    else {
      # w = (x - x0) ((s - c0)/(b_v (x - x0)^v))^(1/v) has valuation 1 and is known to O((x - x0)^(n1 - v + 1))
      let bv = sr_coef(ss, v)
      let q = series_data(ss[1], x0, map(k => sr_coef(ss, k)/bv, range(v, n1 - 1)), 0, n1 - v)
      let w = series_data(ss[1], x0, [1], 1, n1 - v + 1)*q^(1/v)
      let ws = sr_series(w)
      if ws === null then null else {
        let m = n1 - v + 1
        let t = sr_invert_unit(ws, sr_coef(ws, 1), m, sr_t, 0)
        let tv = ((y - c0)/bv)^(1/v)
        x0 + total(map(k => sr_coef(t, k)*tv^k, range(1, m - 1))) + O((y - c0)^(m/v))
      }
    }
  }
}
fn inverse_series(s, y) when is_symbol(y) and sr_inverse_series(s, y) !== null = sr_inverse_series(s, y)

# is_possible_zero(e): whether e is probably zero: true when simplify gives 0; otherwise e is evaluated to 40 digits
# at its symbols set to three complex sample points, a value that cannot be told from 0 counting as zero
fn calc_syms(e) = if is_symbol(e) then (if is_numeric(e) then [] else [e]) else if is_atom(e) then [] else unique(flat_map(calc_syms, apply(list, e)))
fn calc_zero_at(e) =
  if not is_numeric(n(e)) then false
  else if abs(n(e)) > 10^-8 then false
  else if is_failure(n(e, 40)) then true
  else abs(n(e, 40)) < 10^-30
# method: exact_algebraics decides an explicit algebraic number exactly: root_reduce gives a rational number or
# an irrational root object (never 0); other expressions are tested as without the option
fn calc_algebraic_zero(e) = if not is_numeric(e) then null else {
  let r = root_reduce(e)
  if is_rational(r) then r === 0 else if not is_atom(r) and head(r) === root then false else null
}
fn is_possible_zero(e; assumptions = automatic, method = automatic) = {
  let s = if not (method === automatic or method === exact_algebraics) then failure(argument, is_possible_zero, "the method is automatic or exact_algebraics")
    else if method === exact_algebraics and calc_algebraic_zero(e) !== null then calc_algebraic_zero(e)
    else if assumptions === automatic then simplify(e) else simplify(e, assumptions)
  if is_failure(s) or s === true or s === false then s
  else if s === 0 then true else {
    let vs = calc_syms(s)
    let pts = [3/7 + 2*im/11, 5/13 - 7*im/17, -2/3 + 3*im/19]
    if length(vs) == 0 then calc_zero_at(s)
    else every(range(3), k => calc_zero_at(rewrite(s, map(j => vs[j] -> pts[k] + j/23, range(length(vs))))))
  }
}

# --- arithmetic on the sides of equations and inequalities: add_sides, subtract_sides, multiply_sides,
# divide_sides ---

# calc_side_map(e, g): g applied to the relations in e: through and, or, the values of a piecewise and the value of
# a conditional_expression; true and false stay
fn calc_side_map(e, g) =
  if e === true or e === false then e
  else if head(e) === `and` or head(e) === `or` then apply(head(e), map(t => calc_side_map(t, g), apply(list, e)))
  else if head(e) === piecewise then {
    let ps = map(pc => [calc_side_map(pc[1], g), pc[2]], e[1])
    let dflt = calc_side_map(if length(e) > 1 then e[2] else 0, g)
    apply(piecewise, [ps, dflt])
  }
  else if head(e) === conditional_expression then conditional_expression(calc_side_map(e[1], g), e[2])
  else if calc_rel(e) then g(e)
  else e
fn calc_side_arg(e) = e === true or e === false or calc_rel(e) or some([`and`, `or`, piecewise, conditional_expression], h => head(e) === h)

# calc_rel(e): whether e is an equation, an inequation or an inequality (a chain of several sides included)
fn calc_rel(e) = some([equal, unequal, less, greater, less_equal, greater_equal], h => head(e) === h)

# calc_flip(h): the relation with its sides exchanged (for a negative factor)
fn calc_flip(h) = if h === less then greater else if h === greater then less else if h === less_equal then greater_equal else if h === greater_equal then less_equal else h

# calc_sides(e, f): the relation e with f applied to every side
fn calc_sides(e, f) = apply(head(e), map(f, apply(list, e)))

# calc_sign_of(c, assm): 1 or -1 when the sign of c is decided (under the assumptions), else 0
fn calc_sign_of(c, assm) = {
  let pos = if assm === automatic then simplify(c > 0) else simplify(c > 0, assm)
  let neg = if assm === automatic then simplify(c < 0) else simplify(c < 0, assm)
  if pos === true then 1 else if neg === true then -1 else 0
}

# add_sides(rel, c): c added to every side; add_sides(a == b, rel): a and b added to the sides of rel
fn calc_add_sides(e, c) =
  if head(e) === equal and calc_rel(c) and length(e) == 2 and length(c) == 2 then apply(head(c), [e[1] + c[1], e[2] + c[2]])
  else if head(c) === equal and calc_rel(c) and length(c) == 2 and length(e) == 2 then apply(head(e), [e[1] + c[1], e[2] + c[2]])
  else calc_sides(e, s => s + c)

# subtract_sides(rel, c): c subtracted from every side; subtract_sides(rel): the right side subtracted, rel(lhs - rhs, 0)
fn calc_subtract_sides1(e) = if length(e) == 2 then apply(head(e), [e[1] - e[2], 0]) else e
# an equation minus an inequality c1 > c2 crosses the sides, a - c2 > b - c1, so the direction stays that of c (at
# a == b it is c itself)
fn calc_subtract_sides(e, c) =
  if head(c) === equal and length(c) == 2 and length(e) == 2 then apply(head(e), [e[1] - c[1], e[2] - c[2]])
  else if head(e) === equal and calc_rel(c) and length(c) == 2 and length(e) == 2 then apply(head(c), [e[1] - c[2], e[2] - c[1]])
  else calc_sides(e, s => s - c)

# calc_scale(e, c, assm, times): the sides of e multiplied (times true) or divided by c: an inequality reverses for a
# negative c; for a c of undecided sign the result is a piecewise over the signs (c != 0 for an equation, which is
# kept as it is at c = 0)
fn calc_scale(e, c, assm, times) = {
  let f = if times then (s => s*c) else (s => s/c)
  let ineq = some([less, greater, less_equal, greater_equal], h => head(e) === h)
  let sg = calc_sign_of(c, assm)
  if not ineq then {
    let nz = if assm === automatic then simplify(c != 0) else simplify(c != 0, assm)
    let z = if assm === automatic then simplify(c == 0) else simplify(c == 0, assm)
    if nz === true or z === false or sg != 0 then calc_sides(e, f) else piecewise([[calc_sides(e, f), c != 0]], e)
  }
  else if sg == 1 then calc_sides(e, f)
  else if sg == -1 then apply(calc_flip(head(e)), map(f, apply(list, e)))
  else piecewise([[calc_sides(e, f), c > 0], [apply(calc_flip(head(e)), map(f, apply(list, e))), c < 0]], e)
}

# multiply_sides(rel, c), divide_sides(rel, c): every side multiplied or divided by c; with an equation a == b as c,
# by a and b side by side; divide_sides(rel): divided by the right side; assumptions: decide the sign of c
# generate_conditions: (default: the piecewise over the signs above) false: the sides scaled as for a positive c;
# true: the result for c > 0 (an inequality) or c != 0 (an equation) as a conditional_expression; automatic: the
# condition c > 0 for an inequality only. A sign decided under the assumptions needs no condition.
fn calc_scale_gc(e, c, assm, times, gc) = if gc === calc_no_gc then calc_scale(e, c, assm, times) else {
  let f = if times then (s => s*c) else (s => s/c)
  let ineq = some([less, greater, less_equal, greater_equal], h => head(e) === h)
  let sg = calc_sign_of(c, assm)
  let nz = if assm === automatic then simplify(c != 0) else simplify(c != 0, assm)
  if sg == 1 or (not ineq and (sg == -1 or nz === true)) then calc_sides(e, f)
  else if ineq and sg == -1 then apply(calc_flip(head(e)), map(f, apply(list, e)))
  else if gc === false then calc_sides(e, f)
  else if ineq then conditional_expression(calc_sides(e, f), c > 0)
  else if gc === true then conditional_expression(calc_sides(e, f), c != 0)
  else calc_sides(e, f)
}
fn calc_multiply_sides(e, c, assumptions, gc) =
  if head(c) === equal and length(c) == 2 and length(e) == 2 then calc_multiply_eq(e, c, assumptions) else calc_scale_gc(e, c, assumptions, true, gc)
# e multiplied by the sides of the equation c1 == c2: an equation stays one; an inequation or inequality holds
# multiplied by a nonzero (a positive, or a negative with the direction reversed) c1 = c2, and at c1 = 0 both
# products are 0
fn calc_multiply_eq(e, c, assm) = {
  let r = apply(head(e), [e[1]*c[1], e[2]*c[2]])
  let z = equal(e[1]*c[1], e[2]*c[2])
  let ineq = some([less, greater, less_equal, greater_equal], h => head(e) === h)
  # c1 = c2: the sign of either side that is decided
  let sg1 = calc_sign_of(c[1], assm)
  let sg = if sg1 != 0 then sg1 else calc_sign_of(c[2], assm)
  let nz = if sg != 0 then true else if assm === automatic then simplify(c[1] != 0) else simplify(c[1] != 0, assm)
  if head(e) === equal or sg == 1 or (not ineq and nz === true) then r
  else if ineq and sg == -1 then apply(calc_flip(head(e)), [e[1]*c[1], e[2]*c[2]])
  else if ineq then piecewise([[r, c[1] > 0], [apply(calc_flip(head(e)), [e[1]*c[1], e[2]*c[2]]), c[1] < 0]], z)
  else piecewise([[r, c[1] != 0]], z)
}
fn calc_divide_sides1(e, assumptions, gc) = calc_scale_gc(e, last(apply(list, e)), assumptions, false, gc)
fn calc_divide_sides(e, c, assumptions, gc) = {
  if head(c) === equal and length(c) == 2 and length(e) == 2 then {
    let r = apply(head(e), [e[1]/c[1], e[2]/c[2]])
    if calc_sign_of(c[1], assumptions) != 0 or calc_sign_of(c[2], assumptions) != 0 then r else piecewise([[r, c[1] != 0]], e)
  } else calc_scale_gc(e, c, assumptions, false, gc)
}
fn add_sides(e, c) when calc_side_arg(e) = calc_side_map(e, r => calc_add_sides(r, c))
fn subtract_sides(e) when calc_side_arg(e) = calc_side_map(e, calc_subtract_sides1)
fn subtract_sides(e, c) when calc_side_arg(e) = calc_side_map(e, r => calc_subtract_sides(r, c))
fn multiply_sides(e, c; assumptions = automatic, generate_conditions = calc_no_gc) when calc_side_arg(e) = calc_side_map(e, r => calc_multiply_sides(r, c, assumptions, generate_conditions))
fn divide_sides(e; assumptions = automatic, generate_conditions = calc_no_gc) when calc_side_arg(e) = calc_side_map(e, r => calc_divide_sides1(r, assumptions, generate_conditions))
fn divide_sides(e, c; assumptions = automatic, generate_conditions = calc_no_gc) when calc_side_arg(e) = calc_side_map(e, r => calc_divide_sides(r, c, assumptions, generate_conditions))

# --- repeats in sequences: find_repeat, find_transient_repeat ---

# calc_periodic(xs, p): whether xs[i] === xs[i + p] wherever both exist
fn calc_periodic(xs, p, test) = every(range(length(xs) - p), i => test(xs[i], xs[i + p]))

# calc_repeat_list(xs, k): the shortest block that xs repeats (a partial last copy allowed) at least k times, or
# null
fn calc_repeat_list(xs, k, test) = {
  let m = length(xs)
  let ps = select(range(m), p => m >= k*p and calc_periodic(xs, p, test))
  if length(ps) == 0 then null else take(xs, ps[1])
}

# find_repeat(xs), (xs, k), (xs, [k1, k2, ...]): the shortest block b such that xs is b repeated with a partial last
# copy allowed, along each of its first levels (all levels when no k is given; a list k1, k2, ... names the levels
# and the copies). The period of level d is the least p with extent >= k_d p such that every slice along d equals the
# slice p further on: the block of length p then fits at least k_d times. Without k, k_d = 1, so every list has a
# block (a list with no shorter period is its own block); with k, [] (the empty string) when some level has none.
# The option same_test: f replaces === for comparing the elements at the deepest named level.
fn calc_fr_slice(v, d, i) = if d == 1 then v[i] else map(r => calc_fr_slice(r, d - 1, i), v)
fn calc_fr_eq(a, b, depth, test) =
  if depth == 0 then test(a, b)
  else (is_list(a) and is_list(b) and length(a) == length(b) and every(range(length(a)), j => calc_fr_eq(a[j], b[j], depth - 1, test)))
fn calc_fr_extent(v, d) = if d == 1 then length(v) else calc_fr_extent(v[1], d - 1)
fn calc_fr_period(v, d, depth, k, test) = {
  let m = calc_fr_extent(v, d)
  let ps = select(range(m), p => m >= k*p and every(range(m - p), i => calc_fr_eq(calc_fr_slice(v, d, i), calc_fr_slice(v, d, i + p), depth - 1, test)))
  if length(ps) == 0 then null else ps[1]
}
fn calc_fr_block(v, ks, test) = {
  let depth = length(ks)
  let ps = map(d => calc_fr_period(v, d, depth, ks[d], test), range(depth))
  if some(ps, p => p === null) then [] else apply(take, join([v], ps))
}
fn calc_fr_rank(v) = if is_list(v) and length(v) > 0 then 1 + calc_fr_rank(v[1]) else 0
fn calc_find_repeat(xs, k, test) = {
  let ks = if is_list(k) then k else map(i => if k === automatic then 1 else k, range(max(1, calc_fr_rank(xs))))
  if length(xs) == 0 then [] else calc_fr_block(xs, ks, if test === automatic then ((a, b) => a === b) else test)
}
fn find_repeat(xs; same_test = automatic) = find_repeat(xs, automatic, same_test: same_test)
fn find_repeat(xs, k; same_test = automatic) = {
  if is_assoc(xs) then { let r = calc_find_repeat(values(xs), k, same_test); association_thread(take(keys(xs), length(r)), r) }
  else if is_string(xs) then string_join(calc_find_repeat(characters(xs), k, same_test))
  else calc_find_repeat(xs, k, same_test)
}

# find_transient_repeat(xs, k): [transient, block], the shortest transient after which xs repeats the shortest
# block at least k times (a partial last copy allowed); [xs, []] when there is none
fn calc_transient(xs, k, test) = {
  var res = null
  for t in range(0, length(xs) - 1) {
    if res === null then {
      let r = calc_repeat_list(drop(xs, t), k, test)
      if not (r === null) then res = [take(xs, t), r]
    }
  }
  if res === null then [xs, []] else res
}
fn find_transient_repeat(xs, k; same_test = automatic) = {
  let test = if same_test === automatic then ((a, b) => a === b) else same_test
  if is_string(xs) then map(string_join, calc_transient(characters(xs), k, test)) else calc_transient(xs, k, test)
}

# --- series of algebraic functions given as roots: series(root(f, k), a, a0, n) ---

# f = &(P(&1, a)), P polynomial in &1 with coefficients polynomial in a. When P(y, a0) has only simple roots (its
# discriminant is not 0), the k-th root y(a) near a0 stays the continuation of the k-th root y0 at a0 (the roots
# neither meet nor change between real and complex), and it is analytic there (the implicit function theorem); its
# series is found by Newton's iteration y <- y - P(y)/P_y(y) on truncated series, which doubles the number of correct
# terms at each step (Brent and Kung, J. ACM 25 (1978)).
fn calc_root_series(f, k, a, a0, n) = {
  let p = f(calc_rs_y)
  let p0 = rewrite(p, a -> a0)
  # (a root free of a is a constant: the series engine takes it so, and this rule would call itself on it)
  let ok = not free_of(p, a) and is_polynomial_expression(p, [calc_rs_y, a]) and exponent(p0, calc_rs_y) >= 1 and not (discriminant(p0, calc_rs_y) === 0) and is_numeric(discriminant(p0, calc_rs_y))
  if not ok then null else {
    # the root at a0 in radicals (a root object in the arithmetic of the series is not simplified)
    let y0 = to_radicals(root(apply(`fn`, [[`&1`], rewrite(p0, calc_rs_y -> `&1`)]), k))
    let py = d(p, calc_rs_y)
    if not is_numeric(y0) or not free_of(y0, root) or simplify(rewrite(py, [calc_rs_y -> y0, a -> a0])) === 0 then null else {
      var y = y0
      for i in range(ceiling(log(2, n + 1)) + 2) {
        y = normal(series(y - rewrite(p, calc_rs_y -> y)/rewrite(py, calc_rs_y -> y), a, a0, n))
      }
      series(y, a, a0, n)
    }
  }
}
# expansions at infinity for the series of special functions (ds_series, lib/special.mc): erfi u = -i erf(i u) ~
# -i + e^(u^2)/(sqrt(pi) u) sum (1/2)_j u^(-2j) (DLMF 7.12.1 with z = i u, |arg z| < 3 pi/4), and Dawson's integral
# F(u) = (sqrt(pi)/2) e^(-u^2) erfi u ~ -i (sqrt(pi)/2) e^(-u^2) + (1/2) sum (1/2)_j u^(-2j-1) (DLMF 7.5.1, 7.12.1)
fn calc_erfi_s(u, k) = ds_sum(j => pochhammer(1/2, j)*u^(-2*j - 1), 0, floor(k/2) + 1)
rule ds_at(erfi(u_), 1, inf, k_) := ds_pieces([[1, -im], [exp(u^2), pi^(-1/2)*calc_erfi_s(u, k)]])
rule ds_at(dawson_f(u_), 1, inf, k_) := ds_pieces([[1, calc_erfi_s(u, k)/2], [exp(-u^2), -im*sqrt(pi)/2]])
# series at infinity of exp(g) r, where every exponential of x in the expression is exp(g) with g a polynomial in x of
# positive degree with numeric coefficients (a g with other symbols is left to the callers that expand in them): exp(g) times the series of r = e exp(-g) (the exponential factor stays outside, as in the
# expansions of special functions at infinity)
fn calc_sexp(e, x, n) = {
  let gs = unique(select(cases([e], exp(u_) :> u, inf), u => not free_of(u, x)))
  let g = if length(gs) == 1 and is_polynomial(gs[1], x) and exponent(gs[1], x) >= 1 and every(coefficient_list(gs[1], x), c => is_numeric(c)) then gs[1] else null
  let r = if g === null then null else rewrite(e, exp(u_) when not free_of(u, x) :> exp(expand(u - g)))
  let s = if r === null or not free_of(r, exp(_)) or r === e then null else series(r, x, inf, n)
  if s === null or not free_of(s, series) then null else exp(g)*s
}
rule series(e_, x_, x0_, n_) := calc_sexp(e, x, n) when x0 === inf and is_symbol(x) and is_integer(n) and not free_of(e, exp(_)) and not (calc_sexp(e, x, n) === null)
# asin(x) and acos(x) at inf or -inf in the form that holds in every direction off the real axis: with s =
# sqrt(-x^2)/x (i below the axis and for x > 0, -i above it and for x < 0), asin x = s (-(1/2) log(-4 x^2) +
# sum_k binomial(2k, k)/(2k 4^k) x^(-2k)), from asin z = -i asinh(i z) (DLMF 4.23.16), the large-argument
# expansion of asinh (Abramowitz and Stegun 4.6.31) and the oddness of asin; acos = pi/2 - asin (DLMF 4.23.19)
fn calc_asin_inf(x, n) = (-x^2)^(1/2)/x*(-(1/2)*log(-4*x^2) + ds_sum(j => binomial(2*j, j)/(2*j*4^j)*x^(-2*j), 1, floor(n/2)))
rule series(e_, x_, x0_, n_) := calc_asin_inf(x, n) + O(x^(-2*floor(n/2) - 2)) when (x0 === inf or x0 === -inf) and is_symbol(x) and e === asin(x) and is_integer(n) and n >= 0
rule series(e_, x_, x0_, n_) := pi/2 - calc_asin_inf(x, n) + O(x^(-2*floor(n/2) - 2)) when (x0 === inf or x0 === -inf) and is_symbol(x) and e === acos(x) and is_integer(n) and n >= 0
rule series(r_, a_, a0_, n_) := calc_root_series(r[1], r[2], a, a0, n) when not is_atom(r) and head(r) === root and length(r) == 2 and is_integer(r[2]) and is_symbol(a) and is_integer(n) and n >= 0 and is_numeric(a0) and not (calc_root_series(r[1], r[2], a, a0, n) === null)

# --- root sums in a parameter: integrals and series term by term ---

# root_sum(p, y => g(y, a)) with p free of a is the finite sum of g(r, a) over the roots r of p, so an integral or a
# series in a is taken under the sum: root_sum(p, y => integrate(g, a)), and sum_k root_sum(p, y => c_k(y)) (a -
# a0)^k for the Taylor coefficients c_k of g. The integral is used only in closed form (no integrate, piecewise or
# condition left) with a denominator that is a polynomial in y without a common root with p (the resultant is not
# 0), so it is finite at every root; the series only when the series of g is a polynomial in a - a0 of degree at
# most n.
fn calc_rs_parts(r, a) =
  if not is_atom(r) and head(r) === root_sum and length(r) == 2 and not is_atom(r[1]) and head(r[1]) === head(&(1)) and not is_atom(r[2]) and head(r[2]) === head(&(1)) and length(r[1][1]) == 1 and length(r[2][1]) == 1 and free_of(r[1], a) then [r[1][1][1], r[1][2], r[2][1][1], r[2][2]]
  else null
# the root sum with the new summand v (in the summand's variable pr[3]); the function is built on a plain symbol
# (root_sum writes it back with a slot)
fn calc_rs_with(r, pr, v) = replace_part(r, [[2, 2] -> rewrite(v, pr[3] -> calc_rs_z), [2, 1] -> [calc_rs_z]])
# every factor of the denominator is free of y, an exponential (never 0), or a polynomial in y without a common
# root with p
fn calc_rs_finite(v, pr) =
  every(calc_factors(denominator(together(v))), u =>
    free_of(u, pr[3]) or (not is_atom(u) and head(u) === pow and u[1] === e)
    or (is_polynomial(u, pr[3]) and not (expand(resultant(pr[2], rewrite(u, pr[3] -> pr[1]), pr[1])) === 0)))
fn calc_rs_int(r, s) = {
  let a = if is_list(s) then s[1] else s
  let pr = calc_rs_parts(r, a)
  if pr === null or not is_symbol(a) then null
  else {
    let v = integrate(pr[4], s)
    if free_of(v, integrate) and free_of(v, piecewise) and free_of(v, conditional_expression) and calc_rs_finite(v, pr) then calc_rs_with(r, pr, v) else null
  }
}
rule integrate(r_, s_) := calc_rs_int(r, s) when not is_atom(r) and head(r) === root_sum and not (calc_rs_int(r, s) === null)
fn calc_rs_series(r, a, a0, n) = {
  let pr = calc_rs_parts(r, a)
  if pr === null then null
  else {
    let s = normal(series(pr[4], a, a0, n))
    let t = expand(rewrite(s, a -> calc_rs_d + a0))
    if free_of(t, series) and is_polynomial(t, calc_rs_d) and exponent(t, calc_rs_d) <= n then
      series(calc_total(map(k => calc_rs_with(r, pr, coefficient(t, calc_rs_d, k))*(a - a0)^k, range(0, n))), a, a0, n)
    else null
  }
}
rule series(r_, a_, a0_, n_) := calc_rs_series(r, a, a0, n) when not is_atom(r) and head(r) === root_sum and is_symbol(a) and is_integer(n) and n >= 0 and is_numeric(a0) and not (calc_rs_series(r, a, a0, n) === null)

# --- integrals of Bessel functions of odd integer order ---

# J_(n + 1) = J_(n - 1) - 2 J_n' (DLMF 10.6.1) gives, from integrate(J_1) = -J_0, integrate(J_n(u), u) = -J_0 - 2 (J_2 +
# J_4 + ... + J_(n - 1)) for odd n > 0, written with J_0 = (2/u) J_1 - J_2 (DLMF 10.6.1 again) for n >= 3:
# -(2/u) J_1 + J_2 - 2 (J_2 + ... + J_(n - 1)) (for n = 3: -J_2 - (2/u) J_1, which is 1 - J_2 - (2/u) J_1 + const);
# J_(-n) = -J_n for odd n. The term c bessel_j(n, a x + b) with c, a, b free of x, a != 0.
fn calc_bj_anti(n, u) = if n == 1 then -bessel_j(0, u) else -2*bessel_j(1, u)/u + bessel_j(2, u) - 2*calc_total(map(j => bessel_j(2*j, u), range(1, (n - 1)/2)))
fn calc_bj_term(f, x) = {
  let fs = calc_factors(f)
  let js = select(fs, g => not is_atom(g) and head(g) === bessel_j and length(g) == 2 and is_integer(g[1]) and mod(g[1], 2) == 1 and not free_of(g, x))
  let c = product(select(fs, g => not some(js, u => u === g)))
  let ab = if length(js) == 1 then calc_lin(js[1][2], x) else null
  if ab === null or not free_of(c, x) or ab[1] === 0 then null else {
    let n = abs(js[1][1])
    let sg = if js[1][1] < 0 then -1 else 1
    [c*sg/ab[1], n, js[1][2]]
  }
}
rule integrate(f_, x_) := (calc_bj_term(f, x)[1]*calc_bj_anti(calc_bj_term(f, x)[2], calc_bj_term(f, x)[3])) when is_symbol(x) and not (calc_bj_term(f, x) === null)
fn calc_bj_def(f, s) = {
  let t = calc_bj_term(f, s[1])
  if t === null then null else {
    let big = t[1]*calc_bj_anti(t[2], t[3])
    let hi = limit(big, s[1] -> s[3])
    let lo = limit(big, s[1] -> s[2])
    if calc_held_limit(hi) or calc_held_limit(lo) or is_failure(hi) or is_failure(lo) then null else simplify(hi - lo)
  }
}
rule integrate(f_, s_) := calc_bj_def(f, s) when is_list(s) and length(s) == 3 and is_symbol(s[1]) and not (calc_bj_def(f, s) === null)

# --- Mellin transforms of g(x) cut to an interval: unit_step(x - a) g(x), piecewise([[g(x), lo < x and x < hi]]) ---

# g = c x^m exp(-k x^q) (q > 0, k > 0, or k = 0): integrate(x^(s - 1) g, [x, lo, hi]) for 0 <= lo < hi <= inf is
# (c/q) k^(-(s + m)/q) (gamma((s + m)/q, k lo^q) - gamma((s + m)/q, k hi^q)) (DLMF 8.2.2, the substitution u = k x^q),
# gamma(w, 0) = gamma(w) and gamma(w, inf) = 0; for k = 0 it is c (hi^(s + m) - lo^(s + m))/(s + m) (hi finite).
# [c, m, k, q] or null
fn calc_mc_shape(g, x) = {
  let lg = simplify(x*d(g, x)/g)
  let c1 = simplify(d(lg, x))
  if free_of(lg, x) then [simplify(g/x^lg), lg, 0, 1] else {
    let q = simplify(1 + x*d(c1, x)/c1)
    let k = simplify(-c1/(q^2*x^(q - 1)))
    let m = simplify(lg + k*q*x^q)
    let c = simplify(g/(x^m*exp(-k*x^q)))
    if every([q, k, m, c], v => free_of(v, x)) and is_numeric(q) and q > 0 then [c, m, k, q] else null
  }
}
fn calc_mc_cut(g, x, s, lo, hi) = {
  let sh = calc_mc_shape(g, x)
  if sh === null then null else {
    let w = (s + sh[2])/sh[4]
    if sh[3] === 0 then (if hi === inf then null else sh[1]*(hi^(s + sh[2]) - (if lo === 0 then 0 else lo^(s + sh[2])))/(s + sh[2]))
    else if not (refine(sh[3] > 0) === true) then null else {
      let up = if hi === inf then 0 else gamma(w, sh[3]*hi^sh[4])
      let down = if lo === 0 then gamma(w) else gamma(w, sh[3]*lo^sh[4])
      simplify(sh[1]/sh[4]*sh[3]^(-w)*(down - up))
    }
  }
}
# f = unit_step(x - a) g(x) (a free of x): the cut [a, inf) for a > 0, the whole transform for a <= 0, and the
# piecewise of the two when the sign of a is not known; f = piecewise([[g, lo < x and x < hi]]) with numbers
# 0 <= lo < hi
fn calc_mellin_cut(f, x, s) = {
  let fs = calc_factors(f)
  let st = select(fs, u => not is_atom(u) and head(u) === unit_step and length(u) == 1 and not free_of(u, x) and not (calc_lin(u[1], x) === null) and calc_lin(u[1], x)[1] === 1)
  if length(st) == 1 then {
    let a = -calc_lin(st[1][1], x)[2]
    let g = product(select(fs, u => not (u === st[1])))
    let cut = calc_mc_cut(g, x, s, a, inf)
    let whole = calc_mc_cut(g, x, s, 0, inf)
    if not free_of(g, unit_step) or cut === null or whole === null then null
    else if refine(a > 0) === true then cut
    else if refine(a <= 0) === true then whole
    else piecewise([[whole, a <= 0]], cut)
  } else if length(fs) == 1 and not is_atom(f) and head(f) === piecewise and length(f) == 1 and length(f[1]) == 1 then {
    let g = f[1][1][1]
    let cd = f[1][1][2]
    let parts = calc_conj_list(cd)
    let lo = select(parts, p => head(p) === less and p[2] === x)
    let hi = select(parts, p => head(p) === less and p[1] === x)
    if length(parts) == 2 and length(lo) == 1 and length(hi) == 1 and is_numeric(lo[1][1]) and is_numeric(hi[1][2]) and lo[1][1] >= 0 and lo[1][1] < hi[1][2] then calc_mc_cut(g, x, s, lo[1][1], hi[1][2]) else null
  } else null
}
rule mellin_transform(f_, x_, s_) := calc_mellin_cut(f, x, s) when is_symbol(x) and is_symbol(s) and not (calc_mellin_cut(f, x, s) === null)

# --- the unit mass at a symbolic point: integrals and transforms of g(x) dirac_delta(c (x - a)) ---

# [g, a, w] for f = g(x) dirac_delta(u) with u = c x + d linear in x (c != 0 free of x), a = -d/c the point where u
# vanishes and w = 1/abs(c) its weight (the scaling rule of the delta); null for another f. The point a is a real
# number: a shift known not to be real gives null.
fn calc_mass(f, x) = {
  let fs = calc_factors(f)
  let ds = select(fs, g => not is_atom(g) and head(g) === dirac_delta and length(g) == 1 and not free_of(g, x))
  let g = product(select(fs, h => not some(ds, u => u === h)))
  let ab = if length(ds) == 1 then calc_lin(ds[1][1], x) else null
  if ab === null or ab[1] === 0 or not free_of(g, dirac_delta) then null else {
    let a = simplify(-ab[2]/ab[1])
    if refine(element(a, reals)) === false then null else [g, a, 1/abs(ab[1])]
  }
}
# integrate(g(x) dirac_delta(x - a), [x, lo, hi]) = g(a) heaviside_theta(a - lo) heaviside_theta(hi - a), the
# factor of an infinite end left out
fn calc_mass_int(f, s) = {
  let m = calc_mass(f, s[1])
  if m === null then null else {
    let lo = if s[2] === -inf then 1 else heaviside_theta(m[2] - s[2])
    let hi = if s[3] === inf then 1 else heaviside_theta(s[3] - m[2])
    simplify(m[3]*rewrite(m[1], s[1] -> m[2])*lo*hi)
  }
}
rule integrate(f_, s_) := calc_mass_int(f, s) when is_list(s) and length(s) == 3 and is_symbol(s[1]) and (s[2] === -inf or s[3] === inf or refine(s[2] < s[3]) === true) and not (calc_mass_int(f, s) === null)
# the transforms with the kernels exp(-t x) on [0, inf) and exp(i t x)/sqrt(2 pi) on the line
rule laplace_transform(f_, x_, t_) := calc_mass_int(f*exp(-t*x), [x, 0, inf]) when is_symbol(x) and not (calc_mass(f, x) === null)
rule fourier_transform(f_, x_, t_) := calc_mass_int(f*exp(im*t*x), [x, -inf, inf])/sqrt(2*pi) when is_symbol(x) and not (calc_mass(f, x) === null)
# the two-sided Laplace transform of a convolution integral integrate(a(u) b(t - u), [u, -inf, inf]) (the form
# convolve leaves for an undefined function): the product of the transforms (convolution theorem, Doetsch section
# 24), on the intersection of their strips; [a, b(t)] or null
fn calc_blt_conv(e, t) = {
  let ok = not is_atom(e) and head(e) === integrate and length(e) == 2 and is_list(e[2]) and length(e[2]) == 3 and is_symbol(e[2][1]) and e[2][2] === -inf and e[2][3] === inf
  if not ok then null else {
    let u = e[2][1]
    let fs = calc_factors(e[1])
    let a = product(select(fs, g => free_of(g, t)))
    let bt = rewrite(product(select(fs, g => not free_of(g, t))), t -> t + u)
    if free_of(a, u) or not free_of(bt, u) or free_of(bt, t) then null else [rewrite(a, u -> t), bt]
  }
}
rule bilateral_laplace_transform(e_, t_, s_) := bilateral_laplace_transform(calc_blt_conv(e, t)[1], t, s)*bilateral_laplace_transform(calc_blt_conv(e, t)[2], t, s) when is_symbol(t) and is_symbol(s) and not (calc_blt_conv(e, t) === null)
# the Mellin kernel x^(t - 1) on (0, inf): a mass at a symbolic point a gives g(a) a^(t - 1) heaviside_theta(a) (0
# for a < 0; a numeric point is the table's)
rule mellin_transform(f_, x_, t_) := calc_mass_int(f*x^(t - 1), [x, 0, inf]) when is_symbol(x) and not (calc_mass(f, x) === null) and not is_numeric(calc_mass(f, x)[2])

# --- integrals of the spline of interpolation(...): integrate(interpolated(xs, ys, ms)(x), [x, a, b]) ---

# The spline is on [x_i, x_(i+1)] (step h, A = (x_(i+1) - x)/h, B = 1 - A) the cubic A y_i + B y_(i+1) + ((A^3 - A)
# m_i + (B^3 - B) m_(i+1)) h^2/6 with m the second derivatives at the nodes (de Boor, A Practical Guide to Splines,
# 2001, ch. IV); its antiderivative in x is h (-A^2 y_i/2 + B^2 y_(i+1)/2 + h^2/6 (-(A^4/4 - A^2/2) m_i + (B^4/4 -
# B^2/2) m_(i+1))), so the integral over [a, b] within the nodes is the sum over the pieces of the differences of
# that cubic's antiderivative at the ends of each piece cut to [a, b]. Only the spline form (a list of second
# derivatives, no derivative order) with numeric ends inside the nodes; otherwise null.
fn calc_ip_anti(xs, ys, ms, i, x) = {
  let h = xs[i + 1] - xs[i]
  let a = (xs[i + 1] - x)/h
  let bb = 1 - a
  h*(-a^2*ys[i]/2 + bb^2*ys[i + 1]/2 + h^2/6*(-(a^4/4 - a^2/2)*ms[i] + (bb^4/4 - bb^2/2)*ms[i + 1]))
}
fn calc_ip_int(e, s) = {
  let x = s[1]
  let hd = if is_atom(e) or is_atom(head(e)) then null else head(e)
  let ok = not (hd === null) and head(hd) === interpolated and length(hd) == 3 and length(e) == 1 and e[1] === x and is_list(hd[1]) and is_list(hd[2]) and is_list(hd[3]) and length(hd[1]) >= 2 and length(hd[1]) == length(hd[2]) and length(hd[1]) == length(hd[3]) and is_numeric(s[2]) and is_numeric(s[3])
  if not ok then null else {
    let xs = hd[1]
    let ys = hd[2]
    let ms = hd[3]
    let lo = min(s[2], s[3])
    let hi = max(s[2], s[3])
    let sg = if s[2] <= s[3] then 1 else -1
    if not (every(join(xs, ys, ms), is_number) and lo >= xs[1] and hi <= xs[length(xs)]) then null else {
      let parts = map(i => if xs[i + 1] <= lo or xs[i] >= hi then 0 else calc_ip_anti(xs, ys, ms, i, min(hi, xs[i + 1])) - calc_ip_anti(xs, ys, ms, i, max(lo, xs[i])), range(length(xs) - 1))
      sg*calc_total(parts)
    }
  }
}
rule integrate(e_, s_) := calc_ip_int(e, s) when is_list(s) and length(s) == 3 and is_symbol(s[1]) and not is_atom(e) and not (calc_ip_int(e, s) === null)

# --- truncate_sum, convolve, dt, inverse_function ---

# truncate_sum(e, k): every sum(f, [i, a, b]) and inactive(sum)(f, ...) in e cut to its first k terms, the index
# running from a (a, ..., a + k - 1); from -inf the last k terms (b - k + 1, ..., b), over the whole line the terms
# -k, ..., k; a finite range is cut only when it has more than 100 terms. A list k = [k1, k2, ...] names the ranges
# of a multiple sum in order (all keeps one whole). The sum is activated (added when k is an integer) unless
# activate_result: false; working_precision: d gives the result at d digits.
fn calc_ts_spec(sp, k) = {
  if not is_list(sp) or k === all then sp
  else {
    let i = sp[1]
    let a = if length(sp) >= 3 then sp[2] else 1
    let b = if length(sp) >= 3 then sp[3] else sp[2]
    if is_integer(a) and is_integer(b) then {
      if b - a + 1 > 100 then (if a == -b then [i, -k, k] else [i, a, if a == 1 then k else a + k - 1]) else sp
    }
    else if a === -inf and not is_integer(b) and b === inf then [i, -k, k]
    else if a === -inf then [i, b - k + 1, b]
    else [i, a, if a == 1 then k else a + k - 1]
  }
}
fn calc_ts_node(e, kl, activate) = {
  let args = apply(list, e)
  let specs = rest(args)
  let nsp = map(j => calc_ts_spec(specs[j], if is_list(kl) then (if j <= length(kl) then kl[j] else all) else kl), range(length(specs)))
  if activate then apply(sum, join([args[1]], nsp)) else apply(inactive(sum), join([args[1]], nsp))
}
fn calc_ts_walk(e, kl, activate) =
  if is_atom(e) then e
  else if (head(e) === sum or head(e) === inactive(sum)) and length(e) >= 2 and is_list(e[2]) then calc_ts_node(e, kl, activate)
  else apply(head(e), map(t => calc_ts_walk(t, kl, activate), apply(list, e)))
fn truncate_sum(e, k; activate_result = true, working_precision = automatic) = {
  let r = calc_ts_walk(e, k, activate_result)
  if working_precision === automatic then r else (if is_integer(working_precision) then n(r, working_precision) else n(r))
}

# convolve(f, g, x, y): the convolution integrate(f(x) g(y - x), [x, -inf, inf])
# several variables: convolve(f, g, [x1, ...], [y1, ...]); options assumptions: and generate_conditions:
# cv_convolve(f, g, x, y): the convolution of two piecewise polynomials with rational interval bounds: on each interval between the
# sums of the bounds, the sum of the integrals over the overlaps of the pieces (null when f or g is not of that kind).
# The convolution of two bounded functions of bounded support is continuous, so each piece holds at its upper break
# (lo < y <= hi) and the breaks keep their values (the default 0 at the lowest one is the value there)
# bounds [lo, hi] of the interval a condition in x describes, or null
fn cv_bound(c, x) = {
  if head(c) === head(cb_a and cb_b) then {
    let bs = map(q => cv_bound(q, x), apply(list, c))
    if some(bs, b => b === null) then null else [apply(max, map(b => b[1], bs)), apply(min, map(b => b[2], bs))]
  }
  else if head(c) === less or head(c) === less_equal or head(c) === greater or head(c) === greater_equal then {
    let dd = c[1] - c[2]
    let a = simplify(d(dd, x))
    let b = simplify(rewrite(dd, x -> 0))
    if not is_rational(a) or not is_rational(b) or a === 0 then null
    else {
      let r = -b/a
      let up = (head(c) === less or head(c) === less_equal) == (a > 0)
      if up then [-inf, r] else [r, inf]
    }
  }
  else null
}
fn cv_pieces(f, x) = {
  # list of [poly, lo, hi] with finite rational bounds
  if head(f) === piecewise then {
    let cases = f[1]
    let ps = map(cs => { let bd = cv_bound(cs[2], x); if bd === null then null else [cs[1], bd[1], bd[2]] }, cases)
    if some(ps, p => p === null) or not (f[2] === 0) then null
    else {
      let live = select(ps, p => p[3] > p[2])
      if every(live, p => is_rational(p[2]) and is_rational(p[3]) and is_polynomial_expression(p[1], x)) and length(live) > 0 then live else null
    }
  } else null
}
fn cv_convolve(f, g, x, y) = {
  let pf = cv_pieces(f, x)
  let pg = cv_pieces(g, x)
  if pf === null or pg === null then null else {
    let t = cv_t
    var breaks = []
    for p in pf { for q in pg { breaks = join(breaks, [p[2] + q[2], p[2] + q[3], p[3] + q[2], p[3] + q[3]]) } }
    let bs = sort(unique(breaks))
    let cases = map(k => {
      let lo = bs[k]
      let hi = bs[k + 1]
      let ym = (lo + hi)/2
      var tot = 0
      for p in pf { for q in pg {
        let a = max(p[2], ym - q[3])
        let b = min(p[3], ym - q[2])
        if b > a then {
          let la = if p[2] >= ym - q[3] then p[2] else y - q[3]
          let ub = if p[3] <= ym - q[2] then p[3] else y - q[2]
          let inner = integrate(p[1]*rewrite(q[1], x -> y - x), [x, la, ub])
          tot = tot + inner
        }
      } }
      [expand(tot), lo < y and y <= hi]
    }, range(length(bs) - 1))
    let kept = select(cases, c => not (c[1] === 0))
    piecewise(kept, 0)
  }
}

# (the piecewise route gives open pieces, which leave out the breaks: the unit functions go by the integral, whose
# answer has their values there)
fn calc_cv_unit(f) = not free_of(f, unit_box) or not free_of(f, unit_triangle)
fn calc_convolve(f, g, xs, ys, gc) = {
  let pw = if not is_list(xs) and not is_list(ys) and gc === automatic and not calc_cv_unit(f) and not calc_cv_unit(g) then cv_convolve(if head(f) === piecewise then f else piecewise_expand(f), if head(g) === piecewise then g else piecewise_expand(g), xs, ys) else null
  let sep = if pw === null and is_list(xs) and is_list(ys) and length(xs) > 1 and length(xs) == length(ys) and gc === automatic then calc_convolve_sep(f, g, xs, ys) else null
  if not (pw === null) then pw else if not (sep === null) then sep else calc_convolve2(f, g, xs, ys, gc)
}
# several variables, f and g products of factors of one variable each (exp(-x^2 - y^2), unit_box(x, y),
# dirac_delta(x, y)): the integral over the whole space is the product of the convolutions in each variable
# (Fubini); null when a factor holds two variables or a convolution in one variable has no closed form
fn calc_convolve_sep(f, g, xs, ys) = {
  let sf = nl_sep(f, xs)
  let sg = nl_sep(g, xs)
  if sf === null or sg === null then null else {
    let rs = map(i => calc_convolve(sf[1][i], sg[1][i], xs[i], ys[i], automatic), range(length(xs)))
    if some(rs, r => not free_of(r, integrate) or not free_of(r, convolve) or head(r) === failure) then null else simplify(sf[2]*sg[2]*product(rs))
  }
}
fn calc_convolve2(f, g, xs, ys, gc) = {
  let xl = if is_list(xs) then xs else [xs]
  let yl = if is_list(ys) then ys else [ys]
  let rules = map(i => xl[i] -> yl[i] - xl[i], range(1, length(xl)))
  let ranges = map(v => [v, -inf, inf], xl)
  let body = f*rewrite(g, rules)
  simplify(if gc === automatic then apply(integrate, join([body], ranges)) else integrate(body, ranges[1], generate_conditions: gc))
}
fn convolve(f, g, x, y; assumptions = automatic, generate_conditions = automatic) =
  if assumptions === automatic then calc_convolve(f, g, x, y, generate_conditions) else assuming(assumptions, calc_convolve(f, g, x, y, generate_conditions))

# dt(e, x): the total derivative of e in x, every other symbol a function of x whose derivative is dt(s, x);
# dt(e): the total differential, the sum of the partial derivatives in each symbol times dt(s); dt(e, x1, x2, ...)
# in turn
fn calc_dt1(e0, x, cs) = {
  # (the constants of a left derivative are those of this call: dropped here, put back by calc_dt_left)
  let e = rewrite(e0, dt(s_, t_, o_) :> dt(s, t))
  let ss = select(calc_syms(e), s => not (s === x) and count(cs, s) == 0 and not calc_dt_const(s))
  let rules = join([dt(s_, [x, k_]) :> derivative(k)(calc_dtf(s))(x), dt(s_, x) :> derivative(1)(calc_dtf(s))(x)], map(s => s -> calc_dtf(s)(x), ss))
  let r = calc_dt_drop(d(rewrite(e, rules), x), cs)
  rewrite(r, [derivative(k_)(calc_dtf(s_))(t_) :> (if k == 1 then calc_dt_left(s, t, cs) else calc_dt_left(s, [t, k], cs)), calc_dtf(s_)(t_) :> s])
}
# a symbol with the attribute `constant` is a constant of dt, and so is every call of a function with it: its
# derivatives are 0
fn calc_dt_const(s) = is_symbol(s) and member_of(attributes(s), constant)
fn calc_dt_drop(r, cs) = rewrite(r, (derivative(ks__)(f_)(as___) when is_symbol(f) and (calc_dt_const(f) or count(cs, f) > 0)) :> 0)
fn calc_dt_consts(cs) = if is_list(cs) then cs else [cs]
# the differential of a symbol under the constants of the call
fn calc_dt_sym(s, cs) = if length(cs) == 0 then dt(s) else dt(s, constants: cs)
# the total derivative of a symbol, left as it is; with the constants it was taken under (they stay constants when the
# derivative is evaluated again)
fn calc_dt_left(s, t, cs) = if length(cs) == 0 then dt(s, t) else dt(s, t, constants: cs)
rule dt(s_, t_) := 1 when is_symbol(s) and s === t
# calc_nopat(e): whether e contains no pattern (rules of dt are built with dt(s_, x) on their left side)
fn calc_nopat(e) = if is_atom(e) then true else not (head(e) === any) and every(apply(list, e), calc_nopat)
fn dt(e; constants = []) when (not is_symbol(e) or is_numeric(e) or calc_dt_const(e)) and calc_nopat(e) = {
  let cs = calc_dt_consts(constants)
  if is_numeric(e) or calc_dt_const(e) then 0 else expand(calc_total(map(s => calc_dt_drop(d(e, s), cs)*calc_dt_sym(s, cs), select(calc_syms(e), s => count(cs, s) == 0 and not calc_dt_const(s)))))
}
fn dt(e, specs...; constants = []) when length(specs) > 0 and (not is_symbol(e) or is_numeric(e) or calc_dt_const(e)) and calc_nopat(e) =
  fold((g, s) => if is_list(s) then nest(t => calc_dt1(t, s[1], calc_dt_consts(constants)), g, s[2]) else calc_dt1(g, s, calc_dt_consts(constants)), e, specs)

# inverse_function(f): the inverse of a named elementary function (sin -> asin, exp -> log, ...), or of a function
# of one argument whose equation f(y) == x solve can invert (the first solution, its constants c(k) set to 0); otherwise it stays unevaluated
fn calc_inverse_table() = [sin -> asin, cos -> acos, tan -> atan, cot -> acot, sec -> asec, csc -> acsc,
  asin -> sin, acos -> cos, atan -> tan, acot -> cot, asec -> sec, acsc -> csc, sinh -> asinh, cosh -> acosh,
  tanh -> atanh, coth -> acoth, sech -> asech, csch -> acsch, asinh -> sinh, acosh -> cosh, atanh -> tanh,
  acoth -> coth, asech -> sech, acsch -> csch, exp -> log, log -> exp, sqrt -> (t => t^2), identity -> identity,
  product_log -> (t => t*exp(t)), erf -> inverse_erf, erfc -> inverse_erfc, inverse_erf -> erf, inverse_erfc -> erfc]
rule inverse_function(inverse_function(f_)) := f
# the derivative of the inverse of a named function: 1/f'(f^-1(x))
rule derivative(1)(inverse_function(f_))(x_) := 1/derivative(1)(f)(inverse_function(f)(x)) when is_symbol(f)
# the inverse of a function given on a domain, &(conditional_expression(g(&1), cond(&1))): the solutions of
# g(y) == x and cond(y), each with its condition on y made a condition on x by reduce over the reals; the inverse
# when exactly one of them has a condition that is not false (and no generated parameter)
fn calc_inv_branch(v) = if head(v) === conditional_expression then [v[1], reduce(v[2], calc_inv_x, reals)] else [v, true]
fn calc_inv_cond(f) = {
  let g = f(calc_inv_y)
  let sols = check(solve(g[1] == calc_inv_x and g[2], calc_inv_y), null)
  let bs = if is_list(sols) then select(map(s => calc_inv_branch(rewrite(calc_inv_y, s[1])), sols), b => not (b[2] === false)) else []
  if length(bs) == 1 and free_of(bs, c) and free_of(bs, calc_inv_y) and free_of(bs, failure) and free_of(bs, reduce) then
    apply(`fn`, [[`&1`], rewrite(if bs[1][2] === true then bs[1][1] else conditional_expression(bs[1][1], bs[1][2]), calc_inv_x -> `&1`)])
  else null
}
rule inverse_function(f_) := calc_inv_cond(f) when not is_symbol(f) and head(f(calc_inv_y)) === conditional_expression and not (calc_inv_cond(f) === null)
rule inverse_function(f_) := rewrite(f, calc_inverse_table()) when is_symbol(f) and some(calc_inverse_table(), r => r[1] === f)
rule inverse_function(f_) := {
  let sols = solve(f(calc_inv_y) == calc_inv_x, calc_inv_y)
  let v0 = rewrite(calc_inv_y, sols[1])
  let v = rewrite(if head(v0) === conditional_expression then v0[1] else v0, c(k_) :> 0)
  apply(`fn`, [[`&1`], rewrite(v, calc_inv_x -> `&1`)])
} when not is_symbol(f) and is_list(solve(f(calc_inv_y) == calc_inv_x, calc_inv_y)) and length(solve(f(calc_inv_y) == calc_inv_x, calc_inv_y)) > 0
# the value at a real number of an inverse without a closed form: the real solution y of f(y) == c when it is the
# only one (solve over the reals lists every real solution; the equation with its functions expanded, as beta(y, 4)
# into a rational function, when solve does not take it as it is); null when there is none or more than one
fn calc_inv_real1(e, y) = {
  let s = check(solve(e, y, reals), null)
  if is_list(s) and length(s) == 1 and length(s[1]) == 1 and not (head(rewrite(y, s[1])) === conditional_expression) then rewrite(y, s[1]) else null
}
fn calc_inv_real(e, y) = {
  let v = calc_inv_real1(e, y)
  if v === null and not (function_expand(e) === e) then calc_inv_real1(function_expand(e), y) else v
}
fn calc_inv_at(c) = is_numeric(c) and calc_real(c)
rule inverse_function(f_)(c_) := calc_inv_real(f(calc_inv_y) == c, calc_inv_y) when not is_symbol(f) and calc_inv_at(c) and not (calc_inv_real(f(calc_inv_y) == c, calc_inv_y) === null)
# inverse_function(f, k, m): the inverse in the k-th of m arguments, at real numbers: the real y with
# f(c1, .., y, .., cm) == ck when it is the only one
fn calc_inv_args(cs, k, y) = map(j => if j == k then y else cs[j], range(1, length(cs)))
# inverse_function(f, k, m) itself, as a function of m arguments, when solve gives exactly one solution y of
# f(a_1, .., y, .., a_m) == a_k (y in the k-th place) without generated parameters; its condition is kept
fn calc_inv_slots(m) = take([`&1`, `&2`, `&3`, `&4`], m)
fn calc_inv_multi(f, k, m) = {
  let ps = map(j => calc_inv_p(j), range(1, m))
  let sols = check(solve(apply(f, calc_inv_args(ps, k, calc_inv_y)) == calc_inv_p(k), calc_inv_y), null)
  if is_list(sols) and length(sols) == 1 and length(sols[1]) == 1 and free_of(sols, c) and free_of(rewrite(calc_inv_y, sols[1]), calc_inv_y) then
    apply(`fn`, [calc_inv_slots(m), rewrite(rewrite(calc_inv_y, sols[1]), map(j => calc_inv_p(j) -> calc_inv_slots(m)[j], range(1, m)))])
  else null
}
rule inverse_function(f_, k_, m_) := calc_inv_multi(f, k, m) when is_integer(k) and is_integer(m) and 1 <= k and k <= m and m >= 2 and m <= 4 and not is_symbol(f) and not (calc_inv_multi(f, k, m) === null)
rule inverse_function(f_, k_, m_)(cs__) := calc_inv_real(apply(f, calc_inv_args(cs, k, calc_inv_y)) == cs[k], calc_inv_y) when is_integer(k) and is_integer(m) and length(cs) == m and 1 <= k and k <= m and every(cs, calc_inv_at) and not (calc_inv_real(apply(f, calc_inv_args(cs, k, calc_inv_y)) == cs[k], calc_inv_y) === null)

# --- the inverse Laplace transform at a number: the fixed Talbot contour ---

# calc_talbot(f, s, t, m): f(t) for a number t > 0 from F(s) = f by the Bromwich integral on the deformed contour
# s(u) = r u (cot(u) + im), -pi < u < pi, r = 2 m/(5 t), with the trapezoidal rule in m nodes (Abate and Valko, Int.
# J. Numer. Meth. Eng. 60 (2004) 979-993): (r/m) (F(r) exp(r t)/2 + sum over k < m of re(exp(t s(u_k)) F(s(u_k))
# (1 + im sigma(u_k)))), u_k = k pi/m, sigma(u) = u + (u cot(u) - 1) cot(u); about 0.6 m digits when every
# singularity of F lies left of the contour and F is real on the real axis, the sums taken at 2 m digits. The caller
# compares two m (contours scaled apart) before it takes the value.
fn calc_talbot(f, s, t, m) = {
  let r = 2*m/(5*t)
  let node = u => r*u*(cot(u) + im)
  let sig = u => u + (u*cot(u) - 1)*cot(u)
  let term = k => re(n(exp(t*node(k*pi/m))*rewrite(f, s -> node(k*pi/m))*(1 + im*sig(k*pi/m)), 2*m))
  # (the sum cancels digits: 20 are asked of the total, the caller keeps machine precision)
  n(r/m*(n(exp(r*t)*rewrite(f, s -> r), 2*m)/2 + calc_total(map(term, range(1, m - 1)))), 20)
}

# --- Hankel and Hilbert transforms ---

# calc_at(g, s): g(s) computed for a symbol in place of s and then evaluated at s (numbers take the closed form)
fn calc_at(g, s) = if is_symbol(s) and not is_numeric(s) then g(s) else rewrite(g(calc_at_s), calc_at_s -> s)

# hankel_transform(f, r, s), (f, r, s, nu): the Hankel transform integrate(f(r) bessel_j(nu, s r) r, [r, 0, inf])
# (nu = 0) from closed forms for the summands c r^mu, c r^mu exp(-a r), c r^mu exp(-a r^2), c r^nu (r^2 + a^2)^-p and
# c g(r) dirac_delta(r - b) (DLMF 10.22.43, 10.22.49, 10.22.51; Erdelyi et al., Tables of Integral Transforms II,
# ch. 8); a summand of another form leaves the transform unevaluated. inverse_hankel_transform(g, s, r, nu) is the
# same integral (the transform is its own inverse).
# u is a pole of gamma: the summand's formula fails there (its own integral diverges), and the summand declines so
# that the whole f goes to the Mellin product instead of a failure
fn calc_hk_pole(u) = is_number(u) and is_integer(u) and u <= 0
# the decay rate a of exp(-a r) or exp(-a r^2) is a real number <= 0: the integral diverges
fn calc_hk_grows(a) = is_number(a) and is_real(a) and a <= 0
fn calc_hankel_term(f, r, s, nu) = {
  let lg = simplify(r*d(f, r)/f)
  let lg1 = simplify(d(lg, r))
  if free_of(lg, r) then {
    let mu = lg
    let c = simplify(f/r^mu)
    # c r^mu only (r d(f)/f may lose r for a step or a delta, as for unit_step(a - r))
    if free_of(c, r) and not calc_hk_pole((nu + mu + 2)/2) and not calc_hk_pole((nu - mu)/2) then c*2^(mu + 1)*gamma((nu + mu + 2)/2)/gamma((nu - mu)/2)*s^(-mu - 2) else null
  } else if free_of(lg1, r) then {
    let a = -lg1
    let mu = simplify(lg + a*r)
    let c = simplify(f/(r^mu*exp(-a*r)))
    if free_of(mu, r) and free_of(c, r) and not calc_hk_pole(mu + nu + 2) and not calc_hk_grows(a) then simplify(c*gamma(mu + nu + 2)*(s/2)^nu/(gamma(nu + 1)*a^(mu + nu + 2))*hypergeometric_2f1((mu + nu + 2)/2, (mu + nu + 3)/2, nu + 1, -s^2/a^2)) else null
  } else if free_of(simplify(lg1/r), r) then {
    let a = -simplify(lg1/r)/4
    let mu = simplify(lg + 2*a*r^2)
    let c = simplify(f/(r^mu*exp(-a*r^2)))
    if free_of(mu, r) and free_of(c, r) and not calc_hk_pole((mu + nu + 2)/2) and not calc_hk_grows(a) then simplify(c*gamma((mu + nu + 2)/2)*(s/2)^nu/(2*gamma(nu + 1)*a^((mu + nu + 2)/2))*hypergeometric_1f1((mu + nu + 2)/2, nu + 1, -s^2/(4*a))) else null
  } else {
    let fs = calc_factors(f)
    let dep = select(fs, g => not free_of(g, r))
    let c = product(select(fs, g => free_of(g, r)))
    let others = if nu === 0 then dep else select(dep, g => not (g === r^nu))
    let deltas = select(dep, g => head(g) === dirac_delta)
    if length(others) == 1 and length(dep) == (if nu === 0 then 1 else 2) and head(others[1]) === pow and free_of(expand(others[1][1] - r^2), r) and free_of(others[1][2], r) then {
      let a = sqrt(expand(others[1][1] - r^2))
      let p = -others[1][2]
      simplify(c*a^(nu + 1 - p)*s^(p - 1)*bessel_k(nu + 1 - p, a*s)/(2^(p - 1)*gamma(p)))
    } else if length(deltas) == 1 and free_of(expand(deltas[1][1] - r), r) then {
      let b = -expand(deltas[1][1] - r)
      let g2 = product(select(dep, g => not (head(g) === dirac_delta)))
      c*rewrite(g2, r -> b)*b*bessel_j(nu, s*b)
    } else null
  }
}
# c cos(a r) and c sin(a r), and c cos(a r)/(r^2 + b^2) and c sin(a r)/(r^2 + b^2), order 0, or null.
# - cos(a r), sin(a r) have no classical transform; their generalized (Abel) one, the convention of fourier_transform(1),
#   is the limit e -> 0+ of the transform of exp(-(e -+ i a) r), (e -+ i a)/((e -+ i a)^2 + s^2)^(3/2) (DLMF 10.22.49
#   at nu = 0, mu = 1): its real part -a heaviside_theta(a - s)/(a^2 - s^2)^(3/2) for cos, and -a heaviside_theta(s -
#   a)/(s^2 - a^2)^(3/2) for sin (the derivatives in a of the transforms of sin(a r)/r and cos(a r)/r);
# - with 1/(r^2 + b^2): F(a) = integrate(r bessel_j(0, s r) cos(a r)/(r^2 + b^2)) satisfies F'' - b^2 F = -(the
#   transform of cos(a r)) = 0 for 0 < a < s, F is even and F(0) = bessel_k(0, b s) (the rule for (r^2 + a^2)^-p below), so F =
#   cosh(a b) bessel_k(0, b s) for s >= a; the sine integral is (pi/2) exp(-a b) bessel_i(0, b s) for s <= a
#   (Gradshteyn and Ryzhik 6.737; both integrals converge at s = a and are continuous there). The other ranges
#   are incomplete Bessel integrals without a closed form, so the value carries its range as conditional_expression (b = (b^2)^(1/2), the root with re > 0).
# A symbolic a is taken positive, the generic answer as for exp(-a r).
fn calc_hk_trig(f, r, s) = {
  let fs = calc_factors(f)
  let dep = select(fs, g => not free_of(g, r))
  let c = product(select(fs, g => free_of(g, r)))
  let tr = select(dep, g => head(g) === cos or head(g) === sin)
  let a0 = if length(tr) == 1 then simplify(tr[1][1]/r) else null
  let ok = not (a0 === null) and free_of(a0, r) and not (a0 === 0) and (not is_number(a0) or (is_real(a0) and a0 != 0)) and free_of(a0, im)
  if not ok then null else {
    let t = tr[1]
    let a = if is_number(a0) then abs(a0) else a0
    let sg = if is_number(a0) and head(t) === sin and a0 < 0 then -1 else 1
    let rest = select(dep, g => not (g === t))
    if length(rest) == 0 then {
      if head(t) === cos then -c*a*heaviside_theta(a - s)/(a^2 - s^2)^(3/2) else -sg*c*a*heaviside_theta(s - a)/(s^2 - a^2)^(3/2)
    } else if length(rest) == 1 and head(rest[1]) === pow and rest[1][2] === -1 and free_of(expand(rest[1][1] - r^2), r) then {
      let b2 = expand(rest[1][1] - r^2)
      let be = b2^(1/2)
      if b2 === 0 or (is_number(b2) and not (is_real(b2) and b2 > 0)) then null
      else if head(t) === cos then conditional_expression(c*cosh(a*be)*bessel_k(0, be*s), s >= a)
      else conditional_expression(sg*c*pi/2*exp(-a*be)*bessel_i(0, be*s), s <= a)
    } else null
  }
}
# a value with a range: the value where the range holds, null where it fails, the conditional value otherwise
fn calc_hk_resolve(v) =
  if v === undefined then null
  else if v === null or not (head(v) === conditional_expression) then v
  else {
    let c = simplify(v[2])
    if c === true then v[1] else if c === false then null else conditional_expression(v[1], c)
  }
fn calc_hankel(f, r, s, nu) = {
  let tv = if nu === 0 then calc_hk_trig(expand(f), r, s) else null
  if not (tv === null) then tv else calc_hankel0(f, r, s, nu)
}
fn calc_hankel0(f, r, s, nu) = {
  let ts = map(t => calc_hankel_term(t, r, s, nu), calc_terms(expand(f)))
  # a summand without a closed form, or whose own integral diverges (a pole of gamma, as for the summands 1/r^2
  # and exp(-m r)/r^2 of a convergent (1 - exp(-m r))/r^2): the whole f by the Mellin product
  if is_failure(ts) or some(ts, t => is_failure(t) or t === null) then calc_hankel_mb(f, r, s, nu) else simplify(calc_total(ts))
}

# --- transforms as inverse Mellin transforms of products (Mellin-Parseval) ---

# When f has the Mellin transform F(z) on the strip a < re(z) < b, the Hankel transform H(s) = integrate(f(r)
# bessel_j(nu, s r) r, [r, 0, inf]) has the Mellin transform M[H](w) = M[bessel_j(nu, t)](w) F(2 - w) on the strip
# max(-re(nu), 2 - b) < re(w) < min(3/2, 2 - a), and the Mellin convolution of f and g has the transform F(z) G(z) on
# the intersection of their strips (Titchmarsh 1948, sections 1.5 and 2.15; Paris and Kaminski 2001, section 3.1).
# The product is written with gamma functions only (sin(pi u) = pi/(gamma(u) gamma(1 - u)), cos(pi u) = pi/(gamma(1/2 +
# u) gamma(1/2 - u)), and their reciprocals) and inverted by inverse_mellin_transform on that strip. The residue series
# closed to the left is the function on all of x > 0 only when the product of the gamma factors gamma(a w + c)^e has
# decay exponent sum(e |a|) > 0 (the Mellin-Barnes integral converges absolutely and is analytic in a sector about the
# positive axis), or decay exponent 0 and sum(e a) > 0 (the case q > p of a Meijer G-function, whose series in x
# converges everywhere); otherwise (as for p = q, a function with a jump at x = 1) the transform declines.

# the strip [lo, hi, rest] of a Mellin transform's condition c in z (re(z) bounds; -inf, inf for an open side; rest the
# conjunction of the parts free of z), or null for a condition of another form
fn calc_mstrip(c, z) = {
  let cs = if not is_atom(c) and head(c) === `and` then apply(list, c) else [c]
  let t = calc_mstrip_t
  var lo = -inf
  var hi = inf
  var rest = true
  var ok = true
  for q in cs {
    if free_of(q, z) then rest = rest and q
    else if (head(q) === less or head(q) === greater) and length(q) == 2 then {
      let dd = if head(q) === less then q[1] - q[2] else q[2] - q[1]
      let e = expand(rewrite(dd, re(u_) :> calc_mstrip_re(u, z, t)))
      let k = coefficient(e, t, 1)
      let d = expand(e - k*t)
      if not free_of(e, z) or not free_of(e, calc_mstrip_bad) or not is_number(k) or k == 0 or not free_of(d, t) then ok = false
      else if k > 0 then hi = min(hi, -d/k)
      else lo = max(lo, -d/k)
    } else ok = false
  }
  if ok then [lo, hi, rest] else null
}
fn calc_mstrip_re(u, z, t) = {
  let k = coefficient(expand(u), z, 1)
  let d = expand(u - k*z)
  if is_number(k) and is_real(k) and free_of(d, z) then k*t + re(d) else calc_mstrip_bad
}

# e with sin, cos, csc, sec of pi (a w + c) written with gamma functions
fn calc_gamma_form(e, w) = rewrite(e, [
  sin(u_) :> (if free_of(u, w) then sin(u) else pi/(gamma(u/pi)*gamma(1 - u/pi))),
  cos(u_) :> (if free_of(u, w) then cos(u) else pi/(gamma(1/2 + u/pi)*gamma(1/2 - u/pi))),
  csc(u_) :> (if free_of(u, w) then csc(u) else gamma(u/pi)*gamma(1 - u/pi)/pi),
  sec(u_) :> (if free_of(u, w) then sec(u) else gamma(1/2 + u/pi)*gamma(1/2 - u/pi)/pi)])

# [sum(e |a|), sum(e a)] over the gamma factors gamma(a w + c)^e of the product g, or null when a factor in w is not a
# gamma power, a power c^w or rational in w
fn calc_mb_slope(u, w) = {
  let k = coefficient(expand(u), w, 1)
  if is_number(k) and is_real(k) and k != 0 and free_of(expand(u - k*w), w) then k else null
}
fn calc_mb_weight(g, w) =
  if free_of(g, w) then [0, 0]
  else if head(g) === gamma then (if calc_mb_slope(g[1], w) === null then null else [abs(calc_mb_slope(g[1], w)), calc_mb_slope(g[1], w)])
  else if head(g) === pow and free_of(g[1], w) then [0, 0]
  else if head(g) === pow and head(g[1]) === gamma and is_integer(g[2]) then (if calc_mb_slope(g[1][1], w) === null then null else [g[2]*abs(calc_mb_slope(g[1][1], w)), g[2]*calc_mb_slope(g[1][1], w)])
  else if head(g) === pow and is_integer(g[2]) and is_polynomial_expression(g[1], [w]) then [0, 0]
  else if is_polynomial_expression(g, [w]) then [0, 0]
  else null
fn calc_mb_closes_left(g, w) = {
  let ws = map(f => calc_mb_weight(f, w), calc_factors(g))
  if some(ws, p => p === null) then false else {
    let dl = calc_total(map(p => p[1], ws))
    let ka = calc_total(map(p => p[2], ws))
    dl > 0 or (dl == 0 and ka > 0)
  }
}

# The balanced case sum(e |a|) = sum(e a) = 0 (p = q): by Stirling's formula the integrand behaves like (K/x)^w with
# K = C prod |a|^(e a) (C^w the power of the product), so the residues on the left give the function for x < K and
# those on the right (closing to the right) for x > K, and the two may differ (a jump at x = K; Paris and Kaminski
# 2001, section 2.4; Luke 1969, 5.2 for the G-function with p = q). inverse_mellin_transform gives both sides through
# the G-function. Since nothing in that route sees the side x > K by itself, the result is accepted only when its
# forward Mellin transform, by quadrature over (0, K) and (K, inf) at two points of the strip with the parameters
# at sample values, agrees with the product (an independent check of both sides).
fn calc_mb_balanced(g, w) = {
  let ws = map(f => calc_mb_weight(f, w), calc_factors(g))
  if some(ws, p => p === null) then false else calc_total(map(p => p[1], ws)) == 0 and calc_total(map(p => p[2], ws)) == 0
}
fn calc_mb_radius_f(f, w) =
  if free_of(f, w) then 1
  else if head(f) === gamma then abs(calc_mb_slope(f[1], w))^calc_mb_slope(f[1], w)
  else if head(f) === pow and head(f[1]) === gamma and is_integer(f[2]) then abs(calc_mb_slope(f[1][1], w))^(f[2]*calc_mb_slope(f[1][1], w))
  else if head(f) === pow and free_of(f[1], w) then f[1]^coefficient(expand(f[2]), w, 1)
  else 1
fn calc_mb_radius(g, w) = simplify(product(map(f => calc_mb_radius_f(f, w), calc_factors(g))))
# v on one side of k: its steps replaced by their value there
fn calc_mb_side(v, x, pts) = rewrite(v, [heaviside_theta(z_) :> calc_mb_step(heaviside_theta(z), z, x, pts), unit_step(z_) :> calc_mb_step(unit_step(z), z, x, pts)])
# a step whose argument has one sign at every sample point of a side: 1 or 0 there (the jump of the balanced case
# is at k, between the sides)
fn calc_mb_step(st, z, x, pts) = {
  let vals = map(p => n(rewrite(z, x -> p)), pts)
  if every(vals, q => is_number(q) and is_real(q) and q > 0) then 1
  else if every(vals, q => is_number(q) and is_real(q) and q < 0) then 0
  else st
}
# integrate(f(t), [t, 0, inf]) with fi on (0, k) and fo on (k, inf), each smooth inside, with integrable endpoint
# singularities and algebraic decay: tanh-sinh nodes on (0, k), t = k/(1 + exp(-2 y)), and exp-sinh nodes on (k,
# inf), t = k + exp(y), y = (pi/2) sinh(j h), h = 1/16, |j h| <= 9/2 (Takahasi and Mori 1974; Mori and Sugihara
# 2001): at most 145 nodes a side at machine precision (a fixed amount of work), errors far below 10^-6 for such
# integrands. The nodes nearest k come first, and the first value that is not a number (a candidate that is complex on
# the axis, or a function that does not evaluate there) ends the sum: null.
fn calc_mb_node_in(j, k) = {
  let u = n(j/16)
  let y = n(pi/2)*sinh(u)
  let sg = 1/(1 + exp(-2*y))
  let t = if y < 0 then k*sg else k - k/(1 + exp(2*y))
  [t, k/16*n(pi/2)*cosh(u)*2*sg*(1 - sg)]
}
fn calc_mb_node_out(j, k) = {
  let u = n(j/16)
  let y = n(pi/2)*sinh(u)
  [k + exp(y), exp(y)*n(pi/2)*cosh(u)/16]
}
fn calc_mb_de(fi, fo, k) = {
  var acc = 0
  var ok = true
  for j in range(-72, 72) {
    for side in [1, 2] {
      if ok then {
        let tw = if side == 1 then calc_mb_node_in(-j, k) else calc_mb_node_out(j, k)
        let t = tw[1]
        let wt = tw[2]
        let inside = if side == 1 then t > 0 and t < k and wt > 10^-300 else t > k and wt < 10^300
        if inside then {
          let fv = n(if side == 1 then fi(t) else fo(t))
          if is_number(fv) then acc = acc + wt*fv else ok = false
        } else null
      } else null
    }
  }
  if ok then acc else null
}
# the candidate for quadrature: a pFq(a, 1; 2, b; z) with p = q + 1 >= 3 written by the shifted series as
# prod(b - 1)/(prod(a - 1) z) ((p-1)F(q-1)(a - 1; b - 1; z) - 1) (k -> k - 1 in the sum; DLMF 16.4 for z = 1), whose
# value near z = 1 is that of a 2F1 (the pFq series converges too slowly there), and the numbers made machine numbers
fn calc_mb_numeric(v) = n(rewrite(v, hypergeometric_pfq(as_, bs_, z_) :> calc_pfq_shift(as, bs, z)))
fn calc_pfq_shift(as, bs, z) = {
  let i = if is_list(as) and is_list(bs) and length(as) >= 3 and length(as) == length(bs) + 1 then select(range(length(as)), k => as[k] === 1) else []
  let j = if length(i) == 0 then [] else select(range(length(bs)), k => bs[k] === 2)
  let a2 = if length(j) == 0 then [] else delete(as, i[1])
  let b2 = if length(j) == 0 then [] else delete(bs, j[1])
  if length(j) == 0 or some(a2, a => a === 1) or some(b2, b => is_integer(b) and b <= 1) then hypergeometric_pfq(as, bs, z)
  else fold((u, t) => u*(t - 1), 1, b2)/(fold((u, t) => u*(t - 1), 1, a2)*z)*(hypergeometric_pfq(a2 - 1, b2 - 1, z) - 1)
}
fn calc_mb_check(g, w, x, v, lo, hi) = {
  let ps = select(union(calc_syms(g), calc_syms(v)), p => not (p === w) and not (p === x))
  let vals = [3/4, 5/7, 4/3, 6/5]
  if length(ps) > length(vals) then false else {
    let rl = map(i => ps[i] -> vals[i], range(length(ps)))
    let gs = rewrite(g, rl)
    let vs = calc_mb_numeric(rewrite(v, rl))
    let k = n(rewrite(calc_mb_radius(g, w), rl))
    let l0 = rewrite(lo, rl)
    let top = if hi === inf then l0 + 2 else rewrite(hi, rl)
    # two points inside the strip, away from the integers and half-integers where removable singularities of the
    # gamma ratio sit
    let pts = [l0 + 3713*(top - l0)/10000, l0 + 6871*(top - l0)/10000]
    # the candidate on each side of k with its steps decided there (the pieces of the other side, as a 2F1 past its
    # cut, would be evaluated at every node only to be multiplied by 0)
    let vin = if is_number(k) and k > 0 then calc_mb_side(vs, x, [k/1000, k/2, 99*k/100]) else vs
    let vout = if is_number(k) and k > 0 then calc_mb_side(vs, x, [101*k/100, 2*k, 1000*k]) else vs
    if not is_number(n(l0)) or not is_number(n(top)) or not is_number(k) or not (k > 0) then false else not some(pts, w0 => {
      # a fixed number of nodes (work, not time, so every machine decides alike): adaptive quadrature spent minutes
      # on the hypergeometric pieces and ran on for a candidate that grows at infinity
      let iv = calc_mb_de(u => rewrite(vin, x -> u)*u^(w0 - 1), u => rewrite(vout, x -> u)*u^(w0 - 1), k)
      let gv = n(rewrite(gs, w -> w0))
      not (is_number(iv) and is_number(gv) and abs(iv - gv) <= 10^-6*(1 + abs(gv)))
    })
  }
}

# A gamma factor gamma(k w + c) whose poles fall on both sides of the strip lo < re(w) < hi (the first pole -c/k of
# gamma(-w) at the strip's left edge 0) is written gamma(u + N)/(u (u + 1) ... (u + N - 1)), u = k w + c, with N the
# least shift that puts every pole of gamma(u + N) on one side; the rational factors keep the poles in between, on
# the side where they lie. The inversion then takes the contour at the middle of the strip (any line inside it gives
# the same integral), so that a pole on an edge is on the right side of it.
fn calc_mb_sep_f(f, w, lo, hi) = {
  let base = if head(f) === pow and is_integer(f[2]) and f[2] > 0 then f[1] else f
  let e = if head(f) === pow and is_integer(f[2]) and f[2] > 0 then f[2] else 1
  let k = if head(base) === gamma then calc_mb_slope(base[1], w) else null
  if k === null then f else {
    let u = base[1]
    let p0 = -expand(u - k*w)/k
    let nn = if k < 0 and p0 <= lo then floor((lo - p0)*abs(k)) + 1 else if k > 0 and p0 >= hi then floor((p0 - lo)*k) + 1 else 0
    if nn == 0 or nn > 20 then f else (gamma(u + nn)/product(map(j => u + j, range(0, nn - 1))))^e
  }
}
fn calc_mb_sep(g, w, lo, hi) =
  if not (is_number(n(lo)) and (hi === inf or is_number(n(hi)))) then g
  else product(map(f => calc_mb_sep_f(f, w, lo, hi), calc_factors(g)))

# the inverse Mellin transform of the product g in w at x on the strip lo < re(w) < hi, or null
fn calc_mb_invert(g, w, x, lo, hi) = {
  let g2 = ex_all_num(calc_gamma_form(g, w))
  let g3 = if head(g2) === add then simplify(g2) else g2
  let bal = not (lo === -inf) and calc_mb_balanced(g3, w)
  let mid = if hi === inf then lo + 1/2 else (lo + hi)/2
  if lo === -inf or not (simplify(lo < hi) === true) or not (bal or calc_mb_closes_left(g3, w)) then null else {
    let v = inverse_mellin_transform(calc_mb_sep(g3, w, lo, hi), w, x, assumptions: mid < re(w) and re(w) < hi)
    if not (free_of(v, inverse_mellin_transform) and free_of(v, mellin_transform) and free_of(v, sum) and not (head(v) === failure)) then null
    else if bal and not (free_of(v, meijer_g) and calc_mb_check(g3, w, x, v, lo, hi)) then null
    else v
  }
}

# the Hankel transform of order nu by the Mellin product, or null. f is the Meijer G-function its Mellin transform
# defines, and the Hankel transform of a G-function is again one (Luke 1969, 5.6; Prudnikov, Brychkov and Marichev,
# Integrals and Series 3, 1990, 2.24.1; Adamchik and Marichev, ISSAC 1990), which inverse_mellin_transform reduces
# to named functions where a reduction exists. In detail:
# - the strips are checked as above; outside them the transform stays unevaluated;
# - a Mellin transform that needs the scale of a symbolic parameter (f(a r), a^2/r^2) is taken for positive
#   parameters, the generic answer as for exp(-a r) (no condition is attached without generate_conditions);
# - f with a limit L != 0 at infinity (erf(r), sin_integral(r^2)) has no classical transform; its generalized (Abel)
#   transform lim integrate(exp(-e r) f bessel_j(nu, s r) r) as e -> 0+ is that of f - L plus L times the one of 1,
#   which is 0 for nu = 0 and s > 0 (the term L dirac_delta(s)/s at s = 0 is left out, as in fourier_transform's
#   value of 1 away from 0) and L 2 gamma(1 + nu/2)/(gamma(nu/2) s^2) otherwise (DLMF 10.22.43 continued);
# - a G-function with p = q left by the inversion is also tried as G^{n,m}_{q,p}(1/x | 1 - b; 1 - a) (DLMF 16.19.1),
#   whose Slater sum may have simple poles where the original's has coincident ones.
fn calc_hankel_mb(f, r, s, nu) = {
  let v = calc_hankel_mb1(f, r, s, nu)
  let lim = if v === null then limit(f, r -> inf) else null
  if not (v === null) then calc_hk_gflip(v)
  else if lim === 0 or not calc_hk_finite(lim, r) then null else {
    let v2 = calc_hankel_mb1(f - lim, r, s, nu)
    if v2 === null then null else calc_hk_gflip(v2 + (if nu === 0 then 0 else lim*2*gamma(1 + nu/2)/(gamma(nu/2)*s^2)))
  }
}
fn calc_hk_finite(l, r) = free_of(l, r) and free_of(l, limit) and free_of(l, interval) and free_of(l, inf) and free_of(l, complex_infinity) and free_of(l, indeterminate) and not is_failure(l)
fn calc_hk_mellin(f, r, z) = {
  let mf = mellin_transform(f, r, z, generate_conditions: true)
  let ps = select(calc_syms(f), p => not (p === r))
  if head(mf) === conditional_expression or length(ps) == 0 then mf
  else mellin_transform(f, r, z, assumptions: apply(`and`, map(p => p > 0, ps)), generate_conditions: true)
}
fn calc_hankel_mb1(f, r, s, nu) = {
  let z = calc_mb_z
  let w = calc_mb_w
  let mf = calc_hk_mellin(f, r, z)
  let st = if head(mf) === conditional_expression then calc_mstrip(mf[2], z) else null
  if st === null then null else
    calc_mb_invert(2^(w - 1)*gamma((nu + w)/2)/gamma(1 + (nu - w)/2)*rewrite(mf[1], z -> 2 - w), w, s, max(-re(nu), 2 - st[2]), min(3/2, 2 - st[1]))
}
fn calc_hk_gflip1(ab, bb, x) = {
  let p = length(ab[1]) + length(ab[2])
  let q = length(bb[1]) + length(bb[2])
  let g = if p == q then meijer_g([1 - bb[1], 1 - bb[2]], [1 - ab[1], 1 - ab[2]], 1/x) else null
  if g === null or not free_of(g, meijer_g) then meijer_g(ab, bb, x) else g
}
fn calc_hk_gflip(v) = if free_of(v, meijer_g) then v else calc_hk_asinh(simplify(rewrite(v, meijer_g(ab_, bb_, x_) :> calc_hk_gflip1(ab, bb, x))))
# v = R asin(u)/u with R free of u: asin(u)/u is an even function of u, equal to asinh(t)/t with t^2 = -u^2 (the
# same power series), so v = R asinh(t)/t with t = (-u^2)^(1/2) (the Slater sum of a G-function at a negative
# argument, as for (1 - exp(-m r))/r^2)
fn calc_hk_asinh(v) = {
  let us = unique(cases([v], asin(u_) :> u, inf))
  let u = if length(us) == 1 then us[1] else null
  let rest = if u === null then null else simplify(v*u/asin(u))
  if u === null or not free_of(rest, u) then v else {
    let t = simplify((-u^2)^(1/2))
    simplify(rest*asinh(t)/t)
  }
}

# the Mellin convolution integrate(f(x) g(y/x)/x, [x, 0, inf]) by the Mellin product, or null; with gc, the
# conditions of the two transforms free of the transform variable as conditional_expression
fn calc_mconv_mb(f, g, x, y, gc) = {
  let z = calc_mb_z
  let mf = mellin_transform(f, x, z, generate_conditions: true)
  let mg = mellin_transform(g, x, z, generate_conditions: true)
  let sf = if head(mf) === conditional_expression then calc_mstrip(mf[2], z) else null
  let sg = if head(mg) === conditional_expression then calc_mstrip(mg[2], z) else null
  if sf === null or sg === null then null else {
    let v = calc_at(u => calc_mb_invert(mf[1]*mg[1], z, u, max(sf[1], sg[1]), min(sf[2], sg[2])), y)
    let c = simplify(sf[3] and sg[3])
    if v === null then null else if gc and not (c === true) then conditional_expression(v, c) else v
  }
}
# options: assumptions: (the transform computed under them), generate_conditions: true (the convergence conditions
# re(a) > 0 for a decay exp(-a r), and s >= 0, attached as conditional_expression)
fn calc_hk_cond(f, x, p) = {
  let a = simplify(-limit(d(f, x)/f, x -> inf))
  let c = if free_of(a, x) and not (a === 0) and not (head(a) === limit) then (re(a) > 0 and p >= 0) else p >= 0
  let pc = calc_hk_pcond(f, x)
  if pc === true then c else (pc and c)
}
# the parameters the Mellin transform needed positive (calc_hk_mellin): the value holds for them positive; for
# f = c (x^2 + p^2)^k, by continuation in p^2 over re(p^2) > 0, where re(x^2 + p^2) > 0 on the half-line keeps the
# power analytic (the reals p^2 <= 0 put its branch point or pole on the half-line)
fn calc_hk_pcond(f, x) = {
  let ps = select(calc_syms(f), p => not (p === x))
  let mf = if length(ps) == 0 then null else mellin_transform(f, x, calc_mb_z, generate_conditions: true)
  if length(ps) == 0 or head(mf) === conditional_expression then true
  else apply(`and`, map(p => if calc_hk_sqform(f, x, p) then re(p^2) > 0 else p > 0, ps))
}
fn calc_hk_sqform(f, x, p) = {
  let g = simplify(f/(x^2 + p^2)^exponent(simplify(f), x^2 + p^2))
  free_of(g, x) and free_of(g, p)
}
fn calc_hk_run(f, x, p, nu, asm, gc) = {
  # an option read in a condition of the definition arrives as its own name (not yet its default): no assumptions
  let v = if asm === automatic or is_symbol(asm) then calc_hk_resolve(calc_at(w => calc_hankel(f, x, w, nu), p)) else assuming(asm, calc_hk_resolve(calc_at(w => calc_hankel(f, x, w, nu), p)))
  if v === null or not gc then v else conditional_expression(v, calc_hk_cond(f, x, p))
}
fn hankel_transform(f, r, s; assumptions = automatic, generate_conditions = false) when not (calc_hk_run(f, r, s, 0, assumptions, false) === null) = calc_hk_run(f, r, s, 0, assumptions, generate_conditions)
fn hankel_transform(f, r, s, nu; assumptions = automatic, generate_conditions = false) when not (head(nu) === options) and not (calc_hk_run(f, r, s, nu, assumptions, false) === null) = calc_hk_run(f, r, s, nu, assumptions, generate_conditions)
fn inverse_hankel_transform(g, s, r; assumptions = automatic, generate_conditions = false) when not (calc_hk_run(g, s, r, 0, assumptions, false) === null) = calc_hk_run(g, s, r, 0, assumptions, generate_conditions)
fn inverse_hankel_transform(g, s, r, nu; assumptions = automatic, generate_conditions = false) when not (head(nu) === options) and not (calc_hk_run(g, s, r, nu, assumptions, false) === null) = calc_hk_run(g, s, r, nu, assumptions, generate_conditions)

# --- Fourier transforms of radial functions of two variables ---

# f(x, y) = h(r), r = sqrt(x^2 + y^2): with the default parameters the transform (1/(2 pi)) integrate(f exp(i (u x + v y)))
# over the plane is the Hankel transform of order 0 of h at rho = sqrt(u^2 + v^2) (the angular integral is 2 pi
# bessel_j(0, rho r); Stein and Weiss, Introduction to Fourier Analysis on Euclidean Spaces, ch. IV.1). The inverse
# is the same integral, and for an even f (a radial one) the cosine transform (2/pi) integrate over the quadrant of f
# cos(u x) cos(v y) equals it.
fn calc_radial(f, xy) = {
  let g = simplify(rewrite(f, [xy[1] -> calc_rad_r*cos(calc_rad_t), xy[2] -> calc_rad_r*sin(calc_rad_t)]), assumptions: calc_rad_r > 0)
  if free_of(g, calc_rad_t) and free_of(g, xy[1]) and free_of(g, xy[2]) then g else null
}
fn calc_fourier2(f, xy, uv) = {
  let h = calc_radial(f, xy)
  let ht = if h === null then null else hankel_transform(h, calc_rad_r, calc_rad_s)
  if h === null or head(ht) === hankel_transform or is_failure(ht) then null else simplify(rewrite(ht, calc_rad_s -> sqrt(uv[1]^2 + uv[2]^2)))
}
fn calc_two_syms(v) = is_list(v) and length(v) == 2 and every(v, is_symbol)
rule fourier_transform(f_, xy_, uv_) := calc_fourier2(f, xy, uv) when calc_two_syms(xy) and calc_two_syms(uv) and not (calc_fourier2(f, xy, uv) === null)
rule inverse_fourier_transform(f_, xy_, uv_) := calc_fourier2(f, xy, uv) when calc_two_syms(xy) and calc_two_syms(uv) and not (calc_fourier2(f, xy, uv) === null)
rule fourier_cos_transform(f_, xy_, uv_) := calc_fourier2(f, xy, uv) when calc_two_syms(xy) and calc_two_syms(uv) and not (calc_fourier2(f, xy, uv) === null)
rule inverse_fourier_cos_transform(f_, xy_, uv_) := calc_fourier2(f, xy, uv) when calc_two_syms(xy) and calc_two_syms(uv) and not (calc_fourier2(f, xy, uv) === null)

# hilbert_transform(f, t, s): the Hilbert transform (1/pi) PV integrate(f(t)/(s - t), [t, -inf, inf]), by linearity
# from H(sin(a t + b)) = -sign(a) cos(a s + b), H(cos(a t + b)) = sign(a) sin(a s + b), H(exp(im (a t + b))) =
# -im sign(a) exp(im (a s + b)), H(dirac_delta(t)) = 1/(pi s), H(constant) = 0, and for a rational function
# vanishing at infinity H((t - z)^-k) = im sign(im(z)) (s - z)^-k on its partial fractions over the complex numbers
# (a function analytic in the lower half plane is multiplied by im, one analytic in the upper by -im: King, Hilbert
# Transforms I, ch. 4); inverse_hilbert_transform(g, s, t) is -hilbert_transform(g, s, t)
fn calc_lin(e, t) = {
  let a = simplify(d(e, t))
  if free_of(a, t) then [a, simplify(e - a*t)] else null
}
fn calc_hilbert_term(f, t, s) = {
  let fs = calc_factors(f)
  let c = product(select(fs, g => free_of(g, t)))
  let dep = select(fs, g => not free_of(g, t))
  if length(dep) == 0 then 0
  else if length(dep) == 1 and (some([sin, cos, exp, dirac_delta], h => head(dep[1]) === h) or head(dep[1]) === pow and dep[1][1] === e) then {
    let g = dep[1]
    let isexp = head(g) === exp or head(g) === pow
    let arg = if head(g) === pow then g[2] else g[1]
    let ab = if isexp then calc_lin(simplify(arg/im), t) else calc_lin(arg, t)
    if ab === null then null
    else if head(g) === dirac_delta then c/(pi*abs(ab[1])*(s + ab[2]/ab[1]))
    else {
      let sg = sign(ab[1])
      if not is_integer(sg) then null
      else if head(g) === sin then -c*sg*cos(ab[1]*s + ab[2])
      else if head(g) === cos then c*sg*sin(ab[1]*s + ab[2])
      else -im*c*sg*exp(im*(ab[1]*s + ab[2]))
    }
  }
  else null
}
fn calc_is_proper_rational(f, t) = {
  let r = together(f)
  is_polynomial_expression(numerator(r), t) and is_polynomial_expression(denominator(r), t) and degree(numerator(r), t) < degree(denominator(r), t)
}
fn calc_hilbert_rational(f, t, s) = {
  let vs = map(term => {
    let fs = calc_factors(term)
    let c = product(select(fs, g => free_of(g, t)))
    let dep = select(fs, g => not free_of(g, t))
    let base = if length(dep) == 1 then (if head(dep[1]) === pow then dep[1][1] else dep[1]) else null
    let k = if length(dep) == 1 and head(dep[1]) === pow then dep[1][2] else 1
    let z = if base === null then null else simplify(t - base)
    if base === null or not free_of(z, t) or not is_integer(k) or k >= 0 then null
    else {
      let sg = sign(im_part(n(z)))
      if not is_integer(sg) or sg == 0 then null else im*sg*c*(s - z)^k
    }
  }, calc_terms(expand(calc_pf_complex(f, t))))
  if some(vs, v => v === null) then null else simplify(calc_total(vs))
}
fn calc_hilbert_old(f, t, s) = {
  let ts = map(term => calc_hilbert_term(term, t, s), calc_terms(expand(f)))
  if not some(ts, v => v === null) then simplify(calc_total(ts))
  else if calc_is_proper_rational(f, t) then calc_hilbert_rational(f, t, s)
  else null
}

# The general method. Convention H f(s) = (1/pi) PV integrate(f(t)/(s - t), t), so H cos = sin,
# H(f') = (H f)' and H H = -1 (King, Hilbert Transforms I, ch. 3-4).
# 1. A sum of terms exp(im w t + b) R(t), R rational and w real of a known sign (sines and cosines of linear
#    arguments written as exponentials). A function analytic and bounded in the upper half plane has H g = -im g, in
#    the lower H g = im g. So for w != 0, with sigma = sign(w): exp(im w t) P(t) (P a polynomial) has the transform
#    -im sigma exp(im w s) P(s), and exp(im w t)/(t - z)^k = (exp(im w t) - T(t))/(t - z)^k + T(t)/(t - z)^k with T the
#    Taylor polynomial of exp(im w t) at z of degree k - 1: the first part is entire and bounded on the half plane where
#    exp(im w t) is (transform -im sigma times it), the second is rational.
# 2. A rational function vanishing at infinity, on its partial fractions over the complex numbers (multiple poles
#    included): (t - z)^-k gives im sign(im(z)) (s - z)^-k off the real line and, for a real pole (principal value
#    and distribution), -pi (-1)^(k-1)/(k-1)! dirac_delta^(k-1)(s - z) (from H(1/t) = -pi dirac_delta(s), the inverse
#    of H(dirac_delta) = 1/(pi s), and H(f') = (H f)'). A constant has the transform 0; another polynomial part none.
# 3. A piecewise polynomial of compact support (unit_box, sign, unit_step, piecewise): on each piece [a, b] with
#    polynomial p, (1/pi) (integrate((p(t) - p(s))/(s - t), [t, a, b]) + p(s) log(abs((s - a)/(s - b)))).
# The signs of w and im(z) are decided by refine under the assumptions; an undecided sign leaves the transform.
fn calc_hb_sign(e, asm) = {
  let v = if asm === automatic then refine(sign(simplify(e))) else assuming(asm, refine(sign(simplify(e))))
  if is_integer(v) then v else null
}
# [re(z), im(z)] through sums and numeric multiples: im(c u) = re(c) im(u) + im(c) re(u) (z = im a gives re(a))
fn calc_hb_reim(z) =
  if is_number(z) then [re(z), im_part(z)]
  else if head(z) === add then fold((acc, u) => { let p = calc_hb_reim(u); [acc[1] + p[1], acc[2] + p[2]] }, [0, 0], apply(list, z))
  else if head(z) === mul and is_number(calc_num_part(z)) and not (calc_num_part(z) === 1) then {
    let c = calc_num_part(z)
    let p = calc_hb_reim(z/c)
    [re(c)*p[1] - im_part(c)*p[2], re(c)*p[2] + im_part(c)*p[1]]
  }
  else [re(z), im_part(z)]
# the Laurent coefficients [j, c_j] of (t - z)^-j, j = 1..m, of rm/den at the root z of order m of den, with
# den = cofactor p^m and z a simple root of p: rm/den = h/(t - z)^m with h = rm/(cofactor (p/(t - z))^m)
fn calc_hb_laurent(rm, cof, p, m, t, z) = {
  let h = rm/(cof*polynomial_quotient(p, t - z, t)^m)
  map(j => [j, simplify(rewrite(d(h, [t, m - j]), t -> z)/factorial(m - j))], range(m))
}
# the roots of the polynomial p in t (solve, written by power_expand when that is still a root: im a for
# (-a^2)^(1/2)), or null
fn calc_hb_roots(p, t) = {
  let sols = solve(p == 0, t)
  if not is_list(sols) or length(sols) != degree(p, t) then null
  else map(sol => {
    let z = rewrite(t, sol)
    let z2 = power_expand(z)
    if expand(rewrite(p, t -> z2)) === 0 then z2 else z
  }, sols)
}
# [polynomial part, [[z, k, c], ...]] of the rational r in t over the complex numbers, or null: the denominator by
# factor_list into irreducible factors p^m, whose roots are simple
fn calc_hb_pf(r, t) = {
  let rr = together(r)
  let num = expand(numerator(rr))
  let den = expand(denominator(rr))
  if not is_polynomial_expression(num, t) or not is_polynomial_expression(den, t) then null
  else if free_of(den, t) then [simplify(num/den), []]
  else {
    let fl = select(factor_list(den), pm => not free_of(pm[1], t))
    let roots = map(pm => calc_hb_roots(pm[1], t), fl)
    if some(roots, rs => rs === null) then null
    else {
      let q = polynomial_quotient(num, den, t)
      let rm = polynomial_remainder(num, den, t)
      [q, flat_map(i => {
        let p = fl[i][1]
        let m = fl[i][2]
        let cof = cancel(den/p^m)
        flat_map(z => map(jc => [z, jc[1], jc[2]], calc_hb_laurent(rm, cof, p, m, t, z)), roots[i])
      }, range(length(fl)))]
    }
  }
}
# H((t - z)^-k)(s)
fn calc_hb_pole(z, k, s, asm) = {
  let sg = calc_hb_sign(calc_hb_reim(z)[2], asm)
  if sg === null then null
  else if sg == 0 then -pi*(-1)^(k - 1)/factorial(k - 1)*(if k == 1 then dirac_delta(s - z) else d(dirac_delta(s - z), [s, k - 1]))
  else im*sg*(s - z)^(-k)
}
# H of the rational r (w = 0): constants give 0, another polynomial part null
fn calc_hb_rat(r, t, s, asm) = {
  let pf = calc_hb_pf(r, t)
  if pf === null or not free_of(pf[1], t) then null
  else {
    let vs = map(p => {
      let h = calc_hb_pole(p[1], p[2], s, asm)
      if h === null then null else p[3]*h
    }, pf[2])
    if some(vs, v => v === null) then null else calc_total(vs)
  }
}
# H(exp(im w t) r(t))(s) for w != 0 of sign sg
fn calc_hb_osc(w, sg, r, t, s, asm) = {
  let pf = calc_hb_pf(r, t)
  if pf === null then null
  else {
    let e = u => exp(im*w*u)
    let poly = -im*sg*e(s)*rewrite(pf[1], t -> s)
    let vs = map(p => {
      let z = p[1]
      let k = p[2]
      let tay = calc_total(map(j => e(z)*(im*w)^j*(s - z)^j/factorial(j), range(0, k - 1)))
      let rest = map(j => {
        let h = calc_hb_pole(z, k - j, s, asm)
        if h === null then null else e(z)*(im*w)^j/factorial(j)*h
      }, range(0, k - 1))
      if some(rest, v => v === null) then null else p[3]*(-im*sg*(e(s) - tay)/(s - z)^k + calc_total(rest))
    }, pf[2])
    if some(vs, v => v === null) then null else poly + calc_total(vs)
  }
}
# a term c exp(E) R: [w, b, R] with E = im w t + b, or null
fn calc_hb_split(term, t) = {
  let fs = calc_factors(term)
  let isx = g => (head(g) === pow and g[1] === e and not free_of(g[2], t)) or (head(g) === exp and not free_of(g[1], t))
  let ex = select(fs, isx)
  let other = product(select(fs, g => not isx(g)))
  let big = calc_total(map(g => if head(g) === exp then g[1] else g[2], ex))
  let w = simplify(d(big, t)/im)
  let b = simplify(big - im*w*t)
  if not free_of(w, t) or not free_of(b, t) then null else [w, b, other]
}
fn calc_hilbert_osc(f, t, s, asm) = {
  let g = expand(trig_to_exp(f))
  let parts = map(term => calc_hb_split(term, t), calc_terms(g))
  if some(parts, p => p === null) then null
  else {
    let zero = calc_total(map(p => exp(p[2])*p[3], select(parts, p => simplify(p[1]) === 0)))
    let osc = select(parts, p => not (simplify(p[1]) === 0))
    let h0 = if zero === 0 then 0 else calc_hb_rat(zero, t, s, asm)
    let hs = map(p => {
      let sg = calc_hb_sign(calc_hb_reim(p[1])[1], asm)
      let ho = if sg === null or sg == 0 or not (calc_hb_sign(calc_hb_reim(p[1])[2], asm) === 0) then null else calc_hb_osc(p[1], sg, p[3], t, s, asm)
      if ho === null then null else exp(p[2])*ho
    }, osc)
    if h0 === null or some(hs, v => v === null) then null
    else {
      let v = simplify(h0 + calc_total(hs))
      if free_of(f, exp) and free_of(f, e) then calc_hb_trig(v) else v
    }
  }
}
# a transform of sines and cosines back in sines and cosines: exp(im u) = cos(u) + im sin(u) for the exponentials
# with an argument im u (u free of im), then trig_reduce
fn calc_hb_trig(v) = {
  let w = simplify(exp_to_trig(v, hyperbolic: false))
  if free_of(w, exp) and free_of(w, e) then w
  else simplify(trig_reduce(expand(rewrite(v, exp(u_) :> (if free_of(expand(u/im), im) then cos(expand(u/im)) + im*sin(expand(u/im)) else exp(u))))))
}

# 3. piecewise polynomials of compact support: the breakpoints of the step functions and of the piecewise conditions,
# the polynomial on each piece by refine under the piece's bounds
fn calc_hb_calls(f, hs) = if is_atom(f) then [] else join(if some(hs, g => head(f) === g) then [f] else [], flat_map(u => calc_hb_calls(u, hs), apply(list, f)))
fn calc_free_all(f, hs) = every(hs, g => free_of(f, g))
fn calc_hb_breaks(f, t) = {
  let lin = (u, cs) => {
    let a = simplify(d(u, t))
    if not free_of(a, t) or a == 0 or not free_of(simplify(u - a*t), t) then null else map(c => simplify((c - (u - a*t))/a), cs)
  }
  let steps = select(calc_hb_calls(f, [unit_box, sign, unit_step, heaviside_theta]), g => length(g) == 1)
  let fromsteps = map(g => if head(g) === unit_box then lin(g[1], [-1/2, 1/2]) else lin(g[1], [0]), steps)
  let pws = calc_hb_calls(f, [piecewise])
  let conds = flat_map(p => map(c => c[2], p[1]), pws)
  let atoms = flat_map(c => calc_hb_calls(c, [less, less_equal, greater, greater_equal]), conds)
  let fromconds = map(c => {
    let sols = solve(c[1] == c[2], t)
    if is_list(sols) then map(sol => rewrite(t, sol), sols) else null
  }, atoms)
  let all = join(fromsteps, fromconds)
  if some(all, v => v === null) then null else {
    let pts = union(flatten(all))
    if every(pts, p => is_numeric(p) and is_real(n(p))) then sort_by(pts, p => n(p)) else null
  }
}
fn calc_hb_steps(f) = rewrite(f, [unit_box(u_) :> piecewise([[1, abs(u) < 1/2], [1/2, abs(u) == 1/2]], 0),
  unit_step(u_) :> piecewise([[1, u >= 0]], 0), heaviside_theta(u_) :> piecewise([[1, u > 0]], 0)])
fn calc_hb_piece(f, t, lo, hi) = {
  let v = simplify(assuming(lo < t and t < hi, refine(calc_hb_steps(f))))
  if is_polynomial_expression(v, t) then expand(v) else null
}
fn calc_hilbert_box(f, t, s) = {
  let bs = calc_hb_breaks(f, t)
  if bs === null or length(bs) < 2 then null
  else {
    let left = calc_hb_piece(f, t, -inf, bs[1])
    let right = calc_hb_piece(f, t, last(bs), inf)
    let ps = map(i => calc_hb_piece(f, t, bs[i], bs[i + 1]), range(length(bs) - 1))
    if not (left === 0) or not (right === 0) or some(ps, p => p === null) then null
    else {
      let vs = map(i => {
        let p = ps[i]
        let a = bs[i]
        let b = bs[i + 1]
        let pss = rewrite(p, t -> s)
        let q = expand(cancel((p - pss)/(s - t)))
        integrate(q, [t, a, b]) + pss*log(abs((s - a)/(s - b)))
      }, range(length(ps)))
      simplify(calc_total(vs)/pi)
    }
  }
}

fn calc_hilbert(f, t, s, asm) = {
  let steps = [unit_box, sign, unit_step, heaviside_theta, piecewise]
  let a = if calc_free_all(f, join(steps, [dirac_delta])) then calc_hilbert_osc(f, t, s, asm) else null
  let b = if not (a === null) then a else if asm === automatic then calc_hilbert_old(f, t, s) else assuming(asm, calc_hilbert_old(f, t, s))
  let c = if b === null and not calc_free_all(f, steps) then calc_hilbert_box(f, t, s) else b
  let e = if c === null and calc_free_all(f, join(steps, [dirac_delta])) then calc_hilbert_fourier(f, t, s) else c
  if e === null and not calc_free_all(f, [atan, acot]) and calc_free_all(f, join(steps, [dirac_delta])) then calc_hilbert_deriv(f, t, s, asm) else e
}
# 5. Through the derivative: f with inverse tangents of rational arguments, f -> 0 at both infinities and f' rational.
#    Its derivative as a distribution is f' plus J dirac_delta(t - p) at each real point p where f jumps by J (the
#    real zeros and poles of the arguments: acot(u) jumps by pi where u changes sign through 0, atan(u) where u
#    changes sign through a pole), and H(f') = (H f)' (King, Hilbert Transforms I, 4.6), so H f is the antiderivative
#    of H(f') = H_rat(f') + sum J/(pi (s - p)) that vanishes at infinity: the log terms (J/pi) log(abs(s - p)),
#    written (J/(2 pi)) log((s - p)^2) for real s, and the constant from the limit at inf (the same at -inf, else
#    null). f' with real poles (a delta function in H(f')) declines.
fn calc_hb_jumps(f, t) = {
  let args = flat_map(g => [numerator(together(g[1])), denominator(together(g[1]))], calc_hb_calls(f, [atan, acot]))
  if not every(args, a => is_polynomial_expression(a, t)) then null else {
    let pts = union(flat_map(a => if free_of(a, t) then [] else map(r => rewrite(t, r), solve(a == 0, t, reals)), args))
    if not every(pts, p => is_numeric(p) and is_real(n(p))) then null
    else select(map(p => [p, simplify(limit(f, t -> p, direction: from_above) - limit(f, t -> p, direction: from_below))], pts), pj => not (pj[2] === 0))
  }
}
fn calc_hilbert_deriv(f, t, s, asm) = {
  let df = together(simplify(d(f, t)))
  let ok = is_polynomial_expression(numerator(df), t) and is_polynomial_expression(denominator(df), t) and limit(f, t -> inf) === 0 and limit(f, t -> -inf) === 0
  let js = if ok then calc_hb_jumps(f, t) else null
  let hr = if js === null or not every(js, pj => is_numeric(pj[2])) then null else calc_hb_rat(df, t, s, asm)
  if hr === null or not free_of(hr, dirac_delta) then null else {
    let g0 = integrate(hr, s) + calc_total(map(pj => pj[2]/(2*pi)*log((s - pj[1])^2), js))
    # the logarithms of conjugate factors (log(s - im) + log(s + im)) combined into one of a real argument, kept
    # when it agrees with the sum at real sample points (the combination is exact for real s)
    let g1 = calc_hb_log1(simplify(g0))
    let same = every([37/100, -19/10, 13/3], q => abs(n(rewrite(g1 - g0, s -> q))) < 10^-12)
    let g = if same then g1 else g0
    let c1 = limit(g, s -> inf)
    let c2 = limit(g, s -> -inf)
    if calc_hb_vanishes(g, c1, c2) then calc_hb_log1(simplify(g - c1)) else null
  }
}
# the antiderivative g has the same finite limit c1 = c2 at both infinities
fn calc_hb_vanishes(g, c1, c2) = free_of(g, integrate) and is_numeric(c1) and is_numeric(c2) and (simplify(c1 - c2) === 0)
# a sum of logarithms with numeric coefficients written as one c log(R) (R rational), as the tables write it
fn calc_hb_log1(g) = {
  let ts = calc_terms(expand(g))
  let cs = map(u => calc_num_part(u), ts)
  let c = if length(ts) > 0 then cs[1] else 0
  let ok = length(ts) > 1 and every(ts, u => head(u/calc_num_part(u)) === log) and every(cs, q => is_rational(q/c))
  if not ok then g else c*log(simplify(product(map(u => (u/calc_num_part(u))[1]^(calc_num_part(u)/c), ts))))
}
# 4. Through the Fourier transform: H is the multiplier im sign(w) on the transform with the kernel exp(im w t)
#    (H exp(im a t) = -im sign(a) exp(im a s), King, Hilbert Transforms I, 4.2), so H f = inverse_fourier_transform(im
#    sign(w) F(w)). Only when F is an ordinary function (no delta functions, whose product with sign(w) at w = 0 has no
#    meaning) and the inverse transform has a closed form; Fresnel integrals of imaginary arguments are written with
#    real ones (C(i x) = i C(x), S(i x) = -i S(x), DLMF 7.4.8).
fn calc_hilbert_fourier(f, t, s) = {
  let big = fourier_transform(f, t, calc_hb_w)
  if not free_of(big, fourier_transform) or not free_of(big, dirac_delta) or head(big) === failure or not free_of(big, derivative) then null else {
    let v = inverse_fourier_transform(im*sign(calc_hb_w)*big, calc_hb_w, s)
    if not free_of(v, inverse_fourier_transform) or head(v) === failure then null
    else simplify(rewrite(v, [fresnel_c(z_ when free_of(expand(-im*z), im)) :> im*fresnel_c(expand(-im*z)), fresnel_s(z_ when free_of(expand(-im*z), im)) :> -im*fresnel_s(expand(-im*z))]))
  }
}
# computed in a symbol of its own (the transform variable may be the integration variable: hilbert_transform(f, t, t))
fn calc_hb_run(f, t, s, asm) = {
  let v = calc_hilbert(f, t, calc_hb_s, asm)
  if v === null then null else rewrite(v, calc_hb_s -> s)
}
# (the option assumptions: by a rule of its own: the conditions of a definition do not see its options)
rule hilbert_transform(f_, t_, s_) := calc_hb_run(f, t, s, automatic) when not (calc_hb_run(f, t, s, automatic) === null)
rule hilbert_transform(f_, t_, s_, options(assumptions -> a_)) := calc_hb_run(f, t, s, a) when not (calc_hb_run(f, t, s, a) === null)
rule inverse_hilbert_transform(g_, s_, t_) := -calc_hb_run(g, s, t, automatic) when not (calc_hb_run(g, s, t, automatic) === null)
rule inverse_hilbert_transform(g_, s_, t_, options(assumptions -> a_)) := -calc_hb_run(g, s, t, a) when not (calc_hb_run(g, s, t, a) === null)

# fourier_sequence_transform(f, k, w): the discrete-time Fourier transform, the sum of f(k) exp(-im k w) over all
# integers k, by linearity: discrete_delta(k - k0) gives exp(-im k0 w), a one-sided term g(k) unit_step(k - k0) the Z
# transform of g(k + k0) at z = exp(im w) times exp(-im k0 w), and g(k) unit_step(k1 - k) the Z transform of
# g(k1 - k) at z = exp(-im w) times exp(-im k1 w) (Oppenheim and Schafer, Discrete-Time Signal Processing, ch. 2)
fn calc_fst_term(f, k, w) = {
  let fs = calc_factors(f)
  let c = product(select(fs, g => free_of(g, k)))
  let dep = select(fs, g => not free_of(g, k))
  let steps = select(dep, g => head(g) === unit_step and length(g) == 1)
  let deltas = select(dep, g => head(g) === discrete_delta and length(g) == 1)
  let rest = product(select(dep, g => not (head(g) === unit_step or head(g) === discrete_delta)))
  if length(deltas) == 1 and length(steps) == 0 then {
    let ab = calc_lin(deltas[1][1], k)
    if ab === null or not (abs(ab[1]) === 1) then null else {
      let k0 = -ab[2]/ab[1]
      c*rewrite(rest, k -> k0)*exp(-im*k0*w)
    }
  } else if length(steps) == 1 and length(deltas) == 0 then {
    let ab = calc_lin(steps[1][1], k)
    if ab === null then null
    else if ab[1] === 1 then {
      let k0 = -ab[2]
      let zt = z_transform(rewrite(rest, k -> k + k0), k, calc_fst_z)
      if head(zt) === z_transform then null else simplify(c*exp(-im*k0*w)*rewrite(zt, calc_fst_z -> exp(im*w)))
    } else if ab[1] === -1 then {
      let k1 = ab[2]
      let zt = z_transform(rewrite(rest, k -> -k + k1), k, calc_fst_z)
      if head(zt) === z_transform then null else simplify(c*exp(-im*k1*w)*rewrite(zt, calc_fst_z -> exp(-im*w)))
    } else null
  } else null
}
fn calc_fst(f, k, w) = {
  let ts = map(t => calc_fst_term(t, k, w), calc_terms(expand(f)))
  if some(ts, t => t === null) then null else simplify(calc_total(ts))
}

# Two-sided sequences without steps, as distributions in w: a sum of exponentials
# c exp(im a k) (a real; sines and cosines written as exponentials) gives c dirac_comb((w - a)/(2 pi)), since
# sum over k of exp(im (a - w) k) = 2 pi sum over j of dirac_delta(w - a - 2 pi j) (Poisson summation; Oppenheim and
# Schafer, ch. 2); a sequence periodic of integer period P (built from mod(a k + b, N), a, b integers, P = lcm(N))
# by its discrete Fourier series f(k) = sum F_j exp(2 pi im j k/P), F_j = (1/P) sum over m < P of
# f(m) exp(-2 pi im j m/P). The sign of a and its reality by refine under the assumptions.
fn calc_fst_exp(f, k, w, asm) = {
  let parts = map(term => calc_hb_split(term, k), calc_terms(expand(trig_to_exp(f))))
  if some(parts, p => p === null) then null
  else {
    let vs = map(p => {
      let ri = calc_hb_reim(p[1])
      if not (calc_hb_sign(ri[2], asm) === 0) or not is_polynomial_expression(p[3], k) or not free_of(p[3], k) then null
      else p[3]*exp(p[2])*dirac_comb((w - p[1])/(2*pi))
    }, parts)
    if some(vs, v => v === null) then null else calc_total(vs)
  }
}
fn calc_fst_period(f, k) = {
  let ms = calc_hb_calls(f, [mod])
  let ok = length(ms) > 0 and every(ms, m => length(m) == 2 and is_integer(m[2]) and m[2] > 0 and not (calc_lin(m[1], k) === null) and is_integer(calc_lin(m[1], k)[1]))
  if not ok then null else {
    let p = apply(lcm, map(m => m[2], ms))
    let rest = rewrite(f, map(i => ms[i] -> calc_fst_slot(i), range(length(ms))))
    if free_of(rest, k) and p <= 1000 then p else null
  }
}
fn calc_fst_periodic(f, k, w) = {
  let p = calc_fst_period(f, k)
  if p === null then null
  else calc_total(map(j => {
    let fj = simplify(calc_total(map(m => rewrite(f, k -> m)*exp(-2*pi*im*j*m/p), range(0, p - 1)))/p)
    fj*dirac_comb((w - 2*pi*j/p)/(2*pi))
  }, range(0, p - 1)))
}
fn calc_fst1(f, k, w, asm) = {
  let a = if calc_free_all(f, [unit_step, discrete_delta, mod]) then calc_fst_exp(f, k, w, asm) else null
  let b = if a === null and calc_free_all(f, [unit_step, discrete_delta]) then calc_fst_periodic(f, k, w) else a
  let c = if b === null then calc_fst(f, k, w) else simplify(b)
  if c === null and calc_free_all(f, [unit_step, discrete_delta, mod]) then calc_fst_twosided(f, k, w) else c
}
# a two-sided sequence sum of terms exp(im a k) R(k), a real and R rational vanishing at infinity (numerator of
# lower degree): the sum over all k converges for every w but the points w = a mod 2 pi (Dirichlet's test), and is the
# sum of the halves k >= 0 and k <= -1, each a Z transform on the unit circle (Abel's theorem); null for another f
fn calc_fst_twosided(f, k, w) = {
  let parts = map(term => calc_hb_split(term, k), calc_terms(expand(trig_to_exp(f))))
  let ok = every(parts, p => not (p === null) and calc_hb_sign(calc_hb_reim(p[1])[2], automatic) === 0 and calc_is_proper_rational(p[3], k) and not free_of(p[3], k))
  if not ok then null else {
    let up = calc_fst(expand(f*unit_step(k)), k, w)
    let down = calc_fst(expand(f*unit_step(-k - 1)), k, w)
    if up === null or down === null then null else simplify(up + down)
  }
}
# several variables: a sum of products of factors in one variable each (unit_step(n1, n2) = unit_step(n1)
# unit_step(n2)) transforms factor by factor; a sequence periodic in every variable by its Fourier series over the
# period box
fn calc_us_split(e) = if is_atom(e) then e else if head(e) === unit_step and length(e) > 1 then product(map(u => unit_step(u), apply(list, e))) else apply(head(e), map(calc_us_split, apply(list, e)))
fn calc_fst_sep(f, ks, ws, asm) = {
  let g = expand(calc_us_split(f))
  let vs = map(term => {
    let fs = calc_factors(term)
    let c = product(select(fs, u => every(ks, kk => free_of(u, kk))))
    let mixed = some(fs, u => length(select(ks, kk => not free_of(u, kk))) > 1)
    if mixed then null else {
      let ps = map(i => calc_fst1(product(select(fs, u => not free_of(u, ks[i]))), ks[i], ws[i], asm), range(length(ks)))
      if some(ps, v => v === null) then null else c*product(ps)
    }
  }, calc_terms(g))
  if some(vs, v => v === null) then null else simplify(calc_total(vs))
}
fn calc_fst_box(f, ks, ws) = {
  let ps = map(kk => calc_fst_period(f, kk), ks)
  if some(ps, p => p === null) or product(ps) > 4096 then null else {
    let idx = tuples(map(p => range(0, p - 1), ps))
    calc_total(map(j => {
      let fj = simplify(calc_total(map(m => rewrite(f, map(i => ks[i] -> m[i], range(length(ks))))*exp(-2*pi*im*calc_total(map(i => j[i]*m[i]/ps[i], range(length(ks))))), idx))/product(ps))
      fj*product(map(i => dirac_comb((ws[i] - 2*pi*j[i]/ps[i])/(2*pi)), range(length(ks))))
    }, idx))
  }
}
fn calc_fst_run(f, k, w, asm, fp) = {
  # fourier_parameters: [a, b] (default [1, 1]): (|b|/(2 pi))^((1 - a)/2) sum f(k) exp(-im b k w), the transform at b w
  let wv = if fp === automatic then w else fp[2]*w
  let scale = if fp === automatic then 1 else (abs(fp[2])/(2*pi))^((1 - fp[1])/2)
  let v = if is_list(k) then (if is_list(w) and length(w) == length(k) then {
      let s = calc_fst_sep(f, k, if fp === automatic then w else map(u => fp[2]*u, w), asm)
      if s === null and calc_free_all(f, [unit_step, discrete_delta]) then calc_fst_box(f, k, if fp === automatic then w else map(u => fp[2]*u, w)) else s
    } else null)
    else calc_fst1(f, k, wv, asm)
  if v === null then null else simplify(scale*v)
}
fn calc_fst_ok(f, k, w) = (is_symbol(k) or (is_list(k) and every(k, is_symbol)))
# a piecewise sequence in k with pieces on half-lines (k >= m, k > m, k <= m, k < m, m an integer) as a sum of
# one-sided terms: v unit_step(k - m) and v unit_step(m - k); the default on what the pieces leave (a half-line or
# finitely many points), or null
fn calc_fst_ind(c, k) = {
  let hd = if is_atom(c) then null else head(c)
  let ok = hd !== null and length(c) == 2 and c[1] === k and is_integer(c[2])
  if not ok then null
  else if hd === greater_equal then [1, c[2]]
  else if hd === greater then [1, c[2] + 1]
  else if hd === less_equal then [-1, c[2]]
  else if hd === less then [-1, c[2] - 1]
  else null
}
fn calc_fst_step(ind, k) = if ind[1] == 1 then unit_step(k - ind[2]) else unit_step(ind[2] - k)
fn calc_fst_pw(f, k) = if is_atom(f) or not (head(f) === piecewise) or length(f) > 2 then f else {
  let pcs = f[1]
  let d = if length(f) == 2 then f[2] else 0
  let inds = map(pc => calc_fst_ind(pc[2], k), pcs)
  let lows = select(inds, i => i !== null and i[1] == 1)
  let ups = select(inds, i => i !== null and i[1] == -1)
  if some(inds, i => i === null) or length(lows) > 1 or length(ups) > 1 or length(pcs) == 0 then null
  else if length(lows) == 1 and length(ups) == 1 and not (ups[1][2] < lows[1][2]) then null
  else {
    let main = calc_total(map(j => pcs[j][1]*calc_fst_step(inds[j], k), range(length(pcs))))
    let rest = if d === 0 then 0
      else if length(lows) == 1 and length(ups) == 1 then d*calc_total(map(j => discrete_delta(k - j), range(ups[1][2] + 1, lows[1][2] - 1)))
      else if length(lows) == 1 then d*unit_step(lows[1][2] - 1 - k)
      else d*unit_step(k - ups[1][2] - 1)
    main + rest
  }
}
# the region of convergence of the one-sided terms (the Z transforms' conditions at z = exp(+-im w)); with w real,
# |exp(+-im w)| = 1; true when there is no condition
fn calc_fst_conds(f, k, w, asm) = {
  let cs = map(t => {
    let fs = calc_factors(t)
    let steps = select(fs, g => head(g) === unit_step and length(g) == 1)
    let rest = product(select(fs, g => not free_of(g, k) and not (head(g) === unit_step)))
    let ab = if length(steps) == 1 then calc_lin(steps[1][1], k) else null
    if ab === null or not (abs(ab[1]) === 1) then true else {
      let g = if ab[1] === 1 then rewrite(rest, k -> k - ab[2]) else rewrite(rest, k -> -k + ab[2])
      let zt = z_transform(g, k, calc_fst_z, generate_conditions: true)
      if head(zt) === conditional_expression then rewrite(zt[2], calc_fst_z -> exp(ab[1]*im*w)) else true
    }
  }, calc_terms(expand(f)))
  let c = apply(`and`, join([true], cs))
  let real_w = asm !== automatic and simplify(element(w, reals), asm) === true
  let c2 = if real_w then rewrite(c, [abs(exp(im*w)) -> 1, abs(exp(-im*w)) -> 1]) else c
  simplify(rewrite(c2, (1 > abs(u_^-1)) :> (abs(u) > 1)))
}
fn calc_fst_opt(o, name, dflt) = {
  let vs = select(apply(list, o), r => r[1] === name)
  if length(vs) == 0 then dflt else vs[1][2]
}
# several options (assumptions:, fourier_parameters:, generate_conditions:)
fn calc_fst_full(f, k, w, o) = {
  let asm = calc_fst_opt(o, assumptions, automatic)
  let fp = calc_fst_opt(o, fourier_parameters, automatic)
  let gc = calc_fst_opt(o, generate_conditions, false) === true
  let g = if is_symbol(k) then calc_fst_pw(f, k) else f
  let v = if g === null then null else calc_fst_run(g, k, w, asm, fp)
  if v === null or not gc or not is_symbol(k) then v else {
    let c = calc_fst_conds(g, k, w, asm)
    if c === true then v else conditional_expression(v, c)
  }
}
rule fourier_sequence_transform(f_, k_, w_) := calc_fst_full(f, k, w, options()) when is_symbol(k) and head(f) === piecewise and calc_fst_full(f, k, w, options()) !== null
rule fourier_sequence_transform(f_, k_, w_, o_) := calc_fst_full(f, k, w, o) when head(o) === options and calc_fst_ok(f, k, w) and (length(o) > 1 or head(f) === piecewise or some(apply(list, o), r => r[1] === generate_conditions)) and calc_fst_full(f, k, w, o) !== null
rule fourier_sequence_transform(f_, k_, w_) := calc_fst_run(f, k, w, automatic, automatic) when calc_fst_ok(f, k, w) and not (calc_fst_run(f, k, w, automatic, automatic) === null)
rule fourier_sequence_transform(f_, k_, w_, options(assumptions -> a_)) := calc_fst_run(f, k, w, a, automatic) when calc_fst_ok(f, k, w) and not (calc_fst_run(f, k, w, a, automatic) === null)
rule fourier_sequence_transform(f_, k_, w_, options(fourier_parameters -> p_)) := calc_fst_run(f, k, w, automatic, p) when calc_fst_ok(f, k, w) and is_list(p) and length(p) == 2 and not (calc_fst_run(f, k, w, automatic, p) === null)

# --- limits of sequences: discrete_max_limit, discrete_min_limit ---

# calc_period(f, k): a period P of the oscillating factors of f over the integers k (2 for a power with a negative
# base, 2q for sin and cos of (p/q) pi k + b), inf when an angle is not a rational multiple of pi (the values then
# fill the circle densely), 1 when nothing oscillates
fn calc_period(f, k) = {
  if is_atom(f) then 1
  else {
    let own = if head(f) === pow and not free_of(f[2], k) and is_numeric(f[1]) and (n(f[1]) < 0) === true then 2
      else if (head(f) === sin or head(f) === cos) and not free_of(f[1], k) then {
        let ab = calc_lin(f[1], k)
        let q = if ab === null then null else simplify(ab[1]/pi)
        if q === null then inf else if is_rational(q) then 2*denominator(q) else inf
      } else if calc_mod_lin(f, k) then f[2] else 1
    let subs = map(g => calc_period(g, k), apply(list, f))
    if own === inf or some(subs, p => p === inf) then inf else apply(lcm, join([own], subs))
  }
}

# calc_freeze(f, k, r): f along the subsequence k = r (mod P): the oscillating factors (powers with a negative base,
# sin and cos of rational multiples of pi k) take their value at k = r, the rest keeps k
fn calc_freeze(f, k, r) = {
  if is_atom(f) then f
  else if head(f) === pow and not free_of(f[2], k) and is_numeric(f[1]) and (n(f[1]) < 0) === true then (-1)^rewrite(f[2], k -> r)*(-f[1])^f[2]
  else if (head(f) === sin or head(f) === cos) and not free_of(f[1], k) then rewrite(f, k -> r)
  else if calc_mod_lin(f, k) then rewrite(f, k -> r)
  else if calc_mod_int(f) then mod(calc_freeze(calc_mod_fact(f[1], k, f[2]), k, r), f[2])
  else apply(head(f), map(g => calc_freeze(g, k, r), apply(list, f)))
}

# mod(a k + b, m) with integers a, b and m > 0: periodic in k with period m, its value at k = r on k = r (mod m)
fn calc_mod_int(f) = not is_atom(f) and head(f) === mod and length(f) == 2 and is_integer(f[2]) and f[2] > 0
fn calc_mod_lin(f, k) = calc_mod_int(f) and not free_of(f[1], k) and {
  let ab = calc_lin(f[1], k)
  not (ab === null) and is_integer(ab[1]) and is_integer(ab[2])
}
# inside mod(u, m): the summands c factorial(k + j) (integers c, j) of u are multiples of m from k + j >= m on, so
# they are 0 eventually
fn calc_mod_fact(u, k, m) = calc_total(select(calc_terms(expand(u)), t => {
  let fs = calc_factors(t)
  let facts = select(fs, g => not is_atom(g) and head(g) === factorial and is_integer(simplify(g[1] - k)))
  let c = product(select(fs, g => not some(facts, h => h === g)))
  not (length(facts) == 1 and is_integer(c))
}))

# discrete_max_limit(f, k -> inf), discrete_min_limit(f, k -> inf): the upper and lower limits of the sequence f(k)
# over the integers: with a period P of the oscillating parts, the extreme of the limits of the P subsequences
# k = r (mod P); when the oscillation is dense (an angle not a rational multiple of pi), max_limit and min_limit over
# the reals, which agree with the sequence's by equidistribution (Weyl); k -> -inf by k -> -k; lists element-wise
fn calc_dlim(f, spec, kind) = {
  let k = spec[1]
  let g0 = if spec[2] === -inf then rewrite(f, k -> -k) else f
  # Fibonacci and Lucas numbers by Binet's formulas: their oscillating part (-1/golden_ratio)^k is seen
  let g = rewrite(g0, [
    fibonacci(u_) :> (if free_of(u, k) then fibonacci(u) else (golden_ratio^u - (-1/golden_ratio)^u)/sqrt(5)),
    lucas_l(u_) :> (if free_of(u, k) then lucas_l(u) else golden_ratio^u + (-1/golden_ratio)^u)])
  let p = calc_period(g, k)
  if p === inf then {
    let v = if kind === max then max_limit(g, k -> inf) else min_limit(g, k -> inf)
    if free_of(v, max_limit) and free_of(v, min_limit) then v else null
  }
  else if p > 60 then null
  else {
    let ls = map(r => limit(calc_freeze(g, k, r), k -> inf), range(0, p - 1))
    if every(ls, v => calc_real(v) or v === inf or v === -inf) then (if kind === max then apply(max, ls) else apply(min, ls)) else null
  }
}
# max_limit and min_limit of f(x, y) at a point [a, b] where f - its shift is homogeneous of degree 0, f(a + l u,
# b + l w) = f(a + u, b + w) for l > 0: f is constant on the rays from the point, so its upper (lower) limit there is
# the supremum (infimum) of its values on the directions: over (1, t), t real, and the direction (0, 1) (and their
# negatives, f being a function of the direction of degree 0: the values at -(u, w) are those of f(-1, -t), taken
# too). A rational function in which the denominator vanishes along a direction where the numerator does not is
# unbounded near it.
fn calc_hom0(f, xy, ab) = {
  let g = rewrite(f, [xy[1] -> ab[1] + calc_hom_u, xy[2] -> ab[2] + calc_hom_w])
  let scaled = rewrite(g, [calc_hom_u -> calc_hom_l*calc_hom_u, calc_hom_w -> calc_hom_l*calc_hom_w])
  if simplify(scaled - g, assumptions: calc_hom_l > 0) === 0 then g else null
}
fn calc_dir_extreme(f, xy, ab, kind) = {
  let g = calc_hom0(f, xy, ab)
  if g === null then null else {
    let opt = if kind === max then max_value else min_value
    let vs = [opt(rewrite(g, [calc_hom_u -> 1, calc_hom_w -> calc_hom_t]), calc_hom_t), opt(rewrite(g, [calc_hom_u -> -1, calc_hom_w -> calc_hom_t]), calc_hom_t), rewrite(g, [calc_hom_u -> 0, calc_hom_w -> 1]), rewrite(g, [calc_hom_u -> 0, calc_hom_w -> -1])]
    let ok = every(vs, v => (is_numeric(v) and is_real(v)) or v === inf or v === -inf or v === indeterminate or v === complex_infinity)
    let real = select(vs, v => (is_numeric(v) and is_real(v)) or v === inf or v === -inf)
    if not ok or length(real) == 0 then null else (if kind === max then apply(max, real) else apply(min, real))
  }
}
rule max_limit(f_, spec_) := calc_dir_extreme(f, spec[1], spec[2], max) when is_match(spec, _ -> _) and calc_two_syms(spec[1]) and is_list(spec[2]) and length(spec[2]) == 2 and every(spec[2], u => is_numeric(u)) and not (calc_dir_extreme(f, spec[1], spec[2], max) === null)
rule min_limit(f_, spec_) := calc_dir_extreme(f, spec[1], spec[2], min) when is_match(spec, _ -> _) and calc_two_syms(spec[1]) and is_list(spec[2]) and length(spec[2]) == 2 and every(spec[2], u => is_numeric(u)) and not (calc_dir_extreme(f, spec[1], spec[2], min) === null)
rule discrete_max_limit(f_, spec_) := map(g => discrete_max_limit(g, spec), f) when is_list(f)
rule discrete_max_limit(f_, spec_) := calc_dlim(f, spec, max) when is_match(spec, _ -> _) and is_symbol(spec[1]) and (spec[2] === inf or spec[2] === -inf) and not (calc_dlim(f, spec, max) === null)
rule discrete_min_limit(f_, spec_) := map(g => discrete_min_limit(g, spec), f) when is_list(f)
rule discrete_min_limit(f_, spec_) := calc_dlim(f, spec, min) when is_match(spec, _ -> _) and is_symbol(spec[1]) and (spec[2] === inf or spec[2] === -inf) and not (calc_dlim(f, spec, min) === null)
# several indices [k1 -> inf, ..., kn -> inf]: iterated, the last innermost, as for limit: the inner rules take the
# limit of the sequence (it must exist, with a value free of limits and failures), the first the upper (lower) limit
fn calc_dlim_rules(spec) = is_list(spec) and length(spec) >= 2 and every(spec, r => is_match(r, _ -> _) and is_symbol(r[1]) and (r[2] === inf or r[2] === -inf))
fn calc_dlim_iter(f, spec, kind) = {
  let g = fold((u, r) => if u === null then null else {
      let v = discrete_limit(u, r)
      if free_of(v, discrete_limit) and free_of(v, limit) and free_of(v, failure) and free_of(v, indeterminate) and free_of(v, complex_infinity) then v else null
    }, f, reverse(drop(spec, 1)))
  if g === null then null else calc_dlim(g, spec[1], kind)
}
# --- asymptotic: expansions to an order, and oscillating leading terms ---

# asymptotic(f, [x, x0, n]): the expansion of f at x0 to the power n (normal of the series); for an unsolved
# d_solve_value the series solution of the problem (asymptotic_d_solve_value). asymptotic(f, x -> x0,
# series_term_goal: n): the first n coefficients of the expansion (the powers below n), zero ones counted.
fn calc_asy_series(f, x, x0, n) = {
  let s = series(f, x, x0, n)
  if not free_of(s, series) then null else {
    let v = normal(s)
    if free_of(v, failure) and free_of(v, O) and free_of(v, series_data) then v else null
  }
}
fn calc_asy_list(f, s) = if not is_atom(f) and head(f) === d_solve_value and length(f) == 3 and f[3] === s[1] then {
    let v = asymptotic_d_solve_value(f[1], f[2], s)
    if free_of(v, asymptotic_d_solve_value) and free_of(v, failure) then v else null
  } else calc_asy_series(f, s[1], s[2], s[3])
rule asymptotic(f_, s_) := calc_asy_list(f, s) when is_list(s) and length(s) == 3 and is_symbol(s[1]) and free_of(s[2], s[1]) and is_integer(s[3]) and s[3] >= 0 and not (calc_asy_list(f, s) === null)
rule asymptotic(f_, s_, options(series_term_goal -> n_)) := calc_asy_series(f, s[1], s[2], n - 1) when is_match(s, _ -> _) and is_symbol(s[1]) and free_of(s[2], s[1]) and is_integer(n) and n >= 1 and not (calc_asy_series(f, s[1], s[2], n - 1) === null)
# x -> inf (-inf) for a function whose expansion there is a sum of oscillating factors (sin, cos of x - c) times
# series in 1/x, as for Bessel functions: no single term is the function asymptotically (the factors vanish at
# different points), so each oscillating part keeps the leading term of its series. The order is raised until every
# part has a nonzero leading term.
fn calc_asy_part(t, x, x0) = {
  let fs = calc_factors(t)
  let cs = select(fs, g => not free_of(g, O))
  let rest = product(select(fs, g => free_of(g, O)))
  # (a part that is all order term, O(x^-k) sin(...), has no known term yet: 0, so that the order is raised)
  if length(cs) == 1 and not is_atom(cs[1]) and head(cs[1]) === O and not free_of(rest, x) then 0
  else if length(cs) != 1 or is_atom(cs[1]) or not (head(cs[1]) === add) or free_of(rest, x) then null else {
    let p = calc_total(select(calc_terms(cs[1]), u => free_of(u, O)))
    if p === 0 then 0 else {
      let a = asymptotic(p, x -> x0)
      if free_of(a, asymptotic) and free_of(a, failure) then a*rest else null
    }
  }
}
fn calc_asy_osc(f, x, x0, n) = if n > 6 then null else {
  let s = series(f, x, x0, n)
  # (one term: a power or other factor times a series, as the library's expansions of special functions at infinity
  # come out, whose leading term is that factor times the series' leading term)
  if not free_of(s, series) or is_atom(s) or not (head(s) === add or head(s) === mul) then null else {
    let parts = map(t => calc_asy_part(t, x, x0), if head(s) === add then calc_terms(s) else [s])
    if some(parts, p => p === null) then null
    else if some(parts, p => p === 0) then calc_asy_osc(f, x, x0, n + 1)
    else calc_total(parts)
  }
}
# the Coulomb F at +inf: F = P sin(theta) + Q cos(theta) with P = 1 + eta/(2 rho) + ..., Q = (l (l + 1) + eta^2)/(2 rho)
# + ... (DLMF 33.11.1-4); the leading term of each part would keep Q's 1/rho term but not P's, so only the leading
# order sin(theta) is given (theta = rho - eta log(2 rho) - l pi/2 + arg Gamma(1 + l + i eta), DLMF 33.2.9-10)
fn calc_asy_coulomb(l, eta, x) = sin(x - eta*log(2*x) - l*pi/2 + (log_gamma(1 + l + im*eta) - log_gamma(1 + l - im*eta))/(2*im))
rule asymptotic(f_, s_) := calc_asy_coulomb(f[1], f[2], s[1]) when is_match(s, _ -> _) and is_symbol(s[1]) and s[2] === inf and not is_atom(f) and head(f) === coulomb_f and length(f) == 3 and f[3] === s[1] and free_of([f[1], f[2]], s[1])
rule asymptotic(f_, s_) := calc_asy_osc(f, s[1], s[2], 0) when is_match(s, _ -> _) and is_symbol(s[1]) and (s[2] === inf or s[2] === -inf) and not (calc_asy_osc(f, s[1], s[2], 0) === null)

# an unevaluated integral: asymptotic_integrate of it (an antiderivative without closed form at a finite point by its
# integrand's expansion, x^x = 1 + x log(x) + ..., integrated term by term; the constant of integration 0)
fn calc_asy_int(f, s) = {
  let v = asymptotic_integrate(f[1], f[2], s)
  if free_of(v, asymptotic_integrate) and free_of(v, integrate) and free_of(v, series) and not is_failure(v) then v else null
}
rule asymptotic(f_, s_) := calc_asy_int(f, s) when not is_atom(f) and head(f) === integrate and length(f) == 2 and (is_match(s, _ -> _) or is_list(s) and length(s) == 3) and is_symbol(s[1]) and (is_symbol(f[2]) and f[2] === s[1] or is_list(f[2]) and length(f[2]) == 3 and not (f[2][1] === s[1])) and not (calc_asy_int(f, s) === null)

# an unevaluated inverse Laplace transform at t -> 0: Watson's lemma read backwards (Doetsch, Introduction to the
# Theory and Application of the Laplace Transformation (1974), Theorem 37.1). When F(s) ~ sum c_j s^(-a_j), a_j > 0,
# as s -> inf in a sector |arg s| < pi/2 + d, with F analytic there for large |s|, the inverse transform is
# f(t) ~ sum c_j t^(a_j - 1)/gamma(a_j) as t -> 0 from above. F is taken algebraic in s (sums, products and rational
# powers of s and numbers): its singular points are finitely many, so the branch of F analytic for large |s| that
# the expansion at s -> +inf describes meets the condition. A term c s^0 or a positive power (a delta at t = 0) gives
# no answer
fn calc_alg_in(f, s) = if is_atom(f) then f === s or is_numeric(f) else if head(f) === add or head(f) === mul then every(apply(list, f), u => calc_alg_in(u, s)) else if head(f) === pow then is_rational(f[2]) and calc_alg_in(f[1], s) else false
# calc_watson(f, s, n): [[a_j], [c_j]] of the expansion of f at s -> inf to s^-(n + 1); null when a term is not of
# that form
fn calc_watson(f, s, n) = {
  let ser = normal(series(f, s, inf, n + 1))
  if not free_of(ser, series) or not free_of(ser, O) or not free_of(ser, failure) then null else {
    let ts = select(calc_terms(expand(ser)), u => not (u === 0))
    let ex = map(u => simplify(-s*d(u, s)/u), ts)
    let cs = map(i => simplify(ts[i]*s^ex[i]), range(length(ts)))
    if some(range(length(ts)), i => not (is_numeric(ex[i]) and is_real(ex[i]) and ex[i] > 0 and free_of(cs[i], s))) then null
    else [ex, cs]
  }
}
fn calc_watson_value(w, t, lead) = {
  let ix = sort_by(range(length(w[1])), i => w[1][i])
  let use = if lead then take(ix, 1) else ix
  calc_total(map(i => w[2][i]*t^(w[1][i] - 1)/gamma(w[1][i]), use))
}
# the leading term: the expansion to s^-(n + 1) for n = 0, 2, 4, ..., 12 until a term appears
fn calc_watson_lead(f, s, t, n) = if n > 12 then null else {
  let w = calc_watson(f, s, n)
  if w === null then null else if length(w[1]) == 0 then calc_watson_lead(f, s, t, n + 2) else calc_watson_value(w, t, true)
}
fn calc_asy_ilt(f, sp) = {
  let s = f[2]
  let t = f[3]
  if not (sp[1] === t) or not (sp[2] === 0) or not calc_alg_in(f[1], s) then null
  else if is_match(sp, _ -> _) then calc_watson_lead(f[1], s, t, 0)
  else {
    let w = calc_watson(f[1], s, sp[3])
    if w === null then null else calc_watson_value(w, t, false)
  }
}
rule asymptotic(f_, s_) := calc_asy_ilt(f, s) when not is_atom(f) and head(f) === inverse_laplace_transform and length(f) == 3 and is_symbol(f[2]) and is_symbol(f[3]) and (is_match(s, _ -> _) or is_list(s) and length(s) == 3 and is_integer(s[3]) and s[3] >= 0) and not (calc_asy_ilt(f, s) === null)

# --- series of an unevaluated definite integral in a parameter ---

# series(integrate(g, [t, lo, hi]), a, a0, n) with g, lo and hi entire in all their variables (sums, products,
# integer powers, exp, sin, cos, sinh, cosh): with t = lo + (hi - lo) u the integral is that of an entire function of
# (a, u) over u in [0, 1], whose Taylor series in a converges uniformly there, so it integrates term by term
fn calc_entire(e) = if is_atom(e) then (is_symbol(e) or is_numeric(e)) and not (e === inf) and not (e === complex_infinity) and not (e === indeterminate)
  else if head(e) === add or head(e) === mul or head(e) === exp or head(e) === sin or head(e) === cos or head(e) === sinh or head(e) === cosh then every(apply(list, e), u => calc_entire(u))
  else if head(e) === pow then is_integer(e[2]) and e[2] >= 0 and calc_entire(e[1])
  else false
fn calc_int_series(g, t, lo, hi, a, a0, n) = {
  let w = rewrite(g, t -> lo + (hi - lo)*calc_int_u)*(hi - lo)
  let s = series(w, a, a0, n)
  if not free_of(s, series) then null else {
    let p = integrate(normal(s), [calc_int_u, 0, 1])
    if free_of(p, integrate) and free_of(p, calc_int_u) then series(p, a, a0, n) else null
  }
}
rule series(e_, a_, a0_, n_) := calc_int_series(e[1], e[2][1], e[2][2], e[2][3], a, a0, n) when not is_atom(e) and head(e) === integrate and length(e) == 2 and is_list(e[2]) and length(e[2]) == 3 and is_symbol(e[2][1]) and is_symbol(a) and not (e[2][1] === a) and is_integer(n) and n >= 0 and is_numeric(a0) and calc_entire(e[1]) and calc_entire(e[2][2]) and calc_entire(e[2][3]) and not (calc_int_series(e[1], e[2][1], e[2][2], e[2][3], a, a0, n) === null)

rule discrete_max_limit(f_, spec_) := calc_dlim_iter(f, spec, max) when not is_list(f) and calc_dlim_rules(spec) and not (calc_dlim_iter(f, spec, max) === null)
rule discrete_min_limit(f_, spec_) := calc_dlim_iter(f, spec, min) when not is_list(f) and calc_dlim_rules(spec) and not (calc_dlim_iter(f, spec, min) === null)

# Stirling expansion of the gamma-type factors of f(x), x -> inf: factorial, gamma, pochhammer and binomial are written
# with a private head stg(z) = gamma(z); for z = c x + d, log gamma(z) = (z - 1/2) log(c x) - c x + log(2 pi)/2
# + sum_(k >= 2) (-1)^k B_k(d) / (k (k - 1) (c x)^(k - 1)) (Stirling's series, generalized to the shift d by the
# Bernoulli polynomials: DLMF 5.11.8). f must be a product of powers of such factors times a function whose series
# at infinity exists. calc_st_expand(f, x, nterms, mode, order) is [prefactor, kept series terms, power of x in the
# prefactor], or null: mode "terms" keeps the first nterms terms, "order" those up to x^-order in absolute power,
# "all" every term of the series taken (to about x^-(nterms + order + 4))
fn calc_st_atoms(f) = if is_atom(f) then [] else (if head(f) === stg or head(f) === stgb then [f] else union(apply(join, map(calc_st_atoms, apply(list, f)))))
# the Barnes G-function as stgb(z) = barnes_g(z): with z - 1 = c x + w, log G(z) = (u^2/2 - 1/12) log u - 3 u^2/4 +
# u log(2 pi)/2 + 1/12 - log(glaisher) + sum_(j >= 1) B_(2j + 2)/(4 j (j + 1) u^(2j)), u = c x + w -> inf, |ph u| < pi
# (DLMF 5.17.5; zeta'(-1) = 1/12 - log(glaisher)); log u = log(c x) + log(1 + w/(c x)) expanded, its terms with
# nonnegative powers of x joining the main part. The power of x in the prefactor: the constant w^2/2 - 1/12 of the
# coefficient of log(x) (given as dd with dd - 1/2 that power)
fn calc_st_info_g(atom, x, kk) = {
  let arg = atom[1]
  let c = simplify(d(arg, x))
  let w = simplify(arg - c*x - 1)
  let u = c*x + w
  let rest = expand(normal(series((u^2/2 - 1/12)*log(1 + w/(c*x)) + sum(bernoulli_b(2*calc_j + 2)/(4*calc_j*(calc_j + 1)*u^(2*calc_j)), [calc_j, 1, kk]), x, inf, kk)))
  let ts = select(calc_terms(rest), v => not (v === 0))
  let up = calc_total(select(ts, v => calc_st_pow(v, x) >= 0))
  let down = calc_total(select(ts, v => not (calc_st_pow(v, x) >= 0)))
  [(u^2/2 - 1/12)*log(c*x) - 3*u^2/4 + u*log(2*pi)/2 + 1/12 - log(glaisher) + up, down, w^2/2 + 5/12]
}
fn calc_st_info(atom, x, kk) = if head(atom) === stgb then calc_st_info_g(atom, x, kk) else {
  let arg = atom[1]
  let c = simplify(d(arg, x))
  let dd = simplify(arg - c*x)
  [(c*x + dd - 1/2)*log(c*x) - c*x + log(2*pi)/2, sum((-1)^calc_j*bernoulli_b(calc_j, dd)/(calc_j*(calc_j - 1)*c^(calc_j - 1))*x^(1 - calc_j), [calc_j, 2, kk]), dd]
}
fn calc_st_pow(t, x) = simplify(x*d(t, x)/t)
fn calc_st_expand(f, x, nterms, mode, order) = {
  let g = rewrite(f, [factorial(m_) :> stg(m + 1), pochhammer(a_, m_) :> stg(a + m)/stg(a), binomial(a_, b_) :> stg(a + 1)/(stg(b + 1)*stg(a - b + 1)), gamma(m_) :> stg(m), barnes_g(m_) :> stgb(m)])
  let atoms = calc_st_atoms(g)
  let big = select(atoms, a => not free_of(a, x))
  let small = select(atoms, a => free_of(a, x))
  if length(big) == 0 or not is_symbol(x) then null else {
    let kk = nterms + order + 4
    let idx = range(length(big))
    let infos = map(a => calc_st_info(a, x, kk), big)
    let us = map(j => symbol(join_strings("calc_st_u", to_string(j))), idx)
    let g1 = rewrite(rewrite(g, map(j => big[j] -> us[j], idx)), map(a => a -> (if head(a) === stgb then barnes_g(a[1]) else gamma(a[1])), small))
    let es = map(j => simplify(us[j]*d(g1, us[j])/g1), idx)
    let h0 = simplify(g1/product(map(j => us[j]^es[j], idx)))
    let hf = if head(h0) === mul then apply(list, h0) else [h0]
    # (a power x^c with a symbolic c is kept whole too: its series is not one in powers of 1/x)
    let hbig = select(hf, t => not free_of(t, x) and (head(t) === exp or (head(t) === pow and not free_of(t[2], x)) or (head(t) === pow and t[1] === x and not is_numeric(t[2]))))
    let h = product(select(hf, t => not some(hbig, b => b === t)))
    if not every(es, e => free_of(e, x) and every(us, u => free_of(e, u))) or not every(us, u => free_of(h, u)) then null else {
      let l0 = sum(map(j => es[j]*infos[j][1], idx))
      let sr = sum(map(j => es[j]*infos[j][2], idx))
      let p0 = simplify(sum(map(j => es[j]*(infos[j][3] - 1/2), idx)))
      let ser = normal(series(h*exp(sr), x, inf, kk))
      if not free_of(ser, series) then null else {
        let terms = select(if head(ser) === add then apply(list, ser) else [ser], t => not (t === 0))
        let sorted = sort(terms, (a, b) => calc_st_pow(a, x) > calc_st_pow(b, x))
        let kept = if mode === "all" then sorted else if mode === "terms" then take(sorted, min(nterms, length(sorted))) else select(sorted, t => t === sorted[1] or calc_st_pow(t, x) + p0 >= -order)
        [simplify(exp(l0)*product(hbig)), kept, p0]
      }
    }
  }
}
fn calc_st_value(f, x, nterms, mode, order) = {
  let r = calc_st_expand(f, x, nterms, mode, order)
  if r === null then null else (if length(r[2]) == 1 then simplify(rewrite(simplify(r[1]*r[2][1]), 2^(1/2)*2^e_ :> 2^(e + 1/2))) else r[1]*total(r[2]))
}
# difference_root(g)(m) with a symbolic m: the closed form of the recurrence when r_solve_value finds one
fn calc_st_roots(f) = rewrite(f, difference_root(g_)(m_) :> {
  let sol = r_solve_value(g(calc_dry, calc_drk), calc_dry, calc_drk)
  if free_of(sol, r_solve_value) then sol(m) else difference_root(g)(m)
})
fn calc_stirling(f) = rewrite(f, [
  binomial(a_, b_) :> calc_stirling_f(a)/(calc_stirling_f(b)*calc_stirling_f(a - b)),
  factorial(m_) :> calc_stirling_f(m),
  gamma(m_) :> calc_stirling_f(m)/m])
fn calc_stirling_f(m) = sqrt(2*pi)*m^(m + 1/2)*exp(-m)
# Binet: fibonacci(m) = (phi^m - (-1/phi)^m)/sqrt(5) and lucas_l(m) = phi^m + (-1/phi)^m, so phi^m/sqrt(5) and
# phi^m are their leading terms as m grows. Used only where the sequence enters as a factor (a product, quotient or
# power of factors), so that no cancellation between leading terms can hide the smaller ones.
fn calc_binet_factor(t, x) =
  if free_of(t, x) then true
  else if (head(t) === fibonacci or head(t) === lucas_l) and length(t) == 1 then true
  else if head(t) === mul then every(apply(list, t), u => calc_binet_factor(u, x))
  else if head(t) === pow then free_of(t[2], fibonacci) and free_of(t[2], lucas_l) and calc_binet_factor(t[1], x)
  else free_of(t, fibonacci) and free_of(t, lucas_l)
fn calc_binet(f, x) =
  if free_of(f, fibonacci) and free_of(f, lucas_l) or not calc_binet_factor(f, x) then f
  else rewrite(f, [fibonacci(m_) :> (if free_of(m, x) then fibonacci(m) else golden_ratio^m/sqrt(5)),
                   lucas_l(m_) :> (if free_of(m, x) then lucas_l(m) else golden_ratio^m)])
# limit(f, x -> inf) of a product of powers of gamma-type factors whose arguments hold another symbol (n^x n!/
# pochhammer(x, n + 1), the Gauss limit gamma(x)): the leading term of Stirling's series, when it is free of x, is the
# limit (for the values of the other symbols where no factor is 0 or a pole: x not an integer <= 0 here)
fn calc_st_limit(f, x) = {
  let r = calc_st_value(f, x, 1, "terms", 0)
  if r === null or not free_of(r, x) or not free_of(r, stg) or not free_of(r, stgb) then null else simplify(r)
}
fn calc_st_gfactor(u, x) = {
  let b = if not is_atom(u) and head(u) === pow and free_of(u[2], x) then u[1] else u
  free_of(u, x) or b === x or (not is_atom(b) and (head(b) === gamma or head(b) === factorial or head(b) === pochhammer or head(b) === binomial) and every(apply(list, b), a => is_polynomial(a, x) and exponent(a, x) <= 1))
}
# f a product of powers of x, gamma-type factors with arguments linear in x and factors free of x (no sum of terms
# whose sizes would depend on the other symbols), one gamma-type argument holding another symbol
fn calc_st_sym_args(f, x) = every(calc_factors(f), u => calc_st_gfactor(u, x)) and {
  let g =rewrite(f, [factorial(m_) :> stg(m + 1), pochhammer(a_, m_) :> stg(a + m)/stg(a), binomial(a_, b_) :> stg(a + 1)/(stg(b + 1)*stg(a - b + 1)), gamma(m_) :> stg(m)])
  some(calc_st_atoms(g), a => not free_of(a, x) and length(select(calc_syms(a), s => not (s === x))) > 0)
}
rule limit(f_, s_) := calc_st_limit(f, s[1]) when is_match(s, _ -> _) and is_symbol(s[1]) and s[2] === inf and not free_of(f, s[1]) and (not free_of(f, pochhammer) or not free_of(f, gamma) or not free_of(f, factorial) or not free_of(f, binomial)) and calc_st_sym_args(f, s[1]) and not (calc_st_limit(f, s[1]) === null)
fn discrete_asymptotic(f, spec; series_term_goal = 1) when is_match(spec, _ -> _) and spec[2] === inf = {
  let f1 = calc_binet(calc_st_roots(f), spec[1])
  let r = calc_st_value(f1, spec[1], series_term_goal, "terms", 0)
  if not (r === null) then r else {
    let v = asymptotic(calc_stirling(f1), spec)
    if head(v) === asymptotic then v else simplify(v)
  }
}

# element(x, algebraics): whether the number x is algebraic: rationals, im and their sums, products and rational
# powers are; pi and e are not (Lindemann, Hermite), nor exp(a), log(a), sin(a), cos(a), tan(a) for algebraic a other
# than 0 (log: other than 0 and 1) (Lindemann-Weierstrass), nor b^c for algebraic b other than 0 and 1 and algebraic
# irrational c (Gelfond-Schneider; so exp(r pi) for rational r other than 0, while exp(r pi im) is a root of unity),
# nor a sum or a product with one transcendental term and algebraic (nonzero)
# others; other numbers stay undecided
fn calc_algebraic(x) = {
  if is_rational(x) or x === im then true
  else if is_number(x) then (if is_exact(x) then true else null)
  else if x === pi or x === e then false
  else if head(x) === add or head(x) === mul then {
    let vs = map(calc_algebraic, apply(list, x))
    let bad = select(range(length(vs)), i => vs[i] === false)
    if every(vs, v => v === true) then true
    else if length(bad) == 1 and every(range(length(vs)), i => i == bad[1] or vs[i] === true) and (head(x) === add or not some(apply(list, x), t => t === 0)) then false
    else null
  }
  else if head(x) === pow then {
    let b = calc_algebraic(x[1])
    let c = calc_algebraic(x[2])
    if b === true and is_rational(x[2]) then true
    else if x[1] === e and is_rational(simplify(x[2]/(im*pi))) then true
    else if x[1] === e and is_rational(simplify(x[2]/pi)) and not (x[2] === 0) then false
    else if x[1] === e and c === true and not (x[2] === 0) then false
    else if b === true and c === true and not is_rational(x[2]) and not (x[1] === 0) and not (x[1] === 1) then false
    else null
  }
  else if some([exp, sin, cos, tan, sinh, cosh, tanh], h => head(x) === h) and length(x) == 1 then {
    let q = simplify(x[1]/pi)
    if (head(x) === sin or head(x) === cos or head(x) === tan) and is_rational(q) then true
    else if calc_algebraic(x[1]) === true and not (x[1] === 0) then false
    else null
  }
  else if head(x) === log and length(x) == 1 then (if calc_algebraic(x[1]) === true and not (x[1] === 0) and not (x[1] === 1) then false else null)
  # a root of a polynomial with algebraic coefficients
  else if head(x) === root and length(x) == 2 and is_integer(x[2]) and head(x[1]) === `fn` then {
    let p = x[1](calc_root_var)
    if is_polynomial(p, calc_root_var) and every(coefficient_list(p, calc_root_var), c => calc_algebraic(c) === true) then true else null
  }
  else null
}
# a list: true when every element is algebraic, false when one is not, otherwise element by element
rule element(x_, algebraics) := {
  let vs = map(t => element(t, algebraics), x)
  if every(vs, v => v === true) then true else if some(vs, v => v === false) then false else vs
} when is_list(x)
rule element(x_, algebraics) := calc_algebraic(x) when is_numeric(x) and not (calc_algebraic(x) === null)

# --- holonomic functions given by their equations: difference_root, differential_root ---

# difference_root(f)(k): the value at the integer k of the sequence defined by f(y, n), a list of a linear recurrence
# for y(n) and enough initial values, run forward by recurrence_table (and expanded); lists of k element-wise
rule difference_root(f_)(k_) := map(j => difference_root(f)(j), k) when is_list(k)
# below the initial values the recurrence runs backward: w(t) = y(-t) satisfies the equations with n -> -n and every y(e)
# as w(-e), run forward to -k (difference_root(...)(-5) returned the equations: the unevaluated recurrence_table's first
# argument); no value (initial values that do not start the recurrence) leaves the call unevaluated
fn calc_dr_value(f, k) = {
  let t = recurrence_table(f(calc_dry, calc_drk), calc_dry, [calc_drk, k, k])
  if is_list(t) then expand(t[1]) else {
    let e = rewrite(rewrite(f(calc_dry, calc_drk), calc_drk -> -calc_drk), calc_dry(u_) :> calc_drw(-u))
    let r = recurrence_table(e, calc_drw, [calc_drk, -k, -k])
    if is_list(r) then expand(r[1]) else calc_dr_value1(f(calc_dry, calc_drk), k)
  }
}
# a first-order recurrence a(n) y(n) + b(n) y(n + 1) == 0 with initial values at scattered indices (where the
# recurrence stops: a zero of b going up, of a going down): the value given at k, else forward from the nearest
# initial index below k while b does not vanish, else backward from the nearest one above while a does not vanish;
# null when both are blocked (a pole of the sequence)
fn calc_dr_value1(eqs, k) = {
  let r = if is_list(eqs) and length(eqs) >= 2 and head(eqs[1]) === equal then expand(eqs[1][1] - eqs[1][2]) else null
  let a = if r === null then null else coefficient(r, calc_dry(calc_drk))
  let b = if r === null then null else coefficient(r, calc_dry(1 + calc_drk))
  let ivs = if r === null then [] else map(q => [q[1][1], q[2]], select(rest(eqs), q => head(q) === equal and not is_atom(q[1]) and head(q[1]) === calc_dry and is_integer(q[1][1])))
  let ok = not (r === null) and length(ivs) == length(eqs) - 1 and expand(r - a*calc_dry(calc_drk) - b*calc_dry(1 + calc_drk)) === 0 and is_polynomial(a, calc_drk) and is_polynomial(b, calc_drk) and free_of(a, calc_dry) and free_of(b, calc_dry)
  # the initial values must agree with each other where the recurrence carries one to another (else no sequence)
  let agree = (p, q) => {
    let w = if p[1] < q[1] then calc_dr_walk(a, b, p[1], q[1], ivs) else calc_dr_walk(b, a, p[1], q[1], ivs)
    w === null or simplify(w - q[2]) === 0
  }
  if not ok or not every(ivs, p => every(ivs, q => p[1] == q[1] or agree(p, q))) then null else {
    let at = select(ivs, q => q[1] == k)
    let lo = select(ivs, q => q[1] < k)
    let hi = select(ivs, q => q[1] > k)
    let up = if length(lo) == 0 then null else calc_dr_walk(a, b, max(map(q => q[1], lo)), k, ivs)
    if length(at) > 0 then at[1][2] else if not (up === null) then up
    else if length(hi) == 0 then null else calc_dr_walk(b, a, min(map(q => q[1], hi)), k, ivs)
  }
}
# from the initial index i to k by y(j + s) = -p(j') y(j)/q(j') (going up: p = a, q = b at j; going down: p = b, q = a
# at j - 1); null at a zero of q
fn calc_dr_walk(p, q, i, k, ivs) = {
  let y0 = select(ivs, v => v[1] == i)[1][2]
  let js = if k > i then range(i, k - 1) else range(i - 1, k, -1)
  let qs = map(j => rewrite(q, calc_drk -> j), js)
  if some(qs, z => z === 0) then null else expand(fold((y, j) => -rewrite(p, calc_drk -> j)*y/rewrite(q, calc_drk -> j), y0, js))
}
rule difference_root(f_)(k_) := calc_dr_value(f, k) when is_integer(k) and not (calc_dr_value(f, k) === null)
# at an inexact real number with an integer value: the term there as a number of the same precision
rule difference_root(f_)(k_) := (if is_machine_number(k) then n(calc_dr_value(f, round(k))) else n(calc_dr_value(f, round(k)), precision(k))) when is_inexact(k) and calc_real(k) and k == round(k) and abs(k) < 10^6 and is_numeric(calc_dr_value(f, round(k)))

# differential_root(f)(x0): the value at the inexact real x0 of the function defined by f(y, x), a list of a linear
# ordinary differential equation for y(x) and initial values at one point a, by n_dsolve_value from a to x0 (to 14 digits)
fn calc_ic_point(eqs) = {
  let ics = select(rest(eqs), e => head(e) === equal and not is_atom(e[1]) and is_numeric(e[1][1]))
  if length(ics) == 0 then null else ics[1][1][1]
}
rule differential_root(f_)(x0_) := map(t => differential_root(f)(t), x0) when is_list(x0)
rule differential_root(f_)(x0_) := {
  let eqs = f(calc_dfy, calc_dfx)
  let a = calc_ic_point(eqs)
  if x0 == a then n(rewrite(calc_dfy(a), select(rest(eqs), e => e[1] === calc_dfy(a))[1][1] -> select(rest(eqs), e => e[1] === calc_dfy(a))[1][2]))
  else n_dsolve_value(eqs, calc_dfy, [calc_dfx, min(n(a), x0), max(n(a), x0)], precision_goal: 14, accuracy_goal: 14)(x0)
} when is_inexact(x0) and calc_real(x0) and not (calc_ic_point(f(calc_dfy, calc_dfx)) === null)

# --- the written form of difference_root and differential_root ---
# Equal definitions are written alike (the documented form, on both docs pages): the formal names FormalY and
# FormalN (FormalX); the equation as P == 0, where P is the numerator of lhs - rhs over a common denominator,
# collected in the unknown's terms y(n + j) (derivatives y^(j)(x)) with expanded coefficients, its content free of
# the variable divided out, and the coefficient of the highest term with a positive first number; the terms free of
# the unknown first, then the unknown's terms by increasing shift (order); the initial values by their point
# (order). Multiplying by the common denominator or dividing by a content free of the variable changes no solution.
# kind 1: difference_root (FormalN), kind 2: differential_root (FormalX)
fn calc_rt_v(kind) = if kind === 1 then FormalN else FormalX
fn calc_rt_y(kind, j) = if kind === 1 then FormalY(FormalN + j) else if j === 0 then FormalY(FormalX) else derivative(j)(FormalY)(FormalX)
# the shifts (orders) of the unknown's terms in e, or null when FormalY appears in another way
fn calc_rt_js(e, kind) = {
  let v = calc_rt_v(kind)
  let a = if kind === 1 then map(u => expand(u - v), cases([e], FormalY(u_) :> u, inf)) else flatten([map(u => if u === v then 0 else null, cases([e], FormalY(u_) :> u, inf)), map(p => if p[2] === v and is_integer(p[1]) and p[1] > 0 then p[1] else null, cases([e], derivative(k_)(FormalY)(u_) :> [k, u], inf))])
  let js = sort(unique(a))
  if length(js) == 0 or not every(js, j => is_integer(j)) then null else js
}
# [c0, cs, js]: the equation e as c0 + sum cs[i] y_(js[i]) == 0 in the written form, or null when it is not linear
fn calc_rt_eq(e, kind) = {
  let js = if head(e) === equal then calc_rt_js(e, kind) else null
  if js === null then null else {
    let v = calc_rt_v(kind)
    let m = length(js)
    let w = rewrite(e[1] - e[2], map(i => calc_rt_y(kind, js[i]) -> calc_rt_t(i), range(m)))
    let tw = together(w)
    let p = expand(numerator(tw))
    let cs = map(i => expand(coefficient(p, calc_rt_t(i))), range(m))
    let c0 = expand(rewrite(p, map(i => calc_rt_t(i) -> 0, range(m))))
    let lin = free_of(w, FormalY) and free_of(w, FormalY(_)) and free_of(denominator(tw), calc_rt_t(_)) and every(cs, c => free_of(c, calc_rt_t(_))) and expand(p - c0 - calc_total(map(i => cs[i]*calc_rt_t(i), range(m)))) === 0
    if not lin or cs[m] === 0 then null else {
      let g0 = factor(fold(polynomial_gcd, c0, cs))
      let g = if free_of(g0, v) then g0 else if head(g0) === mul then fold((a, b) => a*b, 1, select(apply(list, g0), u => free_of(u, v))) else 1
      let top = cs[m]
      let lead = if head(top) === add then top[1] else top
      let sg = if cb_drr_neg(lead) then -1 else 1
      let k = if g === 0 then sg else sg/g
      [expand(k*c0), map(c => expand(k*c), cs), js]
    }
  }
}
fn calc_rt_piece(c, y) =
  if c === 1 then y
  else if c === -1 then string_join(["-", y])
  else if head(c) === add then string_join(["(", to_string(c), ")*", y])
  else string_join([to_string(c), "*", y])
# the initial value e as [order, point] (kind 2) or [point] (kind 1), or null
fn calc_rt_iv(e, kind) =
  if not (head(e) === equal) or is_atom(e[1]) then null
  else if kind === 1 then (if head(e[1]) === FormalY and length(e[1]) == 1 and is_numeric(e[1][1]) then [e[1][1]] else null)
  else if head(e[1]) === FormalY and length(e[1]) == 1 and is_numeric(e[1][1]) then [0, e[1][1]]
  else if is_match(e[1], derivative(k_)(FormalY)(u_)) and is_numeric(e[1][1]) and is_integer(head(head(e[1]))[1]) then [head(head(e[1]))[1], e[1][1]]
  else null
# the defining function f in the written form, or null
fn calc_rt_form(f, kind) = {
  let eqs = if kind === 1 then f(FormalY, FormalN) else f(FormalY, FormalX)
  let q = if is_list(eqs) and length(eqs) >= 1 then calc_rt_eq(eqs[1], kind) else null
  let ivs = if q === null then [] else rest(eqs)
  let keys = map(e => calc_rt_iv(e, kind), ivs)
  if q === null or some(keys, u => u === null) then null else {
    let ys = map(j => to_string(calc_rt_y(kind, j)), q[3])
    let idx = select(range(length(ys)), i => not (q[2][i] === 0))
    let first = if q[1] === 0 then calc_rt_piece(q[2][idx[1]], ys[idx[1]]) else to_string(q[1])
    let more = map(i => if cb_drr_neg(q[2][i]) then string_join([" - ", calc_rt_piece(expand(-q[2][i]), ys[i])]) else string_join([" + ", calc_rt_piece(q[2][i], ys[i])]),
      if q[1] === 0 then rest(idx) else idx)
    let order = sort_by(range(length(ivs)), i => keys[i])
    # the values go in after parsing (the text of an inexact value loses its precision)
    let ivt = map(i => string_join([", ", to_string(ivs[i][1]), " == calc_rt_p(", to_string(i), ")"]), order)
    let vs = if kind === 1 then "(FormalY, FormalN) => [" else "(FormalY, FormalX) => ["
    rewrite(to_expression(string_join(flatten([vs, first, more, " == 0", ivt, "]"]))), map(i => calc_rt_p(i) -> ivs[i][2], range(length(ivs))))
  }
}
rule difference_root(f_) := difference_root(calc_rt_form(f, 1)) when head(f) === `fn` and calc_rt_new(f, 1)
rule differential_root(f_) := differential_root(calc_rt_form(f, 2)) when head(f) === `fn` and calc_rt_new(f, 2)
fn calc_rt_new(f, kind) = {
  let g = calc_rt_form(f, kind)
  # only a form that is its own form: the sign of the leading term can alternate between passes (the first term of a
  # sum is not always the one written first), and the rewriting would then never end
  not (g === null) and not (g === f) and calc_rt_form(g, kind) === g
}

# --- calculus of differential_root ---
# A differential_root is given by c + sum_(k=0..r) a_k y^(k) == 0 (a_r != 0 at the point p) and y^(k)(p), k < r.
# calc_rt_parts(f): [c, a, p, vs] with the coefficients a = [a_0, ..., a_r] in FormalX and vs = [y(p), ..., y^(r-1)(p)],
# or null (not linear, or the initial values are not y, y', ..., y^(r-1) at one point where a_r does not vanish)
fn calc_rt_parts(f) = {
  let eqs = f(FormalY, FormalX)
  let q = if is_list(eqs) and length(eqs) >= 1 then calc_rt_eq(eqs[1], 2) else null
  let r = if q === null then 0 else q[3][length(q[3])]
  let keys = if q === null then [] else map(e => calc_rt_iv(e, 2), rest(eqs))
  let ok = not (q === null) and r >= 1 and length(keys) == r and every(keys, u => not (u === null)) and every(keys, u => u[2] === keys[1][2]) and sort(map(u => u[1], keys)) === range(0, r - 1)
  if not ok then null else {
    let p = keys[1][2]
    let a = map(k => calc_total(map(i => if q[3][i] === k then q[2][i] else 0, range(length(q[3])))), range(0, r))
    let vs = map(k => select(rest(eqs), e => calc_rt_iv(e, 2)[1] === k)[1][2], range(0, r - 1))
    if simplify(rewrite(a[r + 1], FormalX -> p)) === 0 then null else [q[1], a, p, vs]
  }
}
fn calc_rt_y0(k, p) = if k === 0 then FormalY(p) else derivative(k)(FormalY)(p)
# the differential_root of c + sum a[k + 1] y^(k) == 0 with y^(k)(p) = vs[k + 1]
fn calc_rt_make(c, a, p, vs) = {
  let eq = c + calc_total(map(k => a[k + 1]*calc_rt_y(2, k), range(0, length(a) - 1))) == 0
  let ivs = map(k => calc_rt_y0(k, p) == vs[k + 1], range(0, length(vs) - 1))
  let g = rewrite(to_expression("(FormalY, FormalX) => calc_rt_b"), calc_rt_b -> prepend(ivs, eq))
  differential_root(g)
}
fn calc_rt_at(e, p) = simplify(rewrite(e, FormalX -> p))
# y^(m)(p) from the values v = [y(p), ..., y^(m-1)(p)], m >= r: the (m - r)-th derivative of the equation at p
fn calc_rt_next(c, a, p, v, m) = {
  let r = length(a) - 1
  let s = m - r
  let known = calc_total(map(k => calc_total(map(i => if k == r and i == 0 then 0 else binomial(s, i)*calc_rt_at(d(a[k + 1], [FormalX, i]), p)*v[k + s - i + 1], range(0, s))), range(0, r)))
  simplify(-(known + calc_rt_at(d(c, [FormalX, s]), p))/calc_rt_at(a[r + 1], p))
}
# [y(p), ..., y^(n)(p)]
fn calc_rt_values(s, n) = {
  let r = length(s[2]) - 1
  if n < r then take(s[4], n + 1) else fold((v, m) => append(v, calc_rt_next(s[1], s[2], s[3], v, m)), s[4], range(r, n))
}
# the derivative y': differentiate the equation and remove y with the equation itself, a_0 L' - a_0' L (or, with
# a_0 = 0, the equation of y' read off directly); the initial values y^(k + 1)(p), y^(r)(p) from the equation
fn calc_rt_dx(f) = {
  let s = calc_rt_parts(f)
  if s === null then null else {
    let c = s[1]
    let a = s[2]
    let r = length(a) - 1
    let v = calc_rt_values(s, r)
    if a[1] === 0 then (if r < 2 then null else calc_rt_make(c, rest(a), s[3], take(rest(v), r - 1)))
    else {
      let da0 = d(a[1], FormalX)
      let b = map(j => expand(a[1]*a[j + 1] + (if j < r then a[1]*d(a[j + 2], FormalX) - da0*a[j + 2] else 0)), range(0, r))
      calc_rt_make(expand(a[1]*d(c, FormalX) - da0*c), b, s[3], rest(v))
    }
  }
}
fn calc_rt_dk(f, k) = if k === 0 then differential_root(f) else {
  let g = calc_rt_dx(f)
  if g === null or not (head(g) === differential_root) then null else calc_rt_dk(g[1], k - 1)
}
rule derivative(k_)(differential_root(f_))(x_) := calc_rt_dk(f, k)(x) when is_integer(k) and k > 0 and head(f) === `fn` and not (calc_rt_dk(f, k) === null)
# an antiderivative G (G' = y): when L D = D M for an operator M = sum b_j D^j (b_r = a_r, b_(j-1) = a_(j-1) - b_j',
# exact when b_0' = 0), G satisfies C + M G == 0 with C' = c, of the same order r, and G(p) is chosen to make the
# constant of integration 0 (with b_0 = 0 the constant goes into C and G(p) = 0); otherwise G satisfies
# c + sum a_k G^(k + 1) == 0 with G(p) = 0
fn calc_rt_int(f) = {
  let s = calc_rt_parts(f)
  if s === null then null else {
    let c = s[1]
    let a = s[2]
    let p = s[3]
    let vs = s[4]
    let r = length(a) - 1
    let b = fold((bs, j) => prepend(bs, expand(a[j] - d(bs[1], FormalX))), [a[r + 1]], range(r, 1, -1))
    let cc = expand(integrate(c, FormalX))
    let exact = expand(d(b[1], FormalX)) === 0 and free_of(cc, integrate)
    if exact then {
      let k = calc_total(map(j => calc_rt_at(b[j + 1], p)*vs[j], range(1, r))) + calc_rt_at(cc, p)
      if b[1] === 0 then calc_rt_make(expand(cc - k), b, p, prepend(take(vs, r - 1), 0))
      else calc_rt_make(cc, b, p, prepend(take(vs, r - 1), simplify(-k/b[1])))
    } else calc_rt_make(c, prepend(a, 0), p, prepend(vs, 0))
  }
}
fn calc_rt_app(e, x) = not is_atom(e) and not is_atom(head(e)) and head(head(e)) === differential_root and length(head(e)) == 1 and length(e) == 1 and e[1] === x
rule integrate(e_, x_) := calc_rt_int(head(e)[1])(x) when is_symbol(x) and calc_rt_app(e, x) and not (calc_rt_int(head(e)[1]) === null)
# the Taylor series at the initial point, y^(k)(p) by the derivatives of the equation (Leibniz's rule)
fn calc_rt_series(f, x, n) = {
  let s = calc_rt_parts(f)
  if s === null then null else {
    let v = calc_rt_values(s, n)
    series(calc_total(map(k => v[k + 1]/factorial(k)*(x - s[3])^k, range(0, n))), x, s[3], n)
  }
}
# the value at an exact number x0: the closed form that d_solve_value finds, at x0, when the leading coefficient is a
# constant (the coefficients are then polynomials, the solution of the initial value problem is entire and unique)
fn calc_rt_exact(f, x0) = {
  let s = calc_rt_parts(f)
  if s === null or not free_of(s[2][length(s[2])], FormalX) then null else {
    let sol = d_solve_value(f(FormalY, FormalX), FormalY(FormalX), FormalX)
    let ok = not is_list(sol) and free_of(sol, d_solve_value) and free_of(sol, d_solve) and free_of(sol, differential_root) and free_of(sol, FormalY) and free_of(sol, integrate)
    let v = if ok then simplify(rewrite(sol, FormalX -> x0)) else null
    if v === null or not is_numeric(v) or v === complex_infinity or v === indeterminate then null else v
  }
}
rule differential_root(f_)(x0_) := calc_rt_exact(f, x0) when is_numeric(x0) and not is_inexact(x0) and not (calc_rt_exact(f, x0) === null)
# the value at an inexact complex x0: along the segment x = p + t h, h = x0 - p, 0 <= t <= 1, write y(x) = u(t) + i w(t)
# with real u and w; y^(k)(x) = h^-k (u + i w)^(k)(t), and the real and imaginary parts of the equation are a real
# linear system of order r for u and w, solved by n_dsolve_value (the leading coefficient must not vanish on the
# segment; otherwise there is no value)
fn calc_rt_reim(e) = {
  let cl = coefficient_list(expand(e), calc_rt_tt)
  if not every(cl, c => is_numeric(c)) then null
  else [calc_total(map(j => re(cl[j])*calc_rt_tt^(j - 1), range(length(cl)))), calc_total(map(j => im_part(cl[j])*calc_rt_tt^(j - 1), range(length(cl))))]
}
fn calc_rt_uw(g, k) = if k === 0 then g(calc_rt_tt) else derivative(k)(g)(calc_rt_tt)
fn calc_rt_cplx(f, x0) = {
  let s = calc_rt_parts(f)
  let r = if s === null then 0 else length(s[2]) - 1
  let h = if s === null then 0 else n(x0 - s[3])
  let al = if s === null then [] else map(k => calc_rt_reim(n(rewrite(s[2][k + 1], FormalX -> s[3] + calc_rt_tt*h))*h^(-k)), range(0, r))
  let cc = if s === null then null else calc_rt_reim(n(rewrite(s[1], FormalX -> s[3] + calc_rt_tt*h)))
  let vs = if s === null then [] else map(k => n(h^k*s[4][k + 1]), range(0, r - 1))
  if s === null or h == 0 or cc === null or some(al, u => u === null) or not every(vs, v => is_numeric(v)) then null else {
    # solved for the highest derivatives: A u_r - B w_r = -R1, B u_r + A w_r = -R2 with A + i B the leading coefficient
    let r1 = cc[1] + calc_total(map(k => al[k + 1][1]*calc_rt_uw(calc_rt_u, k) - al[k + 1][2]*calc_rt_uw(calc_rt_w, k), range(0, r - 1)))
    let r2 = cc[2] + calc_total(map(k => al[k + 1][2]*calc_rt_uw(calc_rt_u, k) + al[k + 1][1]*calc_rt_uw(calc_rt_w, k), range(0, r - 1)))
    let ca = al[r + 1][1]
    let cb = al[r + 1][2]
    let e1 = calc_rt_uw(calc_rt_u, r) == -(ca*r1 + cb*r2)/(ca^2 + cb^2)
    let e2 = calc_rt_uw(calc_rt_w, r) == -(ca*r2 - cb*r1)/(ca^2 + cb^2)
    let ics = flatten(map(k => [rewrite(calc_rt_uw(calc_rt_u, k), calc_rt_tt -> 0) == re(vs[k + 1]), rewrite(calc_rt_uw(calc_rt_w, k), calc_rt_tt -> 0) == im_part(vs[k + 1])], range(0, r - 1)))
    let sol = n_dsolve_value(flatten([e1, e2, ics]), [calc_rt_u, calc_rt_w], [calc_rt_tt, 0, 1], precision_goal: 14, accuracy_goal: 14)
    let v = if is_list(sol) and length(sol) == 2 then sol[1](1.0) + im*sol[2](1.0) else null
    if v === null or not is_numeric(v) then null else v
  }
}
rule differential_root(f_)(x0_) := calc_rt_cplx(f, x0) when is_numeric(x0) and is_inexact(x0) and not calc_real(x0) and not (calc_rt_cplx(f, x0) === null)
rule series(e_, x_, x0_, n_) := calc_rt_series(head(e)[1], x, n) when is_symbol(x) and is_integer(n) and n >= 0 and calc_rt_app(e, x) and not (calc_rt_parts(head(e)[1]) === null) and calc_rt_parts(head(e)[1])[3] === x0


# --- wave functions in the piecewise expansion (piecewise_expand calls calc_waves) ---

# calc_waves(f): the waves of f as floor and abs expressions (sawtooth u - floor(u), square wave
# 1 - 2 floor(2 u) + 4 floor(u), triangle wave 1 - 4 |t - 1/2| with t = frac(u + 1/4) and |t - 1/2| written without
# abs as (1/2 - t) + (2 t - 1) floor(2 t)), for piecewise_expand
fn calc_waves(f) = rewrite(f, [
  triangle_wave(u_) :> expand(1 - 4*((1/2 - (u + 1/4 - floor(u + 1/4))) + (2*(u + 1/4 - floor(u + 1/4)) - 1)*(floor(2*(u + 1/4)) - 2*floor(u + 1/4)))),
  sawtooth_wave(u_) :> u - floor(u),
  square_wave(u_) :> 1 - 2*floor(2*u) + 4*floor(u)
])
fn calc_has_waves(f) = not free_of(f, sawtooth_wave(_)) or not free_of(f, square_wave(_)) or not free_of(f, triangle_wave(_))

# ====== algebra and calculus functions (in load order) ======
# Algebra and calculus library: functions written in MathCAS itself, evaluated after the
# calculus functions above, defined in every session. Helper functions are prefixed `cb_` and not part of the interface.

# cb_vars(e): the variables of the numerator and denominator of e
fn cb_vars(e) = {
  let t = together(e)
  union(variables(numerator(t)), variables(denominator(t)))
}

# cb_or(cs), cb_and(cs): the disjunction and conjunction of a list of conditions
fn cb_or(cs) = if length(cs) == 0 then false else if length(cs) == 1 then cs[1] else apply(head(cb_p or cb_q), cs)
fn cb_and(cs) = if length(cs) == 0 then true else if length(cs) == 1 then cs[1] else apply(head(cb_p and cb_q), cs)
fn cb_total(xs) = fold((p, q) => p + q, 0, xs)

# cb_poly(p, xs): whether p is a polynomial in the variables xs
fn cb_poly(p, xs) = is_polynomial_expression(expand(p), xs) === true

# --- between ---

# cb_ranges(r): the closed ranges [lo, hi] a range specification stands for (a pair, a list of pairs, an interval,
# a centered interval), or null
fn cb_pair(r) = is_list(r) and length(r) == 2 and not is_list(r[1]) and not is_list(r[2])
fn cb_ranges(r) = {
  if cb_pair(r) then [r]
  else if is_list(r) and length(r) > 0 and every(r, cb_pair) then r
  else if head(r) === interval then map(p => [p[1], p[2]], apply(list, r))
  else if head(r) === centered_interval and length(r) == 2 then [[r[1] - r[2], r[1] + r[2]]]
  else null
}

# between(x, [a, b]): a <= x <= b; between(x, [[a1, b1], ...]) in one of the ranges; intervals and centered intervals
# as ranges, and as x (contained in a range); between([a, b]) the operator form
rule between(x_, r_) := {
  let rs = cb_ranges(r)
  let xs = if head(x) === interval or head(x) === centered_interval then cb_ranges(x) else null
  if xs === null then cb_or(map(p => p[1] <= x and x <= p[2], rs))
  else cb_and(map(q => cb_or(map(p => p[1] <= q[1] and q[2] <= p[2], rs)), xs))
} when not (cb_ranges(r) === null)
rule between(r_)(x_) := between(x, r)

# element(x, booleans): true for true and false, false for numbers and strings
rule element(x_, booleans) := (x === true or x === false) when x === true or x === false or is_numeric(x) or is_string(x)

# --- the order term o ---

# o(x), o(x, x0): the order term O(x - x0), a series with no terms; o(x)^k is O(x^k), and adding one to an expression
# truncates its series there
rule o(x_) := series_data(x, 0, list(), 1, 1) when is_symbol(x)
rule o(x_, x0_) := series_data(x, x0, list(), 1, 1) when is_symbol(x) and not (x0 === inf)

# --- numerical roots: n_roots ---

# n_roots(p == q, x): the numerical roots of a polynomial equation as x == r1 or x == r2 ..., with multiplicity
# cb_nr_goal(opts): the value of the option precision_goal: among the options, null without it
fn cb_nr_goal(opts) = {
  let rs = flatten(map(o => if not is_atom(o) and head(o) === options then apply(list, o) else [o], opts))
  let hit = select(rs, r => is_match(r, precision_goal -> _))
  if length(hit) == 0 then null else hit[1][2]
}

# (precision_goal: d above machine precision: the roots computed with d digits)
rule n_roots(eq_, x_, opts___) := {
  let p = if head(eq) === equal then eq[1] - eq[2] else eq
  let goal = cb_nr_goal(opts)
  let sols = if is_number(goal) and goal > 16 then n_solve(p == 0, x, working_precision: goal) else n_solve(p == 0, x)
  cb_or(map(s => x == rewrite(x, s), sols))
} when is_symbol(x) and cb_poly(if head(eq) === equal then eq[1] - eq[2] else eq, [x])

# --- Lyapunov and Sylvester equations ---

# cb_vec(m): the columns of the matrix m one after the other; cb_unvec(v, r): the matrix of r rows with those columns
fn cb_vec(m) = flatten(transpose(m))
fn cb_unvec(v, r) = transpose(partition(v, r))
# cb_kron_solve(k, c): the matrix x with k . vec(x) == vec(c)
fn cb_kron_solve(k, c) = cb_unvec(linear_solve(k, cb_vec(c)), length(c))

# lyapunov_solve(a, c): x with a.x + x.a^H == c; lyapunov_solve(a, b, c): x with a.x + x.b == c (Sylvester), by the
# Kronecker form (I (x) a + b^T (x) I) vec(x) = vec(c)
rule lyapunov_solve(a_, c_) := lyapunov_solve(a, conjugate_transpose(a), c) when is_matrix(a) and is_matrix(c)
rule lyapunov_solve(a_, b_, c_) := {
  let ia = identity_matrix(length(a))
  let ib = identity_matrix(length(b))
  cb_kron_solve(kronecker_product(ib, a) + kronecker_product(transpose(b), ia), c)
} when is_matrix(a) and is_matrix(b) and is_matrix(c)

# discrete_lyapunov_solve(a, c): x with a.x.a^H - x == c; (a, b, c): a.x.b - x == c; ([a, d], [b, e], c):
# a.x.b - d.x.e == c
rule discrete_lyapunov_solve(a_, c_) := discrete_lyapunov_solve(a, conjugate_transpose(a), c) when is_matrix(a) and is_matrix(c)
rule discrete_lyapunov_solve(a_, b_, c_) := {
  let k = kronecker_product(transpose(b), a)
  cb_kron_solve(k - identity_matrix(length(k)), c)
} when is_matrix(a) and is_matrix(b) and is_matrix(c)
rule discrete_lyapunov_solve(ad_, be_, c_) := {
  let k = kronecker_product(transpose(be[1]), ad[1]) - kronecker_product(transpose(be[2]), ad[2])
  cb_kron_solve(k, c)
} when is_list(ad) and length(ad) == 2 and is_matrix(ad[1]) and is_list(be) and length(be) == 2 and is_matrix(c)

# --- algebraic Riccati equations ---

# cb_mmax(m): the largest absolute value of an entry of the matrix m
fn cb_mmax(m) = max(map(abs, flatten(m)))
# cb_block(m, i, j, k): the k x k block (i, j) of m (blocks counted from 1)
fn cb_block(m, i, j, k) = table(m[(i - 1)*k + r][(j - 1)*k + s], [r, 1, k], [s, 1, k])

# cb_msign(z, k): the matrix sign function of z by the scaled Newton iteration z <- (c z + z^-1/c)/2 with
# c = |det z|^(-1/n) (Byers 1987), at most 100 steps
fn cb_msign(z, k) = {
  let zi = inverse(z)
  let c = abs(det(z))^(-1/length(z))
  let z2 = (c*z + zi/c)/2
  if k >= 100 or cb_mmax(z2 - z) <= 10^-14*cb_mmax(z2) then z2 else cb_msign(z2, k + 1)
}

# riccati_solve([a, b], [q, r]): the stabilizing solution x of a^H.x + x.a - x.b.r^-1.b^H.x + q == 0, from the sign
# of the Hamiltonian matrix [[a, -g], [-q, -a^H]] with g = b.r^-1.b^H (Roberts 1971, Byers 1987): x solves
# [w12; w22 + I] x = -[w11 + I; w21] in the least-squares sense; machine numbers
rule riccati_solve(ab_, qr_, opts___) := {
  let a = n(ab[1])
  let b = n(ab[2])
  let q = n(qr[1])
  let r = n(qr[2])
  let k = length(a)
  let g = dot(b, inverse(r), conjugate_transpose(b))
  let ah = conjugate_transpose(a)
  let h = join(map(i => join(a[i], -g[i]), range(k)), map(i => join(-q[i], -ah[i]), range(k)))
  let w = cb_msign(h, 0)
  let id = identity_matrix(k)
  let m = join(cb_block(w, 1, 2, k), cb_block(w, 2, 2, k) + id)
  let rhs = -join(cb_block(w, 1, 1, k) + id, cb_block(w, 2, 1, k))
  let mh = conjugate_transpose(m)
  let x = dot(inverse(dot(mh, m)), mh, rhs)
  (x + conjugate_transpose(x))/2
} when is_list(ab) and length(ab) == 2 and is_list(qr) and length(qr) == 2 and is_matrix(ab[1]) and is_matrix(ab[2]) and is_matrix(qr[1]) and is_matrix(qr[2])

# cb_sda(a, g, h, k): the structure-preserving doubling iteration for x = a^H x (I + g x)^-1 a + h (Chu, Fan, Lin and
# Wang 2004): a <- a w a, g <- g + a w g a^H, h <- h + a^H h w a with w = (I + g h)^-1; h tends to x
fn cb_sda(a, g, h, k) = {
  let w = inverse(identity_matrix(length(a)) + dot(g, h))
  let ah = conjugate_transpose(a)
  let a2 = dot(a, w, a)
  let g2 = g + dot(a, w, g, ah)
  let h2 = h + dot(ah, h, w, a)
  if k >= 60 or cb_mmax(h2 - h) <= 10^-14*cb_mmax(h2) then h2 else cb_sda(a2, g2, h2, k + 1)
}

# discrete_riccati_solve([a, b], [q, r]): the stabilizing solution x of
# a^H.x.a - x - a^H.x.b.(r + b^H.x.b)^-1.b^H.x.a + q == 0 by doubling; machine numbers
rule discrete_riccati_solve(ab_, qr_, opts___) := {
  let a = n(ab[1])
  let b = n(ab[2])
  let g = dot(b, inverse(n(qr[2])), conjugate_transpose(b))
  let x = cb_sda(a, g, n(qr[1]), 0)
  (x + conjugate_transpose(x))/2
} when is_list(ab) and length(ab) == 2 and is_list(qr) and length(qr) == 2 and is_matrix(ab[1]) and is_matrix(ab[2]) and is_matrix(qr[1]) and is_matrix(qr[2])
# discrete_riccati_solve([a, b], [q, r, p]) with the cross weight p: a^H.x.a - x - (a^H.x.b + p).(r + b^H.x.b)^-1.
# (b^H.x.a + p^H) + q == 0 is the equation without it for a - b.r^-1.p^H and q - p.r^-1.p^H (the substitution
# u = v - r^-1.p^H.x of the input; Lancaster and Rodman, Algebraic Riccati Equations, 1995, 12.1)
rule discrete_riccati_solve(ab_, qr_, opts___) := {
  let a = n(ab[1])
  let b = n(ab[2])
  let ri = inverse(n(qr[2]))
  let ph = conjugate_transpose(n(qr[3]))
  discrete_riccati_solve([a - dot(b, ri, ph), b], [n(qr[1]) - dot(n(qr[3]), ri, ph), n(qr[2])])
} when is_list(ab) and length(ab) == 2 and is_list(qr) and length(qr) == 3 and is_matrix(ab[1]) and is_matrix(ab[2]) and is_matrix(qr[1]) and is_matrix(qr[2]) and is_matrix(qr[3]) and dimensions(qr[3]) == [length(ab[1]), length(qr[2])]

# --- Pade approximants ---

# cb_pade_t(cs, m, k, t): the [m/k] Pade approximant p(t)/q(t) of the power series with coefficients cs (cs[1] the
# constant term): q(0) = 1 and the coefficients of t^(m+1) ... t^(m+k) of q(t) f(t) vanish (Baker and Graves-Morris,
# Pade Approximants, 1.1)
fn cb_coef(cs, i) = if i < 0 or i >= length(cs) then 0 else cs[i + 1]
fn cb_pade_t(cs, m, k, t) = {
  let mat = table(cb_coef(cs, m + i - j), [i, 1, k], [j, 1, k])
  # a singular system (the block of the Pade table is degenerate): the approximant of the lower denominator degree
  if k > 0 and simplify(det(mat)) === 0 then cb_pade_t(cs, m, k - 1, t) else {
    let qs = if k == 0 then [] else linear_solve(mat, table(-cb_coef(cs, m + i), [i, 1, k]))
    let q = join([1], qs)
    let p = table(cb_total(table(q[j + 1]*cb_coef(cs, i - j), [j, 0, min(i, k)])), [i, 0, m])
    cb_total(table(p[i + 1]*t^i, [i, 0, m]))/cb_total(table(q[j + 1]*t^j, [j, 0, k]))
  }
}

# cb_pade(f, x, x0, m, k): the [m/k] approximant at x0 (x0 = inf through x = 1/t); a pole or zero t^v of the series
# at x0 is taken out first and the degree of the denominator lowered by -v for a pole
fn cb_pade(f, x, x0, m, k) = {
  let t = cb_padet
  let g = if x0 === inf then rewrite(f, x -> 1/t) else rewrite(f, x -> x0 + t)
  # a series in fractional powers t^r (c0 + c1 t + ...) of one class r mod 1 (sin(sqrt(x)) = x^(1/2) (1 - x/6 + ...)):
  # t^r times the approximant of the power series, its numerator degree floor(m - r) so that no power passes t^m
  let r = cb_frac_class(series(g, t, 0, m + k + 2), t)
  if r === null then failure(unevaluated, pade_approximant, "the series mixes fractional powers of several classes")
  else {
    let rt = cb_pade_in(expand(g*t^(-r)), t, floor(m - r), k)*t^r
    if x0 === inf then rewrite(rt, t -> 1/x) else rewrite(rt, t -> x - x0)
  }
}
# cb_pade_in(g, t, m, k): the [m/k] approximant in t at 0 of g, whose series is in integer powers
fn cb_pade_in(g, t, m, k) = {
  let s = series(g, t, 0, m + k + 2)
  let v = if head(s) === series_data and s[4] < 0 then s[4] else 0
  let kk = k + v
  let h = expand(normal(series(g*t^(-v), t, 0, m + kk)))
  let cs = table(coefficient(h, t, i), [i, 0, m + kk])
  cb_pade_t(cs, m, kk, t)*t^v
}
# cb_frac_class(s, t): 0 for a series in integer powers of t (or no series), r in (0, 1) when every power is r mod 1,
# null when the powers fall in several classes
fn cb_frac_class(s, t) = if not free_of(s, series) or is_failure(s) then 0 else {
  let e = expand(normal(s))
  let terms = if head(e) === add then apply(list, e) else [e]
  let exps = map(u => exponent(u, t), terms)
  if every(exps, is_integer) then 0
  else if not every(exps, is_rational) then null
  else {
    let r = min(exps) - floor(min(exps))
    if every(exps, ee => is_integer(ee - r)) then r else null
  }
}

# pade_approximant(f, [x, x0, [m, k]]): the Pade approximant of f at x0 with numerator degree m and denominator
# degree k; pade_approximant(f, [x, x0, n]) the diagonal one [n/n]
rule pade_approximant(f_, spec_) := {
  let mk = if is_list(spec[3]) then spec[3] else [spec[3], spec[3]]
  cb_pade(f, spec[1], spec[2], mk[1], mk[2])
} when is_list(spec) and length(spec) == 3 and is_symbol(spec[1]) and (is_integer(spec[3]) or is_list(spec[3]) and length(spec[3]) == 2)

# --- partial fractions over square-free factors: apart_square_free, partial_fraction_elements ---

# cb_den_factors(d, x): [factor, multiplicity] pairs of the denominator d: each factor of d as written, split into
# its square-free parts (factors free of x dropped), equal factors merged
fn cb_den_factors(d, x) = {
  let fs = if head(d) === mul then apply(list, d) else [d]
  let pairs = flat_map(f => {
    let b = if head(f) === pow and is_integer(f[2]) then f[1] else f
    let e = if head(f) === pow and is_integer(f[2]) then f[2] else 1
    map(p => [p[1], p[2]*e], select(factor_square_free_list(b), p => not free_of(p[1], x)))
  }, fs)
  let bases = unique(map(p => expand(p[1]), pairs))
  # each factor with a positive leading coefficient in x (x - a, not a - x)
  map(b => [cb_lead_positive(b, x), cb_total(map(p => p[2], select(pairs, p => expand(p[1]) === b)))], bases)
}
fn cb_lead_positive(b, x) = {
  let c = coefficient(b, x, exponent(b, x))
  if is_number(c) and c < 0 or not is_number(c) and is_number(calc_num_part(c)) and calc_num_part(c) < 0 then expand(-b) else b
}

# cb_adic(r, d, e, x): r/d^e written as sum_j a_j/d^(e - j) with deg a_j < deg d (repeated division by d)
fn cb_adic(r, d, e, x) = {
  if e == 0 then 0 else {
    let qr = polynomial_quotient_remainder(r, d, x)
    # each numerator as one fraction ((1 + a)/(a (x - a)), not (1 + 1/a)/(x - a))
    together(qr[2])/d^e + cb_adic(qr[1], d, e - 1, x)
  }
}

# cb_xgcd(r0, r1, s0, s1, x): the extended Euclidean algorithm keeping the remainders polynomials in x (each is
# cleared of its denominator, free of x, with the cofactor scaled alike): [g, s] with s a == g mod m
fn cb_xgcd(r0, r1, s0, s1, x) = {
  if together(r1) === 0 then [r0, s0] else if free_of(r1, x) then [r1, s1] else {
    let qr = polynomial_quotient_remainder(r0, r1, x)
    let r2 = together(qr[2])
    let s2 = together(s0 - qr[1]*s1)
    cb_xgcd(r1, expand(numerator(r2)), s1, expand(s2*denominator(r2)), x)
  }
}
# cb_inv_mod(a, m, x): the inverse of a modulo m (coprime polynomials in x)
fn cb_inv_mod(a, m, x) = {
  let g = cb_xgcd(m, a, 0, 1, x)
  together(g[2]/g[1])
}

# cb_apart_sf(e, x): the square-free partial fraction decomposition of e in x: polynomial part plus
# sum_i sum_j a_ij/d_i^j over the square-free (pairwise coprime) factors d_i of the denominator, with deg a_ij <
# deg d_i; the numerators come from the extended gcd of each factor power with the rest of the denominator
fn cb_apart_sf(e, x) = {
  let t = if head(e) === add then together(e) else e
  let num = expand(numerator(t))
  let den = denominator(t)
  let qr = polynomial_quotient_remainder(num, expand(den), x)
  let fs = cb_den_factors(den, x)
  let lead = cancel(expand(den)/expand(product(map(p => p[1]^p[2], fs))))
  let rem = qr[2]/lead
  let parts = map(p => {
    let fi = expand(p[1]^p[2])
    let rest = expand(product(map(q => q[1]^q[2], select(fs, q => not (q === p)))))
    let s = cb_inv_mod(rest, fi, x)
    let tt = together(rem*s)
    let ri = polynomial_remainder(expand(numerator(tt)), fi, x)/denominator(tt)
    cb_adic(ri, p[1], p[2], x)
  }, fs)
  qr[1]/lead + cb_total(parts)
}

# apart_square_free(e), (e, x): e as a polynomial plus a sum of terms a/d^j over the square-free factors d of its
# denominator, deg a < deg d (no factoring beyond square-free); without x in the last variable; element-wise on
# lists and the sides of equations and inequalities
fn cb_structural(e) = is_list(e) or some([equal, less, less_equal, greater, greater_equal, unequal, head(cb_p and cb_q), head(cb_p or cb_q), head(not cb_p)], h => head(e) === h)
rule apart_square_free(e_) := apply(head(e), map(apart_square_free, apply(list, e))) when cb_structural(e)
rule apart_square_free(e_) := apart_square_free(e, last(cb_vars(e))) when not cb_structural(e) and length(cb_vars(e)) > 0
# trig: true: the denominators 1 - sin(v)^2, 1 - cos(v)^2 and their negatives are cos(v)^2, sin(v)^2 and their
# negatives (Pythagoras), so (-1 + sin(v)^2)^-k is (-1)^k sec(v)^(2 k)
fn tg_pyth(b) = {
  let vs = unique(map(t => t[1], cases([b], sin(_), inf)))
  let ws = unique(map(t => t[1], cases([b], cos(_), inf)))
  let a = select(map(v => if expand(b - 1 + sin(v)^2) === 0 then [1, cos, v] else if expand(b + 1 - sin(v)^2) === 0 then [-1, cos, v] else null, vs), q => not (q === null))
  let c = select(map(v => if expand(b - 1 + cos(v)^2) === 0 then [1, sin, v] else if expand(b + 1 - cos(v)^2) === 0 then [-1, sin, v] else null, ws), q => not (q === null))
  let r = join(a, c)
  if length(r) == 0 then null else r[1]
}
fn tg_walk(t) = {
  if is_atom(t) then t
  else if head(t) === pow and is_integer(t[2]) and t[2] < 0 and not (tg_pyth(t[1]) === null) then {
    let q = tg_pyth(t[1])
    q[1]^(-t[2])*(if q[2] === cos then sec(q[3])^(-2*t[2]) else csc(q[3])^(-2*t[2]))
  } else apply(head(t), map(tg_walk, apply(list, t)))
}
rule apart_square_free(e_, o_) := tg_walk(apart_square_free(e)) when not is_atom(o) and head(o) === options and length(o) == 1 and o[1][1] === trig and o[1][2] === true and free_of(apart_square_free(e), apart_square_free)
rule apart_square_free(e_) := e when not cb_structural(e) and length(cb_vars(e)) == 0
rule apart_square_free(e_, x_) := apply(head(e), map(t => apart_square_free(t, x), apply(list, e))) when cb_structural(e)
rule apart_square_free(e_, x_) := cb_apart_sf(e, x) when not cb_structural(e) and is_symbol(x) and cb_poly(numerator(together(e)), [x]) and cb_poly(denominator(together(e)), [x])
rule apart_square_free(e_, x_) := e when not cb_structural(e) and is_symbol(x) and free_of(e, x)

# apart_square_free(e, modulus: p), (e, x, modulus: p): the same decomposition over the prime field F_p (p prime):
# the rational function reduced mod p and cancelled, the denominator made monic and split into square-free factors
# f^k over F_p, the numerators from the extended gcd mod p (von zur Gathen and Gerhard, Modern Computer Algebra, 5.3),
# every coefficient a residue 0 .. p - 1
fn cb_sfm_adic(r, d, e, x, p) = {
  if e == 0 then 0 else {
    let qr = polynomial_quotient_remainder(r, d, x, modulus: p)
    qr[2]/d^e + cb_sfm_adic(qr[1], d, e - 1, x, p)
  }
}
# a factor f^e with p dividing e is kept as the polynomial f^p = f(x^p) (mod p) to the power e/p: the square-free
# decomposition by gcds with the derivative, which vanishes there
fn cb_pth(q, p) = if mod(q[2], p) == 0 then cb_pth([md_red(expand(q[1]^p), p), q[2]/p], p) else q
fn cb_apart_sf_mod(e, x, p) = {
  let t = together(e)
  let n0 = md_red(numerator(t), p)
  let d0 = md_red(denominator(t), p)
  let g = polynomial_gcd(n0, d0, modulus: p)
  let n1 = if g === 1 then n0 else polynomial_quotient(n0, g, x, modulus: p)
  let d1 = if g === 1 then d0 else polynomial_quotient(d0, g, x, modulus: p)
  let c = power_mod(md_lc(d1), -1, p)
  let nm = md_red(n1*c, p)
  let dm = md_red(d1*c, p)
  let qr = polynomial_quotient_remainder(nm, dm, x, modulus: p)
  let fs = map(q => cb_pth(q, p), select(rest(factor_square_free_list(dm, modulus: p)), q => not free_of(q[1], x)))
  let parts = map(q => {
    let fi = md_red(expand(q[1]^q[2]), p)
    let others = md_red(expand(product(map(w => w[1]^w[2], select(fs, w => not (w === q))))), p)
    let s = polynomial_extended_gcd(others, fi, x, modulus: p)[2][1]
    let ri = polynomial_remainder(md_red(expand(qr[2]*s), p), fi, x, modulus: p)
    cb_sfm_adic(ri, q[1], q[2], x, p)
  }, fs)
  qr[1] + cb_total(parts)
}
fn cb_sfm_ok(e, x, o) = md_only(o) and is_prime(md_m(o)) and is_symbol(x) and md_rats(e, md_m(o)) and cb_poly(numerator(together(e)), [x]) and cb_poly(denominator(together(e)), [x])
rule apart_square_free(e_, x_, o_) := cb_apart_sf_mod(e, x, md_m(o)) when cb_sfm_ok(e, x, o)
rule apart_square_free(e_, o_) := cb_apart_sf_mod(e, last(cb_vars(e)), md_m(o)) when md_only(o) and length(cb_vars(e)) > 0 and cb_sfm_ok(e, last(cb_vars(e)), o)

# apart in a kernel of x: when every x of e sits in powers c^x of the powers of one integer a (2^x, 4^x), or in
# rational powers x^(p/q) of x, the kernel becomes the symbol ap_u (a^x = ap_u, x^(1/q) = ap_u), apart is taken in
# ap_u and the kernel is put back
fn ap_log(b, a) = {
  var k = 0
  var t = 1
  while t < b and k < 64 {
    t = t*a
    k = k + 1
  }
  if t == b then k else 0
}
fn ap_kernel_form(e, x) = {
  let ps = unique(cases([e], pow(_, _), inf))
  let ex = select(ps, p => is_integer(p[1]) and p[1] > 1 and p[2] === x)
  let rt = select(ps, p => p[1] === x and is_rational(p[2]) and not is_integer(p[2]))
  if length(ex) > 0 and length(rt) == 0 then {
    let a = min(map(first, ex))
    if every(ex, p => ap_log(p[1], a) > 0) then {
      let e2 = fold((t, p) => rewrite(t, p -> ap_u^ap_log(p[1], a)), e, ex)
      if free_of(e2, x) then [e2, a^x] else null
    } else null
  } else if length(rt) > 0 and length(ex) == 0 then {
    let q = apply(lcm, map(p => denominator(p[2]), rt))
    let e2 = fold((t, p) => rewrite(t, p -> ap_u^(p[2]*q)), e, rt)
    let e3 = if free_of(e2, x) then e2 else rewrite(e2, x -> ap_u^q)
    if free_of(e3, x) then [e3, x^(1/q)] else null
  } else null
}
rule apart(e_, x_) := { let f = ap_kernel_form(e, x); let r = apart(f[1], ap_u); rewrite(r, ap_u -> f[2]) } when is_symbol(x) and not free_of(e, x) and not (ap_kernel_form(e, x) === null) and free_of(apart(ap_kernel_form(e, x)[1], ap_u), apart)
fn ap_sym(e) = {
  let cs = unique(select(flatten(map(p => [p[1], p[2]], cases([e], pow(_, _), inf)), 1), is_symbol))
  if length(cs) == 1 then cs[1] else null
}
rule apart(e_) := apart(e, ap_sym(e)) when not (ap_sym(e) === null) and not (ap_kernel_form(e, ap_sym(e)) === null)

# partial_fraction_elements(r, x): the parts of the partial fraction decomposition of the rational function r as an
# association: "Decomposition", "PolynomialPart", "FractionalPart", "PolynomialCoefficients" (constant term first),
# "FractionalCoefficients" ([pole, multiplicity, [c_1, ..., c_m]] with the term c_j/(x - pole)^j), "Poles",
# "PoleMultiplicities"; partial_fraction_elements(r, x, key) one part
fn cb_pfe(r, x) = {
  let t = together(r)
  let num = expand(numerator(t))
  let den = expand(denominator(t))
  let qr = polynomial_quotient_remainder(num, den, x)
  let poly = qr[1]
  let roots = solve(den == 0, x)
  let poles = unique(map(s => rewrite(x, s), roots))
  let ps = sort(poles)
  let mult = map(p => count(map(s => rewrite(x, s), roots), p), ps)
  let rest = qr[2]/den
  let coefs = map(i => {
    let p = ps[i]
    let m = mult[i]
    let g = cancel(rest*(x - p)^m)
    [p, m, table(simplify(rewrite(d(g, [x, m - j]), x -> p)/factorial(m - j)), [j, 1, m])]
  }, range(length(ps)))
  let frac = cb_total(map(c => cb_total(table(c[3][j]/(x - c[1])^j, [j, 1, c[2]])), coefs))
  assoc("Decomposition" -> poly + frac, "PolynomialPart" -> poly, "FractionalPart" -> frac,
    "PolynomialCoefficients" -> coefficient_list(poly, x), "FractionalCoefficients" -> coefs,
    "Poles" -> ps, "PoleMultiplicities" -> mult)
}
rule partial_fraction_elements(r_, x_) := cb_pfe(r, x) when is_symbol(x) and cb_poly(numerator(together(r)), [x]) and cb_poly(denominator(together(r)), [x])
rule partial_fraction_elements(r_, x_, key_) := cb_pfe(r, x)[key] when is_string(key) and is_symbol(x) and cb_poly(numerator(together(r)), [x]) and cb_poly(denominator(together(r)), [x])
# extension: none (the rationals) or reals: the decomposition over the irreducible factors of the denominator over
# the rationals (apart), whose numerators have lower degree than their factor; over the reals only when every such
# factor is linear or a quadratic without real roots (they are then the irreducible real factors), else no answer
fn cb_pfe_q(r, x) = {
  let t = together(r)
  let poly = polynomial_quotient(expand(numerator(t)), expand(denominator(t)), x)
  let dec = apart(r, x)
  assoc("Decomposition" -> dec, "PolynomialPart" -> poly, "FractionalPart" -> dec - poly)
}
fn cb_real_irreducible(den, x) = every(factor_list(den), p => free_of(p[1], x) or degree(p[1], x) == 1 or (degree(p[1], x) == 2 and discriminant(p[1], x) < 0))
fn cb_pfe_ok(r, x, key, e) = is_string(key) and member(["Decomposition", "PolynomialPart", "FractionalPart"], key) and is_symbol(x) and cb_poly(numerator(together(r)), [x]) and cb_poly(denominator(together(r)), [x]) and (e === none or e === rationals or e === reals and cb_real_irreducible(expand(denominator(together(r))), x))
rule partial_fraction_elements(r_, x_, key_, options(extension -> e_)) := cb_pfe_q(r, x)[key] when cb_pfe_ok(r, x, key, e)

# --- reductions: polynomial_reduction, symmetric_reduction ---

# polynomial_reduction(p, [g1, ...], xs): the remainder of p on division by the polynomials gi (polynomial_reduce)
rule polynomial_reduction(p_, gs_, xs_) := polynomial_reduce(p, gs, xs)[2] when is_list(gs) and is_list(polynomial_reduce(p, gs, xs))
# the options (monomial_order, coefficient_domain) are polynomial_reduce's
rule polynomial_reduction(p_, gs_, xs_, o_) := polynomial_reduce(p, gs, xs, o)[2] when is_list(gs) and not is_atom(o) and head(o) === options and is_list(polynomial_reduce(p, gs, xs, o))

# a single generator g is the ideal <g>; a g free of the variables is a unit of the coefficient field, so the remainder is 0
rule polynomial_reduction(p_, g_, xs_) := polynomial_reduction(p, [g], xs) when not is_list(g) and is_list(xs) and is_polynomial_expression(p, xs) and is_polynomial_expression(g, xs)

# cb_lex_max(rs): the rule exponents -> coefficient of rs with the lexicographically largest exponents
fn cb_lex_max(rs) = last(sort_by(rs, r => r[1]))
# cb_nonincreasing(es): whether e1 >= e2 >= ...
fn cb_nonincreasing(es) = every(range(length(es) - 1), i => es[i] >= es[i + 1])
fn cb_mono(xs, es) = product(map(i => xs[i]^es[i], range(length(xs))))

# cb_symred(f, xs, ss, p, r): the reduction loop: the lexicographically leading term c x^a of f is replaced by
# c s1^(a1 - a2) ... sn^an when a1 >= ... >= an (the fundamental theorem, Gauss's algorithm), else moved to the
# remainder; terms free of xs (all exponents 0) belong to the symmetric part
fn cb_symred(f, xs, ss, p, r) = {
  if f === 0 then [p, r] else {
    let rs = coefficient_rules(f, xs)
    let lt = cb_lex_max(rs)
    let es = lt[1]
    let c = lt[2]
    if every(es, e => e == 0) then [p + c, r]
    else if cb_nonincreasing(es) then {
      let ks = map(i => if i < length(es) then es[i] - es[i + 1] else es[i], range(length(es)))
      let es_poly = product(map(i => symmetric_polynomial(i, xs)^ks[i], range(length(xs))))
      let s_poly = product(map(i => ss[i]^ks[i], range(length(xs))))
      cb_symred(expand(f - c*es_poly), xs, ss, p + c*s_poly, r)
    } else cb_symred(expand(f - c*cb_mono(xs, es)), xs, ss, p, r + c*cb_mono(xs, es))
  }
}

# symmetric_reduction(f, [x1, ..., xn]): [p, q] with f = p + q, p a polynomial in the elementary symmetric
# polynomials of the xi (written out) and q the remainder; symmetric_reduction(f, xs, [s1, ..., sn]) writes p in the
# names si
rule symmetric_reduction(f_, xs_) := {
  let es = map(i => symmetric_polynomial(i, xs), range(length(xs)))
  cb_symred(expand(f), xs, es, 0, 0)
} when is_list(xs) and every(xs, is_symbol)
rule symmetric_reduction(f_, xs_, ss_) := cb_symred(expand(f), xs, ss, 0, 0) when is_list(xs) and is_list(ss) and length(xs) == length(ss)

# --- generating functions: find_generating_function ---

# cb_recurrence(a, k): the coefficients c1..ck of a recurrence a_n = c1 a_(n-1) + ... + ck a_(n-k) that every term
# of the list a after the first k satisfies, or null (the Hankel system of the first k equations, then a check)
fn cb_recurrence(a, k) = {
  let mat = table(a[i + k - j], [i, 1, k], [j, 1, k])
  if simplify(det(mat)) === 0 then null else {
    let cs = map(simplify, linear_solve(mat, table(a[i + k], [i, 1, k])))
    if every(range(k + 1, length(a)), i => simplify(a[i] - cb_total(table(cs[j]*a[i - j], [j, 1, k]))) === 0) then cs else null
  }
}
fn cb_first_recurrence(a, k) = {
  if 2*k > length(a) - 1 then null else {
    let c = cb_recurrence(a, k)
    if c === null then cb_first_recurrence(a, k + 1) else c
  }
}

# find_generating_function(a, x): a rational generating function sum_n a_(n+1) x^n of the list a: the shortest
# linear recurrence with constant coefficients that the terms satisfy (checked on at least one term beyond those
# that determine it) gives the denominator 1 - c1 x - ... - ck x^k and the numerator by truncation
rule find_generating_function(a_, x_) := {
  let cs = cb_first_recurrence(a, 1)
  let k = length(cs)
  let q = 1 - cb_total(table(cs[j]*x^j, [j, 1, k]))
  let s = cb_total(table(a[i]*x^(i - 1), [i, 1, length(a)]))
  let p = cb_total(table(coefficient(expand(q*s), x, i)*x^i, [i, 0, k - 1]))
  factor(p)/factor(q)
} when is_list(a) and is_symbol(x) and length(a) >= 3 and not (cb_first_recurrence(a, 1) === null)
# no such recurrence among the terms: an Euler product a_1/prod_k (1 - x^k)^b_k with integer exponents b_k (the
# counting function of partitions with parts from a multiset): log of the series gives c_n = sum_(d | n) d b_d, from
# n u_n = sum_(i = 1..n) c_i u_(n - i) (u = a/a_1), then b_n by Moebius inversion (Andrews, The Theory of Partitions,
# 1976, 10.3). Accepted when every b_n is an integer and at most half of them are nonzero (the zero ones are the
# checks), the last nonzero one before the end of the list
fn cb_euler_exps(a) = {
  let u = map(t => t/a[1], a)
  let m = length(a) - 1
  var c = []
  for n in range(m) {
    c = append(c, n*u[n + 1] - cb_total(table(c[i]*u[n - i + 1], [i, 1, n - 1])))
  }
  map(n => cb_total(map(dv => moebius_mu(n/dv)*c[dv], divisors(n)))/n, range(m))
}
fn cb_euler_gf(a, x) = {
  let b = if a[1] === 0 or not every(a, t => is_rational(t)) then null else cb_euler_exps(a)
  let nz = if b === null then [] else select(range(length(b)), k => not (b[k] === 0))
  if b === null or not every(b, is_integer) or length(nz) == 0 or 2*length(nz) > length(b) or last(nz) == length(b) then null
  else a[1]/product(map(k => (1 - x^k)^b[k], nz))
}
rule find_generating_function(a_, x_) := cb_euler_gf(a, x) when is_list(a) and is_symbol(x) and length(a) >= 6 and cb_first_recurrence(a, 1) === null and not (cb_euler_gf(a, x) === null)
# neither: the term found by find_sequence_function (a_k = g(k), checked at every term there), its generating function
# sum_n g(n + 1) x^n in closed form, accepted when the Taylor coefficients of that closed form are the terms again
fn cb_fgf_closed(a, x) = {
  let k = cb_fgf_k
  let g = if length(a) >= 6 and every(a, is_rational) then cb_fsf_sub(a, k) else null
  let gg = if g === null or not free_of(g, difference_root) then null else generating_function(rewrite(g, k -> k + 1), k, x)
  let ok = not (gg === null) and free_of(gg, generating_function) and free_of(gg, sum) and free_of(gg, k)
  let cs = if ok then check(map(i => simplify(series_coefficient(gg, [x, 0, i])), range(0, length(a) - 1)), null) else null
  if is_list(cs) and every(range(length(a)), i => simplify(cs[i] - a[i]) === 0) then gg else null
}
rule find_generating_function(a_, x_) := cb_fgf_closed(a, x) when is_list(a) and is_symbol(x) and cb_first_recurrence(a, 1) === null and not (cb_fgf_closed(a, x) === null)

# --- generating functions of quasi-polynomial sequences ---

# f(n) built from n by sums, products and powers of n and of periodic atoms: mod(a, p), kronecker_symbol(a, m),
# jacobi_symbol(a, m) and (-1)^a, with a = u n + c (integers u, c), after quotient(a, p) = (a - mod(a, p))/p and
# floor(a/v) = (a - mod(a, v))/v. Then f(n) = sum_j n^j c_j(n) with c_j periodic of a common period P (the lcm of p,
# 8|m| (the Kronecker symbol (n/2) has period 8, (n/m') period m' for odd m'), |m| and 2), so sum_n c_j(n) x^n =
# U_j(x)/(1 - x^P) with U_j = sum_(r < P) c_j(r) x^r and the factor n^j is (x d/dx)^j (Stanley, Enumerative
# Combinatorics I, 4.4, quasi-polynomials). null when f has another dependence on n.
fn calc_qp_lin(a, n) = is_polynomial(a, n) and exponent(a, n) <= 1 and is_integer(coefficient(a, n, 1)) and is_integer(coefficient(a, n, 0))
fn calc_qp_period(e, n) =
  if is_atom(e) then null
  else if head(e) === mod and length(e) == 2 and is_integer(e[2]) and e[2] > 0 and calc_qp_lin(e[1], n) and not free_of(e[1], n) then e[2]
  else if head(e) === kronecker_symbol and length(e) == 2 and is_integer(e[2]) and e[2] != 0 and calc_qp_lin(e[1], n) and not free_of(e[1], n) then 8*abs(e[2])
  else if head(e) === jacobi_symbol and length(e) == 2 and is_integer(e[2]) and e[2] > 0 and mod(e[2], 2) == 1 and calc_qp_lin(e[1], n) and not free_of(e[1], n) then e[2]
  else if head(e) === pow and e[1] === -1 and calc_qp_lin(e[2], n) and not free_of(e[2], n) then 2
  else null
fn calc_qp_pre(e, n) =
  if is_atom(e) then e
  else {
    let e2 = apply(head(e), map(u => calc_qp_pre(u, n), apply(list, e)))
    if not is_atom(e2) and head(e2) === quotient and length(e2) == 2 and is_integer(e2[2]) and e2[2] > 0 and calc_qp_lin(e2[1], n) then (e2[1] - mod(e2[1], e2[2]))/e2[2]
    else if not is_atom(e2) and head(e2) === floor and length(e2) == 1 and is_polynomial(e2[1], n) and exponent(e2[1], n) == 1 and is_rational(coefficient(e2[1], n, 1)) and is_rational(coefficient(e2[1], n, 0)) then {
      let v = lcm(denominator(coefficient(e2[1], n, 1)), denominator(coefficient(e2[1], n, 0)))
      let a = expand(v*e2[1])
      (a - mod(a, v))/v
    }
    else e2
  }
fn calc_qp_atoms(e, n) =
  if is_atom(e) then []
  else if not (calc_qp_period(e, n) === null) then [e]
  else flat_map(u => calc_qp_atoms(u, n), apply(list, e))
fn calc_qp_gf(f, n, x) = {
  let g0 = calc_qp_pre(f, n)
  let atoms = unique(calc_qp_atoms(g0, n))
  if length(atoms) == 0 then null
  else {
    let p = apply(lcm, map(a => calc_qp_period(a, n), atoms))
    let ks = map(i => calc_qp_k(i), range(length(atoms)))
    let g = expand(rewrite(g0, map(i => atoms[i] -> ks[i], range(length(atoms)))))
    if not is_polynomial(g, join([n], ks)) then null
    else {
      var acc = 0
      for j in range(0, exponent(g, n)) {
        let cj = coefficient(g, n, j)
        let u = calc_total(map(r => rewrite(cj, map(i => ks[i] -> rewrite(atoms[i], n -> r), range(length(atoms))))*x^r, range(0, p - 1)))
        var h = u/(1 - x^p)
        for i in range(j) { h = x*d(h, x) }
        acc = acc + h
      }
      cancel(together(acc))
    }
  }
}
rule generating_function(f_, n_, x_) := calc_qp_gf(f, n, x) when is_symbol(n) and is_symbol(x) and not free_of(f, n) and not (calc_qp_gf(f, n, x) === null)

# --- series in several variables ---

# series(f, [x, x0, n], [y, y0, m], ...): the series in x to order n whose coefficients (exact functions of the
# other variables) are series in y to order m, and so on: the iterated expansion, x outermost
fn calc_series_multi(f, specs) = {
  let sp = specs[1]
  let s = series(f, sp[1], sp[2], sp[3])
  if length(specs) == 1 then (if head(s) === series_data then s else null)
  else if not (head(s) === series_data) then null
  else {
    let cs = map(c => if free_of(c, specs[2][1]) then c else calc_series_multi(c, rest(specs)), apply(list, s[3]))
    if some(cs, c => c === null) then null else series_data(s[1], s[2], cs, s[4], s[5])
  }
}
fn calc_series_multi_ok(specs) = every(specs, sp => is_list(sp) and length(sp) == 3 and is_symbol(sp[1]) and is_integer(sp[3]))
rule series(f_, s1_, s2_) := calc_series_multi(f, [s1, s2]) when is_list(s1) and is_list(s2) and calc_series_multi_ok([s1, s2]) and not (calc_series_multi(f, [s1, s2]) === null)
rule series(f_, s1_, s2_, s3_) := calc_series_multi(f, [s1, s2, s3]) when is_list(s1) and is_list(s2) and is_list(s3) and calc_series_multi_ok([s1, s2, s3]) and not (calc_series_multi(f, [s1, s2, s3]) === null)

# function_range of an integer step of the variable itself: floor, ceiling, round and integer_part of x
# take only integer values, and every integer k (at x = k)
rule function_range(f_, x_, y_) := element(y, integers) when is_symbol(x) and is_symbol(y) and not (x === y) and (f === floor(x) or f === ceiling(x) or f === round(x) or f === integer_part(x))

# function_range(f(z), z, y, complexes) of an inverse circular or hyperbolic function of the variable itself: the
# image of its principal branch, a strip with the parts of its edges that the closure of the branch cuts reaches
# (the cuts and their sides as in DLMF 4.23 and 4.37: counter-clockwise continuity). With a = re(y), b = im_part(y):
fn calc_principal_range(f, y) = {
  let a = re(y)
  let b = im_part(y)
  let h = pi/2
  if f === acos then a == 0 and b >= 0 or 0 < a and a < pi or a == pi and b <= 0
  else if f === asin then a == -h and b >= 0 or -h < a and a < h or a == h and b <= 0
  else if f === acosh then a == 0 and 0 <= b and b <= pi or a > 0 and -pi < b and b <= pi
  else if f === asech then a == 0 and (0 <= b and b < h or h < b and b <= pi) or a > 0 and -pi < b and b <= pi
  else if f === asinh then a < 0 and -h <= b and b < h or a == 0 and -h <= b and b <= h or a > 0 and -h < b and b <= h
  else if f === acsch then a < 0 and -h <= b and b < h or a == 0 and (-h <= b and b < 0 or 0 < b and b <= h) or a > 0 and -h < b and b <= h
  else if f === atanh then a < 0 and -h < b and b <= h or a == 0 and -h < b and b < h or a > 0 and -h <= b and b < h
  else if f === acoth then a < 0 and -h < b and b <= h or a == 0 and (-h < b and b < 0 or 0 < b and b <= h) or a > 0 and -h <= b and b < h
  else null
}
# the generating function of the numbers of representations as sums of k squares: theta_3(0, x)^k, the k-th power
# of sum x^(m^2) over the integers m (Hardy and Wright 20.13); the Z transform is its value at 1/z
rule generating_function(f_, n_, x_) := elliptic_theta(3, 0, x)^f[1] when head(f) === squares_r and length(f) == 2 and f[2] === n and is_symbol(n) and is_integer(f[1]) and f[1] >= 1
rule z_transform(f_, n_, z_) := elliptic_theta(3, 0, 1/z)^f[1] when head(f) === squares_r and length(f) == 2 and f[2] === n and is_symbol(n) and is_integer(f[1]) and f[1] >= 1
rule function_range(f_, z_, y_, complexes) := calc_principal_range(head(f), y) when is_symbol(z) and is_symbol(y) and not (z === y) and length(f) == 1 and f[1] === z and not (calc_principal_range(head(f), y) === null)

# --- integrals over regions given by boole or piecewise ---

# integrate(g boole(c), [x1, a1, b1], ..., [xn, an, bn]) (or piecewise([[g, c]]) with default 0): the region c and the
# bounds by a cylindrical decomposition (reduce over the reals in the order of the integration variables, x1 outermost),
# then on each cell an iterated integral with the cell's bounds; cells of lower dimension (x == c) have measure 0
# (Collins' cylindrical algebraic decomposition; Fubini). null when reduce gives no decomposition or a cell is not of
# the nested form lo(x1..x(i-1)) < xi < hi(x1..x(i-1)).
fn calc_bi_atoms(c) = if not is_atom(c) and head(c) === `and` then flat_map(calc_bi_atoms, apply(list, c)) else [c]
# the radicand q of a term c q^(1/2) with q of degree 2 in x and c free of x, else null
fn calc_bi_rad(t, x) = {
  let fs = if not is_atom(t) and head(t) === mul then apply(list, t) else [t]
  let rs = select(fs, u => not is_atom(u) and head(u) === pow and u[2] === 1/2 and not free_of(u[1], x))
  if length(rs) == 1 and free_of(product(select(fs, u => not (u === rs[1]))), x) and is_polynomial(rs[1][1], x) and exponent(rs[1][1], x) == 2 then rs[1][1] else null
}
# a term c q^(1/2) integrated with the square of q completed (x shifted by the vertex x0, so that the bounds and
# the radicand are simpler: the radicand at an algebraic bound is then a number the arithmetic decides)
fn calc_bi_shift(t, x, lo, hi) = {
  let q = calc_bi_rad(t, x)
  if q === null then integrate(t, [x, lo, hi])
  else {
    let x0 = -coefficient(q, x, 1)/(2*coefficient(q, x, 2))
    integrate((t/q^(1/2))*expand(rewrite(q, x -> x + x0))^(1/2), [x, lo - x0, hi - x0])
  }
}
# the integral of g over [lo, hi]; term by term with completed squares where the whole is left
fn calc_bi_int(g, x, lo, hi) = {
  let r = integrate(g, [x, lo, hi])
  if free_of(r, integrate) then r
  else {
    let ts = if not is_atom(g) and head(g) === add then apply(list, g) else [g]
    let ps = map(t => calc_bi_shift(t, x, lo, hi), ts)
    if some(ps, p => not free_of(p, integrate)) then r else calc_total(ps)
  }
}
fn calc_bi(form, vs, i, g) = {
  if form === false then 0
  else if i > length(vs) then (if form === true then g else null)
  else if not is_atom(form) and head(form) === `or` then {
    let ps = map(u => calc_bi(u, vs, i, g), apply(list, form))
    if some(ps, p => p === null) then null else calc_total(ps)
  } else if i == 1 and some(calc_bi_atoms(form), a => calc_free_all(a, vs)) then {
    # conditions on the parameters only: decided by the assumptions (refine), else no answer
    let atoms = calc_bi_atoms(form)
    let ps = map(a => refine(a), select(atoms, a => calc_free_all(a, vs)))
    let rest_atoms = select(atoms, a => not calc_free_all(a, vs))
    if some(ps, p => p === false) then 0
    else if every(ps, p => p === true) then calc_bi(if length(rest_atoms) == 0 then true else fold((p, q) => p and q, rest_atoms[1], rest(rest_atoms)), vs, i, g)
    else null
  } else {
    let x = vs[i]
    let atoms = calc_bi_atoms(form)
    let mine = select(atoms, a => not is_atom(a) and length(a) == 2 and (a[1] === x or a[2] === x) and calc_free_all(if a[1] === x then a[2] else a[1], drop(vs, i - 1)))
    let others = select(atoms, a => not some(mine, m => m === a))
    if some(mine, a => head(a) === equal) then 0
    else {
      let los = map(a => if a[1] === x then a[2] else a[1], select(mine, a => (a[2] === x and (head(a) === less or head(a) === less_equal)) or (a[1] === x and (head(a) === greater or head(a) === greater_equal))))
      let his = map(a => if a[1] === x then a[2] else a[1], select(mine, a => (a[1] === x and (head(a) === less or head(a) === less_equal)) or (a[2] === x and (head(a) === greater or head(a) === greater_equal))))
      if length(los) > 1 or length(his) > 1 or length(los) + length(his) != length(mine) then null
      else {
        let lo = if length(los) == 0 then -inf else los[1]
        let hi = if length(his) == 0 then inf else his[1]
        let rest_form = if length(others) == 0 then true else fold((p, q) => p and q, others[1], rest(others))
        let body = calc_bi(rest_form, vs, i + 1, g)
        if body === null then null else calc_bi_int(body, x, lo, hi)
      }
    }
  }
}
fn calc_bi_parts(f) = {
  let fs = calc_factors(f)
  let bs = select(fs, u => head(u) === boole)
  if length(bs) == 1 then [product(select(fs, u => not (head(u) === boole))), bs[1][1]]
  else if head(f) === piecewise and length(f) == 1 and length(f[1]) == 1 then [f[1][1][1], f[1][1][2]]
  else if head(f) === piecewise and length(f) == 2 and f[2] === 0 and length(f[1]) == 1 then [f[1][1][1], f[1][1][2]]
  else null
}
fn calc_bint(f, specs) = {
  let parts = calc_bi_parts(f)
  if parts === null or not every(specs, s => is_list(s) and length(s) == 3 and is_symbol(s[1])) then null
  else {
    let vs = map(s => s[1], specs)
    let bounds = flat_map(s => join(if s[2] === -inf then [] else [s[2] <= s[1]], if s[3] === inf then [] else [s[1] <= s[3]]), specs)
    let region = fold((p, q) => p and q, parts[2], bounds)
    let form = reduce(region, vs, reals)
    if head(form) === reduce or is_failure(form) then null
    else {
      let v = calc_bi(form, vs, 1, parts[1])
      if v === null or not free_of(v, integrate) then null else simplify(v)
    }
  }
}
fn calc_bint_ok(f, specs) = (not free_of(f, boole) or not free_of(f, piecewise)) and not (calc_bint(f, specs) === null)
rule integrate(f_, s1_, s2_) := calc_bint(f, [s1, s2]) when calc_bint_ok(f, [s1, s2])
rule integrate(f_, s1_, s2_, s3_) := calc_bint(f, [s1, s2, s3]) when calc_bint_ok(f, [s1, s2, s3])

# --- extrema of sums of periodic functions with incommensurable periods ---

# f = g + h + c, g and h continuous and periodic in x with periods P and Q whose ratio is irrational (an algebraic
# number of degree at least 2), c free of x: the curve x -> (x mod P, x mod Q) is dense in the torus (Kronecker's
# theorem; Hardy and Wright, An Introduction to the Theory of Numbers, theorem 442), so sup f = sup g + sup h + c and
# inf f = inf g + inf h + c (the values only: whether the bound is attained is not decided here). The terms of f are
# grouped by commensurable periods; null unless there are exactly two groups.
fn calc_kron_period(g, x) = {
  let p = function_period(g, x)
  if is_numeric(p) and not (head(p) === function_period) and p > 0 then p else null
}
fn calc_kron_join(groups, t, p, x) = {
  let is = select(range(length(groups)), i => is_rational(simplify(groups[i][2]/p)))
  if length(is) == 0 then join(groups, [[t, p]]) else map(i => if i == is[1] then [groups[i][1] + t, function_period(groups[i][1] + t, x)] else groups[i], range(length(groups)))
}
fn calc_kron(f, x, kind) = {
  let ts = calc_terms(f)
  let c = calc_total(select(ts, t => free_of(t, x)))
  let vs = select(ts, t => not free_of(t, x))
  let ps = map(t => calc_kron_period(t, x), vs)
  if length(vs) < 2 or some(ps, p => p === null) then null else {
    let groups = fold((gs, i) => calc_kron_join(gs, vs[i], ps[i], x), [], range(length(vs)))
    if length(groups) != 2 or some(groups, gr => not is_numeric(gr[2]) or head(gr[2]) === function_period) then null else {
      let r = simplify(groups[1][2]/groups[2][2])
      let mp = minimal_polynomial(r, calc_kron_t)
      let irrational = is_numeric(r) and is_polynomial_expression(mp, [calc_kron_t]) and exponent(mp, calc_kron_t) >= 2
      let cont = every(groups, gr => function_continuous(gr[1], x) === true)
      let ext = map(gr => kind(gr[1], x), groups)
      if not irrational or not cont or some(ext, v => not is_numeric(v) or not free_of(v, kind)) then null else simplify(c + calc_total(ext))
    }
  }
}
rule max_value(f_, x_) := calc_kron(f, x, max_value) when is_symbol(x) and head(f) === add and not (calc_kron(f, x, max_value) === null)
rule min_value(f_, x_) := calc_kron(f, x, min_value) when is_symbol(x) and head(f) === add and not (calc_kron(f, x, min_value) === null)

# --- optimization over a vector variable ---

# minimize, maximize, min_value, max_value, arg_min, arg_max of [f, cons] in one symbol v used as a vector (through
# dot): v is split into its entries v1, ..., vn, the vector inequalities into scalar ones (lo_scalars), the problem
# solved in the entries and v given back as the vector of their values. The dimension is that of the vectors and
# matrices v meets: dot(m, v) with m a matrix (its columns) or a vector, dot(v, w) (w's length); several that
# disagree, a cone, or no dimension found leave the problem.
fn calc_vdims(e, v) = {
  let ds = cases(e, dot(a_, b_) :> [a, b], [0, inf])
  join(map(p => if is_matrix(p[1]) then length(p[1][1]) else length(p[1]), select(ds, p => is_list(p[1]) and p[2] === v)),
    map(p => length(p[2]), select(ds, p => is_list(p[2]) and p[1] === v)))
}
fn calc_vopt(fname, fc, v) = {
  let f = if is_list(fc) then fc[1] else fc
  let cons = if is_list(fc) and length(fc) == 2 then fc[2] else true
  let ds = unique(calc_vdims([f, cons], v))
  if length(ds) != 1 or not is_integer(ds[1]) or ds[1] < 1 or ds[1] > 64 then null
  else {
    let xs = map(k => to_expression(string_join(["calc_v", to_string(k)])), range(ds[1]))
    let parts = flatten(map(lo_scalars, calc_conj_list(rewrite(cons, v -> xs))), 1)
    if some(parts, p => not calc_free_all(p, [vector_greater_equal, vector_less_equal, vector_greater, vector_less, v])) then null
    else {
      let c = if length(parts) == 0 then true else fold((a, b) => a and b, parts[1], rest(parts))
      let g = rewrite(f, v -> xs)
      let r = fname([g, c], xs)
      if head(r) === fname or is_failure(r) then null
      else if fname === minimize or fname === maximize then (if is_list(r) and length(r) == 2 and is_list(r[2]) then [r[1], [v -> rewrite(xs, r[2])]] else null)
      else r
    }
  }
}
fn calc_conj_list(c) = if not is_atom(c) and head(c) === `and` then flat_map(calc_conj_list, apply(list, c)) else if c === true then [] else [c]
fn calc_vopt_ok(fname, fc, v) = is_symbol(v) and not free_of(fc, dot) and not (calc_vopt(fname, fc, v) === null)
rule minimize(fc_, v_) := calc_vopt(minimize, fc, v) when calc_vopt_ok(minimize, fc, v)
rule maximize(fc_, v_) := calc_vopt(maximize, fc, v) when calc_vopt_ok(maximize, fc, v)
rule min_value(fc_, v_) := calc_vopt(min_value, fc, v) when calc_vopt_ok(min_value, fc, v)
rule max_value(fc_, v_) := calc_vopt(max_value, fc, v) when calc_vopt_ok(max_value, fc, v)
rule arg_min(fc_, v_) := calc_vopt(arg_min, fc, v) when calc_vopt_ok(arg_min, fc, v)
rule arg_max(fc_, v_) := calc_vopt(arg_max, fc, v) when calc_vopt_ok(arg_max, fc, v)

# The global extrema of a quadratic a x^2 + b x + c in x whose leading coefficients are real parameters, by the
# complete case split: the maximum is c - b^2/(4 a) at -b/(2 a) when a < 0, c (at x = 0, every point being a maximum)
# when a = b = 0, and unbounded (inf, the point indeterminate) otherwise; the minimum likewise with a > 0. Used when
# a coefficient is not a number.
fn calc_pq_parts(f, x) =
  if not is_symbol(x) or is_list(f) or not is_polynomial_expression(f, [x]) or exponent(f, x) > 2 or exponent(f, x) < 1 then null
  else {
    let a2 = coefficient(f, x, 2)
    let a1 = coefficient(f, x, 1)
    let a0 = expand(f - a2*x^2 - a1*x)
    if every([a2, a1, a0], is_number) or not free_of([a2, a1, a0], x) or not free_of([a2, a1, a0], im) then null else [a2, a1, a0]
  }
# [value, point] of the maximum (s = 1) or minimum (s = -1)
fn calc_pq_opt(f, x, s) = {
  let cs = calc_pq_parts(f, x)
  let a2 = cs[1]
  let a1 = cs[2]
  let a0 = cs[3]
  let big = if s == 1 then inf else -inf
  if a2 === 0 then [piecewise([[a0, a1 == 0]], big), piecewise([[0, a1 == 0]], indeterminate)]
  else {
    let opens = if s == 1 then a2 < 0 else a2 > 0
    [piecewise([[a0 - a1^2/(4*a2), opens], [a0, a2 == 0 and a1 == 0]], big), piecewise([[-a1/(2*a2), opens], [0, a2 == 0 and a1 == 0]], indeterminate)]
  }
}
rule maximize(f_, x_) := (r => [r[1], [x -> r[2]]])(calc_pq_opt(f, x, 1)) when not (calc_pq_parts(f, x) === null)
rule minimize(f_, x_) := (r => [r[1], [x -> r[2]]])(calc_pq_opt(f, x, -1)) when not (calc_pq_parts(f, x) === null)
rule max_value(f_, x_) := calc_pq_opt(f, x, 1)[1] when not (calc_pq_parts(f, x) === null)
rule min_value(f_, x_) := calc_pq_opt(f, x, -1)[1] when not (calc_pq_parts(f, x) === null)
rule arg_max(f_, x_) := calc_pq_opt(f, x, 1)[2] when not (calc_pq_parts(f, x) === null)
rule arg_min(f_, x_) := calc_pq_opt(f, x, -1)[2] when not (calc_pq_parts(f, x) === null)

# --- truth-value search: find_instance over booleans ---

# cb_assignments(vs): every assignment of true and false to the symbols vs, as lists of rules (false first)
fn cb_assignments(vs) = if length(vs) == 0 then [[]] else flat_map(b => map(a => join([vs[1] -> b], a), cb_assignments(rest(vs))), [false, true])

# find_instance(c, vs, booleans): an assignment of truth values to vs that makes c true, [] when there is none
# (the 2^n assignments in turn, at most 2^16)
rule find_instance(c_, vs_, booleans) := {
  let ws = if is_list(vs) then vs else [vs]
  let hits = select(cb_assignments(ws), a => rewrite(c, a) === true)
  if length(hits) == 0 then [] else [hits[1]]
} when (is_list(vs) and length(vs) <= 16 and every(vs, is_symbol)) or is_symbol(vs)

# --- change of variables in integrals: integrate_change_variables ---

# cb_icv1(f, spec, u, eq): one integral in x (spec x or [x, a, b]) rewritten in u with x = h(u) from eq, f(h(u)) h'(u),
# the limits mapped through u = g(x); null when eq does not give x in terms of u
fn cb_plain(v) = if head(v) === conditional_expression then rewrite(v[1], c(1) -> 0) else v
fn cb_icv1(f, spec, u, eq) = {
  let x = if is_list(spec) then spec[1] else spec
  # u == g(x): f/g' with g(x) written as u, when that removes x; else x = h(u) and f(h(u)) h'(u)
  let gx = if eq[1] === u then eq[2] else if eq[2] === u then eq[1] else null
  let direct = if gx === null then null else simplify(rewrite(f/d(gx, x), gx -> u))
  let xs = solve(eq, x)
  let us = solve(eq, u)
  let g = if not (direct === null) and free_of(direct, x) then direct
    else if is_list(xs) and length(xs) > 0 then simplify(power_expand(cb_plain(rewrite(f, x -> cb_plain(rewrite(x, xs[1]))))*d(cb_plain(rewrite(x, xs[1])), u)))
    else null
  if g === null then null
  else if is_list(spec) and length(spec) == 3 then {
    let lim = s => if not (gx === null) then simplify(rewrite(gx, x -> s)) else simplify(cb_plain(rewrite(rewrite(u, us[1]), x -> s)))
    [g, [u, lim(spec[2]), lim(spec[3])]]
  } else [g, u]
}

# integrate_change_variables(inactive(integrate)(f, x), u, eq): the inactive integral rewritten in the new variable u
# related to x by the equation eq (u == g(x) or x == h(u)): the integrand f(h(u)) h'(u), definite limits mapped;
# integrate_change_variables(inactive(integrate)(f, x, y), [u, v], [eq1, eq2]) with the Jacobian determinant
rule integrate_change_variables(i_, u_, eq_) := {
  let parts = apply(list, i)
  let r = cb_icv1(parts[1], parts[2], u, eq)
  if r === null then failure(argument, integrate_change_variables, "the equation does not give the variable") else apply(head(i), r)
} when head(i) === inactive(integrate) and length(i) == 2 and is_symbol(u) and head(eq) === equal
rule integrate_change_variables(i_, us_, eqs_) := {
  let parts = apply(list, i)
  let f = parts[1]
  let xs = rest(parts)
  let sol = solve(eqs, xs)
  let hs = map(x => rewrite(x, sol[1]), xs)
  let jac = simplify(abs(det(map(h => d(h, us), hs))))
  let g = simplify(rewrite(f, map(k => xs[k] -> hs[k], range(length(xs))))*jac)
  apply(head(i), join([g], us))
} when head(i) === inactive(integrate) and is_list(us) and is_list(eqs) and length(us) == length(eqs) and length(i) == length(us) + 1 and every(rest(apply(list, i)), is_symbol)

# integrate_change_variables(inactive(integrate)(f, x, y), [u, v], "Cartesian" -> name): the named coordinates of
# the plane, x and y as functions of [u, v], the absolute Jacobian determinant and the range of the coordinates:
# "Polar" x = r cos(t), y = r sin(t), r >= 0, -pi < t <= pi, Jacobian r; "PlanarParabolic" x = (u^2 - v^2)/2, y =
# u v, v >= 0, Jacobian u^2 + v^2 (Moon and Spencer, Field Theory Handbook, 1961, ch. I). An indefinite integral
# carries the range as assumptions:. A definite iterated integral [x, a, b], [y, c(x), d(x)] in polar coordinates
# becomes [r, r0, r1], [t, t0, t1] when the region is that polar rectangle: r0, r1, t0, t1 are the least and
# greatest radius and angle at the four corners, and the region is proved equal to the rectangle R (t1 - t0 <= pi)
# by its boundary lying in R (each of the four sides, by maximize of r^2 - r1^2, r0^2 - r^2 and the two half-plane
# conditions of the angles along it: a region bounded by a curve inside the simply connected R lies in R) and its
# area equal to R's, (r1^2 - r0^2) (t1 - t0)/2; otherwise null.
fn cb_coords(name, us) =
  if name === "Polar" then [[us[1]*cos(us[2]), us[1]*sin(us[2])], us[1], us[1] >= 0 and -pi < us[2] and us[2] <= pi]
  else if name === "PlanarParabolic" then [[(us[1]^2 - us[2]^2)/2, us[1]*us[2]], us[1]^2 + us[2]^2, element(us[1], reals) and 0 <= us[2] and (us[1] != 0 or us[2] != 0)]
  else null
fn cb_named(i, us, name) = {
  let parts = apply(list, i)
  let f = parts[1]
  let specs = rest(parts)
  let cs = cb_coords(name, us)
  let xs = map(sp => if is_list(sp) then sp[1] else sp, specs)
  if cs === null or length(specs) != 2 or not every(xs, is_symbol) then null else {
    let g = simplify(rewrite(f, [xs[1] -> cs[1][1], xs[2] -> cs[1][2]])*cs[2], assumptions: cs[3])
    if every(specs, is_symbol) then apply(head(i), [g, us[1], us[2], options(assumptions -> (element(xs[1], reals) and element(xs[2], reals) and cs[3]))])
    else if name === "Polar" and every(specs, sp => is_list(sp) and length(sp) == 3) then {
      let bx = cb_polar_box(specs[1], specs[2])
      if bx === null then null else apply(head(i), [g, [us[1], bx[1], bx[2]], [us[2], bx[3], bx[4]]])
    } else null
  }
}
# g <= 0 on [lo, hi] in x, by maximize
fn cb_le0(g, x, lo, hi) = {
  let m = if free_of(g, x) then [g] else if simplify(hi - lo) === 0 then [simplify(rewrite(g, x -> lo))] else maximize([g, lo <= x and x <= hi], x)
  is_list(m) and is_numeric(m[1]) and simplify(m[1] <= 0) === true
}
fn cb_polar_box(sx, sy) = {
  let x = sx[1]
  let y = sy[1]
  let lo = sx[2]
  let hi = sx[3]
  let cy = sy[2]
  let dy = sy[3]
  let at = (e, p) => simplify(rewrite(e, x -> p))
  let corners = [[lo, at(cy, lo)], [lo, at(dy, lo)], [hi, at(cy, hi)], [hi, at(dy, hi)]]
  let ok0 = free_of(lo, y) and free_of(hi, y) and free_of([lo, hi], x) and free_of([cy, dy], y) and every(flatten(corners), p => is_numeric(p) and is_real(n(p)))
  if not ok0 then null else {
    let rs = map(p => simplify(sqrt(p[1]^2 + p[2]^2)), corners)
    let ths = map(p => simplify(arg(p[1] + im*p[2])), select(corners, p => not (simplify(p[1]^2 + p[2]^2) === 0)))
    let r0 = min(rs)
    let r1 = max(rs)
    let t0 = if length(ths) == 0 then 0 else min(ths)
    let t1 = if length(ths) == 0 then 0 else max(ths)
    let ok1 = simplify(r1 > r0) === true and simplify(t1 > t0) === true and simplify(t1 - t0 <= pi) === true
    let area = if ok1 then integrate(1, sx, sy) else null
    let ok2 = ok1 and is_numeric(area) and simplify(area - (r1^2 - r0^2)*(t1 - t0)/2) === 0
    if not ok2 then null else {
      # the conditions g(x, y) <= 0 of R, on the sides x = lo and x = hi (y between the curves there) and on the
      # curves y = c(x) and y = d(x)
      let gs = [x^2 + y^2 - r1^2, r0^2 - x^2 - y^2, sin(t0)*x - cos(t0)*y, cos(t1)*y - sin(t1)*x]
      let sides = every(gs, g => cb_le0(at(g, lo), y, at(cy, lo), at(dy, lo)) and cb_le0(at(g, hi), y, at(cy, hi), at(dy, hi)) and cb_le0(simplify(rewrite(g, y -> cy)), x, lo, hi) and cb_le0(simplify(rewrite(g, y -> dy)), x, lo, hi))
      if sides then [r0, r1, t0, t1] else null
    }
  }
}
rule integrate_change_variables(i_, us_, sys_) := cb_named(i, us, sys[2]) when (head(i) === inactive(integrate) or head(i) === inactive(n_integrate)) and is_list(us) and length(us) == 2 and every(us, is_symbol) and cb_is_rule(sys) and sys[1] === "Cartesian" and not (cb_named(i, us, sys[2]) === null)

# --- Radon transform ---

# radon_transform(f, [x, y], [p, phi]): the integral of f over the line x cos(phi) + y sin(phi) = p, parametrized by
# t: x = p cos(phi) - t sin(phi), y = p sin(phi) + t cos(phi), integrated over the real t (Deans, The Radon
# Transform and Some of Its Applications, chapter 1)
# Before integrating, powers sin(phi)^n (n >= 2) are written with cos(phi), so that x^2 + y^2 becomes p^2 + t^2. A factor
# unit_step(q(t)) with q quadratic in t and a negative leading coefficient restricts t to the interval between the
# roots of q: the transform is the integral over that interval where the discriminant D of q is positive, and 0
# elsewhere (piecewise, D > 0 solved for p). A factor dirac_delta(x - a, y - b) (the unit mass at (a, b)) gives c(a,
# b) dirac_delta(p - a cos(phi) - b sin(phi)), the rotation (x, y) -> (p, t) having Jacobian 1. Options: assumptions:
# (the integral computed under them), generate_conditions: true (its convergence conditions as
# conditional_expression).
fn cb_rad_trig(e, phi) = expand(rewrite(ex_all_num(e), sin(u_)^n_ :> (if u === phi and is_integer(n) and n >= 2 then sin(u)^mod(n, 2)*(1 - cos(u)^2)^quotient(n, 2) else sin(u)^n)))
fn cb_find_step(e, t) =
  if is_atom(e) then null
  else if head(e) === unit_step and length(e) == 1 and not free_of(e, t) then e
  else fold((a, u) => if a === null then cb_find_step(u, t) else a, null, apply(list, e))
fn cb_rad_step(g, t, p, asm) = {
  let s1 = cb_find_step(g, t)
  let rest0 = if s1 === null then null else rewrite(g, s1 -> 1)
  let st = if s1 === null or not free_of(rest0, unit_step) or not (expand(g - rest0*s1) === 0) then [] else [s1]
  if length(st) != 1 then null else {
    let q = expand(st[1][1])
    let ok = is_polynomial_expression(q, [t]) and exponent(q, t) == 2
    let a2 = if ok then coefficient(q, t, 2) else 0
    if not ok or not is_number(a2) or not (a2 < 0) then null else {
      let a1 = coefficient(q, t, 1)
      let a0 = expand(q - a2*t^2 - a1*t)
      let dd = simplify(a1^2 - 4*a2*a0)
      let rest = rest0
      let v = integrate(rest, [t, (-a1 + sqrt(dd))/(2*a2), (-a1 - sqrt(dd))/(2*a2)])
      let c = if is_polynomial_expression(dd, [p], is_rational) then reduce(dd > 0, p, reals) else dd > 0
      if not free_of(v, integrate) or head(v) === failure then null else {
        let pw = piecewise([[simplify(v), if head(c) === reduce or head(c) === failure then dd > 0 else c]], 0)
        if asm === true then pw else simplify(pw, assumptions: asm)
      }
    }
  }
}
# a factor dirac_delta(q(t)) with q quadratic in t (numeric leading coefficient), the rest r(t) free of deltas: the
# sum of r(t0)/abs(q'(t0)) over the real roots t0 of q (the composition of the delta with a function with simple
# zeros; Gel'fand and Shilov, Generalized Functions I, B.3.1). Both roots have abs(q'(t0)) = sqrt(D), D the
# discriminant: the value where D > 0, 0 where D < 0 (no root), and indeterminate at D = 0 (a double root: the
# integral diverges)
fn cb_rad_dq(g, t, p) = {
  let ds = unique(select(calc_hb_calls(g, [dirac_delta]), u => length(u) == 1 and not free_of(u, t)))
  let rest = if length(ds) == 1 then rewrite(g, ds[1] -> 1) else 0
  let q = if length(ds) == 1 then expand(ds[1][1]) else 0
  let ok = length(ds) == 1 and free_of(rest, dirac_delta) and expand(g - rest*ds[1]) === 0 and is_polynomial_expression(q, [t]) and exponent(q, t) == 2 and is_number(coefficient(q, t, 2)) and not (coefficient(q, t, 2) == 0)
  if not ok then null else {
    let a2 = coefficient(q, t, 2)
    let a1 = coefficient(q, t, 1)
    let a0 = expand(q - a2*t^2 - a1*t)
    let dd = simplify(a1^2 - 4*a2*a0)
    let v = simplify((rewrite(rest, t -> (-a1 + sqrt(dd))/(2*a2)) + rewrite(rest, t -> (-a1 - sqrt(dd))/(2*a2)))/sqrt(dd))
    let solved = c => if is_polynomial_expression(dd, [p], is_rational) then reduce(c, p, reals) else c
    let pos = solved(dd > 0)
    let neg = solved(dd < 0)
    if head(pos) === reduce or head(pos) === failure or head(neg) === reduce or head(neg) === failure then piecewise([[v, dd > 0], [0, dd < 0]], indeterminate)
    else piecewise([[v, pos], [0, neg]], indeterminate)
  }
}
fn cb_rad_delta(f, xy) = {
  let fs = calc_factors(f)
  let ds = select(fs, u => head(u) === dirac_delta and length(u) == 2)
  if length(ds) != 1 then null else {
    let a = expand(xy[1] - ds[1][1])
    let b = expand(xy[2] - ds[1][2])
    let rest = product(select(fs, u => not (u === ds[1])))
    if free_of(a, xy[1]) and free_of(a, xy[2]) and free_of(b, xy[1]) and free_of(b, xy[2]) then [rewrite(rest, [xy[1] -> a, xy[2] -> b]), a, b] else null
  }
}
# an undefined function of the two variables, u(x, y) (a symbol without attributes: the library's functions of two
# arguments are listable, the arithmetic is flat): its transform stays (held)
fn cb_rad_undef(u) = is_symbol(u) and attributes(u) === []
fn cb_rad_held(f, xy) = not is_atom(f) and cb_rad_undef(head(f)) and apply(list, f) === xy
# [u, a, b] for a factor that is the partial derivative derivative(a, b)(u)(x, y) (a = b = 0 for u(x, y)), or null
fn cb_rad_dpart(g, xy) =
  if cb_rad_held(g, xy) then [head(g), 0, 0]
  else if not is_atom(g) and apply(list, g) === xy and not is_atom(head(g)) and not is_atom(head(head(g))) and head(head(head(g))) === derivative and length(head(head(g))) == 2 and length(head(g)) == 1 and cb_rad_undef(head(g)[1]) and is_integer(head(head(g))[1]) and is_integer(head(head(g))[2]) then [head(g)[1], head(head(g))[1], head(head(g))[2]]
  else null
fn cb_rad_has_held(f, xy) = not is_atom(f) and (not (cb_rad_dpart(f, xy) === null) or some(apply(list, f), u => cb_rad_has_held(u, xy)))
# the transform of a linear combination of an undefined u and its partial derivatives (and terms free of u):
# R[derivative(a, b)(u)] = cos(phi)^a sin(phi)^b d^(a + b)/dp^(a + b) R[u] (Deans, The Radon Transform and Some of Its
# Applications, section 2.4); null for a term of another form (u times a function of x, y)
fn cb_rad_linear(f, xy, pf, asm, gc) = {
  let ts = calc_terms(expand(f))
  let one = t => {
    let fs = calc_factors(t)
    let hs = select(fs, g => not (cb_rad_dpart(g, xy) === null))
    let c = product(select(fs, g => cb_rad_dpart(g, xy) === null))
    if length(hs) == 0 then cb_radon(t, xy, pf, asm, gc)
    else if length(hs) > 1 or not free_of(c, xy[1]) or not free_of(c, xy[2]) then null else {
      let q = cb_rad_dpart(hs[1], xy)
      let r0 = radon_transform(q[1](xy[1], xy[2]), xy, pf)
      c*cos(pf[2])^q[2]*sin(pf[2])^q[3]*(if q[2] + q[3] == 0 then r0 else d(r0, [pf[1], q[2] + q[3]]))
    }
  }
  let vs = map(one, ts)
  if some(vs, v => v === null or head(v) === failure) then failure(unevaluated, radon_transform, "the line integral has no closed form")
  else simplify(calc_total(vs))
}
fn cb_radon(f, xy, pf, asm, gc) = {
  let dl = cb_rad_delta(f, xy)
  if not is_atom(f) and head(f) === equal and length(f) == 2 then {
    let l = cb_radon(f[1], xy, pf, asm, gc)
    let r = cb_radon(f[2], xy, pf, asm, gc)
    if head(l) === failure then l else if head(r) === failure then r else l == r
  }
  else if cb_rad_held(f, xy) then radon_transform(f, xy, pf)
  else if cb_rad_has_held(f, xy) then cb_rad_linear(f, xy, pf, asm, gc)
  else if not is_atom(f) and head(f) === inverse_radon_transform and length(f) == 3 and f[3] === xy and is_list(f[2]) and length(f[2]) == 2 then rewrite(f[1], [f[2][1] -> pf[1], f[2][2] -> pf[2]])
  else if not (dl === null) then dl[1]*dirac_delta(pf[1] - dl[2]*cos(pf[2]) - dl[3]*sin(pf[2])) else {
    let g = cb_rad_trig(rewrite(f, [xy[1] -> pf[1]*cos(pf[2]) - cb_radt*sin(pf[2]), xy[2] -> pf[1]*sin(pf[2]) + cb_radt*cos(pf[2])]), pf[2])
    let sq = cb_rad_dq(g, cb_radt, pf[1])
    let sv = if sq === null then cb_rad_step(g, cb_radt, pf[1], asm) else sq
    if not (sv === null) then sv else {
      let r = if asm === true then integrate(g, [cb_radt, -inf, inf], generate_conditions: gc) else integrate(g, [cb_radt, -inf, inf], assumptions: asm, generate_conditions: gc)
      # in a product, each sum factor is factored on its own (its integer content taken out): factored as part of the
      # whole product, its sign followed the leading term in the order of all the product's kernels (exp(-p^2) and
      # pi^(1/2) among them), and (-1/2)*(-3 - 6 p^2 - ...) came out where (1/2)*(3 + 6 p^2 + ...) is the same value
      let tidy0 = e => simplify(trig_reduce(rewrite(cb_plain(e), sin(pf[2])^2 -> 1 - cos(pf[2])^2)))
      let tidy = e => {
        let t = tidy0(e)
        if head(t) === mul then product(map(u => if not is_atom(u) and head(u) === add then factor(u) else u, calc_factors(t))) else t
      }
      if not free_of(r, integrate) then failure(unevaluated, radon_transform, "the line integral has no closed form")
      else if head(r) === conditional_expression then conditional_expression(tidy(r[1]), r[2])
      else tidy(r)
    }
  }
}
rule radon_transform(f_, xy_, pf_, opts___) := cb_radon(f, xy, pf, nl_asm(opts), nl_gc(opts)) when is_list(xy) and length(xy) == 2 and is_list(pf) and length(pf) == 2 and not cb_rad_held(f, xy)

# --- asymptotic expansions of integrals, sums and products ---

# cb_lead(f, x, x0): the lowest-order nonzero term of the series of f at x0
fn cb_lead(f, x, x0) = {
  let s = series(f, x, x0, 1)
  if head(s) === series_data and length(select(apply(list, s[3]), c => not (c === 0))) > 0 then {
    let k = s[4]
    let c = select(apply(list, s[3]), c => not (c === 0))[1]
    let j = first(select(range(length(s[3])), i => not (s[3][i] === 0))) - 1
    if x0 === inf then c*x^(-(k + j)) else c*(x - x0)^(k + j)
  } else s
}
# cb_series(s, x, x0, k): the series of s to order k at x0; at infinity gamma-type factors by Stirling's series
# (calc_st_expand) and an exponential factor kept whole beside the series of the rest
fn cb_series(s, x, x0, k) = {
  if x0 === inf then {
    let r = calc_st_value(s, x, k, "order", k)
    if not (r === null) then r else {
      let r0 = normal(series(s, x, x0, k))
      if free_of(r0, series) then r0 else {
        let fs = if head(s) === mul then apply(list, s) else [s]
        let big = select(fs, t => not free_of(t, x) and (head(t) === exp or (head(t) === pow and not free_of(t[2], x))))
        let rest = select(fs, t => not some(big, b => b === t))
        let r1 = if length(big) == 0 then r0 else normal(series(product(rest), x, x0, k))
        if length(big) > 0 and free_of(r1, series) then product(big)*r1 else r0
      }
    }
  } else normal(series(s, x, x0, k))
}
# cb_lead2(s, x, x0): the leading term at x0, by Stirling's series at infinity when s has gamma-type factors
fn cb_lead2(s, x, x0) = {
  let r = if x0 === inf then calc_st_value(s, x, 1, "terms", 0) else null
  if r === null then cb_lead(s, x, x0) else r
}
fn cb_is_rule(sp) = head(sp) === head(cb_a -> cb_b)
fn cb_asym_spec(sp) = is_list(sp) and length(sp) == 3 or cb_is_rule(sp)

# cb_asym_int(f, ispec, x, x0, k): the series of the integrand in x integrated term by term when x0 is finite and x is
# not the integration variable, else the series of the integral
# cb_upto(e, x, x0, k): the terms of the expanded e of degree at most k in x - x0, logarithms not counted (x0 = 0
# only: a series of x^(x^x) holds a term or two beyond its order)
fn cb_upto(e, x, x0, k) = if not (x0 === 0) then e else {
  let ts = if head(e) === add then apply(list, e) else [e]
  cb_total(select(ts, u => exponent(rewrite(u, log(x) -> cb_upto_log), x) <= k))
}
fn cb_asym_int(f, ispec, x, x0, k) = {
  let t = if is_list(ispec) then ispec[1] else ispec
  if not (t === x) and not (x0 === inf) then expand(integrate(normal(series(f, x, x0, k)), ispec))
  else {
    let big = integrate(f, ispec)
    # an antiderivative without a closed form at a finite point: the integrand's series (with its logarithms,
    # x^x = 1 + x log(x) + ...) integrated term by term to the order k (the constant of integration 0)
    if not free_of(big, integrate) and not is_list(ispec) and not (x0 === inf) then {
      let s = series(f, x, x0, k - 1)
      if free_of(normal(s), series) and not is_failure(s) then cb_upto(expand(integrate(expand(normal(s)), x)), x, x0, k) else normal(series(big, x, x0, k))
    } else normal(series(big, x, x0, k))
  }
}

# --- Laplace's method: integrals of g(t) exp(-x phi(t)) over [a, b] as x -> inf ---
# The minimum c of phi on [a, b] decides (Laplace's method and Watson's lemma; Olver, Asymptotics and Special
# Functions, ch. 3, 7-8; Bender and Orszag, Advanced Mathematical Methods, 6.4): with phi(c + tau) - phi(c) = u^p
# (p = 1 at an end where phi' > 0, p = 2 where phi' = 0 and phi'' > 0), tau = tau(u) by series reversion and
# G(u) = g(c + tau(u)) tau'(u) = sum a_m u^m, the integral is exp(-x phi(c)) times sum a_m m!/x^(m+1) (p = 1),
# sum a_m Gamma((m+1)/2)/(2 x^((m+1)/2)) (p = 2 at an end) or sum over even m of a_m Gamma((m+1)/2)/x^((m+1)/2) (p = 2
# inside). The other ends and points add exponentially smaller terms, which are left out. k terms are given (k even
# orders inside). null when f is not of that form or the minimum is not a single nondegenerate point.

# cb_revert(w, s, u, n): the series s(u) to order n with w(s(u)) = u, w a polynomial in s with w(0) = 0, w'(0) != 0
fn cb_revert(w, s, u, n) = {
  let w1 = coefficient(w, s, 1)
  let step = tt => cb_trunc((u - (expand(rewrite(w, s -> tt)) - w1*tt))/w1, u, 0, n)
  nest(step, u/w1, n + 1)
}
fn cb_laplace(f, t, a, b, x, k) = {
  let phi = simplify(-d(log(f), x))
  let g = simplify(f*exp(x*phi))
  if not free_of(phi, x) or not free_of(g, x) or not is_integer(k) or k < 1 then null else {
    let dphi = d(phi, t)
    # on a bounded interval inside it (the critical points of sin(t) on [0, pi], not the family pi/2 + pi c(1))
    let finite_ab = not (a === -inf) and not (b === inf)
    let sol = if free_of(dphi, t) then [] else solve(if finite_ab then dphi == 0 and a < t and t < b else dphi == 0, t, reals)
    let crit = if is_list(sol) then select(union(map(r => rewrite(t, r), sol)), c => is_numeric(n(c)) and free_of(c, t) and n(a) < n(c) and n(c) < n(b)) else []
    let ends = select([a, b], e => not (e === inf or e === -inf))
    let at = c => n(rewrite(phi, t -> c))
    let cands = join(crit, ends)
    let vals = map(at, cands)
    # an infinite end must not lower phi
    let tail_ok = every(select([a, b], e => e === inf or e === -inf), e => {
      let l = limit(phi, t -> e)
      l === inf or (is_numeric(n(l)) and n(l) > min(vals))
    })
    if length(cands) == 0 or not every(vals, is_real) or not tail_ok then null else {
      let mv = min(vals)
      let at_min = select(range(length(cands)), i => abs(vals[i] - mv) <= 10^-10*(1 + abs(mv)))
      if length(at_min) != 1 then null else {
        let i = at_min[1]
        let c = cands[i]
        let inside = i <= length(crit)
        # the end b as the start of s = b - t
        let upper = not inside and c === b and not (a === b)
        let ph = if upper then rewrite(phi, t -> b - cb_lt) else rewrite(phi, t -> c + cb_lt)
        let gg = if upper then rewrite(g, t -> b - cb_lt) else rewrite(g, t -> c + cb_lt)
        # p: the order of the first nonzero derivative at c (positive; even inside)
        let ds = table(n(simplify(rewrite(d(ph, [cb_lt, j]), cb_lt -> 0))), [j, 1, 6])
        let nz = select(range(6), j => not (abs(ds[j]) < 10^-12))
        let p = if length(nz) == 0 then 0 else if ds[nz[1]] > 0 and (not inside or is_even(nz[1])) then nz[1] else 0
        if p == 0 then null else {
          let nmax = if inside then 2*k - 1 else k - 1
          let psi = cb_trunc(ph - rewrite(ph, cb_lt -> 0), cb_lt, 0, nmax + p + 1)
          let r = cb_trunc((expand(psi/cb_lt^p))^(1/p), cb_lt, 0, nmax + 1)
          let w = expand(cb_lt*r)
          let tau = cb_revert(w, cb_lt, cb_lu, nmax + 1)
          let gu = cb_trunc(rewrite(gg, cb_lt -> tau)*d(tau, cb_lu), cb_lu, 0, nmax)
          let am = m => coefficient(gu, cb_lu, m)
          # int_0^inf u^m exp(-x u^p) du = gamma((m + 1)/p)/(p x^((m + 1)/p)); inside, both sides: the even m twice
          let terms = if inside then table(2*am(2*j)*gamma((2*j + 1)/p)/(p*x^((2*j + 1)/p)), [j, 0, k - 1])
            else table(am(m)*gamma((m + 1)/p)/(p*x^((m + 1)/p)), [m, 0, nmax])
          let e0 = simplify(rewrite(phi, t -> c))
          exp(-x*e0)*cb_total(map(simplify, terms))
        }
      }
    }
  }
}

# --- ranges cut by a condition on the variable (boole(t > c), piecewise([[v, t >= c]], 0)) ---
# cb_cond_cut(cond, t): [side, c, strict] for t > c, t >= c, c < t, c <= t (side 1: the range above c) and the
# reverse (side -1), c free of t; null for another condition
fn cb_cond_cut(cond, t) = {
  let hs = [greater, greater_equal, less, less_equal]
  if is_atom(cond) or length(cond) != 2 or not some(hs, h => head(cond) === h) then null else {
    let up = head(cond) === greater or head(cond) === greater_equal
    let strict = head(cond) === greater or head(cond) === less
    if cond[1] === t and free_of(cond[2], t) then [if up then 1 else -1, cond[2], strict]
    else if cond[2] === t and free_of(cond[1], t) then [if up then -1 else 1, cond[1], strict]
    else null
  }
}
# cb_cut_factor(u, t): [side, c, strict, value] for a factor boole(cond) (value 1) or piecewise([[v, cond]], 0)
fn cb_cut_factor(u, t) = {
  let cc = if is_atom(u) then null
    else if head(u) === boole and length(u) == 1 then cb_cond_cut(u[1], t)
    else if head(u) === piecewise and length(u) == 2 and u[2] === 0 and is_list(u[1]) and length(u[1]) == 1 and length(u[1][1]) == 2 then cb_cond_cut(u[1][1][2], t)
    else null
  if cc === null then null else join(cc, [if head(u) === boole then 1 else u[1][1][1]])
}
# cb_cut(f, t): [rest, cuts] with the cut factors of f taken out (cuts empty when there is none)
fn cb_cut(f, t) = {
  let fs = calc_factors(f)
  let cs = map(u => cb_cut_factor(u, t), fs)
  let idx = select(range(length(fs)), i => not (cs[i] === null))
  [product(map(i => if cs[i] === null then fs[i] else cs[i][4], range(length(fs)))), map(i => cs[i], idx)]
}
# cb_cut_sum(f, [k, lo, hi]): the summand without its cuts and the range of the integers k they leave, for numeric
# bounds; null when there is no cut or a bound is not a real number
fn cb_cut_sum(f, kspec) = {
  let k = kspec[1]
  let rc = cb_cut(f, k)
  if length(rc[2]) == 0 or not every(rc[2], c => is_numeric(c[2]) and is_real(c[2])) then null else {
    let los = map(c => if c[3] then floor(c[2]) + 1 else ceiling(c[2]), select(rc[2], c => c[1] == 1))
    let his = map(c => if c[3] then ceiling(c[2]) - 1 else floor(c[2]), select(rc[2], c => c[1] == -1))
    let lo = if length(los) == 0 then kspec[2] else if kspec[2] === -inf then apply(max, los) else apply(max, join([kspec[2]], los))
    let hi = if length(his) == 0 then kspec[3] else if kspec[3] === inf then apply(min, his) else apply(min, join([kspec[3]], his))
    [rc[1], [k, lo, hi]]
  }
}
# cb_cut_int(f, [t, lo, hi], x, x0): one cut t > c(x) (or t < c(x)) with lo < c(x0) < hi: the integrand without it
# and the range from c(x) (to c(x)); null otherwise
fn cb_cut_int(f, ispec, x, x0) = {
  let t = ispec[1]
  let rc = cb_cut(f, t)
  if length(rc[2]) != 1 then null else {
    let c = rc[2][1]
    let c0 = n(rewrite(c[2], x -> x0))
    let inside = is_numeric(c0) and is_real(c0) and (ispec[2] === -inf or n(ispec[2]) < c0) and (ispec[3] === inf or c0 < n(ispec[3]))
    if not inside then null else [rc[1], if c[1] == 1 then [t, c[2], ispec[3]] else [t, ispec[2], c[2]], rewrite(c[2], x -> x0)]
  }
}
# cb_cut_series(h, ispec, c0, x, x0, k): the integral of h over ispec, one of whose bounds c(x) moves (c(x0) = c0),
# to order k in x at x0: the closed form expanded, else the integral with the bound at c0 term by term plus the piece
# between c0 and c(x), with t = c0 + (c(x) - c0) u an integral over u in [0, 1] of an expansion in x
fn cb_cut_series(h, ispec, c0, x, x0, k) = {
  let j = integrate(h, ispec)
  if free_of(j, integrate) and not is_failure(j) then cb_series(j, x, x0, k) else {
    let t = ispec[1]
    let moving_lo = not free_of(ispec[2], x)
    let c = if moving_lo then ispec[2] else ispec[3]
    let fixed = expand(integrate(normal(series(h, x, x0, k)), if moving_lo then [t, c0, ispec[3]] else [t, ispec[2], c0]))
    let w = rewrite(h, t -> c0 + (c - c0)*cb_cut_u)*(c - c0)
    let piece = expand(integrate(normal(series(w, x, x0, k)), [cb_cut_u, 0, 1]))
    expand(fixed + (if moving_lo then -piece else piece))
  }
}

# asymptotic_integrate(f, [t, a, b], [x, x0, k]): the expansion of the integral to order k in x at x0;
# asymptotic_integrate(f, x, [x, x0, k]) of the antiderivative; x -> x0 for the leading term. A factor boole(t > c(x))
# (or a piecewise with one such piece) with c(x0) inside the range moves a bound: the range is cut there first
rule asymptotic_integrate(f_, ispec_, sp_) := {
  let cut = cb_cut_int(f, ispec, sp[1], sp[2])
  let r = cb_cut_series(cut[1], cut[2], cut[3], sp[1], sp[2], if cb_is_rule(sp) then 4 else sp[3])
  if cb_is_rule(sp) then cb_lead(r, sp[1], sp[2]) else r
} when cb_asym_spec(sp) and is_list(ispec) and length(ispec) == 3 and is_symbol(sp[1]) and not (sp[2] === inf) and not (ispec[1] === sp[1]) and not (cb_cut_int(f, ispec, sp[1], sp[2]) === null)
rule asymptotic_integrate(f_, ispec_, sp_) := {
  let lap = if sp[2] === inf and is_list(ispec) and length(ispec) == 3 and not (ispec[1] === sp[1]) then cb_laplace(f, ispec[1], ispec[2], ispec[3], sp[1], if cb_is_rule(sp) then 1 else sp[3]) else null
  if not (lap === null) then lap
  else if cb_is_rule(sp) then {
    let t = if is_list(ispec) then ispec[1] else ispec
    if not (t === sp[1]) and not (sp[2] === inf) then cb_lead(cb_asym_int(f, ispec, sp[1], sp[2], 4), sp[1], sp[2])
    else if not (sp[2] === inf) and not is_list(ispec) and not free_of(integrate(f, ispec), integrate) then cb_lead(cb_asym_int(f, ispec, sp[1], sp[2], 3), sp[1], sp[2])
    else cb_lead(integrate(f, ispec), sp[1], sp[2])
  } else cb_asym_int(f, ispec, sp[1], sp[2], sp[3])
} when cb_asym_spec(sp)

# asymptotic_sum(f, [k, a, b], [x, x0, m]): the expansion of the sum to order m in x at x0: the summand expanded in a
# parameter x at a finite point and summed term by term, else the series of the closed-form sum; x -> x0 for the
# leading term. Factors boole(k > c) and piecewise([[v, k >= c]], 0) with a numeric c cut the range of k first.
rule asymptotic_sum(f_, kspec_, sp_) := {
  let cut = cb_cut_sum(f, kspec)
  asymptotic_sum(cut[1], cut[2], sp)
} when cb_asym_spec(sp) and is_list(kspec) and length(kspec) == 3 and is_symbol(kspec[1]) and not (cb_cut_sum(f, kspec) === null)
rule asymptotic_sum(f_, kspec_, sp_) := {
  let x = sp[1]
  let x0 = sp[2]
  let k = if is_list(kspec) then kspec[1] else kspec
  let param = not (x === k) and not (x0 === inf) and not (is_list(kspec) and not free_of(rest(kspec), x))
  # over an infinite range the summand's expansion need not sum term by term (e^(-a k) at a = 0: the terms 1, k, ...
  # diverge): the closed-form sum expanded first; term by term only when every coefficient sum converges
  let infinite = is_list(kspec) and length(kspec) == 3 and (kspec[3] === inf or kspec[2] === -inf)
  let closed = if param and infinite then sum(f, kspec) else null
  if param and infinite and free_of(closed, sum) and not is_failure(closed) then {
    if cb_is_rule(sp) then cb_lead(closed, x, x0) else cb_series(closed, x, x0, sp[3])
  } else if param then {
    let r = expand(sum(normal(series(f, x, x0, if cb_is_rule(sp) then 3 else sp[3])), kspec))
    if infinite and (not free_of(r, sum) or not free_of(r, inf) or not free_of(r, complex_infinity) or is_failure(r)) then failure(unevaluated, asymptotic_sum, "the expansion of the summand does not sum term by term over the infinite range")
    else if cb_is_rule(sp) then cb_lead(r, x, x0) else r
  } else {
    let s = sum(f, kspec)
    let em = if not free_of(s, sum) and is_list(sp) and length(sp) == 3 and x0 === inf and is_integer(sp[3]) then
      (if kspec === x then cb_em_indef(f, k, sp[3]) else cb_em_sum(f, kspec, sp)) else null
    # exponentially small or factorial terms: the tail from the ratio of consecutive terms
    let rt = if em === null and not free_of(s, sum) then cb_ratio_asym(f, kspec, sp) else null
    if not (em === null) then em
    else if not (rt === null) then rt
    else if not free_of(s, sum) then failure(unevaluated, asymptotic_sum, "the sum has no closed form")
    else {
      # a closed form whose expansion is not known (harmonic_number(n, 1, exp(-7)) at infinity): the tail from the
      # ratio, else no answer
      let r = if cb_is_rule(sp) then cb_lead2(s, x, x0) else cb_series(s, x, x0, sp[3])
      let known = free_of(r, series) and not is_failure(r)
      let tt = if known or not (kspec === k and is_symbol(k) and not (x === k) and x0 === inf) or cb_is_rule(sp) then null else cb_param_indef(f, k, x, sp[3])
      let rt2 = if known or not (tt === null) then null else cb_ratio_asym(f, kspec, sp)
      if known then r else if not (tt === null) then tt else if not (rt2 === null) then rt2 else failure(unevaluated, asymptotic_sum, "the expansion of the closed form is not known")
    }
  }
} when cb_asym_spec(sp)

# cb_tail(g, k, n, j0, m): sum_(j >= n + j0) g(j) as n -> inf to order m, for a g whose expansion at infinity has powers j^-a
# with a > 1 only: each term c j^-a summed as c zeta(a, n + j0), whose expansion at infinity (Euler-Maclaurin, DLMF
# 25.11.43) the series library has; null for another g
fn cb_tail_terms(g, k, m) = {
  let gs = expand(normal(series(g, k, inf, m + 2)))
  if not free_of(gs, log) or not free_of(gs, exp) then null else if head(gs) === add then apply(list, gs) else [gs]
}
fn cb_tail(g, k, n, j0, m) = {
  let ts = cb_tail_terms(g, k, m)
  let pw = if ts === null then null else map(t => simplify(-k*d(t, k)/t), ts)
  if ts === null or some(pw, a => not (is_numeric(a) and is_real(a) and a > 1)) then null
  else normal(series(calc_total(map(i => simplify(ts[i]*k^pw[i])*zeta(pw[i], n + j0), range(length(ts)))), n, inf, m))
}
# a product (sum) over [k, lo, n] with no closed form, n -> inf: its value over [k, lo, inf] (numerically when there
# is no closed form) times exp(-T) (less T), T the tail from n + 1 on of log f (of f)
# cb_em_const(f, k, lo, isprod, m): the product (sum) of f over k >= lo as a machine number: the terms up to N = 200
# at 40 digits and the tail beyond N from the expansion to 8 orders more (its error of the order of N^-(m + 9))
fn cb_em_const(f, k, lo, isprod, m) = {
  let nn = 200
  let t = cb_tail(if isprod then log(f) else f, k, cb_em_n, 1, m + 8)
  let tv = if t === null then null else n(rewrite(t, cb_em_n -> nn), 40)
  let vals = map(j => n(rewrite(f, k -> j), 40), range(lo, nn))
  let c = if tv === null then null else if isprod then product(vals)*exp(tv) else calc_total(vals) + tv
  if c === null or not is_numeric(c) or not is_real(c) then null else set_precision(c, machine_precision)
}
fn cb_em_product(f, kspec, sp) = {
  let n = sp[1]
  let m = sp[3]
  if is_list(kspec) and length(kspec) == 3 and kspec[3] === n and free_of(kspec[2], n) and is_integer(kspec[2]) then {
    let t = cb_tail(log(f), kspec[1], n, 1, m)
    let c = if t === null then null else cb_em_const(f, kspec[1], kspec[2], true, m)
    if t === null or not is_numeric(c) then null else c*normal(series(exp(-t), n, inf, m))
  } else null
}
# cb_em_product_indef(f, k, m): the indefinite product P (P(k + 1) = f(k) P(k)) as k -> inf to order m for a factor
# f -> 1: exp of the indefinite sum of log(f) (cb_em_indef), expanded; checked: the expansion of P(k + 1) - f P(k)
# vanishes to order m + 1 (null otherwise, and when the sum of log(f) does not tend to 0)
fn cb_em_product_indef(f, k, m) = {
  let r = cb_em_indef(log(f), k, m)
  let p = if r === null or not (limit(r, k -> inf) === 0) then null else expand(normal(series(exp(r), k, inf, m)))
  if p === null or not free_of(p, series) or not free_of(p, exp) then null
  else if not cb_vanishes(expand(rewrite(normal(series(rewrite(p, k -> k + 1) - f*p, k, inf, m + 1)), log(k^-1) -> -log(k)))) then null
  else p
}
fn cb_em_sum(f, kspec, sp) = {
  let n = sp[1]
  let m = sp[3]
  if is_list(kspec) and length(kspec) == 3 and kspec[3] === n and free_of(kspec[2], n) and is_integer(kspec[2]) then {
    let t = cb_tail(f, kspec[1], n, 1, m)
    let c0 = if t === null then null else sum(f, [kspec[1], kspec[2], inf])
    let c = if t === null then null else if free_of(c0, sum) and is_numeric(n(c0)) then c0 else cb_em_const(f, kspec[1], kspec[2], false, m)
    if t === null or not is_numeric(c) then null else c - t
  } else null
}

# cb_em_indef(f, k, m): the indefinite sum F (F(k + 1) - F(k) = f(k)) of a summand without closed-form sum as
# k -> inf to order m, by the Euler-Maclaurin formula (DLMF 2.10.1; Graham, Knuth, Patashnik, Concrete Mathematics,
# 9.5): F = A - f/2 + sum_j B_(2j)/(2j)! f^(2j - 1), A the antiderivative of f's expansion in powers of k and log(k)
# (without constant, as the indefinite sum is defined up to one); checked: the expansion of F(k + 1) - F(k) - f
# vanishes to order m + 1 (null otherwise, and for summands whose expansion has exponentials)
fn cb_em_indef(f, k, m) = {
  let fs = if m < 0 or m > 30 then null else expand(rewrite(normal(series(f, k, inf, m + 2)), log(k^-1) -> -log(k)))
  if fs === null or not free_of(fs, series) or not free_of(fs, exp) or not free_of(fs, k^k) or free_of(fs, k) then null else {
    let a = expand(integrate(fs, k))
    let em = calc_total(map(j => bernoulli_b(2*j)/factorial(2*j)*d(fs, [k, 2*j - 1]), range(m + 2)))
    let r = if not free_of(a, integrate) then null else rewrite(cb_series(a - fs/2 + em, k, inf, m), log(k^-1) -> -log(k))
    if r === null or not free_of(r, series) then null
    else if not cb_vanishes(expand(rewrite(normal(series(rewrite(r, k -> k + 1) - r - f, k, inf, m + 1)), log(k^-1) -> -log(k)))) then null
    else r
  }
}

# cb_param_indef(f, k, x, m): the indefinite sum in k expanded in a parameter x -> inf to order m: the summand's
# expansion in x summed term by term (indefinite sums are linear); checked: the expansion in x of F(k + 1) - F(k) - f
# vanishes to order m (null otherwise)
fn cb_param_indef(f, k, x, m) = {
  let r = if not is_integer(m) or m < 0 or m > 30 then null else expand(sum(normal(series(f, x, inf, m)), k))
  if r === null or is_failure(r) or not free_of(r, sum) or not free_of(r, series) then null
  else if not cb_vanishes(normal(series(rewrite(r, k -> k + 1) - r - f, x, inf, m))) then null
  else r
}
# cb_vanishes(s): a truncated series (after normal) has no terms: 0, or the order term alone
fn cb_vanishes(s) = s === 0 or head(s) === O or expand(function_expand(s)) === 0 or simplify(s) === 0

# --- tails of sums from the ratio of consecutive terms ---
# For a hypergeometric term t (rho(k) = t(k + 1)/t(k) a rational function of k) with rho -> r, r not 1 or -1, the
# tail T(k) = sum_(j >= k) t(j) is t(k) S(k) with S(k) = sum_(j >= 0) prod_(l < j) rho(k + l), the solution of
# S(k) = 1 + rho(k) S(k + 1); S is a series in 1/k, found by S <- (1 + rho(k) S(k + 1) - r S(k))/(1 - r), which
# fixes one more power each step (de Bruijn, Asymptotic Methods in Analysis, 3.3; Wong, Asymptotic Approximations
# of Integrals, ch. 1). A t with gamma-type factors (r = 0: 1/k!, a^k/k!) is written by Stirling's series
# (calc_st_expand) and multiplied by S. A geometric term r^k g(k) with g rational keeps g exact by Euler's
# transformation, sum_(j >= 0) r^j g(k + j) = sum_m r^m/(1 - r)^(m + 1) Delta^m g(k) (Knopp, Theory and Application
# of Infinite Series, 144), whose cut after M terms leaves r^(k + M)/(1 - r)^M Delta^M g(k). For |r| < 1 T is the
# tail, for |r| > 1 a formal T with T(k) - T(k + 1) = t(k) all the same. m terms are given (m from 1 to 12); every
# T is checked numerically: |T(K) - T(K + 1) - t(K)|/|t(K)| must fall by 2^(m - 1/2) or more from K = 60 to 120.
fn cb_ratio_of(t, k) = {
  let q = together(simplify(function_expand(rewrite(t, k -> k + 1)/t)))
  if calc_real_rational(q, k) then q else null
}
fn cb_ratio_s(rho, r, k, m) = nest(s => cb_trunc((1 + rho*rewrite(s, k -> k + 1) - r*s)/(1 - r), k, inf, m - 1), 1/(1 - r), m)
fn cb_ratio_res(tt, t, k, kk) = {
  let tv = n(rewrite(t, k -> kk), 60)
  let a = n(rewrite(tt, k -> kk), 60)
  let b = n(rewrite(tt, k -> kk + 1), 60)
  let v = if is_numeric(tv) and is_numeric(a) and is_numeric(b) and not (tv == 0) then abs((a - b - tv)/tv) else null
  if is_numeric(v) and is_real(v) then v else null
}
fn cb_ratio_ok(tt, t, k, m) = {
  let a = cb_ratio_res(tt, t, k, 60)
  let b = cb_ratio_res(tt, t, k, 120)
  not (a === null) and not (b === null) and (b < 10^-28 or b <= a*2^(1/2 - m))
}
# cb_ratio_tail(t, k, m): [T, r] or null
fn cb_ratio_tail(t, k, m) = {
  let rho = if not is_integer(m) or m < 1 or m > 12 then null else cb_ratio_of(t, k)
  let r = if rho === null then null else limit(rho, k -> inf)
  if r === null or not is_numeric(r) or not is_real(r) or r == 1 or r == -1 then null else {
    let g = if r == 0 then null else simplify(t/r^k)
    let tt = if not (g === null) and calc_real_rational(together(g), k) then {
      let w = simplify(t/g)
      calc_total(map(j => simplify(r^j/(1 - r)^(j + 1)*w)*factor(together(calc_total(map(i => (-1)^(j - i)*binomial(j, i)*rewrite(g, k -> k + i), range(0, j))))), range(0, m - 1)))
    } else {
      let s = cb_ratio_s(rho, r, k, m)
      let st = calc_st_expand(t, k, m, "terms", 0)
      if st === null then t*s else {
        let ps = select(calc_terms(cb_trunc(total(st[2])*s, k, inf, m + 2)), u => not (u === 0))
        st[1]*total(take(sort(ps, (a, b) => calc_st_pow(a, k) > calc_st_pow(b, k)), min(m, length(ps))))
      }
    }
    if free_of(tt, series) and free_of(tt, O) and cb_ratio_ok(tt, t, k, m) then [tt, r] else null
  }
}
# cb_ratio_const(t, k, a): sum_(k >= a) t(k), in closed form or else numerically; null when not a finite number
fn cb_ratio_const(t, k, a) = {
  let c0 = sum(t, [k, a, inf])
  let c = if free_of(c0, sum) and not is_failure(c0) then c0 else n_sum(t, [k, a, inf])
  if is_numeric(n(c)) and is_real(n(c)) then c else null
}
# cb_ratio_indef(t, k, m): the indefinite sum F (F(k + 1) - F(k) = t(k)) as k -> inf: for |r| < 1 the partial sum
# F(k) = sum_(j = 1)^(k - 1) t(j) = C - T(k) (C the sum from 1 on: F(1) = 0), for |r| > 1 -T(k)
fn cb_ratio_indef(t, k, m) = {
  let tr = cb_ratio_tail(t, k, m)
  if tr === null then null else if abs(tr[2]) > 1 then -tr[1] else {
    let c = cb_ratio_const(t, k, 1)
    if c === null then null else c - tr[1]
  }
}
# cb_ratio_sum(t, [k, a, n + c], n, m): sum_(k = a)^(n + c) t(k) = C_a - T(n + c + 1) as n -> inf, |r| < 1
fn cb_ratio_sum(t, kspec, n, m) = {
  let k = kspec[1]
  let c = if is_list(kspec) and length(kspec) == 3 and is_symbol(k) and free_of(kspec[2], n) and is_integer(kspec[2]) then simplify(kspec[3] - n) else null
  let tr = if c === null or not is_integer(c) then null else cb_ratio_tail(t, k, m)
  let ca = if tr === null or not (abs(tr[2]) < 1) then null else cb_ratio_const(t, k, kspec[2])
  if ca === null then null else ca - rewrite(tr[1], k -> n + c + 1)
}
# cb_ratio_asym(f, kspec, sp): the tail expansion for asymptotic_sum(f, kspec, sp) with sp[2] = inf; null otherwise
fn cb_ratio_asym(f, kspec, sp) = {
  let m = if cb_is_rule(sp) then 1 else sp[3]
  if not (sp[2] === inf) or not is_integer(m) then null
  else if kspec === sp[1] then cb_ratio_indef(f, kspec, m)
  else cb_ratio_sum(f, kspec, sp[1], m)
}

# asymptotic_product(f, [k, a, b], [x, x0, m]): the expansion of the closed-form product to order m in x at x0;
# x -> x0 for the leading term
rule asymptotic_product(f_, kspec_, sp_) := {
  let s = product(f, kspec)
  let em = if not free_of(s, product) and is_list(sp) and length(sp) == 3 and sp[2] === inf and is_integer(sp[3]) then
    (if kspec === sp[1] then cb_em_product_indef(f, kspec, sp[3]) else cb_em_product(f, kspec, sp)) else null
  if not (em === null) then em
  else if not free_of(s, product) then failure(unevaluated, asymptotic_product, "the product has no closed form")
  else if cb_is_rule(sp) then cb_lead2(s, sp[1], sp[2]) else cb_series(s, sp[1], sp[2], sp[3])
} when cb_asym_spec(sp)
# series_term_goal: g with x -> inf: the leading term and g more terms of Stirling's series (the count for
# products: goal 2 gives three terms)
rule asymptotic_product(f_, kspec_, sp_, options(series_term_goal -> g_)) := {
  let s = product(f, kspec)
  let r = if free_of(s, product) then calc_st_value(s, sp[1], g + 1, "terms", 0) else null
  if not free_of(s, product) then failure(unevaluated, asymptotic_product, "the product has no closed form")
  else if r === null then asymptotic_product(f, kspec, sp) else r
} when cb_is_rule(sp) and sp[2] === inf and is_integer(g) and g >= 0

# cb_newton(fs, ys, cur, x, x0, k, it): the power-series solution ys(x) of fs == 0 from the start cur to order k by
# Newton's iteration on truncated series (each step doubles the order; the Jacobian is invertible at the point)
fn cb_trunc(t, x, x0, k) = expand(normal(series(t, x, x0, k)))
fn cb_newton_step(fs, ys, cur, x, x0, k) = {
  let sub = map(i => ys[i] -> cur[i], range(length(ys)))
  let fv = map(f => rewrite(f, sub), fs)
  let jac = map(f => map(y => rewrite(d(f, y), sub), ys), fs)
  let step = linear_solve(jac, fv)
  map(i => cb_trunc(cur[i] - step[i], x, x0, k), range(length(ys)))
}
fn cb_newton(fs, ys, cur, x, x0, k, it) = {
  let nxt = cb_newton_step(fs, ys, cur, x, x0, k)
  if it <= 0 or every(range(length(ys)), i => expand(nxt[i] - cur[i]) === 0) then nxt else cb_newton(fs, ys, nxt, x, x0, k, it - 1)
}
fn cb_eqs(eqs) = map(e => if head(e) === equal then e[1] - e[2] else e, if is_list(eqs) then eqs else if head(eqs) === head(cb_p and cb_q) then apply(list, eqs) else [eqs])
fn cb_regular(fs, ys, pt, x, x0) = {
  let sub = join(map(i => ys[i] -> pt[i], range(length(ys))), [x -> x0])
  not (simplify(det(map(f => map(y => rewrite(d(f, y), sub), ys), fs))) === 0)
}

# cb_puiseux(f, y, x, k, y0, realq): the branches y(x) of the polynomial equation f(x, y) = 0 as x -> 0 (those
# through y(0) = y0 when y0 is not null), by Newton's polygon (Newton-Puiseux; Walker, Algebraic Curves (1950),
# ch. IV.3; Duval, Rational Puiseux expansions, Compositio Math. 70 (1989)). With a_i(x) the coefficient of y^i,
# each edge of the lower convex hull of the points (i, ord a_i) with slope -g gives the branches y = x^g (c + ...)
# for the roots c of its characteristic polynomial sum lc(a_i) c^i over the points on the edge; for a simple root,
# x = t^q, y = t^(g q) (c + z) turns f/t^(b q) (b the edge's value) into an equation regular at (0, 0) whose
# solution z(t) Newton's iteration on series gives. The branches come by decreasing g, then by the real and the
# imaginary part of c; a regular branch (g = 0) to x^k, the others to x^g times terms below x^k. A repeated root
# of a characteristic polynomial (a branch that needs a second polygon) gives null; realq keeps the real branches.
fn cb_ord(a, x) = {
  let cl = coefficient_list(expand(a), x)
  first(select(range(length(cl)), j => not (cl[j] === 0))) - 1
}
fn cb_cross(o, a, b) = (a[1] - o[1])*(b[2] - o[2]) - (a[2] - o[2])*(b[1] - o[1])
fn cb_hull_push(hl, p) = if length(hl) >= 2 and cb_cross(hl[length(hl) - 1], hl[length(hl)], p) <= 0 then cb_hull_push(take(hl, length(hl) - 1), p) else join(hl, [p])
fn cb_branch(f, y, x, k, g, c, beta) = {
  let q = denominator(g)
  let pp = numerator(g)
  let gg = expand(expand(rewrite(f, [x -> cb_pt^q, y -> cb_pt^pp*(c + cb_pz)]))/cb_pt^(beta*q))
  let kk = if g === 0 then k else k*q - 1
  let z = if kk < 1 then 0 else cb_newton([gg], [cb_pz], [0], cb_pt, 0, kk, kk + 2)[1]
  expand(rewrite(cb_pt^pp*(c + z), cb_pt -> x^(1/q)))
}
fn cb_puiseux(f, y, x, k, y0, realq) = {
  let f1 = if y0 === null then f else expand(rewrite(f, y -> y0 + y))
  cb_puiseux_on(f1, f1, y, x, k, y0, realq)
}
# cb_lowest(e, v, b): the exponent of the lowest power of v in the series of e at v = 0 (below v^b), null when the
# series vanishes to that order
fn cb_lowest(e, v, b) = {
  let s = expand(normal(series(e, v, 0, b)))
  if s === 0 then null else cb_ord(s, v)
}
# cb_analytic_poly(f1, y, x): for an equation analytic at (x, y) = (0, 0), the Taylor polynomial of total degree
# m + a, with m the order of f1(0, y) in y and a that of f1(x, 0) in x: every point of the Newton polygon on the way
# from (0, a) down to (m, 0) has i + ord <= m + a, so the polygon's edges of positive slope and their characteristic
# polynomials are those of f1 (null when f1(0, y) or f1(x, 0) vanishes to order 12)
fn cb_analytic_poly(f1, y, x) = {
  let m = cb_lowest(rewrite(f1, x -> 0), y, 12)
  let a = cb_lowest(rewrite(f1, y -> 0), x, 12)
  if m === null or a === null then null
  else expand(rewrite(normal(series(rewrite(f1, [x -> cb_pl*x, y -> cb_pl*y]), cb_pl, 0, m + a)), cb_pl -> 1))
}
# cb_puiseux_on(f1, p1, y, x, k, y0, realq): the branches of f1 (shifted to y0 when y0 is not null) from the Newton
# polygon of the polynomial p1 (f1 itself, or its Taylor polynomial for an analytic f1 through (0, 0))
fn cb_puiseux_on(f1, p1, y, x, k, y0, realq) = {
  let cs = coefficient_list(p1, y)
  let pts = map(i => [i - 1, cb_ord(cs[i], x)], select(range(length(cs)), i => not (expand(cs[i]) === 0)))
  let hull = fold((hl, p) => cb_hull_push(hl, p), [], pts)
  let edges = select(map(j => [hull[j], hull[j + 1]], range(length(hull) - 1)), e => y0 === null or e[2][2] < e[1][2])
  let found = map(e => {
    let g = (e[1][2] - e[2][2])/(e[2][1] - e[1][1])
    let on = select(pts, p => e[1][1] <= p[1] and p[1] <= e[2][1] and p[2] == e[1][2] - g*(p[1] - e[1][1]))
    let chp = expand(total(map(p => coefficient(expand(cs[p[1] + 1]), x, p[2])*cb_pc^(p[1] - e[1][1]), on)))
    let simple = exponent(polynomial_gcd(chp, d(chp, cb_pc)), cb_pc) == 0
    let cs1 = if simple then map(s => cb_pc_value(s), solve(chp == 0, cb_pc)) else null
    if cs1 === null then null else {
      let cs2 = if realq then select(cs1, c => im_part(n(c)) == 0) else cs1
      map(c => cb_branch(f1, y, x, k, g, c, e[1][2] + g*e[1][1]), sort_by(cs2, c => [re(n(c)), im_part(n(c))]))
    }
  }, edges)
  if some(found, r => r === null) then null
  else map(r => if y0 === null then r else expand(y0 + r), flatten(found, 1))
}
fn cb_pc_value(s) = rewrite(cb_pc, s)

# cb_sqfree(p, y): p without its repeated factors in y
fn cb_sqfree(p, y) = {
  let g = polynomial_gcd(p, d(p, y))
  if exponent(g, y) == 0 then p else expand(cancel(p/g))
}
# cb_puiseux_all(f1, y, x, k, y0, realq, depth): every branch of the polynomial equation f1(x, y) = 0 as x -> 0 (with
# y0 = 0 those with y -> 0), by Newton's polygon with a second polygon for a repeated root c of a characteristic
# polynomial: x = t^q, y = t^p (c + z) and the branches z -> 0 of the transformed equation (the Newton-Puiseux
# algorithm in full; Walker, Algebraic Curves (1950), ch. IV.3), at most four polygons deep (null beyond); a factor
# y^m of f1 gives the branch y = 0
fn cb_puiseux_all(f1, y, x, k, y0, realq, depth) = {
  let cs0 = coefficient_list(f1, y)
  let m0 = length(select(range(length(cs0)), i => every(range(i), j => expand(cs0[j]) === 0)))
  let cs = drop(cs0, m0)
  let fr = expand(cancel(f1/y^m0))
  let pts = map(i => [i - 1, cb_ord(cs[i], x)], select(range(length(cs)), i => not (expand(cs[i]) === 0)))
  let hull = fold((hl, p) => cb_hull_push(hl, p), [], pts)
  let edges = select(map(j => [hull[j], hull[j + 1]], range(length(hull) - 1)), e => y0 === null or e[2][2] < e[1][2])
  let found = map(e => {
    let g = (e[1][2] - e[2][2])/(e[2][1] - e[1][1])
    let on = select(pts, p => e[1][1] <= p[1] and p[1] <= e[2][1] and p[2] == e[1][2] - g*(p[1] - e[1][1]))
    let chp = expand(total(map(p => coefficient(expand(cs[p[1] + 1]), x, p[2])*cb_pc^(p[1] - e[1][1]), on)))
    let cs1 = map(s => cb_pc_value(s), solve(cb_sqfree(chp, cb_pc) == 0, cb_pc))
    let cs2 = if realq then select(cs1, c => im_part(n(c)) == 0) else cs1
    let beta = e[1][2] + g*e[1][1]
    let q = denominator(g)
    let pp = numerator(g)
    let bs = map(c => if not (simplify(rewrite(d(chp, cb_pc), cb_pc -> c)) === 0) then [cb_branch(fr, y, x, k, g, c, beta)]
      else if depth >= 4 then null else {
        let gg = expand(expand(rewrite(fr, [x -> cb_pt^q, y -> cb_pt^pp*(c + cb_pz)]))/cb_pt^(beta*q))
        let zs = cb_puiseux_all(rewrite(gg, [cb_pt -> cb_rx, cb_pz -> cb_rz]), cb_rz, cb_rx, k*q, 0, realq, depth + 1)
        if zs === null then null else map(zb => expand(rewrite(cb_rx^pp*(c + zb), cb_rx -> x^(1/q))), zs)
      }, sort_by(cs2, c => [re(n(c)), im_part(n(c))]))
    if some(bs, r => r === null) then null else flatten(bs, 1)
  }, edges)
  if some(found, r => r === null) then null else join(if m0 > 0 then [0] else [], flatten(found, 1))
}
fn cb_terms(e) = if head(e) === add then apply(list, e) else [e]
# cb_upto(e, x, k): the terms of e with powers of x up to x^k
fn cb_upto(e, x, k) = total(select(cb_terms(expand(e)), u => exponent(u, x) <= k))
fn cb_den(e, x) = fold((a, u) => lcm(a, denominator(exponent(u, x))), 1, cb_terms(expand(e)))
# cb_pair_ok(fs, ys, bs, x, k): the series bs (in powers x^(j/q)) solve fs to order x^k: with x = u^q every
# coefficient of u^i, i <= k q, of each residual simplifies to 0
fn cb_pair_ok(fs, ys, bs, x, k) = {
  let q = fold((a, b) => lcm(a, cb_den(b, x)), 1, bs)
  let sub = join(map(i => ys[i] -> rewrite(bs[i], [x^e_ :> cb_qt^(q*e), x -> cb_qt^q]), range(length(ys))), [x -> cb_qt^q])
  every(fs, f => simplify(cb_upto(rewrite(f, sub), cb_qt, k*q)) === 0)
}
# cb_puiseux_system(fs, ys, x, k, y0s, realq): the branches of two polynomial equations in two unknowns as x -> 0
# (through y0s, or all of them when y0s is null). Each unknown's branches are those of the square-free resultant
# that eliminates the other (its zeros are the projections of the common zeros); a pair of branches is kept when it
# solves both equations to order x^k (the residual's terms up to x^k vanish: the error of series cut after x^k
# enters the residual times a bounded derivative). Without a start every branch of each resultant must be paired,
# and one coordinate must determine the other (otherwise null); each kept series to its terms up to x^k
fn cb_puiseux_system(fs, ys, x, k, y0s, realq) = {
  let rs = [cb_sqfree(expand(resultant(fs[1], fs[2], ys[2])), ys[1]), cb_sqfree(expand(resultant(fs[1], fs[2], ys[1])), ys[2])]
  if some(range(2), i => expand(rs[i]) === 0 or exponent(rs[i], ys[i]) < 1) then null else {
    let bs = map(i => cb_puiseux_all(if y0s === null then rs[i] else expand(rewrite(rs[i], ys[i] -> y0s[i] + ys[i])), ys[i], x, k, if y0s === null then null else 0, realq, 0), range(2))
    if some(bs, b => b === null) then null else {
      let bs1 = if y0s === null then bs else map(i => map(b => expand(y0s[i] + b), bs[i]), range(2))
      let pairs = flatten(map(b1 => map(b2 => [b1, b2], select(bs1[2], b2 => cb_pair_ok(fs, ys, [b1, b2], x, k))), bs1[1]), 1)
      let used1 = map(b1 => length(select(pairs, p => p[1] === b1)), bs1[1])
      let used2 = map(b2 => length(select(pairs, p => p[2] === b2)), bs1[2])
      let complete = not (y0s === null) or every(used1, u => u >= 1) and every(used2, u => u >= 1)
      if not complete or not (every(used1, u => u <= 1) or every(used2, u => u <= 1)) then null
      else map(p => map(i => cb_upto(p[i], x, k), range(2)), pairs)
    }
  }
}

# asymptotic_solve(eqs, [y, y0], [x, x0, k]): the solution y(x) of eqs through y(x0) = y0 as a series to order k;
# asymptotic_solve(eqs, [y], ...) for each root y0 of eqs at x0; asymptotic_solve(eqs, [[y1, y2], [a1, a2]], ...) for
# systems; regular points only (an invertible Jacobian in the ys)
rule asymptotic_solve(eqs_, yspec_, xspec_, opts___) := {
  let fs0 = cb_eqs(eqs)
  let several = is_list(yspec[1])
  let ys = if several then yspec[1] else [yspec[1]]
  let x = cb_shift
  let x0 = 0
  # direction: from_below expands in powers of x0 - x (fractional powers of a positive quantity there)
  let below = cb_opt([opts], direction) === from_below
  let sgn = if below then -1 else 1
  let fs = map(e => rewrite(e, xspec[1] -> xspec[2] + sgn*cb_shift), fs0)
  let k = xspec[3]
  let starts = if length(yspec) == 2 then [if several then yspec[2] else [yspec[2]]] else {
    let sols = solve(map(f => rewrite(f, x -> x0) == 0, fs), ys)
    map(s => map(y => rewrite(y, s), ys), sols)
  }
  # reals: the real branches (a regular branch through a real start has real coefficients when the equations do)
  let realq = some(flatten([opts]), o => o === reals)
  let starts1 = if realq and is_list(starts) then select(starts, pt => every(pt, v => im_part(n(v)) == 0)) else starts
  let good = if is_list(starts1) then select(starts1, pt => cb_regular(fs, ys, pt, x, x0)) else []
  # every branch or none: a start where the Jacobian is singular (y^5 - x y + x^2 at y = 0), or branches that leave
  # to infinity (x y^4 - (x + 1) y^2 + x == 1: the degree in y drops at x = 0) need Puiseux expansions in fractional
  # powers, which are not implemented; leaving them out would give an incomplete list
  let lost = length(ys) == 1 and length(fs) == 1 and is_polynomial_expression(fs[1], [ys[1]]) and exponent(rewrite(fs[1], x -> x0), ys[1]) < exponent(fs[1], ys[1])
  # one polynomial equation in x and y: every branch by Newton's polygon; one equation analytic at a given start:
  # the branches through it by the polygon of its Taylor polynomial
  let ystart = if length(yspec) == 2 then (if several then yspec[2][1] else yspec[2]) else null
  let poly = length(ys) == 1 and length(fs) == 1 and is_polynomial_expression(fs[1], [ys[1], x])
  let single = length(ys) == 1 and length(fs) == 1 and (poly or not (ystart === null)) and every(cb_opt_items([opts]), o => o === reals or cb_is_rule(o) and o[1] === direction)
  let singular = not is_list(starts1) or length(starts) == 0 or length(good) < length(starts1) or lost
  let pu = if not (single and singular) then null
    else if poly then cb_puiseux(fs[1], ys[1], x, k, ystart, realq)
    else {
      let f1 = rewrite(fs[1], ys[1] -> ystart + ys[1])
      let p1 = cb_analytic_poly(f1, ys[1], x)
      if p1 === null then null else {
        let r = cb_puiseux_on(f1, p1, ys[1], x, k, ystart, realq)
        if r === null then null else map(b => expand(ystart + b), r)
      }
    }
  # two polynomial equations in two unknowns: the branches by resultants and Newton's polygon
  let sys2 = length(ys) == 2 and length(fs) == 2 and every(fs, f => is_polynomial_expression(f, [ys[1], ys[2], x])) and every(cb_opt_items([opts]), o => o === reals or cb_is_rule(o) and o[1] === direction)
  let pu2 = if not (sys2 and singular) then null
    else cb_puiseux_system(fs, ys, x, k, if length(yspec) == 2 then yspec[2] else null, realq)
  let back = if below then xspec[2] - xspec[1] else xspec[1] - xspec[2]
  if not (pu === null) then map(r => [ys[1] -> rewrite(r, x -> back)], pu)
  else if not (pu2 === null) then sort(map(r => [ys[1] -> rewrite(r[1], x -> back), ys[2] -> rewrite(r[2], x -> back)], pu2))
  else if singular then
    failure(unevaluated, asymptotic_solve, "a branch through a singular point or to infinity needs a Puiseux expansion")
  else map(pt => {
    let r = cb_newton(fs, ys, pt, x, x0, k, k + 2)
    map(i => ys[i] -> rewrite(r[i], cb_shift -> back), range(length(ys)))
  }, good)
} when is_list(yspec) and is_list(xspec) and length(xspec) == 3 and is_symbol(xspec[1]) and not (xspec[2] === inf) and not cb_log_scale(eqs, xspec)

# cb_opt_items(opts): the arguments after the fixed ones, with options(...) opened into its rules
fn cb_opt_items(opts) = flatten(map(o => if not is_atom(o) and head(o) === options then apply(list, o) else [o], flatten(opts)))
# cb_opt(opts, name): the value of the option name among opts, null when it is not given
fn cb_opt(opts, nm) = {
  let hits = select(cb_opt_items(opts), o => cb_is_rule(o) and o[1] === nm)
  if length(hits) == 0 then null else hits[1][2]
}

# cb_log_scale(eqs, xspec): x enters the equations only through log(x), at x0 = 0 or inf (where log(x) is
# unbounded): the solution is a series in w = 1/log(x) -> 0
fn cb_log_scale(eqs, xspec) = is_symbol(xspec[1]) and (xspec[2] === 0 or xspec[2] === inf) and not free_of(eqs, log(xspec[1])) and free_of(rewrite(eqs, log(xspec[1]) -> 1/cb_lw), xspec[1])
rule asymptotic_solve(eqs_, yspec_, xspec_, opts___) := {
  let r = asymptotic_solve(rewrite(eqs, log(xspec[1]) -> 1/cb_lw), yspec, [cb_lw, 0, xspec[3]], opts)
  if is_failure(r) or not is_list(r) then r else rewrite(r, cb_lw -> 1/log(xspec[1]))
} when is_list(yspec) and is_list(xspec) and length(xspec) == 3 and cb_log_scale(eqs, xspec)

# several variables [[x1, x2], [a1, a2], k]: x_i = a_i + l u_i makes the solution a series in l whose term of
# degree j is homogeneous of degree j in the u_i; to order k in l, then l = 1, gives the terms of total degree up to
# k (a regular point: fractional powers of l are no expansion in the x_i)
rule asymptotic_solve(eqs_, yspec_, xspec_, opts___) := {
  let xs = xspec[1]
  let x0s = xspec[2]
  let r = asymptotic_solve(rewrite(eqs, map(i => xs[i] -> x0s[i] + cb_ml*xs[i], range(length(xs)))), yspec, [cb_ml, 0, xspec[3]], opts)
  if is_failure(r) or not is_list(r) then r
  else if not every(flatten(map(b => map(e => e[2], b), r)), v => is_polynomial_expression(v, [cb_ml])) then
    failure(unevaluated, asymptotic_solve, "a branch through a singular point needs a Puiseux expansion, which is not defined in several variables")
  else map(b => map(e => e[1] -> expand(rewrite(rewrite(e[2], cb_ml -> 1), map(i => xs[i] -> xs[i] - x0s[i], range(length(xs))))), b), r)
} when is_list(yspec) and is_list(xspec) and length(xspec) == 3 and is_list(xspec[1]) and is_list(xspec[2]) and length(xspec[1]) == length(xspec[2]) and length(xspec[1]) >= 1 and every(xspec[1], is_symbol) and every(xspec[2], p => not (p === inf))

# --- stability of equilibria: d_stability_conditions, r_stability_conditions ---

# cb_unknowns(vs, t): the unknown functions named by vs (y, y(t), or a list of them)
fn cb_unknowns(vs) = map(v => if is_symbol(v) then v else head(v), if is_list(vs) then vs else [vs])

# cb_order(eqs, y, t, disc): the highest derivative (disc false) or shift (disc true) of y in eqs, at most 8
fn cb_term(y, t, j, disc) = if j == 0 then y(t) else if disc then y(t + j) else derivative(j)(y)(t)
fn cb_order(eqs, y, t, disc) = last(join([0], select(range(8), j => not free_of(eqs, cb_term(y, t, j, disc)))))

# cb_first_order(eqs, ys, t, disc): the equations as a first-order system: the state [y_1, y_1', ..., y_2, ...] (for
# each unknown its value and derivatives or shifts below its order), and the right-hand sides of the next state,
# from solving the equations for the highest terms; null when that fails
fn cb_first_order(eqs, ys, t, disc) = {
  let es = if is_list(eqs) then eqs else [eqs]
  let ords = map(y => max(1, cb_order(es, y, t, disc)), ys)
  let tops = map(i => cb_term(ys[i], t, ords[i], disc), range(length(ys)))
  let sol = solve(es, tops)
  if not is_list(sol) or length(sol) == 0 then null else {
    let state = flat_map(i => table(cb_term(ys[i], t, j, disc), [j, 0, ords[i] - 1]), range(length(ys)))
    let names = flat_map(i => table(cb_stv(i, j), [j, 0, ords[i] - 1]), range(length(ys)))
    let back = map(k => state[k] -> names[k], range(length(state)))
    let nxt = flat_map(i => join(table(cb_stv(i, j + 1), [j, 0, ords[i] - 2]), [rewrite(rewrite(tops[i], sol[1]), back)]), range(length(ys)))
    [names, nxt]
  }
}

# cb_stability(eqs, vs, t, pts, disc): [[point, condition], ...]: at each equilibrium the eigenvalues of the
# Jacobian of the first-order system, the condition Re(lambda) < 0 (continuous) or |lambda| < 1 (discrete) for all of
# them, decided for numbers (Lyapunov's indirect method; boundary cases count as not stable)
# (an eigenvalue that is a root object or holds a fractional power may be complex for real parameters: |l| < 1)
fn cb_stab_cond(l, disc) = {
  let real = free_of(l, im) and free_of(l, root) and every(cases([l], pow(_, q_) :> q, inf), q => is_integer(q))
  let v = if disc then (if real then -1 < l and l < 1 else abs(l) < 1) else re(l) < 0
  if is_numeric(l) then (if disc then n(abs(l)) < 1 else n(re(l)) < 0) else v
}
# cb_jury(jp): the conditions for all roots of the characteristic polynomial of the 1 x 1 or 2 x 2 matrix jp to lie in
# the open unit disk for real parameters: z^2 + a1 z + a0 has them when a0 < 1 and |a1| < 1 + a0 (Jury's test; Schur
# and Cohn), z + a0 when |a0| < 1
fn cb_jury(jp) = {
  let cp = coefficient_list(characteristic_polynomial(jp, cb_z), cb_z)
  let m = length(cp) - 1
  let a = map(c => simplify(c/cp[m + 1]), cp)
  if m == 1 then (-1 < simplify(-a[1]) and simplify(-a[1]) < 1)
  else cb_and([a[1] < 1, -1 - a[1] < a[2], a[2] < 1 + a[1]])
}
# cb_stable_edge(g, x, x0, l): a fixed point x0 of the map x -> g(x) whose multiplier l is 1 or -1 attracts when the
# Schwarzian derivative (third derivative over the first, less 3/2 the square of second over first) is negative
# there (l = -1), resp. when the second derivative is 0 and the third negative (l = 1); otherwise it is not
# asymptotically stable
fn cb_stable_edge(g, x, x0, l) = {
  let g1 = rewrite(d(g, x), x -> x0)
  let g2 = rewrite(d(g, x, x), x -> x0)
  let g3 = rewrite(d(g, x, x, x), x -> x0)
  if l == -1 then simplify(g3/g1 - 3/2*(g2/g1)^2) < 0 else (simplify(g2) == 0 and simplify(g3) < 0)
}
# cb_periodic_stab(jac, names, pt, t): a recurrence whose linearization at the equilibrium pt is periodic in t: true or
# false for asymptotic stability, or null. Atoms mod(c^t, m) (integers c, m > 0) follow s(t + 1) = mod(c s(t), m), so
# they are periodic from a preperiod on (found by iterating that map until a value repeats); the rest of the Jacobian
# J(t) must satisfy J(t + p) = J(t) (simplify, p <= 12). With L the common period and T0 past every preperiod, the
# monodromy matrix M = J(T0 + L - 1) ... J(T0) decides (Floquet theory for difference equations; Elaydi, An
# Introduction to Difference Equations, 3rd ed., 2005, 4.6, and Lyapunov's indirect method): stable when every
# eigenvalue of M has modulus < 1, unstable when one has modulus > 1; null for modulus 1 or non-numeric eigenvalues.
fn cb_mod_orbit(c, m) = {
  var seen = [mod(1, m)]
  var r = null
  var j = 0
  while r === null and j < 1000 {
    let nx = mod(c*last(seen), m)
    let pos = position(seen, nx)
    if length(pos) > 0 then r = [pos[1][1] - 1, length(seen) - pos[1][1] + 1] else seen = append(seen, nx)
    j = j + 1
  }
  r
}
fn cb_periodic_stab(jac, names, pt, t) = {
  let full = if length(pt) == length(names) then pt else join(pt, table(0, [length(names) - length(pt)]))
  let jp = simplify(rewrite(jac, map(k => names[k] -> full[k], range(length(names)))))
  let ms = unique(cases([jp], mod(pow(c_, u_), m_) :> [c, u, m], inf))
  let okm = every(ms, a => is_integer(a[1]) and is_integer(a[3]) and a[3] > 0 and a[2] === t)
  let orbs = if okm then map(a => cb_mod_orbit(a[1], a[3]), ms) else null
  let ks = map(i => cb_ps_k(i), range(length(ms)))
  let j2 = rewrite(jp, map(i => mod(ms[i][1]^t, ms[i][3]) -> ks[i], range(length(ms))))
  let p = if not okm or some(orbs, o => o === null) or not free_of(j2, mod) then null
    else first(select(range(1, 12), q => every(flatten([simplify(rewrite(j2, t -> t + q) - j2)]), z => z === 0)), null)
  if p === null then null else {
    let l = apply(lcm, join([p], map(o => o[2], orbs)))
    let t0 = max(join([0], map(o => o[1], orbs)))
    let mono = fold((acc, s) => dot(rewrite(jp, t -> s), acc), identity_matrix(length(names)), range(t0, t0 + l - 1))
    let ls = eigenvalues(mono)
    if not every(ls, z => is_numeric(z)) then null else {
      let rad = max(map(z => n(abs(z), 30), ls))
      if rad < 1 then true else if rad > 1 then false else null
    }
  }
}
fn cb_stability(eqs, vs, t, pts, disc) = {
  let ys = cb_unknowns(vs)
  let fo = cb_first_order(eqs, ys, t, disc)
  let names = fo[1]
  let rhs = fo[2]
  let jac = map(g => map(s => d(g, s), names), rhs)
  let points = if pts === null then (if disc then r_fixed_points(eqs, vs, t) else d_fixed_points(eqs, vs, t)) else pts
  # a linearization that depends on n or t ((-1)^n): the eigenvalues of the Jacobian at one step do not decide (the
  # products over a period do); not implemented. (b^n a(n+1) a(n)^2 has the Jacobian 0 at 0: decided.)
  let moving = not free_of(rhs, t) and (not is_list(points) or some(points, pt => {
    let full = if length(pt) == length(names) then pt else join(pt, table(0, [length(names) - length(pt)]))
    not free_of(simplify(rewrite(jac, map(k => names[k] -> full[k], range(length(names))))), t)
  }))
  let periodic = if moving and disc and is_list(points) then map(pt => cb_periodic_stab(jac, names, pt, t), points) else null
  if moving and not (is_list(periodic) and every(periodic, c => not (c === null)))
  then failure(unevaluated, if disc then r_stability_conditions else d_stability_conditions, "the equations are not autonomous: their coefficients depend on the variable")
  else if moving then map(i => [points[i], periodic[i]], range(length(points)))
  else {
  map(pt => {
    let full = if length(pt) == length(names) then pt else join(pt, table(0, [length(names) - length(pt)]))
    let jp = rewrite(jac, map(k => names[k] -> full[k], range(length(names))))
    let ls = map(simplify, eigenvalues(jp))
    let symbolic = disc and length(names) <= 2 and not every(ls, l => is_numeric(l))
    let edge = disc and length(names) == 1 and is_numeric(ls[1]) and simplify(abs(ls[1])) === 1
    [pt, if symbolic then cb_jury(jp) else (if edge then cb_stable_edge(rhs[1], names[1], full[1], ls[1]) else cb_and(map(l => cb_stab_cond(l, disc), ls)))]
  }, points)
  }
}

# d_stability_conditions(eqs, vs, t): for each equilibrium of the autonomous differential equations, [point,
# condition for asymptotic stability]; d_stability_conditions(eqs, vs, t, points) at the given points
rule d_stability_conditions(eqs_, vs_, t_) := cb_stability(eqs, vs, t, null, false) when is_symbol(t) and not (cb_first_order(eqs, cb_unknowns(vs), t, false) === null)
rule d_stability_conditions(eqs_, vs_, t_, pts_) := cb_stability(eqs, vs, t, pts, false) when is_symbol(t) and is_list(pts) and not (cb_first_order(eqs, cb_unknowns(vs), t, false) === null)

# r_stability_conditions(eqs, vs, n): the same for the recurrence equations, |lambda| < 1
rule r_stability_conditions(eqs_, vs_, t_) := cb_stability(eqs, vs, t, null, true) when is_symbol(t) and not (cb_first_order(eqs, cb_unknowns(vs), t, true) === null)
rule r_stability_conditions(eqs_, vs_, t_, pts_) := cb_stability(eqs, vs, t, pts, true) when is_symbol(t) and is_list(pts) and not (cb_first_order(eqs, cb_unknowns(vs), t, true) === null)

# --- identities of sequences: difference_root_reduce ---

# difference_root_reduce(lhs == rhs, n): true when the identity holds for the integers n = 0, ..., 40 (and false at
# the first integer where it fails); for holonomic sides of total order below 40 this decides the identity, since a
# holonomic sequence vanishing on more consecutive terms than its order (and its leading-coefficient zeros) is zero
fn cb_seq_ok(v) = is_numeric(v) and simplify(v) === 0
# e with the free occurrences of the symbol k replaced by v: pure functions (the defining function of a
# difference_root, whose bound variable may be k) are left alone
fn cb_subst_free(e, k, v) =
  if e === k then v
  else if is_atom(e) then e
  else if head(e) === `fn` then e
  else apply(cb_subst_free(head(e), k, v), map(u => cb_subst_free(u, k, v), apply(list, e)))
# An identity is true only with a proof: lhs - rhs is a sum of C-finite sequences (cb_drr_cpoly below) whose
# characteristic polynomial has degree d and a nonzero constant term, and it vanishes at n = 0, ..., d - 1 (a
# sequence satisfying a recurrence with constant coefficients and nonzero ends is determined by d consecutive
# values: Kauers and Paule, The Concrete Tetrahedron, 2011, ch. 4); or lhs - rhs simplifies to 0. It is false at
# the first integer where the two sides differ. Otherwise the call stays unevaluated (agreement on finitely many
# integers is not a proof: mod(n, 41) == n holds for n = 0, ..., 40).
fn cb_drr_identity(e, k) = {
  if simplify(e) === 0 then true else {
    let p = cb_drr_cpoly(e, k)
    let d = if p === null then null else exponent(p, cb_x)
    let ok = not (p === null) and d <= 60 and not (simplify(rewrite(p, cb_x -> 0)) === 0)
    let vals = map(j => simplify(cb_subst_free(e, k, j)), range(0, if ok then max(d - 1, 0) else 40))
    if some(vals, v => is_numeric(v) and not (v === 0)) then false
    else if ok and every(vals, v => cb_drr_zero(v)) then true
    else null
  }
}
rule difference_root_reduce(eq_, k_, opts___) := cb_drr_identity(eq[1] - eq[2], k) when head(eq) === equal and is_symbol(k) and not (cb_drr_identity(eq[1] - eq[2], k) === null)

# --- reduction of a sequence to one difference_root: difference_root_reduce(expr, n) ---
# Three classes, each with a proof that the recurrence and the initial values define the sequence:
# - periodic sequences: every occurrence of n inside mod(a n + b, m) (integer a, b, m > 0) or kronecker_symbol(n, m)
#   (odd m > 0: a Jacobi symbol, periodic in its upper argument with period m by multiplicativity over the primes
#   of m); then y(n + p) = y(n) with p the lcm of the periods; quotient(n, m): y(n + m) = y(n) + 1;
# - hypergeometric terms (polynomials, rational functions, c^n, exp, factorials, gamma, binomials, Catalan numbers
#   with arguments linear in n): t(n + 1)/t(n) = A(n)/B(n) rational, so B(n) y(n + 1) - A(n) y(n) = 0, with y(0)
#   when B has no root among n = 0, 1, 2, ... (Petkovsek, Wilf and Zeilberger, A = B, 1996, ch. 5);
# - C-finite sequences (sums and products of c^n, exp, fibonacci, lucas_l, difference_root with constant
#   coefficients, sums over [k, a, n] of these, with arguments a n + b, a a positive integer): the
#   characteristic polynomial of a sum is the lcm, of a product the polynomial of the products of the roots
#   (a resultant), of an argument a n + b the polynomial of the a-th powers of the roots (a resultant), of a
#   partial sum the polynomial times (x - 1) (Kauers and Paule, ch. 4; Stanley, Enumerative Combinatorics 1, 4.2).
#   A constant c added to such a sequence gives the inhomogeneous P(S) y = P(1) c, or the homogeneous P(S)(S - 1)
#   with method: homogeneous.
# The result is written as the difference_root of FormalY, FormalN with the terms in increasing shift.

# [a, b] when u = a k + b with a, b free of k
fn cb_drr_lin(u, k) = {
  let a = simplify(d(u, k))
  if free_of(a, k) then [a, expand(u - a*k)] else null
}
fn cb_drr_monic(p) = {
  let q = expand(p)
  let lc = coefficient(q, cb_x, exponent(q, cb_x))
  expand(q/lc)
}
# the polynomial whose roots are the a-th powers of the roots of p
fn cb_drr_cpow(p, a) =
  if a === 1 then p
  else if a < 0 then (if simplify(rewrite(p, cb_x -> 0)) === 0 then null else cb_drr_cpow(cb_drr_monic(cb_x^exponent(p, cb_x)*rewrite(p, cb_x -> 1/cb_x)), -a))
  else cb_drr_monic(resultant(rewrite(p, cb_x -> cb_y), cb_x - cb_y^a, cb_y))
# the polynomial whose roots are the products of the roots of p and of q
fn cb_drr_cmul(p, q) = {
  let dq = exponent(q, cb_x)
  cb_drr_monic(resultant(rewrite(p, cb_x -> cb_y), expand(cb_y^dq*rewrite(q, cb_x -> cb_x/cb_y)), cb_y))
}
# the characteristic polynomial (in cb_x) of the constant-coefficient recurrence of the difference_root f, or null
fn cb_drr_dr_poly(f) = {
  let eqs = f(cb_dy, cb_dn)
  let r = if is_list(eqs) and length(eqs) >= 1 and head(eqs[1]) === equal then expand(eqs[1][1] - eqs[1][2]) else null
  if r === null then null else {
    let offs = select(range(-12, 12), j => not (coefficient(r, cb_dy(cb_dn + j)) === 0))
    let rest = if length(offs) == 0 then null else expand(r - cb_drr_sum(map(j => coefficient(r, cb_dy(cb_dn + j))*cb_dy(cb_dn + j), offs)))
    if length(offs) < 2 or not (rest === 0) or not every(map(j => coefficient(r, cb_dy(cb_dn + j)), offs), c => free_of(c, cb_dn) and free_of(c, cb_dy)) then null
    else cb_drr_monic(cb_drr_sum(map(j => coefficient(r, cb_dy(cb_dn + j))*cb_x^(j - min(offs)), offs)))
  }
}
fn cb_drr_sum(l) = calc_total(l)
# the characteristic polynomial of the C-finite sequence t(k), or null
fn cb_drr_cpoly(t, k) =
  if free_of(t, k) then cb_x - 1
  else if is_polynomial(t, k) then (cb_x - 1)^(exponent(t, k) + 1)
  else if head(t) === add then {
    let ps = map(u => cb_drr_cpoly(u, k), apply(list, t))
    if some(ps, p => p === null) then null else cb_drr_monic(apply(polynomial_lcm, ps))
  }
  else if head(t) === mul then {
    let ps = map(u => cb_drr_cpoly(u, k), select(apply(list, t), u => not free_of(u, k)))
    if some(ps, p => p === null) then null else fold(cb_drr_cmul, ps[1], rest(ps))
  }
  else if head(t) === pow and free_of(t[1], k) and not (cb_drr_lin(t[2], k) === null) then cb_x - t[1]^cb_drr_lin(t[2], k)[1]
  else if head(t) === pow and is_integer(t[2]) and t[2] > 0 and t[2] <= 6 then {
    let p = cb_drr_cpoly(t[1], k)
    if p === null then null else fold(cb_drr_cmul, p, table(p, t[2] - 1))
  }
  else if head(t) === exp and not (cb_drr_lin(t[1], k) === null) then cb_x - exp(cb_drr_lin(t[1], k)[1])
  else if (head(t) === fibonacci or head(t) === lucas_l) and length(t) == 1 and not (cb_drr_lin(t[1], k) === null) and is_integer(cb_drr_lin(t[1], k)[1]) and not (cb_drr_lin(t[1], k)[1] === 0) then
    cb_drr_cpow(cb_x^2 - cb_x - 1, cb_drr_lin(t[1], k)[1])
  # Fibonacci and Lucas polynomials: F(n + 2, z) = z F(n + 1, z) + F(n, z), the same for L
  else if (head(t) === fibonacci or head(t) === lucas_l) and length(t) == 2 and free_of(t[2], k) and not (cb_drr_lin(t[1], k) === null) and is_integer(cb_drr_lin(t[1], k)[1]) and not (cb_drr_lin(t[1], k)[1] === 0) then
    cb_drr_cpow(cb_x^2 - t[2]*cb_x - 1, cb_drr_lin(t[1], k)[1])
  else if head(t) === sum and length(t) == 2 and is_list(t[2]) and length(t[2]) == 3 and is_symbol(t[2][1]) and free_of(t[2][2], k) and not (cb_drr_lin(t[2][3], k) === null) and cb_drr_lin(t[2][3], k)[1] === 1 then {
    let p = cb_drr_cpoly(t[1], t[2][1])
    if p === null or not (cb_subst_free(t[1], k, cb_drr_z) === t[1]) then null else cb_drr_monic((cb_x - 1)*p)
  }
  else if not is_atom(head(t)) and head(head(t)) === difference_root and length(t) == 1 and not (cb_drr_lin(t[1], k) === null) and is_integer(cb_drr_lin(t[1], k)[1]) and not (cb_drr_lin(t[1], k)[1] === 0) then {
    let p = cb_drr_dr_poly(head(t)[1])
    if p === null then null else cb_drr_cpow(p, cb_drr_lin(t[1], k)[1])
  }
  else null
# a value proved 0: by simplify, or with fibonacci and lucas_l of a symbolic index written in Binet's form
# (F(s + j) = (A phi^j - B psi^j)/sqrt(5), L(s + j) = A phi^j + B psi^j with A = phi^s, B = cos(pi s) phi^-s
# independent of the integer j; 0 as a polynomial in the A, B is 0 for every s)
fn cb_drr_zero(v) = simplify(v) === 0 or simplify(expand(cb_drr_binet(v))) === 0
fn cb_drr_split(u) = {
  let j = if head(u) === add then cb_drr_sum(select(apply(list, u), t => is_integer(t))) else if is_integer(u) then u else 0
  [expand(u - j), j]
}
fn cb_drr_binet(v) = rewrite(v, [
  fibonacci(u_) :> (cb_ba(cb_drr_split(u)[1])*((1 + sqrt(5))/2)^cb_drr_split(u)[2] - cb_bb(cb_drr_split(u)[1])*((1 - sqrt(5))/2)^cb_drr_split(u)[2])/sqrt(5),
  lucas_l(u_) :> cb_ba(cb_drr_split(u)[1])*((1 + sqrt(5))/2)^cb_drr_split(u)[2] + cb_bb(cb_drr_split(u)[1])*((1 - sqrt(5))/2)^cb_drr_split(u)[2]
])

# the period of t in k (all occurrences of k inside periodic atoms), 1 for a constant, null otherwise
fn cb_drr_period(t, k) =
  if free_of(t, k) then 1
  else if is_atom(t) then null
  else if head(t) === mod and length(t) == 2 and is_integer(t[2]) and t[2] > 0 and not (cb_drr_lin(t[1], k) === null) and is_integer(cb_drr_lin(t[1], k)[1]) and is_integer(cb_drr_lin(t[1], k)[2]) then t[2]
  else if head(t) === kronecker_symbol and length(t) == 2 and is_integer(t[2]) and t[2] > 0 and mod(t[2], 2) == 1 and t[1] === k then t[2]
  else if is_atom(head(t)) then {
    let ps = map(u => cb_drr_period(u, k), apply(list, t))
    if some(ps, p => p === null) then null else apply(lcm, ps)
  }
  else null

# the text of the coefficient c times FormalY(j + FormalN), and whether it is written with a leading minus
fn cb_drr_arg(j) = if j === 0 then "FormalN" else string_join([to_string(j), " + FormalN"])
fn cb_drr_piece(c, j) = {
  let y = string_join(["FormalY(", cb_drr_arg(j), ")"])
  if c === 1 then y
  else if c === -1 then string_join(["-", y])
  else if head(c) === add then string_join(["(", to_string(c), ")*", y])
  else string_join([to_string(c), "*", y])
}
fn cb_drr_neg(c) = not (head(c) === add) and (is_numeric(c) and is_real(c) and c < 0 or head(c) === mul and is_numeric(c[1]) and is_real(c[1]) and c[1] < 0)
# the difference_root of the recurrence c0 + sum cs[j] y(n + j - 1) == 0 (coefficients in k) and the values y(j), j in js
fn cb_drr_make(c0, cs, k, vals) = {
  let cf = map(c => expand(rewrite(c, k -> FormalN)), cs)
  let idx = select(range(1, length(cf)), i => not (cf[i] === 0))
  let first = if c0 === 0 then string_join([cb_drr_piece(cf[idx[1]], idx[1] - 1)]) else to_string(c0)
  let more = map(i => if cb_drr_neg(cf[i]) then string_join([" - ", cb_drr_piece(expand(-cf[i]), i - 1)]) else string_join([" + ", cb_drr_piece(cf[i], i - 1)]),
    if c0 === 0 then rest(idx) else idx)
  let ivs = map(v => string_join([", FormalY(", to_string(v[1]), ") == ", to_string(v[2])]), vals)
  to_expression(string_join(flatten(["difference_root((FormalY, FormalN) => [", first, more, " == 0", ivs, "])"])))
}

# find_sequence_function: the forms the bases of the prelude do not give (null when none fits)
# - pairs [x_k, y_k] with the x_k an arithmetic progression a, a + h, ...: the function g of the y_k (as terms 1, 2,
#   ...) written at k = (x - a)/h + 1, checked at every pair;
# - every second term 0: g of the other terms, (1 - (-1)^n)/2 g((n + 1)/2) (zeros at even n) or (1 + (-1)^n)/2 g(n/2)
#   (zeros at odd n), checked at every term;
# - a P-recursive sequence of rational terms: a recurrence sum_{i=0..r} p_i(n) y(n + i) + q(n) == 0, the p_i of
#   degree d, q of degree e or absent, guessed as the one-dimensional null space of the linear system the terms
#   give, with at least two equations beyond the unknowns (the guessing of Salvy and Zimmermann, gfun, ACM TOMS 20,
#   1994; Kauers and Paule, The Concrete Tetrahedron, 2011, ch. 7); the shapes by increasing order r <= 4, then by
#   increasing number of unknowns, d <= 4. The leading coefficient p_r must have no root among n = 1, 2, .... The answer is r_solve_value's
#   closed form when it gives every term exactly, else the difference_root of the recurrence with y(1), ..., y(r),
#   which gives every term by construction (the recurrence holds at every n of the data).
fn cb_fsf_more(xs, x) = {
  let z = cb_fsf_interleave(xs, x)
  if z === null then cb_fsf_rec(xs, x) else z
}
fn cb_fsf_sub(ys, x) = {
  let g = check(find_sequence_function(ys, x), null)
  if g === null then null else if not free_of(g, find_sequence_function) then null else g
}
fn cb_fsf_holds(f, xs, x) = every(range(length(xs)), k => cb_fsf_zero(check(simplify(rewrite(f, x -> k) - xs[k]), null)))
fn cb_fsf_zero(z) = if z === null then false else z === 0
fn cb_fsf_pairs(ps, x) = {
  let us = map(p => p[1], ps)
  let ys = map(p => p[2], ps)
  let m = length(ps)
  let h = us[2] - us[1]
  if not every(us, u => is_rational(u)) or h === 0 or not every(range(m - 1), k => us[k + 1] - us[k] === h) then null
  else {
    let g = cb_fsf_sub(ys, x)
    if g === null then null else {
      let f = simplify(rewrite(g, x -> expand((x - us[1])/h + 1)))
      if every(range(m), k => cb_fsf_zero(check(simplify(rewrite(f, x -> us[k]) - ys[k]), null))) then f else null
    }
  }
}
fn cb_fsf_interleave(xs, x) =
  if length(xs) < 6 then null else {
    let m = length(xs)
    let ev = map(k => xs[2*k], range(floor(m/2)))
    let od = map(k => xs[2*k - 1], range(ceiling(m/2)))
    let f = if every(ev, t => t === 0) and not every(od, t => t === 0) then {
        let g = cb_fsf_sub(od, x)
        if g === null then null else (1 - (-1)^x)/2*rewrite(g, x -> (x + 1)/2)
      } else if every(od, t => t === 0) and not every(ev, t => t === 0) then {
        let g = cb_fsf_sub(ev, x)
        if g === null then null else (1 + (-1)^x)/2*rewrite(g, x -> x/2)
      } else null
    if f === null then null else if cb_fsf_holds(f, xs, x) then f else null
  }
fn cb_fsf_rec(xs, x) =
  if not every(xs, t => is_rational(t)) then null else {
    let m = length(xs)
    var found = null
    for r in range(1, 4) {
      for u in range(2, 30) {
        for d in range(0, 4) {
          for e in range(-1, d) {
            if found === null and (r + 1)*(d + 1) + e + 1 == u and m - r >= u + 1 then found = cb_fsf_try(xs, x, r, d, e)
          }
        }
      }
    }
    found
  }
fn cb_fsf_try(xs, x, r, d, e) = {
  let m = length(xs)
  let rows = map(n => join(flatten(map(i => map(j => n^j*xs[n + i], range(0, d)), range(0, r)), 1), map(j => n^j, range(0, e))), range(m - r))
  let ns = null_space(rows)
  if not (is_list(ns) and length(ns) == 1) then null else {
    let v0 = ns[1]
    let v1 = v0*apply(lcm, map(denominator, v0))
    let v = v1/apply(gcd, v1)
    let ps = map(i => total(map(j => v[i*(d + 1) + j + 1]*x^j, range(0, d))), range(0, r))
    let q = if e < 0 then 0 else total(map(j => v[(r + 1)*(d + 1) + j + 1]*x^j, range(0, e)))
    let lead = ps[r + 1]
    let sg = if lead === 0 then 1 else sign(coefficient(lead, x, exponent(lead, x)))
    if lead === 0 or not cb_fsf_lead_ok(lead, x) then null else {
      let cs = map(p => expand(sg*p), ps)
      let q1 = expand(sg*q)
      let eq = total(map(i => cs[i + 1]*cb_fsf_y(x + i), range(0, r))) + q1 == 0
      let res = check(r_solve_value(join([eq], map(k => cb_fsf_y(k) == xs[k], range(r))), cb_fsf_y(x), x), null)
      if res === null then cb_fsf_droot(q1, cs, xs, x, r) else if free_of(res, r_solve_value) and free_of(res, cb_fsf_y) and free_of(res, difference_root) and cb_fsf_holds(res, xs, x) then res
      else cb_fsf_droot(q1, cs, xs, x, r)
    }
  }
}
# the integer polynomial p (content 1) has no root among n = 1, 2, ...: p = x^j h with h(0) != 0, and an integer root
# of h divides h(0) (the rational root theorem)
fn cb_fsf_lead_ok(p, x) = {
  let pe = expand(p)
  let j = min(map(t => exponent(t, x), if head(pe) === add then apply(list, pe) else [pe]))
  let h = expand(pe/x^j)
  let h0 = rewrite(h, x -> 0)
  is_integer(h0) and not (h0 === 0) and abs(h0) < 10^12 and every(divisors(abs(h0)), dv => not (expand(rewrite(h, x -> dv)) === 0))
}
fn cb_fsf_droot(q1, cs, xs, x, r) =cb_drr_make(expand(rewrite(q1, x -> FormalN)), cs, x, map(k => [k, xs[k]], range(r)))(x)

# the ratio t(k + 1)/t(k) of a hypergeometric term as a rational function of k, or null
fn cb_drr_gratio(u, k) = {
  # gamma(u(k + 1))/gamma(u(k)) for u = a k + b with an integer a
  let l = cb_drr_lin(u, k)
  if l === null or not is_integer(l[1]) then null
  else if l[1] >= 0 then expand(function_expand(pochhammer(u, l[1])))
  else 1/expand(function_expand(pochhammer(u + l[1], -l[1])))
}
fn cb_drr_hratio(t, k) =
  if free_of(t, k) then 1
  else if is_polynomial(numerator(together(t)), k) and is_polynomial(denominator(together(t)), k) then rewrite(t, k -> k + 1)/t
  else if head(t) === mul then {
    let rs = map(u => cb_drr_hratio(u, k), apply(list, t))
    if some(rs, r => r === null) then null else fold((a, b) => a*b, 1, rs)
  }
  else if head(t) === pow and free_of(t[1], k) and not (cb_drr_lin(t[2], k) === null) then t[1]^cb_drr_lin(t[2], k)[1]
  else if head(t) === pow and free_of(t[2], k) and is_integer(t[2]) then {
    let r = cb_drr_hratio(t[1], k)
    if r === null then null else r^t[2]
  }
  else if head(t) === exp and not (cb_drr_lin(t[1], k) === null) then exp(cb_drr_lin(t[1], k)[1])
  else if head(t) === gamma and length(t) == 1 then cb_drr_gratio(t[1], k)
  else if head(t) === factorial and length(t) == 1 then cb_drr_gratio(t[1] + 1, k)
  else if head(t) === pochhammer and length(t) == 2 and free_of(t[1], k) then {
    let r1 = cb_drr_gratio(t[1] + t[2], k)
    if r1 === null then null else r1
  }
  else if head(t) === binomial and length(t) == 2 then {
    let rs = [cb_drr_gratio(t[1] + 1, k), cb_drr_gratio(t[2] + 1, k), cb_drr_gratio(t[1] - t[2] + 1, k)]
    if some(rs, r => r === null) then null else rs[1]/(rs[2]*rs[3])
  }
  else if head(t) === catalan_number and length(t) == 1 then {
    let r = cb_drr_hratio(binomial(2*t[1], t[1])/(t[1] + 1), k)
    r
  }
  else null

# the difference_root of t as a sequence in k, or null
fn cb_drr(t, k, homog) = {
  let p = cb_drr_period(t, k)
  if not (p === null) and p > 1 and p <= 200 then
    cb_drr_make(0, flatten([-1, table(0, p - 1), 1]), k, map(j => [j, cb_subst_free(t, k, j)], range(0, p - 1)))
  else if head(t) === quotient and length(t) == 2 and t[1] === k and is_integer(t[2]) and t[2] > 0 and t[2] <= 200 then
    cb_drr_make(-1, flatten([-1, table(0, t[2] - 1), 1]), k, map(j => [j, quotient(j, t[2])], range(0, t[2] - 1)))
  else {
    let r = cb_drr_hratio(t, k)
    let rr = if r === null then null else together(simplify(r))
    let num = if rr === null then null else expand(numerator(rr))
    let den = if rr === null then null else expand(denominator(rr))
    let hyp = not (rr === null) and is_polynomial(num, k) and is_polynomial(den, k) and not (num === 0)
    if hyp then {
      let sg = if is_real(coefficient(den, k, exponent(den, k))) and coefficient(den, k, exponent(den, k)) < 0 then -1 else 1
      let t0 = cb_subst_free(t, k, 0)
      let bad = is_polynomial(den, k) and exponent(den, k) > 0 and not (reduce(den == 0 and k >= 0, k, integers) === false)
      # a first-order recurrence whose leading coefficient vanishes at an index n >= 0 does not give the terms from
      # y(0); a polynomial is then taken as the C-finite sequence it also is
      let rat = is_polynomial(numerator(together(t)), k) and is_polynomial(denominator(together(t)), k)
      if bad and rat and not is_polynomial(t, k) then cb_drr_rat_points(t, k, expand(-sg*num), expand(sg*den))
      else if bad or not is_numeric(t0) and not free_of(t0, k) or t0 === complex_infinity or t0 === indeterminate then (if is_polynomial(t, k) then cb_drr_cfin(t, k, homog) else null)
      else cb_drr_make(0, [expand(-sg*num), expand(sg*den)], k, [[0, t0]])
    } else cb_drr_cfin(t, k, homog)
  }
}
# a rational function t whose first-order recurrence B(n) y(n + 1) = A(n) y(n) (c0 = -A, c1 = B) stops at integers:
# the values are given where the recurrence cannot reach them. The integers where t is defined fall into runs joined
# by steps n -> n + 1 with A(n) B(n) != 0 (one value gives the whole run); between neighbouring runs a step with
# B(n) != 0 carries the value up and one with A(n) != 0 carries it down. A run that no neighbour reaches gets its
# value (at its upper end for the run reaching -inf, at its lower end otherwise). Outside the integer roots of A and
# B and the poles of t every step works both ways. The values are then checked against t at every index of the
# window and three beyond it on each side, through the evaluation of the difference_root itself.
fn cb_drr_int_roots(p, k) = if free_of(p, k) then [] else select(map(s => rewrite(k, s), solve(p == 0, k)), r => is_integer(r))
fn cb_drr_def(t, k, j) = {
  let v = check(cb_subst_free(t, k, j), null)
  not (v === null) and is_numeric(v) and not (v === complex_infinity) and not (v === indeterminate)
}
fn cb_drr_rat_points(t, k, c0, c1) = {
  let poles = cb_drr_int_roots(denominator(together(t)), k)
  let sp = join(join(cb_drr_int_roots(c0, k), cb_drr_int_roots(c1, k)), poles)
  if length(sp) == 0 then null else {
    let lo = min(sp) - 1
    let hi = max(sp) + 1
    let js = select(range(lo, hi), j => cb_drr_def(t, k, j))
    let av = j => rewrite(c0, k -> j)
    let bv = j => rewrite(c1, k -> j)
    # runs: a new run starts at j unless j - 1 is defined and the step from j - 1 works both ways
    let starts = select(js, j => not (member(js, j - 1) and not (av(j - 1) === 0) and not (bv(j - 1) === 0)))
    let ends = join(starts, [hi + 1])
    let runs = map(i => select(js, j => j >= ends[i] and j < ends[i + 1]), range(length(starts)))
    let nr = length(runs)
    # reached from the left neighbour (step up from its last index) or from the right one (step down to the own last)
    let from_left = i => if i == 1 then false else last(runs[i - 1]) + 1 == runs[i][1] and not (bv(last(runs[i - 1])) === 0)
    let from_right = i => if i == nr then false else last(runs[i]) + 1 == runs[i + 1][1] and not (av(last(runs[i])) === 0)
    let need = select(range(nr), i => not from_left(i) and not from_right(i))
    let pts = map(i => if i == 1 then last(runs[1]) else runs[i][1], need)
    let dr = if length(pts) == 0 then null else cb_drr_make(0, [c0, c1], k, map(j => [j, cb_subst_free(t, k, j)], pts))
    let f = if dr === null then null else dr[1]
    let good = not (dr === null) and every(range(lo - 3, hi + 3), j => if cb_drr_def(t, k, j) then calc_dr_value1(f(calc_dry, calc_drk), j) === cb_subst_free(t, k, j) else calc_dr_value1(f(calc_dry, calc_drk), j) === null)
    if good then dr else null
  }
}
fn cb_drr_cfin(t, k, homog) = {
  let c0 = if head(t) === add then cb_drr_sum(select(apply(list, t), u => free_of(u, k))) else 0
  let h = expand(t - c0)
  let ph = cb_drr_cpoly(h, k)
  let pp = if ph === null then null else if homog and not (c0 === 0) then cb_drr_monic(polynomial_lcm(ph, cb_x - 1)) else ph
  let dd = if pp === null then 0 else exponent(pp, cb_x)
  if pp === null or dd < 1 or dd > 40 or simplify(rewrite(pp, cb_x -> 0)) === 0 then null
  else {
    let inh = if homog or c0 === 0 then 0 else simplify(-rewrite(pp, cb_x -> 1)*c0)
    cb_drr_make(inh, coefficient_list(pp, cb_x), k, map(j => [j, expand(cb_subst_free(t, k, j))], range(0, dd - 1)))
  }
}
fn cb_drr_homog(opts) = not free_of(opts, method -> homogeneous)
rule difference_root_reduce(t_, k_, opts___) := cb_drr(t, k, cb_drr_homog([opts]))(k) when is_symbol(k) and not is_list(t) and not (head(t) === equal) and not (cb_drr(t, k, cb_drr_homog([opts])) === null)
rule difference_root_reduce(t_, k_, opts___) := map(u => cb_drr(u, k, cb_drr_homog([opts]))(k), t) when is_symbol(k) and is_list(t) and every(t, u => not (cb_drr(u, k, cb_drr_homog([opts])) === null))
rule difference_root_reduce(f_) := cb_drr(f(cb_drk), cb_drk, false) when head(f) === `fn` and not (cb_drr(f(cb_drk), cb_drk, false) === null)

# --- recurrences in a root of the index: r_solve_value(a(n) == c(n) a(n^(1/q)) + g(n), a(n), n) ---
# q an integer >= 2: with n = exp(q^t) and b(t) = a(exp(q^t)), the first-order recurrence b(t) = c b(t - 1) + g in t
# (n^(1/q) = exp(q^(t - 1))), solved by r_solve_value; then q^t = log(n) and t = log(log(n))/log(q) (n > 1). The solution is
# substituted back into the equation and kept only when that simplifies to 0 for n > 1.
fn cb_root_rec(eq, a, n) = {
  let e = expand(eq[1] - eq[2])
  let us = unique(cases([e], a(u_) :> u, inf))
  let rt = select(us, u => not (u === n))
  let q = if length(us) == 2 and length(rt) == 1 and head(rt[1]) === pow and rt[1][1] === n and is_rational(rt[1][2]) and numerator(rt[1][2]) == 1 and denominator(rt[1][2]) >= 2 then denominator(rt[1][2]) else null
  let ca = if q === null then null else coefficient(e, a(n))
  let cb = if q === null then null else coefficient(e, a(rt[1]))
  let cg = if q === null then null else expand(e - ca*a(n) - cb*a(rt[1]))
  if q === null or not free_of([ca, cb, cg], a) or ca === 0 then null else {
    let t = cb_rr_t
    let sub = u => simplify(power_expand(rewrite(u, n -> exp(q^t))))
    let sol = check(r_solve_value(cb_rr_b(t) == sub(-cb/ca)*cb_rr_b(t - 1) + sub(-cg/ca), cb_rr_b(t), t), null)
    if sol === null or not free_of(sol, r_solve_value) or not free_of(sol, cb_rr_b) then null else {
      # q^(t + c) = q^c Q with Q = q^t = log(n)
      let s1 = rewrite(sol, pow(q, u_) when not free_of(u, t) :> q^expand(u - t)*cb_rr_q)
      let s = simplify(power_expand(rewrite(s1, [cb_rr_q -> log(n), t -> log(log(n))/log(q)])), n > 1)
      let chk = check(simplify(power_expand(rewrite(e, a(u_) :> rewrite(s, n -> u))), n > 1), null)
      if free_of(s, t) and chk === 0 then s else null
    }
  }
}
rule r_solve_value(eq_, y_, n_) := cb_root_rec(eq, head(y), n) when head(eq) === equal and is_symbol(n) and not is_atom(y) and length(y) == 1 and y[1] === n and is_symbol(head(y)) and not (cb_root_rec(eq, head(y), n) === null)

# --- Green's functions of second-order linear boundary and initial value problems: green_function ---

# cb_bc(bc, u, f, x): the boundary functional bc (an equation in u(p) and u'(p)) applied to the function f of x
fn cb_bc(bc, u, f, x) = simplify(rewrite(bc[1] - bc[2], u -> (z => rewrite(f, x -> z))))
# cb_bc_point(bc): the point p of u(p) or u'(p) on the left side of bc
fn cb_bc_point(bc) = bc[1][1]

# green_function([L, bc1, bc2], u(x), [x, a, b], y): the Green's function G(x, y) of the second-order linear
# differential operator L (an expression in u(x), u'(x), u''(x)) with two homogeneous conditions: L G = delta(x - y).
# Conditions at one point (an initial value problem) give the causal G = theta(x - y) (u1(y) u2(x) - u1(x) u2(y))/
# (a2(y) W(y)); conditions at two points give G = ua(min) ub(max)/(a2(y) W(ua, ub)(y)) with ua, ub the homogeneous
# solutions satisfying the left and right conditions (variation of parameters; Stakgold, Green's Functions and
# Boundary Value Problems, 3.2)
rule green_function(eqs_, ux_, xspec_, y_) := {
  let es = if is_list(eqs) then eqs else [eqs]
  let op = if head(es[1]) === equal then es[1][1] - es[1][2] else es[1]
  let bcs = rest(es)
  let u = head(ux)
  let x = xspec[1]
  let a2 = coefficient(expand(op), derivative(2)(u)(x))
  let sol = rewrite(u(x), d_solve(op == 0, u(x), x)[1])
  let u1 = coefficient(expand(sol), c(1))
  let u2 = coefficient(expand(sol), c(2))
  let at = (f, z) => rewrite(f, x -> z)
  let a2y = at(a2, y)
  if cb_bc_point(bcs[1]) === cb_bc_point(bcs[2]) then {
    let w = at(u1*d(u2, x) - d(u1, x)*u2, y)
    simplify((at(u1, y)*u2 - u1*at(u2, y))/(a2y*w))*heaviside_theta(x - y)
  } else {
    let ua = expand(cb_bc(bcs[1], u, u2, x)*u1 - cb_bc(bcs[1], u, u1, x)*u2)
    let ub = expand(cb_bc(bcs[2], u, u2, x)*u1 - cb_bc(bcs[2], u, u1, x)*u2)
    let w = at(ua*d(ub, x) - d(ua, x)*ub, y)
    simplify(at(ua, y)*ub/(a2y*w))*heaviside_theta(x - y) + simplify(ua*at(ub, y)/(a2y*w))*heaviside_theta(y - x)
  }
} when is_list(eqs) and length(eqs) == 3 and is_list(xspec) and is_symbol(y) and not is_atom(ux)

# green_function(L, u(x, t), [x, -inf, inf], t, [y, s]): the causal fundamental solution of a constant-coefficient
# heat or wave operator on the whole line, L G = dirac_delta(x - y) dirac_delta(t - s) (Evans, Partial Differential
# Equations, 2.3.1 and 2.4.1): for a u_t - b u_xx (k = b/a > 0) heaviside_theta(t - s) exp(-(x - y)^2/(4 k (t -
# s)))/(2 a sqrt(pi) sqrt(k (t - s))); for a u_tt - b u_xx (c^2 = b/a > 0) heaviside_theta(t - s - abs(x - y)/c)/(2 a
# c). Another operator (lower-order terms, variable coefficients) is not done.
fn cb_green_pde(op0, ux, xspec, t, ys) = {
  let op = expand(if is_list(op0) then op0[1] else op0)
  let u = head(ux)
  let x = xspec[1]
  let ut = coefficient(op, derivative(0, 1)(u)(x, t))
  let utt = coefficient(op, derivative(0, 2)(u)(x, t))
  let uxx = coefficient(op, derivative(2, 0)(u)(x, t))
  let rest = expand(op - ut*derivative(0, 1)(u)(x, t) - utt*derivative(0, 2)(u)(x, t) - uxx*derivative(2, 0)(u)(x, t))
  let consts = every([ut, utt, uxx], c => is_numeric(c) and is_real(c))
  let y = ys[1]
  let s = ys[2]
  if not (rest === 0) or not consts then null
  else if utt === 0 and not (ut === 0) and -uxx/ut > 0 then {
    let k = -uxx/ut
    heaviside_theta(t - s)*exp(-(x - y)^2/(4*k*(t - s)))/(2*ut*sqrt(pi)*sqrt(k*(t - s)))
  }
  else if ut === 0 and not (utt === 0) and -uxx/utt > 0 then heaviside_theta(t - s - abs(x - y)/sqrt(-uxx/utt))/(2*utt*sqrt(-uxx/utt))
  else null
}
rule green_function(op_, ux_, xspec_, t_, ys_) := cb_green_pde(op, ux, xspec, t, ys) when not is_atom(ux) and length(ux) == 2 and is_list(xspec) and length(xspec) == 3 and xspec[2] === -inf and xspec[3] === inf and is_symbol(t) and apply(list, ux) === [xspec[1], t] and is_list(ys) and length(ys) == 2 and (not is_list(op) or length(op) == 1) and not (cb_green_pde(op, ux, xspec, t, ys) === null)
# the unknown named without its arguments (u, not u(x)): the Green's function as a function of (x, y), or of (x, t,
# y, s), the same value as with u(x) or u(x, t)
fn cb_lambda(vs, body) = apply(head((cb_v) => cb_v), [vs, body])
fn cb_green_named(g) = if free_of(g, green_function) and free_of(g, failure) then g else null
rule green_function(eqs_, u_, xspec_, y_) := cb_lambda([xspec[1], y], cb_green_named(green_function(eqs, u(xspec[1]), xspec, y))) when is_symbol(u) and is_list(eqs) and length(eqs) == 3 and is_list(xspec) and length(xspec) == 3 and is_symbol(xspec[1]) and is_symbol(y) and not (cb_green_named(green_function(eqs, u(xspec[1]), xspec, y)) === null)
rule green_function(op_, u_, xspec_, t_, ys_) := cb_lambda([xspec[1], t, ys[1], ys[2]], cb_green_pde(op, u(xspec[1], t), xspec, t, ys)) when is_symbol(u) and is_list(xspec) and length(xspec) == 3 and is_symbol(xspec[1]) and xspec[2] === -inf and xspec[3] === inf and is_symbol(t) and is_list(ys) and length(ys) == 2 and (not is_list(op) or length(op) == 1) and not (cb_green_pde(op, u(xspec[1], t), xspec, t, ys) === null)

# ====== further calculus functions (loaded after the libraries above, before the further functions library, whose
# helpers they call only when their functions run) ======
# Calculus library: functions written in MathCAS itself that call two helpers of the further functions
# library (ff_sph_coefs and ff_sph_j_all) when they run. Helper functions are prefixed `cf_`.

# --- spheroidal_s1_prime ---
# The z-derivative of the radial spheroidal function of the first kind. With S1(z) = P(z) N(z)/D, P = (z^2 - 1)^(m/2)
# z^(-m), N = sum a_k w_k j_v(gamma z) (v = n + 2k) and D = sum (-1)^k a_k w_k (see spheroidal_s1):
# S1' = P' N/D + P gamma sum a_k w_k j_v'(gamma z)/D, P'/P = m/(z (z^2 - 1)), and j_v'(x) = j_(v-1)(x) - (v + 1) j_v(x)/x
# for v >= 1, j_0' = -j_1 (DLMF 10.51.2).
fn cf_s1p(nn, m, g, z) = {
  let p = if is_machine_number(n(abs(z))) and is_machine_number(n(abs(g))) then 16 else min(precision(z), precision(g))
  let lam = spheroidal_eigenvalue(nn, m, g)
  let kk = 20 + ceiling(abs(n(g))) + floor(p/2)
  let a = ff_sph_coefs(nn, m, g^2, lam, kk)
  let k0 = -floor((nn - m)/2)
  let x = g*z
  let js = ff_sph_j_all(nn + 2*kk + 1, x)
  let w = k => factorial(nn + m + 2*k)/factorial(nn - m + 2*k)
  let nu = i => nn + 2*(k0 + i - 1)
  let jp = i => if nu(i) == 0 then -js[2] else js[nu(i)] - (nu(i) + 1)*js[nu(i) + 1]/x
  let num = total(map(i => a[i]*w(k0 + i - 1)*js[nu(i) + 1], range(length(a))))
  let dnum = total(map(i => a[i]*w(k0 + i - 1)*jp(i), range(length(a))))
  let den = total(map(i => (-1)^(k0 + i - 1)*a[i]*w(k0 + i - 1), range(length(a))))
  let pz = (z^2 - 1)^(m/2)*z^(-m)
  ff_cx(pz*(m/(z*(z^2 - 1))*num + g*dnum)/den)
}

rule spheroidal_s1_prime(nn_, m_, g_, z_) := map(w => spheroidal_s1_prime(nn, m, g, w), z) when is_list(z)
rule spheroidal_s1_prime(nn_, m_, g_, z_) := cf_s1p(round(nn), round(m), g, z) when ff_intq(nn) and ff_intq(m) and nn >= m and m >= 0 and is_numeric(g) and is_numeric(z) and not is_list(z) and (is_inexact(g) or is_inexact(z)) and z != 0 and g != 0 and abs(z) != 1

# --- differences with a step and along several levels ---

# differences(xs, n, s): the n-th differences with step s, x[i + s] - x[i] each time (the native handles step 1);
# differences(xs, [n1, n2, ...]): n_d differences along level d of an array
rule differences(xs_, n_, s_) := nest(l => map(i => l[i + s] - l[i], range(length(l) - s)), xs, n) when is_list(xs) and is_integer(n) and n >= 0 and is_integer(s) and s >= 1
fn calc_diff_level(xs, d, n) = if d == 1 then differences(xs, n) else map(r => calc_diff_level(r, d - 1, n), xs)
rule differences(xs_, ns_) := fold((a, d) => (if ns[d] == 0 then a else calc_diff_level(a, d, ns[d])), xs, range(length(ns))) when is_list(xs) and is_list(ns) and length(ns) > 0 and every(ns, is_integer)

# difference_quotient of a falling power with the step of the quotient: n factorial_power(x, n - 1, h) (the step-h
# factorial power x (x - h) ... (x - (n - 1) h) satisfies Delta_h x^(n, h) = n h x^(n - 1, h))
rule difference_quotient(factorial_power(x_, n_, h_), [x_, h_]) := n*factorial_power(x, n - 1, h) when is_symbol(x) and is_symbol(h) and not is_integer(n)

# a sum of a list-valued summand over an infinite range is taken elementwise
rule sum(f_, sp_) := map(g => sum(g, sp), f) when is_list(f) and is_list(sp) and length(sp) == 3 and sp[3] === inf

# sums of the form c (-1)^k (a k + b)^-s over k >= k0 with a symbolic s (c and s free of k, rationals a, a k0 + b > 0):
# sum_(j>=0) (a j + b)^-s = a^-s zeta(s, b/a), and the alternating sum is (2a)^-s (zeta(s, b/(2a)) -
# zeta(s, (a + b)/(2a))) (split into even and odd j; DLMF 25.11.1, 25.11.10 for Re s > 1, and the alternating one
# for Re s > 0, continued in s). cos and sin of m pi k + u with an integer m are first written as (-1)^(m k) times
# cos u, sin u.
fn calc_hz_trig(f, u, k) = {
  let l = cb_drr_lin(u, k)
  let m = if l === null then null else simplify(l[1]/pi)
  if m === null or not is_integer(m) then f(u) else if mod(m, 2) == 0 then f(l[2]) else (-1)^k*f(l[2])
}
fn calc_hz(t, k, k0) = {
  let fs = calc_factors(expand(rewrite(t, [cos(u_) :> calc_hz_trig(cos, u, k), sin(u_) :> calc_hz_trig(sin, u, k)])))
  let alt = select(fs, u => u === (-1)^k)
  let pw = select(fs, u => head(u) === pow and not free_of(u[1], k) and free_of(u[2], k) and not is_numeric(u[2]))
  let cs = select(fs, u => free_of(u, k))
  let l = if length(pw) == 1 then cb_drr_lin(pw[1][1], k) else null
  let b = if l === null then null else l[1]*k0 + l[2]
  if l === null or length(alt) > 1 or length(alt) + 1 + length(cs) != length(fs) or not is_rational(l[1]) or not is_rational(b) or l[1] <= 0 or b <= 0 then null else {
    let s = -pw[1][2]
    let a = l[1]
    let c = fold((x, y) => x*y, 1, cs)
    if length(alt) == 0 then c*a^(-s)*zeta(s, b/a)
    else c*(-1)^k0*(2*a)^(-s)*(zeta(s, b/(2*a)) - zeta(s, (a + b)/(2*a)))
  }
}
# zeta(s, 1/4) and zeta(s, 3/4) at odd s >= 3: their sum is (4^s - 2^s) zeta(s) and their difference 4^s beta(s), with
# Dirichlet's beta(2m + 1) = (-1)^m E_2m pi^(2m + 1)/(4^(m + 1) (2m)!) (DLMF 25.11.11 with q = 1/4, 3/4; 24.7.6)
fn calc_beta_odd(s) = (-1)^((s - 1)/2)*euler_e(s - 1)*pi^s/(4^((s + 1)/2)*factorial(s - 1))
rule zeta(s_, q_) := ((4^s - 2^s)*zeta(s) + (if q === 1/4 then 1 else -1)*4^s*calc_beta_odd(s))/2 when is_integer(s) and s >= 3 and mod(s, 2) == 1 and (q === 1/4 or q === 3/4)
rule sum(t_, sp_) := calc_hz(t, sp[1], sp[2]) when is_list(sp) and length(sp) == 3 and is_symbol(sp[1]) and is_integer(sp[2]) and sp[3] === inf and not (calc_hz(t, sp[1], sp[2]) === null)
# c log(k) k^-s (times (-1)^k) over k >= k0 >= 1, s an exact number: the derivative in s of zeta(s) = sum k^-s
# (re s > 1), so sum log(k) k^-s = -zeta'(s); and of eta(s) = sum (-1)^(k - 1) k^-s = (1 - 2^(1 - s)) zeta(s) (re s > 0,
# DLMF 25.2.3), so sum (-1)^k log(k) k^-s = eta'(s) = 2^(1 - s) log(2) zeta(s) + (1 - 2^(1 - s)) zeta'(s), and at s = 1
# eta'(1) = euler_gamma log(2) - log(2)^2/2 (the limit, with zeta(s) = 1/(s - 1) + euler_gamma + O(s - 1)); the terms
# below k0 (at most 50) are taken off
fn calc_logz(t, k, k0) = {
  let fs = calc_factors(t)
  let lg = select(fs, u => u === log(k))
  let alt = select(fs, u => u === (-1)^k)
  let pw = select(fs, u => head(u) === pow and u[1] === k and free_of(u[2], k))
  let cs = select(fs, u => free_of(u, k))
  let s = if length(pw) == 1 then -pw[1][2] else if length(pw) == 0 then 0 else null
  let ok = length(lg) == 1 and length(alt) <= 1 and length(pw) <= 1 and length(lg) + length(alt) + length(pw) + length(cs) == length(fs)
  if not ok or s === null or not (is_numeric(s) and is_exact(s)) or not is_integer(k0) or k0 < 1 or k0 > 50 then null
  else if not (n(re(s)) > (if length(alt) == 0 then 1 else 0)) then null else {
    let c = fold((x, y) => x*y, 1, cs)
    let zp = rewrite(d(zeta(calc_logz_s), calc_logz_s), calc_logz_s -> s)
    let full = if length(alt) == 0 then -zp
      else if s === 1 then euler_gamma*log(2) - log(2)^2/2
      else 2^(1 - s)*log(2)*zeta(s) + (1 - 2^(1 - s))*zp
    c*(full - calc_total(map(j => rewrite(t/c, k -> j), range(1, k0 - 1))))
  }
}
rule sum(t_, sp_) := calc_logz(t, sp[1], sp[2]) when is_list(sp) and length(sp) == 3 and is_symbol(sp[1]) and is_integer(sp[2]) and sp[3] === inf and not free_of(t, log) and not (calc_logz(t, sp[1], sp[2]) === null)
# a factor free of the index comes out of a sum whose rest has a closed form
fn calc_sum_out(t, sp) = {
  let fs = calc_factors(t)
  let c = fold((x, y) => x*y, 1, select(fs, u => free_of(u, sp[1])))
  let r = fold((x, y) => x*y, 1, select(fs, u => not free_of(u, sp[1])))
  let v = if c === 1 then null else sum(r, sp)
  if v === null or not free_of(v, sum) then null else c*v
}
rule sum(t_, sp_) := calc_sum_out(t, sp) when head(t) === mul and is_list(sp) and length(sp) == 3 and is_symbol(sp[1]) and not (calc_sum_out(t, sp) === null)
# hyper_harmonic_number(r, k) of the summation index (an integer r >= 1) written out as (k + 1) ... (k + r - 1)/(r -
# 1)! (H(k) + 1/(k + 1) + ... + 1/(k + r - 1) - H(r - 1)) (the gamma form at an integer order; each 1/(k + i) taken
# into the product), then summed as harmonic sums
fn calc_hhn_poly(k, r, i) = product(map(j => k + j, select(range(r - 1), j => j != i)))/factorial(r - 1)
fn calc_hhn_open(f, k) = rewrite(f, hyper_harmonic_number(r_, u_) when is_integer(r) and r >= 1 and u === k :> calc_hhn_poly(k, r, 0)*(harmonic_number(k) - harmonic_number(r - 1)) + calc_total(map(i => calc_hhn_poly(k, r, i), range(r - 1))))
fn calc_hhn_sum(f, sp) = {
  let g = expand(calc_hhn_open(f, sp[1]))
  let v = if g === f or not free_of(g, hyper_harmonic_number) then null else sum(g, sp)
  if v === null or not free_of(v, sum) then null else v
}
rule sum(f_, sp_) := calc_hhn_sum(f, sp) when is_list(sp) and length(sp) == 3 and is_symbol(sp[1]) and not (sp[3] === inf) and not is_numeric(sp[3]) and not free_of(f, hyper_harmonic_number) and not (calc_hhn_sum(f, sp) === null)
# the even and odd halves of the binomial theorem: binomial(N, 2k) c^k and binomial(N, 2k + 1) c^k summed over k = 0..U
# with the range covering every index of its parity up to N (2 U <= N <= 2 U + 1, resp. 2 U + 1 <= N <= 2 U + 2; the
# terms past N are 0): ((1 + r)^N + (1 - r)^N)/2 and ((1 + r)^N - (1 - r)^N)/(2 r) with r = sqrt(c) (the even and odd
# parts of (1 + r)^N; Graham, Knuth and Patashnik, Concrete Mathematics, 1994, 5.1); c and N free of k
fn calc_bisect_sum(t, sp) = {
  let k = sp[1]
  let fs = calc_factors(t)
  let bs = select(fs, u => head(u) === binomial)
  let ps = select(fs, u => head(u) === pow and free_of(u[1], k) and u[2] === k)
  let ok = length(sp) == 3 and sp[2] === 0 and length(bs) == 1 and not (fs === []) and length(ps) <= 1 and length(bs) + length(ps) == length(fs) and free_of(bs[1][1], k)
  let lo = if ok then expand(bs[1][2] - 2*k) else null
  let c = if length(ps) == 1 then ps[1][1] else 1
  let nn = if ok then bs[1][1] else null
  let gap = if ok then expand(nn - 2*sp[3]) else null
  if not ok or c === 0 then null
  else if lo === 0 and (gap === 0 or gap === 1) then ((1 + sqrt(c))^nn + (1 - sqrt(c))^nn)/2
  else if lo === 1 and (gap === 1 or gap === 2) then ((1 + sqrt(c))^nn - (1 - sqrt(c))^nn)/(2*sqrt(c))
  else null
}
rule sum(t_, sp_) := calc_bisect_sum(t, sp) when is_list(sp) and length(sp) == 3 and is_symbol(sp[1]) and not free_of(t, binomial) and not (calc_bisect_sum(t, sp) === null)

# sum(g boole(m1 + m2 <= n), [m1, 1, n1], [m2, 1, n2]) with the box holding the triangle (n1, n2 >= n - 1): summed
# along the diagonals m1 + m2 = j, sum(sum(g(m, j - m), [m, 1, j - 1]), [j, 2, n]) (a reindexing of the same terms;
# Tornheim's double series and its partial sums, Tornheim 1950, become sums over j of inner sums in harmonic numbers)
fn calc_diag_sum(f, s1, s2) = {
  let fs = calc_factors(f)
  let bs = select(fs, u => head(u) === boole)
  if not (is_list(s1) and is_list(s2) and length(s1) == 3 and length(s2) == 3 and is_symbol(s1[1]) and is_symbol(s2[1]) and s1[2] === 1 and s2[2] === 1 and length(bs) == 1) then null else {
    let m1 = s1[1]
    let m2 = s2[1]
    let c = bs[1][1]
    let lin = if head(c) === less_equal then c[1] - c[2] else if head(c) === less then c[1] - c[2] + 1 else null
    let e = if lin === null then null else expand(lin)
    let top = if e === null then null else -expand(e - m1 - m2)
    let ok = not (e === null) and free_of(top, m1) and free_of(top, m2) and is_integer(expand(s1[3] - top + 1)) and expand(s1[3] - top + 1) >= 0 and is_integer(expand(s2[3] - top + 1)) and expand(s2[3] - top + 1) >= 0
    if not ok then null else {
      let g = product(select(fs, u => not (head(u) === boole)))
      let j = calc_diag_j
      let v = sum(sum(rewrite(g, [m1 -> calc_diag_m, m2 -> j - calc_diag_m]), [calc_diag_m, 1, j - 1]), [j, 2, top])
      if free_of(v, sum) then v else null
    }
  }
}
rule sum(f_, s1_) := calc_diag_sum(f[1], s1, f[2]) when not is_atom(f) and head(f) === sum and length(f) == 2 and not free_of(f[1], boole) and not (calc_diag_sum(f[1], s1, f[2]) === null)
# the angle of the origin is indeterminate
rule atan(x_, y_) := indeterminate when x === 0 and y === 0

# calc_to_radicals(e): every root(p, k) in e whose polynomial p has degree 2 to 32 and numeric coefficients and whose
# roots (from roots) are all radicals (degree 2 to 4, binomials x^n - c, products of those), replaced by the radical
# expression nearest to the value of the k-th root at 30 digits (the nearest by a factor 1000 over the others, so the
# choice is sure); others are kept. algebraic_number(r, [c0, c1, ...]) is c0 + c1 r + ... with r in radicals.
fn calc_to_rad_root(e) = {
  let p = e[1]
  let k = e[2]
  let poly = p(calc_trx)
  let deg = degree(poly, calc_trx)
  if not (is_integer(deg) and deg >= 2 and deg <= 32) then e else {
    let eqs = roots(poly == 0, calc_trx)
    let vals = if head(eqs) === head(cb_a or cb_b) then map(q => q[2], apply(list, eqs)) else (if head(eqs) === equal then [eqs[2]] else [])
    let target = n(e, 30)
    if length(vals) == deg and is_numeric(target) and free_of(vals, root) then {
      # the distances at 30 digits, as machine numbers to compare
      let errs = map(v => n(abs(n(v, 30) - target)), vals)
      let best = first(select(range(length(vals)), i => errs[i] == min(errs)))
      let others = select(range(length(vals)), i => not (i === best))
      if every(others, i => errs[i] > 1000*errs[best]) and errs[best] < 10^-20*(1 + abs(target)) then vals[best] else e
    } else e
  }
}
fn calc_to_rad_algebraic(e) = {
  let r = calc_to_radicals(e[1])
  let cs = e[2]
  if free_of(r, root) and is_list(cs) then sum(cs[i]*r^(i - 1), [i, length(cs)]) else e
}
fn calc_to_radicals(e) =
  if is_atom(e) then e
  else if head(e) === root and length(e) == 2 then calc_to_rad_root(e)
  else if head(e) === algebraic_number and length(e) == 2 then calc_to_rad_algebraic(e)
  else apply(head(e), map(calc_to_radicals, apply(list, e)))

# to_radicals(e, options): cubics: false keeps the roots of irreducible cubics other than a x^3 + b (the ones that
# need Cardano's formula), quartics: false those of irreducible quartics other than a x^4 + b x^2 + c (Ferrari's);
# assumptions: (none for no assumptions) decide the roots of a polynomial with parameters: its roots from roots, the
# real ones by the assumptions, root(p, k) the k-th smallest real root when every comparison needed is decided by
# the assumptions (k past the real roots, or a comparison left open, keeps root(p, k))
fn calc_trad_opts(opts) = {
  let rs = flatten(map(o => if not is_atom(o) and head(o) === options then apply(list, o) else [o], opts))
  let known = every(rs, r => is_match(r, cubics -> _) or is_match(r, quartics -> _) or is_match(r, assumptions -> _))
  let get = (nm, dflt) => {
    let hit = select(rs, r => r[1] === nm)
    if length(hit) == 0 then dflt else hit[1][2]
  }
  if not known or length(rs) == 0 then null else {
    let asm = get(assumptions, true)
    [not (get(cubics, true) === false), not (get(quartics, true) === false), if asm === none then true else asm]
  }
}
fn calc_trad_plain(poly, x, deg) = {
  let cs = coefficient_list(poly, x)
  let mid = if deg == 3 then [cs[2], cs[3]] else [cs[2], cs[4]]
  every(mid, c => c === 0)
}
fn calc_to_rad_root_o(e, o) = {
  let poly = e[1](calc_trx)
  let deg = degree(poly, calc_trx)
  if not is_numeric(n(e)) then calc_to_rad_param(e, o[3])
  else if (deg == 3 and not o[1] or deg == 4 and not o[2]) and not calc_trad_plain(poly, calc_trx, deg) then e
  else calc_to_rad_root(e)
}
fn calc_to_rad_param(e, asm) = {
  let k = e[2]
  let eqs = roots(e[1](calc_trx) == 0, calc_trx)
  let vals = if head(eqs) === head(cb_a or cb_b) then map(q => q[2], apply(list, eqs)) else (if head(eqs) === equal then [eqs[2]] else [])
  let deg = degree(e[1](calc_trx), calc_trx)
  let ps = select(variables(e[1](calc_trx)), v => not (v === calc_trx))
  # a statement c decided true by simplify or, with one parameter, by reduce of its negation over the reals
  let holds = c => simplify(c, assumptions: asm) === true or (length(ps) == 1 and reduce(asm and not c, ps[1], reals) === false)
  # real by simplify; not real when v^2 is real and negative
  let isreal = map(v => if simplify(element(v, reals), assumptions: asm) === true then true else if simplify(element(expand(v^2), reals), assumptions: asm) === true and holds(expand(v^2) < 0) then false else null, vals)
  if length(vals) != deg or not free_of(vals, root) or not every(isreal, r => r === true or r === false) or not is_integer(k) then e else {
    var rest = select(range(deg), i => isreal[i] === true)
    var pick = null
    var ok = true
    for step in range(k) {
      if ok then {
        let ms = select(rest, i => every(rest, j => i === j or holds(vals[i] <= vals[j])))
        if length(ms) == 0 then ok = false else {
          pick = vals[ms[1]]
          rest = select(rest, j => not (j === ms[1]))
        }
      }
    }
    if ok and not (pick === null) then pick else e
  }
}
fn calc_to_radicals_o(e, o) =
  if is_atom(e) then e
  else if head(e) === root and length(e) == 2 then calc_to_rad_root_o(e, o)
  else apply(head(e), map(t => calc_to_radicals_o(t, o), apply(list, e)))
rule to_radicals(e_, opts___) := calc_to_radicals_o(e, calc_trad_opts(opts)) when calc_trad_opts(opts) !== null

# eigenvalues(m, cubics: true), (m, k, quartics: true): the eigenvalues with the roots of cubics (quartics) written
# with radicals
fn calc_eig_rad(opts) = {
  let rs = flatten(map(o => if not is_atom(o) and head(o) === options then apply(list, o) else [o], opts))
  if length(rs) > 0 and every(rs, r => is_match(r, cubics -> true) or is_match(r, quartics -> true)) then [some(rs, r => r[1] === cubics), some(rs, r => r[1] === quartics), true] else null
}
rule eigenvalues(m_, opts___) := calc_to_radicals_o(eigenvalues(m), calc_eig_rad(opts)) when is_list(m) and calc_eig_rad(opts) !== null
rule eigenvalues(m_, k_, opts___) := calc_to_radicals_o(eigenvalues(m, k), calc_eig_rad(opts)) when is_list(m) and is_integer(k) and calc_eig_rad(opts) !== null

# derivatives of the zeta function at 0: zeta'(0) = -log(2 pi)/2 (from the functional equation), and zeta''(0) =
# (12 gamma^2 - pi^2 - 12 log(2 pi)^2 + 24 gamma_1)/24 (Stieltjes constant gamma_1; the Laurent coefficients of the
# functional equation at s = 0)
rule derivative(1)(zeta)(0) := -log(2*pi)/2
rule derivative(2)(zeta)(0) := (12*euler_gamma^2 - pi^2 - 12*log(2*pi)^2 + 24*stieltjes_gamma(1))/24

# an infinite product of gamma(i + c_j)^e_j (and linear factors i + c = gamma(i + c + 1)/gamma(i + c)) over i = lo, lo +
# 1, ...: the partial product to N is prod_j (G(N + 1 + c_j)/G(lo + c_j))^e_j (G the Barnes G-function, G(z + 1) =
# gamma(z) G(z)), and by log G(z + 1) = z^2/2 log z - 3 z^2/4 + z/2 log(2 pi) - log(glaisher) + 1/12 + log(z)/12 + O(1/z^2)
# (DLMF 5.17.5) the terms of sum_j e_j log G(N + 1 + c_j) that grow or stay are polynomials of degree <= 2 in the
# c_j: when sum e_j = sum e_j c_j = sum e_j c_j^2 = 0 they cancel and the product is prod_j G(lo + c_j)^-e_j. None of
# lo + c_j may be an integer <= 0 (a factor 0 or a pole); a constant factor must be 1.
fn calc_gprod_parts(g, i) = {
  let b = if head(g) === pow and is_integer(g[2]) then g[1] else g
  let e = if head(g) === pow and is_integer(g[2]) then g[2] else 1
  let lin = u => is_polynomial(u, i) and exponent(u, i) == 1 and coefficient(u, i, 1) === 1
  if free_of(g, i) then [[g]]
  else if head(b) === gamma and length(b) == 1 and lin(b[1]) then [[expand(b[1] - i), e]]
  else if lin(b) then [[expand(b - i + 1), e], [expand(b - i), -e]]
  else null
}
fn calc_gprod_inf(f, i, lo) = {
  let ps = map(g => calc_gprod_parts(g, i), calc_factors(f))
  let ok = is_integer(lo) and not some(ps, p => p === null)
  let all = if ok then flatten(ps, 1) else []
  let cs = select(all, p => length(p) == 1)
  let gs = select(all, p => length(p) == 2)
  let mom = r => simplify(expand(calc_total(map(p => p[2]*p[1]^r, gs))))
  let fine = ok and length(gs) > 0 and simplify(product(map(p => p[1], cs))) === 1 and mom(0) === 0 and mom(1) === 0 and mom(2) === 0 and not some(gs, p => is_integer(simplify(lo + p[1])) and simplify(lo + p[1]) <= 0)
  if fine then product(map(p => barnes_g(lo + p[1])^(-p[2]), gs)) else null
}
# a finite product to a symbolic bound of gamma(i + c)^e and factorial(i + c)^e (e an integer) times factors whose
# product is known: prod_(i = lo)^hi gamma(i + c) = G(hi + c + 1)/G(lo + c) (G(z + 1) = gamma(z) G(z), DLMF 5.17.1),
# lo + c not an integer <= 0
fn calc_gprod_fin(f, i, lo, hi) = {
  let lin = u => is_polynomial(u, i) and exponent(u, i) == 1 and coefficient(u, i, 1) === 1
  let gpart = g => {
    let b = if head(g) === pow and is_integer(g[2]) then g[1] else g
    let e = if head(g) === pow and is_integer(g[2]) then g[2] else 1
    if not is_atom(b) and head(b) === gamma and length(b) == 1 and lin(b[1]) then [expand(b[1] - i), e]
    else if not is_atom(b) and head(b) === factorial and length(b) == 1 and lin(b[1]) then [expand(b[1] - i + 1), e]
    else null
  }
  let fs = calc_factors(f)
  let ps = map(gpart, fs)
  let gs = select(ps, p => not (p === null))
  let others = product(map(j => fs[j], select(range(length(fs)), j => ps[j] === null)))
  let rp = if length(gs) == 0 or some(gs, p => not free_of(p[1], i) or is_integer(simplify(lo + p[1])) and simplify(lo + p[1]) <= 0) then null
    else if free_of(others, i) then others^(hi - lo + 1) else product(others, [i, lo, hi])
  if rp === null or not free_of(rp, product) then null else rp*product(map(p => (barnes_g(hi + p[1] + 1)/barnes_g(lo + p[1]))^p[2], gs))
}
rule product(f_, sp_) := calc_gprod_fin(f, sp[1], sp[2], sp[3]) when is_list(sp) and length(sp) == 3 and is_symbol(sp[1]) and is_integer(sp[2]) and not is_numeric(sp[3]) and not (sp[3] === inf) and (not free_of(f, gamma) or not free_of(f, factorial)) and not (calc_gprod_fin(f, sp[1], sp[2], sp[3]) === null)
rule product(f_, sp_) := calc_gprod_inf(f, sp[1], if length(sp) == 2 then 1 else sp[2]) when is_list(sp) and (length(sp) == 2 or length(sp) == 3) and is_symbol(sp[1]) and last(sp) === inf and not free_of(f, gamma) and not (calc_gprod_inf(f, sp[1], if length(sp) == 2 then 1 else sp[2]) === null)

# the Weierstrass product: prod_(n >= 1) (1 + z/n) exp(-z/n) = exp(-euler_gamma z)/gamma(1 + z) (Whittaker and Watson, 12.1)
rule product(f_, [n_, 1, inf]) := {
  let efs = select(calc_factors(f), t => head(t) === pow and t[1] === e and not free_of(t[2], n))
  let w = if length(efs) == 1 then -efs[1][2] else null
  let z = if w === null then null else simplify(n*w)
  if z === null or not free_of(z, n) or not (simplify(f/efs[1] - 1 - w) === 0) then null else exp(-euler_gamma*z)/gamma(1 + z)
} when not (head(f) === pow) and is_symbol(n) and calc_is_weierstrass(f, n)
fn calc_is_weierstrass(f, n) = {
  let efs = select(calc_factors(f), t => head(t) === pow and t[1] === e and not free_of(t[2], n))
  if length(efs) != 1 then false else {
    let w = -efs[1][2]
    let z = simplify(n*w)
    free_of(z, n) and simplify(f/efs[1] - 1 - w) === 0
  }
}

# --- vector calculus in orthogonal coordinates: grad, div, curl, laplacian with a coordinate system ---
# grad(f, q, sys), div(v, q, sys), curl(v, q, sys), laplacian(f, q, sys) for sys cartesian, polar (r, t),
# cylindrical (r, t, z) and spherical (r, t, p: t the angle from the z axis, p the azimuth), from the scale
# factors h_i of the coordinates (Morse and Feshbach, Methods of Theoretical Physics, 1953, section 1.4): the
# gradient (1/h_i) df/dq_i; the divergence (1/H) sum d(H v_i/h_i)/dq_i with H = h_1 h_2 h_3; the curl
# (1/(h_j h_k)) (d(h_k v_k)/dq_j - d(h_j v_j)/dq_k) for (i, j, k) cyclic (in the plane the scalar
# (1/(h_1 h_2)) (d(h_2 v_2)/dq_1 - d(h_1 v_1)/dq_2)); the Laplacian (1/H) sum d((H/h_i^2) df/dq_i)/dq_i
fn vc_scale(sys, q) =
  if not (is_symbol(sys) and is_list(q)) then null
  else if sys === cartesian then constant_array(1, length(q))
  else if sys === polar and length(q) == 2 then [1, q[1]]
  else if sys === cylindrical and length(q) == 3 then [1, q[1], 1]
  else if sys === spherical and length(q) == 3 then [1, q[1], q[1]*sin(q[2])]
  else null
fn vc_ok(sys, q) = not (vc_scale(sys, q) === null) and every(q, x => is_symbol(x))
rule grad(f_, q_, sys_) := { let hs = vc_scale(sys, q); map(i => simplify(d(f, q[i])/hs[i]), range(length(q))) } when vc_ok(sys, q) and not is_list(f)
rule div(v_, q_, sys_) := {
  let hs = vc_scale(sys, q)
  let big = apply(mul, hs)
  simplify(total(map(i => d(big*v[i]/hs[i], q[i]), range(length(q))))/big)
} when vc_ok(sys, q) and is_list(v) and length(v) == length(q)
rule curl(v_, q_, sys_) := {
  let hs = vc_scale(sys, q)
  if length(q) == 2 then simplify((d(hs[2]*v[2], q[1]) - d(hs[1]*v[1], q[2]))/(hs[1]*hs[2]))
  else map(i => {
    let j = mod(i, 3) + 1
    let k = mod(i + 1, 3) + 1
    simplify((d(hs[k]*v[k], q[j]) - d(hs[j]*v[j], q[k]))/(hs[j]*hs[k]))
  }, range(3))
} when vc_ok(sys, q) and is_list(v) and length(v) == length(q) and (length(q) == 2 or length(q) == 3)
rule laplacian(f_, q_, sys_) := {
  let hs = vc_scale(sys, q)
  let big = apply(mul, hs)
  simplify(total(map(i => d(big/hs[i]^2*d(f, q[i]), q[i]), range(length(q))))/big)
} when vc_ok(sys, q) and not is_list(f)

# Antiderivatives in u of the theta-quotient family: d/du theta_a(u, q) is theta_a'(u, q) (entire in u, so the
# definite integral is the difference); Z(u) = d/du log Theta_n(u) and E(u) = Z(u) + E u/K (DLMF 22.16.32, 22.16.27),
# where the Neville theta_n is Theta_n up to a factor free of u (DLMF 20.9, 22.2).
rule integrate(f_, x_) := elliptic_theta(f[1], x, f[3]) when is_symbol(x) and head(f) === elliptic_theta_prime and length(f) == 3 and f[2] === x and free_of([f[1], f[3]], x)
rule integrate(f_, s_) := elliptic_theta(f[1], s[3], f[3]) - elliptic_theta(f[1], s[2], f[3]) when is_list(s) and length(s) == 3 and is_symbol(s[1]) and head(f) === elliptic_theta_prime and length(f) == 3 and f[2] === s[1] and free_of([f[1], f[3], s[2], s[3]], s[1])
rule integrate(f_, x_) := log(neville_theta_n(x, f[2])) when is_symbol(x) and head(f) === jacobi_zn and length(f) == 2 and f[1] === x and free_of(f[2], x)
rule integrate(f_, x_) := log(neville_theta_n(x, f[2])) + elliptic_e(f[2])*x^2/(2*elliptic_k(f[2])) when is_symbol(x) and head(f) === jacobi_epsilon and length(f) == 2 and f[1] === x and free_of(f[2], x)

# The sum over all integers k of prod (a_i)_k / prod (b_j)_k z^k is, by definition, the bilateral series
# bilateral_hypergeometric_pfq([a...], [b...], z) (Slater, Generalized Hypergeometric Functions, 6.1; DLMF 16.4(v))
fn calc_bil_up(g, k) = not is_atom(g) and head(g) === pochhammer and length(g) == 2 and g[2] === k and free_of(g[1], k)
fn calc_bil_down(g, k) = not is_atom(g) and head(g) === pow and g[2] === -1 and calc_bil_up(g[1], k)
fn calc_bil_z(g, k) = not is_atom(g) and head(g) === pow and g[2] === k and free_of(g[1], k)
fn calc_bil(f, k) = {
  let fs = calc_factors(f)
  let ups = select(fs, g => calc_bil_up(g, k))
  let downs = select(fs, g => calc_bil_down(g, k))
  let zs = select(fs, g => calc_bil_z(g, k))
  if length(ups) + length(downs) + length(zs) == length(fs) and length(zs) <= 1 and length(downs) >= 1
  then bilateral_hypergeometric_pfq(map(g => g[1], ups), map(g => g[1][1], downs), if length(zs) == 1 then zs[1][1] else 1)
  else null
}
rule sum(f_, sp_) := calc_bil(f, sp[1]) when is_list(sp) and length(sp) == 3 and is_symbol(sp[1]) and sp[2] === -inf and sp[3] === inf and not (calc_bil(f, sp[1]) === null)

# --- holonomic closure: right-hand sides removed by their annihilators, derivatives in a parameter ---
# (Stanley, "Differentiably finite power series", Europ. J. Combin. 1 (1980), theorem 2.3; Kauers and Paule, The
# Concrete Tetrahedron (2011), chapter 7: a sum of holonomic functions is annihilated by the composition of their
# operators.)
#
# A right-hand side that is not a polynomial in the variable is removed: for differential_root, c + L y == 0 with
# B c = 0 for B = D^s + q_(s-1) D^(s-1) + ... + q_0 with constant coefficients (the least s <= 4) gives the
# homogeneous B L y == 0 of order r + s, its values y^(k)(p), k < r + s, from the equation itself; for
# difference_root, c + L y == 0 with c a hypergeometric or C-finite sequence (difference_root_reduce's recurrence
# B) gives B L y == 0, the values after the given ones from the recurrence. A polynomial right-hand side stays.

# the coefficients [q_0, ..., q_(s-1)] with c^(s) + sum q_j c^(j) == 0 identically, or null: the terms of the
# expanded exponential form grouped by their factors in x, each group's coefficient 0
fn calc_hol_dd(e, x, j) = if j === 0 then e else d(e, [x, j])
fn calc_hol_xpart(t, x) = fold((u, v) => u*v, 1, select(calc_factors(t), u => not free_of(u, x)))
fn calc_hol_ann_s(c, x, s) = {
  let qs = map(j => calc_hol_q(j), range(0, s - 1))
  let ex = expand(trig_to_exp(calc_hol_dd(c, x, s) + calc_total(map(j => qs[j + 1]*calc_hol_dd(c, x, j), range(0, s - 1)))))
  let ts = if head(ex) === add then apply(list, ex) else [ex]
  let parts = unique(map(t => calc_hol_xpart(t, x), ts))
  let eqs = map(p => expand(calc_total(map(t => t/p, select(ts, t => calc_hol_xpart(t, x) === p)))) == 0, parts)
  let sol = if every(parts, p => not free_of(p, x)) then solve(eqs, qs) else []
  let vals = if is_list(sol) and length(sol) >= 1 then map(simplify, rewrite(qs, sol[1])) else null
  if vals === null or not free_of(vals, calc_hol_q) or not free_of(vals, x) then null else vals
}
fn calc_hol_ann(c, x) = fold((r, s) => if r === null then calc_hol_ann_s(c, x, s) else r, null, range(1, 4))
fn calc_hol_dhom(f) = {
  let s = calc_rt_parts(f)
  let c = if s === null then 0 else s[1]
  let q = if c === 0 or is_polynomial(c, FormalX) or not free_of(c, FormalY) then null else calc_hol_ann(c, FormalX)
  if q === null then null else {
    let r = length(s[2]) - 1
    let m = length(q)
    let ly = calc_total(map(k => s[2][k + 1]*calc_rt_y(2, k), range(0, r)))
    let eq = expand(calc_hol_dd(ly, FormalX, m) + calc_total(map(j => q[j + 1]*calc_hol_dd(ly, FormalX, j), range(0, m - 1)))) == 0
    let v = calc_rt_values(s, r + m - 1)
    let ivs = map(k => calc_rt_y0(k, s[3]) == v[k + 1], range(0, r + m - 1))
    differential_root(rewrite(to_expression("(FormalY, FormalX) => calc_rt_b"), calc_rt_b -> prepend(ivs, eq)))
  }
}
rule differential_root(f_) := calc_hol_dhom(f) when head(f) === `fn` and not (calc_hol_dhom(f) === null)
# the recurrence [c0, cs, js] and the sorted points of the initial values of a difference_root, or null
fn calc_hol_rparts(f) = {
  let eqs = f(FormalY, FormalN)
  let q = if is_list(eqs) and length(eqs) >= 2 then calc_rt_eq(eqs[1], 1) else null
  let keys = if q === null then [] else map(e => calc_rt_iv(e, 1), rest(eqs))
  if q === null or some(keys, u => u === null) or not every(keys, u => is_integer(u[1])) then null else [q, sort(map(u => u[1], keys))]
}
fn calc_hol_rhom(f) = {
  let pr = calc_hol_rparts(f)
  let c = if pr === null then 0 else pr[1][1]
  let bc = if c === 0 or is_polynomial(c, FormalN) or not free_of(c, FormalY) then null else cb_drr(c, FormalN, false)
  let bq = if bc === null or is_atom(bc) or not (head(bc) === difference_root) then null else calc_rt_eq(bc[1](FormalY, FormalN)[1], 1)
  if bq === null or not (bq[1] === 0) then null else {
    let q = pr[1]
    let ly = calc_total(map(i => q[2][i]*FormalY(FormalN + q[3][i]), range(length(q[3]))))
    let bly = calc_total(map(i => bq[2][i]*rewrite(ly, FormalN -> FormalN + bq[3][i]), range(length(bq[3]))))
    let pts = pr[2]
    let s = max(bq[3]) - min(bq[3])
    let last = pts[length(pts)]
    let vals = map(k => calc_dr_value(f, k), range(last + 1, last + s))
    if some(vals, v => v === null) then null else {
      let more = map(i => FormalY(last + i) == vals[i], range(s))
      difference_root(rewrite(to_expression("(FormalY, FormalN) => calc_rt_b"), calc_rt_b -> prepend(join(rest(f(FormalY, FormalN)), more), expand(bly) == 0)))
    }
  }
}
rule difference_root(f_) := calc_hol_rhom(f) when head(f) === `fn` and not (calc_hol_rhom(f) === null)

# The derivative g = dy/dt of y = differential_root(f)(x) in a parameter t of its equation or values: from
# c + sum a_k y^(k) == 0, L g + u == 0 with u = c_t + sum (a_k)_t y^(k). Every derivative of u is reduced by the
# equation to w_i = sum beta_(i,k) y^(k) (k < r) + gamma_i; the first m with mu_0 w_0 + ... + mu_m w_m free of y
# (a null vector of the beta columns, m <= r) gives sum mu_i (L g)^(i) + sum mu_i gamma_i == 0, of order r + m. The
# values g^(k)(p) are the t-derivatives of the given ones (k < r) and then (L g)^(i)(p) = -u^(i)(p).
# the vector [beta_0, ..., beta_(r-1), gamma] of y^(r) and of the derivative of a vector w
fn calc_hol_yr(c, a) = {
  let r = length(a) - 1
  append(map(k => together(-a[k + 1]/a[r + 1]), range(0, r - 1)), together(-c/a[r + 1]))
}
fn calc_hol_dv(w, yr) = {
  let r = length(w) - 1
  append(map(i => together(d(w[i], FormalX) + (if i >= 2 then w[i - 1] else 0) + w[r]*yr[i]), range(r)), together(d(w[r + 1], FormalX) + w[r]*yr[r + 1]))
}
fn calc_hol_mu(ws, r) = {
  let m = transpose(map(w => take(w, r), ws))
  let ns = if length(ws) == 1 then (if every(flatten(m), u => simplify(u) === 0) then [[1]] else []) else null_space(m)
  if is_list(ns) and length(ns) >= 1 then ns[1] else null
}
fn calc_hol_mfound(m, mu) = if mu === null then null else [m, mu]
fn calc_hol_dpar(f, t) = {
  let s = calc_rt_parts(f)
  if s === null or not free_of(s[3], t) then null else {
    let c = s[1]
    let a = s[2]
    let p = s[3]
    let r = length(a) - 1
    let yr = calc_hol_yr(c, a)
    let base = append(map(k => d(a[k + 1], t), range(0, r - 1)), d(c, t))
    let w0 = map(i => together(base[i] + d(a[r + 1], t)*yr[i]), range(r + 1))
    let ws = fold((l, i) => append(l, calc_hol_dv(l[length(l)], yr)), [w0], range(r))
    let found = fold((acc, m) => if acc === null then calc_hol_mfound(m, calc_hol_mu(take(ws, m + 1), r)) else acc, null, range(0, r))
    if found === null then null else calc_hol_dmake(s, t, ws, found[1], found[2])
  }
}
fn calc_hol_dmake(s, t, ws, m, mu) = {
  let a = s[2]
  let p = s[3]
  let r = length(a) - 1
  let lg = calc_total(map(k => a[k + 1]*calc_rt_y(2, k), range(0, r)))
  let eq = expand(numerator(together(calc_total(map(i => mu[i + 1]*calc_hol_dd(lg, FormalX, i), range(0, m))) + calc_total(map(i => mu[i + 1]*ws[i + 1][r + 1], range(0, m)))))) == 0
  # u^(i)(p) from the values of y at p
  let up = map(i => simplify(rewrite(calc_total(map(k => ws[i + 1][k + 1]*s[4][k + 1], range(0, r - 1))) + ws[i + 1][r + 1], FormalX -> p)), range(0, m))
  let g0 = map(k => simplify(d(s[4][k + 1], t)), range(0, r - 1))
  let gv = fold((v, i) => append(v, simplify((-up[i + 1] - calc_total(map(k => calc_total(map(l => if k == r and l == i then 0 else binomial(i, l)*calc_rt_at(calc_hol_dd(a[k + 1], FormalX, i - l), p)*v[k + l + 1], range(0, i))), range(0, r))))/calc_rt_at(a[r + 1], p))), g0, range(0, m - 1))
  let ivs = map(k => calc_rt_y0(k, p) == gv[k + 1], range(0, r + m - 1))
  differential_root(rewrite(to_expression("(FormalY, FormalX) => calc_rt_b"), calc_rt_b -> prepend(ivs, eq)))
}
fn calc_hol_papp(e, t) = calc_rt_app(e, e[1]) and is_symbol(t) and not (e[1] === t) and free_of(e[1], t) and not free_of(head(e)[1], t)
rule d(e_, t_) := calc_hol_dpar(head(e)[1], t)(e[1]) when not is_atom(e) and not is_list(t) and calc_hol_papp(e, t) and not (calc_hol_dpar(head(e)[1], t) === null)
rule d(e_, sp_) := fold((u, j) => d(u, sp[1]), e, range(sp[2])) when not is_atom(e) and is_list(sp) and length(sp) == 2 and is_integer(sp[2]) and sp[2] >= 1 and calc_hol_papp(e, sp[1])

# The indefinite sum S(k) = sum(t, k) of a hypergeometric t (ratio r = t(k + 1)/t(k) rational) that Gosper's
# algorithm leaves without a closed form: S(k + 1) - S(k) = t(k) and t(k + 1) = r t(k) give
# den(k) S(k + 2) - (den(k) + num(k)) S(k + 1) + num(k) S(k) == 0 (r = num/den), with S(k0) = 0, S(k0 + 1) = t(k0)
# at the first integer k0 <= 0 below which t is not defined (S(k) = sum of t(j) for k0 <= j < k), k0 >= -20.
fn calc_hol_isum(t, k) = {
  let r = together(simplify(function_expand(rewrite(t, k -> k + 1)/t)))
  let num = expand(numerator(r))
  let den = expand(denominator(r))
  let ok = not free_of(r, k) and is_polynomial(num, k) and is_polynomial(den, k) and not is_polynomial(t, k) and not (num === 0)
  let k0 = if ok then calc_hol_start(t, k, 0) else 0
  let t0 = if ok then simplify(rewrite(t, k -> k0)) else null
  if not ok or not is_numeric(t0) or t0 === complex_infinity or t0 === indeterminate or some(range(k0, k0 + 40), j => rewrite(den, k -> j) == 0) then null else {
    let n = FormalN
    let eq = expand(rewrite(den, k -> n)*FormalY(n + 2) - rewrite(den + num, k -> n)*FormalY(n + 1) + rewrite(num, k -> n)*FormalY(n)) == 0
    difference_root(rewrite(to_expression("(FormalY, FormalN) => calc_rt_b"), calc_rt_b -> [eq, FormalY(k0) == 0, FormalY(k0 + 1) == t0]))
  }
}
fn calc_hol_start(t, k, j) = {
  let v = if j <= -20 then null else n(rewrite(t, k -> j - 1))
  if v === null or not is_number(v) or v === complex_infinity or v === indeterminate or not free_of(v, inf) then j else if not (abs(v) < 10.0^300) or v == 0 then j else calc_hol_start(t, k, j - 1)
}
rule sum(t_, k_) := calc_hol_isum(t, k)(k) when is_symbol(k) and not (k === inf) and not free_of(t, k) and not (calc_hol_isum(t, k) === null)
rule d(e_, v1_, v2_) := d(d(e, v1), v2) when not is_atom(e) and not is_list(v1) and calc_hol_papp(e, v2) or not is_atom(e) and not is_list(v2) and calc_hol_papp(e, v1)
