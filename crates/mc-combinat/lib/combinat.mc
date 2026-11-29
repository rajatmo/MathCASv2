#! mathcas 2
# The number-sequence library: functions written in MathCAS itself, evaluated after the
# prelude when the engine starts. Everything here is in the bare namespace. Rules as for the prelude: never define a
# symbol that has a native implementation (rules for the forms a native declines are fine). Every public function is
# listed in `FUNCTIONS` (src/lib.rs) and has a page docs/functions/<name>.mcn.

# --- polygonal numbers, bits and small constants ---

# polygonal_number(k): the k-th triangular number; polygonal_number(r, k): the k-th r-gonal number
# ((r - 2) k^2 - (r - 4) k)/2 (a polynomial in both arguments, so symbolic arguments work); lists thread
rule polygonal_number(ks_) := map(polygonal_number, ks) when is_list(ks)
rule polygonal_number(k_) := k*(k + 1)/2 when not is_list(k)
# a regular polygon stands for its number of sides
rule polygonal_number(p_, k_) := polygonal_number(length(p[1]), k) when not is_atom(p) and head(p) === polygon
rule polygonal_number(p_, k_) := polygonal_number(last(p), k) when not is_atom(p) and head(p) === regular_polygon
rule polygonal_number(r_, k_) := ((r - 2)*k^2 - (r - 4)*k)/2 when not is_list(r) and not is_list(k)
rule polygonal_number(r_, ks_) := map(j => polygonal_number(r, j), ks) when is_list(ks) and not is_list(r)
rule polygonal_number(rs_, k_) := map(j => polygonal_number(j, k), rs) when is_list(rs) and not is_list(k)
# two lists of one length pair up
rule polygonal_number(rs_, ks_) := map(i => polygonal_number(rs[i], ks[i]), range(length(rs))) when is_list(rs) and is_list(ks) and length(rs) == length(ks)

# thue_morse(k): the parity of the number of 1 bits of the integer k >= 0 (lists thread)
rule thue_morse(ks_) := map(thue_morse, ks) when is_list(ks)
rule thue_morse(k_) := mod(digit_sum(k, 2), 2) when is_integer(k) and k >= 0

# golden_angle: pi (3 - sqrt(5)), the angle in radians that divides a circle in the golden ratio
golden_angle := pi*(3 - sqrt(5))

# bit_length(k): the number of bits of k (of -k - 1 for negative k); bit_shift_right(k, s): floor(k / 2^s);
# bit_flip(k, i): k with bit i (0 the least significant) flipped; all thread over lists. bit_shift_right(k) shifts
# by one bit. For k >= 0 a negative bit index counts from the most significant bit (-1 is the top bit of the
# bit_length(k) bits); an index past the top leaves k as it is.
rule bit_length(ks_) := map(bit_length, ks) when is_list(ks)
rule bit_length(k_) := integer_length(if k < 0 then -k - 1 else k, 2) when is_integer(k)
rule bit_shift_right(k_) := bit_shift_right(k, 1)
rule bit_shift_right(ks_, s_) := map(j => bit_shift_right(j, s), ks) when is_list(ks)
rule bit_shift_right(k_, s_) := quotient(k, 2^s) when is_integer(k) and is_integer(s) and s >= 0
rule bit_flip(ks_, i_) := map(j => bit_flip(j, i), ks) when is_list(ks)
rule bit_flip(k_, i_) := bit_xor(k, 2^i) when is_integer(k) and is_integer(i) and i >= 0
rule bit_flip(k_, i_) := (if bit_length(k) + i >= 0 then bit_xor(k, 2^(bit_length(k) + i)) else k) when is_integer(k) and k >= 0 and is_integer(i) and i < 0

# bit_set(k, i): k with bit i set to 1; bit_clear(k, i): k with bit i set to 0 (negative k in two's complement, as
# bit_and and bit_or take them); bit_shift_left(k, s): k 2^s (bit_shift_left(k) shifts by one bit; a negative s
# shifts right, floor(k / 2^-s)); all thread over lists
rule bit_set(ks_, i_) := map(j => bit_set(j, i), ks) when is_list(ks)
rule bit_set(k_, i_) := bit_or(k, 2^i) when is_integer(k) and is_integer(i) and i >= 0
rule bit_clear(ks_, i_) := map(j => bit_clear(j, i), ks) when is_list(ks)
rule bit_clear(k_, i_) := bit_and(k, bit_not(2^i)) when is_integer(k) and is_integer(i) and i >= 0
rule bit_shift_left(k_) := bit_shift_left(k, 1)
rule bit_shift_left(ks_, s_) := map(j => bit_shift_left(j, s), ks) when is_list(ks)
rule bit_shift_left(k_, s_) := k*2^s when is_integer(k) and is_integer(s) and s >= 0
rule bit_shift_left(k_, s_) := floor(k/2^(-s)) when is_integer(k) and is_integer(s) and s < 0

# find_linear_recurrence(xs), (xs, d): the coefficients [c1, ..., cL] of the shortest linear recurrence
# x_n = c1 x_(n-1) + ... + cL x_(n-L) with constant coefficients that the exact entries xs satisfy (numbers or
# expressions in symbols, over the field of rational functions of the symbols), by the algorithm of Berlekamp and
# Massey (Massey, IEEE Trans. Inform. Theory 15 (1969)); a recurrence counts as found only when the list
# also checks it beyond the 2 L terms that determine it, 2 L < length(xs); with d, only when L <= d. A failure
# otherwise.
fn sr_berlekamp_massey(s) = {
  var c = [1]
  var b = [1]
  var l = 0
  var m = 1
  var bb = 1
  for k in range(length(s)) {
    let dk = together(s[k] + total(map(i => c[i + 1]*s[k - i], range(min(l, length(c) - 1)))))
    if dk === 0 or is_possible_zero(dk) then m = m + 1
    else {
      let t = c
      let shifted = join(constant_array(0, m), b*(dk/bb))
      let len = max(length(c), length(shifted))
      c = map(together, pad_right(c, len) - pad_right(shifted, len))
      if 2*l <= k - 1 then {
        l = k - l
        b = t
        bb = dk
        m = 1
      } else m = m + 1
    }
  }
  map(i => -(if i < length(c) then c[i + 1] else 0), range(l))
}
# sr_exact_terms(e): whether e contains no inexact number
fn sr_exact_terms(e) = if is_number(e) then is_exact(e) else if is_atom(e) then true else every(apply(list, e), sr_exact_terms)
fn find_linear_recurrence(xs) when is_list(xs) and length(xs) >= 2 and sr_exact_terms(xs) = {
  let r = sr_berlekamp_massey(xs)
  if length(r) >= 1 and 2*length(r) < length(xs) then r else failure(no_recurrence)
}
fn find_linear_recurrence(xs, d) when is_list(xs) and is_integer(d) and d >= 1 and length(xs) >= 2 and sr_exact_terms(xs) = {
  let r = sr_berlekamp_massey(xs)
  if length(r) >= 1 and length(r) <= d and 2*length(r) < length(xs) then r else failure(no_recurrence)
}

# is_perfect_number(k): whether the integer k is perfect, the sum of its proper divisors (sigma_1(k) = 2 k)
rule is_perfect_number(k_) := is_integer(k) and k > 0 and divisor_sigma(1, k) == 2*k

# --- Roman numerals ---

# roman_numeral(k): the Roman numeral of the integer k >= 0 as a string (0 is "N"; the thousands are repeated M);
# from_roman_numeral(s): the integer of a Roman numeral string
rule roman_numeral(ks_) := map(roman_numeral, ks) when is_list(ks)
rule roman_numeral(0) := "N"
rule roman_numeral(k_) := {
  let vals = [900, 500, 400, 100, 90, 50, 40, 10, 9, 5, 4, 1]
  let syms = ["CM", "D", "CD", "C", "XC", "L", "XL", "X", "IX", "V", "IV", "I"]
  var r = mod(k, 1000)
  var out = [string_join(constant_array("M", quotient(k, 1000)))]
  for i in range(12) {
    while r >= vals[i] {
      out = append(out, syms[i])
      r = r - vals[i]
    }
  }
  string_join(out)
} when is_integer(k) and k > 0
# a Roman numeral has no sign: a negative k gives the numeral of |k|
rule roman_numeral(k_) := roman_numeral(-k) when is_integer(k) and k < 0
rule from_roman_numeral(ss_) := map(from_roman_numeral, ss) when is_list(ss)
# "N" (nulla) is 0, the inverse of roman_numeral(0)
rule from_roman_numeral(s_) := 0 when is_string(s) and to_upper(s) == "N"
rule from_roman_numeral(s_) := from_digits(to_upper(s), roman) when is_string(s) and to_upper(s) != "N"

# --- polynomial forms of the Bernoulli, Euler and Bell numbers ---

# bell_b(m, x): the Bell polynomial, the sum of stirling_s2(m, j) x^j; bernoulli_b(m, x): the Bernoulli polynomial,
# the sum of binomial(m, j) B_j x^(m - j); euler_e(m, x): the Euler polynomial, the sum of binomial(m, j) E_j
# (x - 1/2)^(m - j) / 2^j. The integer-index numbers are natives and x any expression (a list threads).
rule bell_b(m_, x_) := expand(sum(stirling_s2(m, j)*x^j, [j, 0, m])) when is_integer(m) and m >= 0 and not is_list(x)
rule bernoulli_b(m_, x_) := expand(sum(binomial(m, j)*bernoulli_b(j)*x^(m - j), [j, 0, m])) when is_integer(m) and m >= 0 and not is_list(x)
rule euler_e(m_, x_) := expand(sum(binomial(m, j)*euler_e(j)/2^j*(x - 1/2)^(m - j), [j, 0, m])) when is_integer(m) and m >= 0 and not is_list(x)
rule bell_b(m_, xs_) := map(x => bell_b(m, x), xs) when is_list(xs)
rule bernoulli_b(m_, xs_) := map(x => bernoulli_b(m, x), xs) when is_list(xs)
rule euler_e(m_, xs_) := map(x => euler_e(m, x), xs) when is_list(xs)
# at x = 1/2 and a symbolic index: E_m(1/2) = 2^-m E_m and B_m(1/2) = -(1 - 2^(1 - m)) B_m (DLMF 24.4.6, 24.4.27)
rule euler_e(m_, 1/2) := euler_e(m)/2^m when is_symbol(m)
rule bernoulli_b(m_, 1/2) := -(1 - 2^(1 - m))*bernoulli_b(m) when is_symbol(m)
rule bell_b(ms_) := map(bell_b, ms) when is_list(ms)
rule bernoulli_b(ms_) := map(bernoulli_b, ms) when is_list(ms)
rule euler_e(ms_) := map(euler_e, ms) when is_list(ms)

# norlund_b(m, a): the Norlund (generalised Bernoulli) number, m! times the coefficient of t^m in (t/(e^t - 1))^a,
# a polynomial in a; norlund_b(m, a, x): the Norlund polynomial, with e^(x t) in the generating function. The power
# series of g = f^a, f = t/(e^t - 1), by the recurrence m g_m = sum over j of (a j - m + j) f_j g_(m - j).
fn norlund_series(m: Int, a) = {
  var g = [1]
  for j in range(m) {
    var s = 0
    for i in range(j) {
      s = s + (a*i - j + i)*bernoulli_b(i)/factorial(i)*g[j - i + 1]
    }
    g = append(g, expand(s/j))
  }
  g
}
rule norlund_b(m_, a_) := expand(factorial(m)*last(norlund_series(m, a))) when is_integer(m) and m >= 0
# a list of orders threads over m (the series is computed once for each)
rule norlund_b(ms_, a_) := map(m => norlund_b(m, a), ms) when is_list(ms)
rule norlund_b(ms_, a_, x_) := map(m => norlund_b(m, a, x), ms) when is_list(ms)
rule norlund_b(m_, a_, x_) := {
  let g = norlund_series(m, a)
  expand(sum(binomial(m, j)*factorial(j)*g[j + 1]*x^(m - j), [j, 0, m]))
} when is_integer(m) and m >= 0

# --- chinese remainders, Farey sequences and convergents ---

# crt_solve(rs, ms): [x, M], x the least non-negative solution of x = r_i mod m_i and M the lcm of the moduli, or []
# when the congruences are inconsistent
fn crt_solve(rs, ms) = {
  var x = 0
  var big = 1
  var ok = true
  for i in range(length(rs)) {
    if ok then {
      let mi = ms[i]
      let g = gcd(big, mi)
      let d = rs[i] - x
      if mod(d, g) != 0 then ok = false else {
        let q = quotient(mi, g)
        let t = if q == 1 then 0 else mod(quotient(d, g)*modular_inverse(quotient(big, g), q), q)
        x = x + big*t
        big = big*q
        x = mod(x, big)
      }
    }
  }
  if ok then [x, big] else []
}

# chinese_remainder(rs, ms): the least non-negative x with x = r_i mod m_i (positive integer moduli, not
# necessarily coprime; no value when the congruences are inconsistent); chinese_remainder(rs, ms, d): the least x >= d
rule chinese_remainder(rs_, ms_) := crt_solve(rs, ms)[1] when is_list(rs) and is_list(ms) and length(rs) == length(ms) and length(rs) > 0 and every(rs, is_integer) and every(ms, m => is_integer(m) and m > 0) and length(crt_solve(rs, ms)) == 2
rule chinese_remainder(rs_, ms_, d_) := {
  let s = crt_solve(rs, ms)
  s[1] + s[2]*ceiling((d - s[1])/s[2])
} when is_list(rs) and is_list(ms) and length(rs) == length(ms) and length(rs) > 0 and every(rs, is_integer) and every(ms, m => is_integer(m) and m > 0) and is_integer(d) and length(crt_solve(rs, ms)) == 2

# farey_sequence(k): the fractions in [0, 1] with denominator at most k, in increasing order; farey_sequence(k, j):
# the j-th of them
fn farey_list(k: Int) = {
  var out = [0, 1/k]
  var a = 0
  var b = 1
  var c = 1
  var d = k
  while c < d {
    let q = quotient(k + b, d)
    let e = q*c - a
    let f = q*d - b
    a = c
    b = d
    c = e
    d = f
    out = append(out, c/d)
  }
  out
}
rule farey_sequence(ks_) := map(farey_sequence, ks) when is_list(ks)
rule farey_sequence(k_) := { if k == 1 then [0, 1] else farey_list(k) } when is_integer(k) and k >= 1
rule farey_sequence(k_, j_) := farey_list(k)[j] when is_integer(k) and k >= 2 and is_integer(j) and j >= 1 and j <= length(farey_list(k))

# conv_terms(ts): the convergents of the continued fraction with terms ts, by p_k = a_k p_(k-1) + p_(k-2)
fn conv_terms(ts) = {
  var p0 = 1
  var q0 = 0
  var p1 = ts[1]
  var q1 = 1
  var out = [ts[1]]
  for i in range(2, length(ts)) {
    let p2 = expand(ts[i]*p1 + p0)
    let q2 = expand(ts[i]*q1 + q0)
    p0 = p1
    q0 = q1
    p1 = p2
    q1 = q2
    out = append(out, p1/q1)
  }
  out
}
# convergents(x), convergents(x, k): the convergents of the continued fraction of x (a list: of the continued
# fraction with these terms); a periodic list [a0, ..., [b1, ..., bk]] gives the convergents of a0, ..., b(k-1) and
# then the exact value of the periodic fraction, where the first period closes
rule convergents(ts_) := {
  let per = last(ts)
  let head = join(most(ts), most(per))
  append(if length(head) > 0 then conv_terms(head) else [], from_continued_fraction(ts))
} when is_list(ts) and length(ts) > 0 and is_list(last(ts)) and length(last(ts)) > 0
rule convergents(ts_) := conv_terms(ts) when is_list(ts) and length(ts) > 0 and not is_list(last(ts))
rule convergents(x_) := conv_terms(continued_fraction(x)) when is_rational(x) or (is_inexact(x) and is_real(x))
rule convergents(x_, k_) := conv_terms(continued_fraction(rewrite(x, golden_ratio -> (1 + sqrt(5))/2), k)) when is_integer(k) and k >= 1 and not is_list(x)

# --- mantissa and exponent, digits of numbers, expansions ---

# mx_cmp(a, b): the sign of a - b for a closed numeric pair (exact when both are rational)
fn mx_cmp(a, b) = if is_rational(a) and is_rational(b) then sign(a - b) else if is_inexact(a) or is_inexact(b) then sign(a - b) else sign(n(a - b, 40))

# mantissa_exponent(x), mantissa_exponent(x, b): [m, e] with x = m b^e and 1/b <= |m| < 1 (b = 10 by default; zero
# gives [0, 0]); exact for exact x, so the mantissa of 123451 is 123451/1000000
rule mantissa_exponent(xs_) := map(mantissa_exponent, xs) when is_list(xs)
rule mantissa_exponent(x_) := mantissa_exponent(x, 10) when is_numeric(x) and not is_list(x)
rule mantissa_exponent(x_, b_) := {
  if x == 0 then [0, 0] else {
    let ax = abs(x)
    var e = floor(n(log(ax)/log(b))) + 1
    while mx_cmp(ax, b^e) >= 0 { e = e + 1 }
    while mx_cmp(ax, b^(e - 1)) < 0 { e = e - 1 }
    [if is_inexact(x) then x*b^(-e) else x/b^e, e]
  }
} when is_numeric(x) and is_numeric(b) and not is_list(x) and mx_cmp(b, 1) > 0

# number_digit(x, k), number_digit(x, k, b): the digit of |x| at position k in base b (b^k's place; negative k after
# the point); a list of positions gives a list, a list of numbers a list of those lists
rule number_digit(xs_, ks_) := map(x => number_digit(x, ks), xs) when is_list(xs)
rule number_digit(xs_, ks_, b_) := map(x => number_digit(x, ks, b), xs) when is_list(xs)
rule number_digit(x_, ks_) := number_digit(x, ks, 10) when is_list(ks)
rule number_digit(x_, k_) := number_digit(x, k, 10) when is_integer(k)
rule number_digit(x_, ks_, b_) := map(k => number_digit(x, k, b), ks) when is_list(ks)
rule number_digit(x_, k_, b_) := {
  let ax = if is_inexact(x) then rationalize(abs(x), 0) else abs(x)
  # an inexact number has ceiling(precision) significant digits, the places below are unknown
  let lowest = if is_inexact(x) and x != 0 then real_digits(abs(x), b, 1)[2] - ceiling(precision(x)*n(log(10)/log(b))) else null
  if lowest !== null and k < lowest then indeterminate else mod(floor(ax/b^k), b)
} when is_integer(k) and is_integer(b) and b > 1 and is_numeric(x)
rule number_digit(x_, k_, b_) := {
  let ax = abs(x)
  let e = rd_phi(ax, 1)[2]
  if k >= e then 0 else rd_phi(ax, e - k)[1][e - k]
} when is_integer(k) and b === golden_ratio and is_numeric(x) and not is_inexact(x) and is_real(x) and x != 0 and rd_phi(abs(x), 1) !== null

# to_radicals of sines, cosines and tangents of rational multiples of pi: cos(r pi) brought to 0 <= r <= 1/2 by
# symmetry, then the value the evaluator knows in radicals, or for an even denominator the half-angle formula
# cos(a) = sqrt((1 + cos(2 a))/2) (a in [0, pi/2], so the root is nonnegative) down to such a value; otherwise
# with roots of unity, cos(r pi) = ((-1)^r + (-1)^(-r))/2 and tan(r pi) = -i (w - 1)/(w + 1) with w = (-1)^(2 r)
fn trad_cosn(r) = {
  let s = mod(r, 2)
  if s > 1 then trad_cosn(2 - s)
  else if s > 1/2 then {
    let c = trad_cosn(1 - s)
    if c === null then null else -c
  }
  else {
    let c = cos(s*pi)
    if free_of(c, cos) and free_of(c, sin) then c
    else if mod(denominator(s), 2) == 0 then {
      let c2 = trad_cosn(2*s)
      if c2 === null then null else sqrt((1 + c2)/2)
    }
    else null
  }
}
fn trad_cos(r) = {
  let c = trad_cosn(r)
  if c === null then ((-1)^r + (-1)^(-r))/2 else c
}
fn trad_sin(r) = {
  let c = trad_cosn(1/2 - r)
  if c === null then ((-1)^r - (-1)^(-r))/(2*im) else c
}
fn trad_tan(r) = {
  let s = trad_cosn(1/2 - r)
  let c = trad_cosn(r)
  if s === null or c === null then -im*((-1)^(2*r) - 1)/((-1)^(2*r) + 1) else s/c
}
fn trad_f(f, u) = {
  let r = u/pi
  if not is_rational(r) then f(u)
  else if f === sin then trad_sin(r) else if f === cos then trad_cos(r) else if f === tan then trad_tan(r)
  else if f === cot then 1/trad_tan(r) else if f === sec then 1/trad_cos(r) else if f === csc then 1/trad_sin(r)
  else f(u)
}
fn trad_trig(e) = rewrite(e, [sin(u_) :> trad_f(sin, u), cos(u_) :> trad_f(cos, u), tan(u_) :> trad_f(tan, u),
  cot(u_) :> trad_f(cot, u), sec(u_) :> trad_f(sec, u), csc(u_) :> trad_f(csc, u)])

# the digits in base golden_ratio (real_digits(x, golden_ratio, n)): the greedy expansion, each step taking the
# largest power phi^k not above what is left, so the digits are 0 and 1 with no two ones adjacent (Renyi, Acta
# Math. Acad. Sci. Hungar. 8 (1957)). phi^k = F(k - 1) + F(k) phi for every integer k (Fibonacci numbers extended
# to negative indices), so what is left is x - a - b phi with rationals a and b; its sign is exact for a rational
# x (c + d sqrt(5) with rationals c, d: the sign of the larger of c^2 and 5 d^2) and otherwise read from values
# with ten guard digits at 40, 160 and 640 digits (null when none of them decides)
fn rd_phi_q(c, d) = if c^2 > 5*d^2 then sign(c) else if c^2 < 5*d^2 then sign(d) else 0
fn rd_phi_n(v) = {
  var s = null
  for p in [40, 160, 640] {
    if s === null then {
      let w = n(v, p)
      if abs(w) > 10^(10 - p) then s = sign(w)
    }
  }
  s
}
fn rd_phi_sign(x, a, b) = if is_rational(x) then rd_phi_q(x - a - b/2, -b/2) else rd_phi_n(x - a - b*golden_ratio)
fn rd_phi(x, len) = {
  var e = floor(n(log(x)/log(golden_ratio))) + 1
  var ok = true
  # phi^(e - 1) <= x < phi^e
  var up = rd_phi_sign(x, fibonacci(e - 1), fibonacci(e))
  while ok and up !== null and up >= 0 {
    e = e + 1
    up = rd_phi_sign(x, fibonacci(e - 1), fibonacci(e))
  }
  var down = rd_phi_sign(x, fibonacci(e - 2), fibonacci(e - 1))
  while ok and down !== null and down < 0 {
    e = e - 1
    down = rd_phi_sign(x, fibonacci(e - 2), fibonacci(e - 1))
  }
  if up === null or down === null then ok = false
  var a = 0
  var b = 0
  var ds = []
  for k in range(e - 1, e - len, -1) {
    if ok then {
      let a1 = a + fibonacci(k - 1)
      let b1 = b + fibonacci(k)
      let s = rd_phi_sign(x, a1, b1)
      if s === null then ok = false
      else if s >= 0 then {
        a = a1
        b = b1
        ds = append(ds, 1)
      } else ds = append(ds, 0)
    }
  }
  if ok then [ds, e] else null
}

# number_expand(x), (x, b), (x, b, len): the digits of x in base b times their place values, 157 as [100, 50, 7]; a
# fraction stays in the last term (the units place), len terms keep the lower digits in the last one; complex
# numbers expand both parts
fn expand_real_old(x, b: Int, len) = {
  let ax = abs(x)
  let ip = floor(ax)
  let ds = if ip == 0 then [0] else integer_digits(ip, b)
  let nd = length(ds)
  let m = if len === null then nd else min(len, nd)
  var out = map(i => ds[i]*b^(nd - i), range(m))
  if m < nd or ax != ip then out = append(most(out), ax - total(most(out))) else out = out
  map(t => sign(x)*t, out)
}
# the place of the leading digit of a nonzero real: b^top <= |x| < b^(top + 1)
fn ne_top(ax, b) = real_digits(ax, b, 1)[2] - 1
# n terms of |x|: its digits at the places top, top - 1, ... times their place values, then the rest in the last term
# (an inexact number is first rounded to its n - 1 digits)
fn ne_terms(ax, b: Int, top, n) = {
  let q = b^(top - n + 2)
  let ar = if is_inexact(ax) then round(rationalize(ax, 0)/q)*q else ax
  let ds = map(j => mod(floor(ar/b^(top - j + 1)), b)*b^(top - j + 1), range(n - 1))
  append(ds, ax - total(ds))
}
# the number of digits of a terminating |x| in base b, or none
fn ne_exact_digits(ax, b: Int, top) = {
  var d = denominator(ax)
  var k = 0
  while d != 1 and k < 10000 { let g = gcd(d, b); if g == 1 then k = 10000 else { d = d/g; k = k + 1 } }
  if d == 1 then top + 1 + max(0, ne_scale(ax, b)) else none
}
fn ne_scale(ax, b: Int) = { var k = 0; var v = ax; while v != floor(v) { v = v*b; k = k + 1 }; k }
fn expand_real(x, b: Int, len) = expand_parts([x], b, len)[1]
# the expansion of several real parts over common places
fn expand_parts(xs, b: Int, len) = {
  let axs = map(abs, xs)
  let nz = select(axs, a => a != 0)
  let inexact = some(xs, is_inexact)
  if length(nz) == 0 then map(x => [x], xs) else {
    let top = max(map(a => ne_top(a, b), nz))
    let n = if len !== null then len
      else if inexact then ceiling(min(map(precision, select(xs, is_inexact)))*n(log(10)/log(b)))
      else {
        let ds = map(a => if a == 0 then 1 else ne_exact_digits(a, b, top), axs)
        if some(ds, d => d === none) then none else max(ds)
      }
    if n === none then map(x => expand_real_old(x, b, null), xs)
    else map(i => map(t => sign(xs[i])*t, ne_terms(axs[i], b, top, max(n, 1))), range(length(xs)))
  }
}
rule number_expand(x_) := number_expand(x, 10) when is_numeric(x)
rule number_expand(x_, b_) := number_expand(x, b, null) when is_numeric(x)
rule number_expand(x_, b_, len_) := {
  if is_real(x) then expand_real(x, b, len) else {
    let r = expand_parts([re(x), im_part(x)], b, len)
    map(i => r[1][i] + sqrt(-1)*r[2][i], range(length(r[1])))
  }
} when is_numeric(x) and is_integer(b) and b > 1 and (len === null or (is_integer(len) and len > 0))
# a base b > 1 that is not an integer (or an inexact one): the greedy expansion of |x| in powers of b (Renyi's
# beta-expansion: the digit at place k is floor(r/b^k) of the rest r), n - 1 places from the leading one (b^top <=
# |x| < b^(top + 1)) and the rest in the last term; n is len, or the base-b digits the precision of the inexact
# numbers holds
fn ne_beta(x, b, len) = {
  let ax = abs(x)
  var top = floor(n(log(ax)/log(b)))
  while b^top > ax { top = top - 1 }
  while b^(top + 1) <= ax { top = top + 1 }
  let nn = if len !== null then len else ceiling(min(map(precision, select([x, b], is_inexact)))*n(log(10)/log(b)))
  var r = ax
  var out = []
  for j in range(nn - 1) {
    let p = b^(top - j + 1)
    let d = floor(r/p)
    # an inexact base gives inexact terms (2.0 at the units place)
    out = append(out, if is_inexact(b) then n(d*p) else d*p)
    r = r - d*p
  }
  # the rest from x itself (one rounding, not the running one)
  map(t => sign(x)*t, append(out, ax - total(out)))
}
rule number_expand(x_, b_, len_) := ne_beta(x, b, len) when is_real(x) and x != 0 and is_numeric(b) and is_real(b) and b > 1 and not is_integer(b) and ((len === null and (is_inexact(x) or is_inexact(b))) or (is_integer(len) and len > 0))

# number_compose(digits, bases): the sum of digit times base, the inverse of the decomposition of number_decompose
rule number_compose(ds_, bs_) := sum(map(i => ds[i]*bs[i], range(length(ds)))) when is_list(ds) and is_list(bs) and length(ds) == length(bs)
# fewer digits than bases: the digits are the last places (the smallest bases)
rule number_compose(ds_, bs_) := number_compose(ds, take(bs, -length(ds))) when is_list(ds) and is_list(bs) and length(ds) >= 1 and length(ds) < length(bs)

# --- de Bruijn sequences, group counts, Mersenne exponents ---

# de_bruijn_sequence(k, m), (alphabet, m): the lexicographically least cyclic sequence of the k^m words of length m
# over k symbols (the alphabet's, or 0..k-1); a string alphabet gives a string. FKM construction by the Lyndon words
# whose length divides m (Fredricksen, Kessler, Maiorana; Ruskey's formulation)
fn de_bruijn_indices(k: Int, m: Int) = {
  var w = [0]
  var out = []
  var go = true
  while go {
    if mod(m, length(w)) == 0 then out = join(out, w)
    let l = length(w)
    w = map(i => w[mod(i - 1, l) + 1], range(m))
    while length(w) > 0 and last(w) == k - 1 { w = most(w) }
    if length(w) == 0 then go = false else w = append(most(w), last(w) + 1)
  }
  out
}
rule de_bruijn_sequence(k_, m_) := de_bruijn_indices(k, m) when is_integer(k) and k >= 1 and is_integer(m) and m >= 1
rule de_bruijn_sequence(a_, m_) := map(i => a[i + 1], de_bruijn_indices(length(a), m)) when is_list(a) and length(a) >= 1 and is_integer(m) and m >= 1
rule de_bruijn_sequence(s_, m_) := string_join(map(i => characters(s)[i + 1], de_bruijn_indices(string_length(s), m))) when is_string(s) and string_length(s) >= 1 and is_integer(m) and m >= 1

# the exponents of the Mersenne primes found so far (2^p - 1 for p in the list; the 52nd is 136279841)
combinat_mersenne_exponents := [2, 3, 5, 7, 13, 17, 19, 31, 61, 89, 107, 127, 521, 607, 1279, 2203, 2281, 3217, 4253, 4423, 9689, 9941, 11213, 19937, 21701, 23209, 44497, 86243, 110503, 132049, 216091, 756839, 859433, 1257787, 1398269, 2976221, 3021377, 6972593, 13466917, 20996011, 24036583, 25964951, 30402457, 32582657, 37156667, 42643801, 43112609, 57885161, 74207281, 77232917, 82589933, 136279841]
# mersenne_prime_exponent(k): the k-th known Mersenne prime exponent, k = 1 to 52; is_mersenne_prime_exponent(p):
# whether p is one of the known exponents; lists thread
rule mersenne_prime_exponent(ks_) := map(mersenne_prime_exponent, ks) when is_list(ks)
rule mersenne_prime_exponent(k_) := combinat_mersenne_exponents[k] when is_integer(k) and k >= 1 and k <= 52
rule is_mersenne_prime_exponent(ps_) := map(is_mersenne_prime_exponent, ps) when is_list(ps)
rule is_mersenne_prime_exponent(p_) := if is_integer(p) then member_of(combinat_mersenne_exponents, p) else false

# finite_abelian_group_count(k): the number of abelian groups of order k, the product of partitions_p(e) over the
# prime powers p^e exactly dividing k
rule finite_abelian_group_count(ks_) := map(finite_abelian_group_count, ks) when is_list(ks)
rule finite_abelian_group_count(k_) := product(map(f => partitions_p(f[2]), factor_integer(k))) when is_integer(k) and k >= 1

# finite_group_count(k): the number of groups of order k up to isomorphism: from a table for k up to 64, and by
# Hoelder's formula for squarefree k (the sum over m | k of the products over primes p | m of (p^c - 1)/(p - 1),
# c the number of primes q | k/m with q = 1 mod p); other orders stay unevaluated
combinat_group_counts := [1, 1, 1, 2, 1, 2, 1, 5, 2, 2, 1, 5, 1, 2, 1, 14, 1, 5, 1, 5, 2, 2, 1, 15, 2, 2, 5, 4, 1, 4, 1, 51, 1, 2, 1, 14, 1, 2, 2, 14, 1, 6, 1, 4, 2, 2, 1, 52, 2, 5, 1, 5, 1, 15, 2, 13, 2, 2, 1, 13, 1, 2, 4, 267]
fn holder_count(k: Int) = {
  let ps = map(f => f[1], factor_integer(k))
  sum(map(m => {
    let mp = select(ps, p => mod(m, p) == 0)
    let rst = select(ps, p => mod(m, p) != 0)
    product(map(p => (p^count_if(rst, q => mod(q, p) == 1) - 1)/(p - 1), mp))
  }, divisors(k)))
}
rule finite_group_count(ks_) := map(finite_group_count, ks) when is_list(ks)
rule finite_group_count(k_) := combinat_group_counts[k] when is_integer(k) and k >= 1 and k <= 64
rule finite_group_count(k_) := holder_count(k) when is_integer(k) and k > 64 and is_square_free(k)
# a prime power p^e with e <= 4: 1, 2, 5 and (p odd, as every p^4 above 64 is) 15 groups (Hoelder 1893 for p^3,
# Burnside, Theory of Groups of Finite Order, 1897, for p^4)
rule finite_group_count(k_) := [1, 2, 5, 15][factor_integer(k)[1][2]] when is_integer(k) and k > 64 and length(factor_integer(k)) == 1 and factor_integer(k)[1][2] <= 4

# --- representations of integers ---

# frobenius_solve(coins, k): the lists of non-negative integers x with coins.x = k, in increasing lexicographic
# order; frobenius_solve(coins, k, m): at most m of them
fn frobenius_list(cs, k: Int) = {
  if length(cs) == 1 then (if mod(k, cs[1]) == 0 then [[quotient(k, cs[1])]] else [])
  else flat_map(x => map(r => join([x], r), frobenius_list(rest(cs), k - x*cs[1])), range(0, quotient(k, cs[1])))
}
rule frobenius_solve(cs_, k_) := frobenius_list(cs, k) when is_list(cs) and length(cs) > 0 and every(cs, c => is_integer(c) and c > 0) and is_integer(k) and k >= 0
rule frobenius_solve(cs_, k_, m_) := take(frobenius_list(cs, k), min(m, length(frobenius_list(cs, k)))) when is_list(cs) and length(cs) > 0 and every(cs, c => is_integer(c) and c > 0) and is_integer(k) and k >= 0 and is_integer(m) and m >= 0

# frobenius_number(coins): the largest integer that is not a non-negative combination of the positive integers
# coins (inf when their gcd exceeds 1), by shortest paths over the residues modulo the smallest coin
rule frobenius_number(cs_) := {
  if apply(gcd, cs) > 1 then inf else {
    let a = min(cs)
    var dist = join([0], constant_array(10^100, a - 1))
    var changed = true
    while changed {
      changed = false
      for r in range(0, a - 1) {
        for c in cs {
          let nx = mod(r + c, a)
          if dist[r + 1] + c < dist[nx + 1] then {
            dist[nx + 1] = dist[r + 1] + c
            changed = true
          }
        }
      }
    }
    max(dist) - a
  }
} when is_list(cs) and length(cs) > 0 and every(cs, c => is_integer(c) and c > 0)

# --- sums of squares and of powers ---

# sq_chi(m): the character modulo 4 (1 for m = 1 mod 4, -1 for m = 3 mod 4, else 0)
fn sq_chi(m: Int) = if mod(m, 4) == 1 then 1 else if mod(m, 4) == 3 then -1 else 0

# squares_r(d, k): the number of ways to write the integer k >= 0 as a sum of d squares of integers (order and signs
# count). d = 2, 4, 6, 8 by the classical divisor-sum formulas (Jacobi, Eisenstein, Liouville), the other d by
# convolving the one-square counts
fn squares_convolve(d: Int, k: Int) = {
  var one = constant_array(0, k + 1)
  one[1] = 1
  var j = 1
  while j*j <= k {
    one[j*j + 1] = 2
    j = j + 1
  }
  var cur = one
  for step in range(d - 1) {
    var nxt = constant_array(0, k + 1)
    for t in range(0, k) {
      if one[t + 1] != 0 then {
        for u in range(0, k - t) {
          nxt[t + u + 1] = nxt[t + u + 1] + one[t + 1]*cur[u + 1]
        }
      }
    }
    cur = nxt
  }
  cur[k + 1]
}
rule squares_r(d_, k_) := map(j => squares_r(d, j), k) when is_list(k)
rule squares_r(ds_, k_) := map(j => squares_r(j, k), ds) when is_list(ds) and not is_list(k)
rule squares_r(0, k_) := { if k == 0 then 1 else 0 } when is_integer(k) and k >= 0
rule squares_r(d_, 0) := 1 when is_integer(d) and d >= 0
rule squares_r(2, k_) := 4*sum(map(m => sq_chi(m), divisors(k))) when is_integer(k) and k >= 1
rule squares_r(4, k_) := 8*sum(select(divisors(k), m => mod(m, 4) != 0)) when is_integer(k) and k >= 1
rule squares_r(6, k_) := 16*sum(map(m => sq_chi(quotient(k, m))*m^2, divisors(k))) - 4*sum(map(m => sq_chi(m)*m^2, divisors(k))) when is_integer(k) and k >= 1
rule squares_r(8, k_) := 16*sum(map(m => (-1)^(k + m)*m^3, divisors(k))) when is_integer(k) and k >= 1
rule squares_r(d_, k_) := squares_convolve(d, k) when is_integer(d) and is_integer(k) and k >= 1 and d >= 1 and d != 2 and d != 4 and d != 6 and d != 8 and k <= 3000

# pw_root(m, p): the integer part of the p-th root of m >= 0, exactly
fn pw_root(m: Int, p: Int) = {
  var r = floor(n(m^(1/p), 30))
  if m > 10^15 then r = if p == 2 then floor(sqrt(m)) else r
  while r^p > m { r = r - 1 }
  while (r + 1)^p <= m { r = r + 1 }
  r
}

# the representations of m as a sum of k p-th powers x_1 <= ... <= x_k with x_1 >= lo, in lexicographic order
fn pw_reps(m: Int, k: Int, p: Int, lo: Int) = {
  if k == 1 then {
    let r = pw_root(m, p)
    if r^p == m and r >= lo then [[r]] else []
  } else {
    var out = []
    var x = lo
    while k*x^p <= m {
      for t in pw_reps(m - x^p, k - 1, p, x) {
        out = append(out, join([x], t))
      }
      x = x + 1
    }
    out
  }
}

# gauss_mul(a, b): the product of two Gaussian integers given as [re, im]
fn gauss_mul(a, b) = [a[1]*b[1] - a[2]*b[2], a[1]*b[2] + a[2]*b[1]]

# the Gaussian integer [a, b] with a^2 + b^2 = p for a prime p = 1 mod 4 (Hermite-Serret)
fn gauss_prime(p: Int) = {
  var c = 2
  var t = power_mod(c, quotient(p - 1, 4), p)
  while mod(t*t, p) != p - 1 {
    c = c + 1
    t = power_mod(c, quotient(p - 1, 4), p)
  }
  var a = p
  var b = t
  while b*b > p {
    let r = mod(a, b)
    a = b
    b = r
  }
  [b, pw_root(p - b*b, 2)]
}

# the representations of m as a sum of two squares x <= y, from the factorisation over the Gaussian integers
fn two_squares(m: Int) = {
  var items = [[1, 0]]
  var ok = true
  for f in factor_integer(m) {
    let p = f[1]
    let e = f[2]
    if p == 2 then {
      let shift = if mod(e, 2) == 0 then [2^quotient(e, 2), 0] else [2^quotient(e, 2), 2^quotient(e, 2)]
      items = map(g => gauss_mul(g, shift), items)
    } else if mod(p, 4) == 3 then {
      if mod(e, 2) == 1 then ok = false else items = map(g => gauss_mul(g, [p^quotient(e, 2), 0]), items)
    } else {
      let pi0 = gauss_prime(p)
      let cj = [pi0[1], -pi0[2]]
      var pows = []
      for j in range(0, e) {
        var v = [1, 0]
        for u in range(j) { v = gauss_mul(v, pi0) }
        for u in range(e - j) { v = gauss_mul(v, cj) }
        pows = append(pows, v)
      }
      items = flat_map(g => map(v => gauss_mul(g, v), pows), items)
    }
  }
  if not ok then [] else sort(unique(map(g => sort([abs(g[1]), abs(g[2])]), items)))
}

# powers_representations(m, k, p): the ways to write the integer m >= 0 as a sum of k p-th powers of non-negative
# integers, as increasing lists, in lexicographic order; for two squares of a large m by the Gaussian factorisation
# the representations of m as a sum of two cubes 0 <= a <= b: a^3 + b^3 = s (s^2 - 3 a b) for s = a + b, so s divides m
# and lies between the cube roots of m and 4 m; then a b = (s^2 - m/s)/3 and a, b are the roots of t^2 - s t + a b
fn two_cubes(m: Int) = {
  var out = []
  let r0 = pw_root(m, 3)
  if r0^3 == m then out = [[0, r0]]
  let hi = pw_root(4*m, 3) + 1
  var pairs = []
  for s in select(divisors(m), d => d >= r0 and d <= hi) {
    let t = s^2 - quotient(m, s)
    if t > 0 and mod(t, 3) == 0 then {
      let d = s^2 - 4*quotient(t, 3)
      if d >= 0 then {
        let q = pw_root(d, 2)
        if q^2 == d and mod(s + q, 2) == 0 and s - q >= 2 then pairs = append(pairs, [quotient(s - q, 2), quotient(s + q, 2)])
      }
    }
  }
  join(out, sort(pairs))
}
rule powers_representations(m_, k_, p_) := {
  if k == 2 and p == 2 and m > 10^7 then two_squares(m) else if k == 2 and p == 3 and m > 10^6 then two_cubes(m) else pw_reps(m, k, p, 0)
} when is_integer(m) and m >= 0 and is_integer(k) and k >= 1 and is_integer(p) and p >= 1

# --- continued fraction K ---

# cfk_value(fs, gs): fs[1]/(gs[1] + fs[2]/(gs[2] + ... + fs[m]/gs[m]))
fn cfk_value(fs, gs) = {
  var t = last(gs)
  for i in range(length(gs) - 1, 1, -1) {
    t = gs[i] + fs[i + 1]/t
  }
  fs[1]/t
}
fn cfk_spec(sp) = if length(sp) == 2 then [sp[1], 1, sp[2]] else sp
fn cfk_terms(e, sp) = map(j => rewrite(e, sp[1] -> j), range(sp[2], sp[3]))
# continued_fraction_k(f, g, [i, imin, imax]): the finite continued fraction f(imin)/(g(imin) + f(imin + 1)/(g(imin + 1)
# + ...)) up to imax; continued_fraction_k(f, [i, imin, imax]): the same with every numerator 1; [i, imax] means
# [i, 1, imax]
# an infinite continued fraction with constant numerator f and denominator g: the limit of the convergents is the
# root of K^2 + g K - f = 0 of smaller modulus (the ratio of the minimal solution of the recurrence; equal moduli
# do not converge); other infinite fractions are not evaluated
fn cfk_fix(f, g) = {
  let d = sqrt(g^2 + 4*f)
  let r1 = simplify((d - g)/2)
  let r2 = simplify((-d - g)/2)
  let a1 = n(abs(r1), 30)
  let a2 = n(abs(r2), 30)
  if a1 < a2 then r1 else if a2 < a1 then r2 else failure(divergent)
}
fn cfk_inf(f, g, i) = if free_of(f, i) and free_of(g, i) and is_numeric(f) and is_numeric(g) then cfk_fix(f, g) else failure(infinite_continued_fraction)
fn cfk_gen_opt(o) = not is_atom(o) and head(o) === options and length(o) == 1 and o[1][1] === generate_conditions and o[1][2] === true
fn continued_fraction_k(held f, held g, held sp) = {
  let o = quote(sp)[1]
  if cfk_gen_opt(o) then {
    let sg = unquote(quote(g))
    if is_list(sg) and last(cfk_spec(sg)) === inf and free_of(unquote(quote(f)), cfk_spec(sg)[1]) then cfk_conditions(unquote(quote(f)), cfk_spec(sg)[1]) else failure(argument, continued_fraction_k)
  } else {
    let s = cfk_spec(o)
    if s[3] === inf then cfk_inf(unquote(quote(f)), unquote(quote(g)), s[1])
    else cfk_value(cfk_terms(unquote(quote(f)), s), cfk_terms(unquote(quote(g)), s))
  }
}
# generate_conditions: true with a symbolic constant denominator g: the limit 2/(g + sqrt(g^2 + 4)) of K(1/g) with
# the condition that the two roots of z^2 + g z - 1 differ in modulus (|g - d| < |g + d|, d = sqrt(g^2 + 4)), under
# which the convergents converge (Lorentzen and Waadeland, Continued Fractions, 1.1 and 4.2)
fn cfk_conditions(g, i) = {
  let d = sqrt(g^2 + 4)
  if is_numeric(g) then cfk_inf(1, g, i) else conditional_expression(2/(g + d), abs(g - d) - abs(g + d) < 0)
}
fn continued_fraction_k(held g, held sp) = {
  let s = cfk_spec(quote(sp)[1])
  if s[3] === inf then cfk_inf(1, unquote(quote(g)), s[1])
  else {
    let gs = cfk_terms(unquote(quote(g)), s)
    cfk_value(constant_array(1, length(gs)), gs)
  }
}

# --- Clebsch-Gordan coefficients and 3j, 6j symbols, Wigner functions ---

# the angular momentum helpers: am_int(x) holds when x is a non-negative integer, am_ok(x) when 2x is an integer
fn am_int(x) = is_integer(x) and x >= 0
fn am_hint(x) = is_integer(2*x)
fn am_fact(x) = if is_integer(x) and x >= 0 then factorial(x) else null
# am_tri(a, b, c): whether a, b, c satisfy the triangle condition with integer perimeter a + b + c
fn am_tri(a, b, c) = am_int(a + b - c) and am_int(a - b + c) and am_int(-a + b + c)
fn am_delta(a, b, c) = sqrt(factorial(a + b - c)*factorial(a - b + c)*factorial(-a + b + c)/factorial(a + b + c + 1))

# clebsch_gordan([j1, m1], [j2, m2], [j, m]): the Clebsch-Gordan coefficient of j1, j2 coupled to j, by Racah's
# sum; zero outside the selection rules; exact (square roots of rationals)
fn cg_value(j1, m1, j2, m2, j, m) = {
  let lo = max(0, j2 - j - m1, j1 - j + m2)
  let hi = min(j1 + j2 - j, j1 - m1, j2 + m2)
  let s = sum(map(k => (-1)^k/(factorial(k)*factorial(j1 + j2 - j - k)*factorial(j1 - m1 - k)*factorial(j2 + m2 - k)*factorial(j - j2 + m1 + k)*factorial(j - j1 - m2 + k)), range(lo, hi)))
  sqrt((2*j + 1)*factorial(j + j1 - j2)*factorial(j - j1 + j2)*factorial(j1 + j2 - j)/factorial(j1 + j2 + j + 1))*sqrt(factorial(j + m)*factorial(j - m)*factorial(j1 - m1)*factorial(j1 + m1)*factorial(j2 - m2)*factorial(j2 + m2))*s
}
fn am_ready(j1, m1, j2, m2, j, m) = is_numeric(j1) and is_numeric(m1) and is_numeric(j2) and is_numeric(m2) and is_numeric(j) and is_numeric(m) and is_rational(j1) and is_rational(m1) and is_rational(j2) and is_rational(m2) and is_rational(j) and is_rational(m)
fn am_valid(j1, m1, j2, m2, j, m) = am_ready(j1, m1, j2, m2, j, m) and am_hint(j1) and am_hint(j2) and am_hint(j) and am_hint(m1) and am_hint(m2) and am_hint(m)
fn am_zero(j1, m1, j2, m2, j, m) = not (m == m1 + m2 and am_tri(j1, j2, j) and am_int(j1 - m1) and am_int(j1 + m1) and am_int(j2 - m2) and am_int(j2 + m2) and am_int(j - m) and am_int(j + m))
rule clebsch_gordan([j1_, m1_], [j2_, m2_], [j_, m_]) := { if am_zero(j1, m1, j2, m2, j, m) then 0 else cg_value(j1, m1, j2, m2, j, m) } when am_valid(j1, m1, j2, m2, j, m)
# six independent symbols: the coefficient written by its 3j symbol, (-1)^(j1 - j2 + m) sqrt(2 j + 1) times
# three_j_symbol([j1, m1], [j2, m2], [j, -m]) (DLMF 34.1.1), the form the symbols are tabulated in
fn am_syms(j1, m1, j2, m2, j, m) = is_symbol(j1) and is_symbol(m1) and is_symbol(j2) and is_symbol(m2) and is_symbol(j) and is_symbol(m)
rule clebsch_gordan([j1_, m1_], [j2_, m2_], [j_, m_]) := (-1)^(j1 - j2 + m)*sqrt(2*j + 1)*three_j_symbol([j1, m1], [j2, m2], [j, -m]) when am_syms(j1, m1, j2, m2, j, m)

# three_j_symbol([j1, m1], [j2, m2], [j3, m3]): Wigner's 3j symbol, (-1)^(j1 - j2 - m3)/sqrt(2 j3 + 1) times the
# Clebsch-Gordan coefficient of j1, j2 to j3 with -m3
rule three_j_symbol([j1_, m1_], [j2_, m2_], [j3_, m3_]) := { if am_zero(j1, m1, j2, m2, j3, -m3) then 0 else (-1)^(j1 - j2 - m3)/sqrt(2*j3 + 1)*cg_value(j1, m1, j2, m2, j3, -m3) } when am_valid(j1, m1, j2, m2, j3, -m3)

# six_j_symbol([j1, j2, j3], [j4, j5, j6]): Wigner's 6j symbol by Racah's formula; zero unless the four triples
# (j1 j2 j3), (j1 j5 j6), (j4 j2 j6), (j4 j5 j3) satisfy the triangle conditions
rule six_j_symbol([j1_, j2_, j3_], [j4_, j5_, j6_]) := {
  if not (am_tri(j1, j2, j3) and am_tri(j1, j5, j6) and am_tri(j4, j2, j6) and am_tri(j4, j5, j3)) then 0 else {
    let lo = max(j1 + j2 + j3, j1 + j5 + j6, j4 + j2 + j6, j4 + j5 + j3)
    let hi = min(j1 + j2 + j4 + j5, j2 + j3 + j5 + j6, j3 + j1 + j6 + j4)
    am_delta(j1, j2, j3)*am_delta(j1, j5, j6)*am_delta(j4, j2, j6)*am_delta(j4, j5, j3)*sum(map(t => (-1)^t*factorial(t + 1)/(factorial(t - j1 - j2 - j3)*factorial(t - j1 - j5 - j6)*factorial(t - j4 - j2 - j6)*factorial(t - j4 - j5 - j3)*factorial(j1 + j2 + j4 + j5 - t)*factorial(j2 + j3 + j5 + j6 - t)*factorial(j3 + j1 + j6 + j4 - t)), range(lo, hi)))
  }
} when is_rational(j1) and is_rational(j2) and is_rational(j3) and is_rational(j4) and is_rational(j5) and is_rational(j6) and am_hint(j1) and am_hint(j2) and am_hint(j3) and am_hint(j4) and am_hint(j5) and am_hint(j6)

# a numeric argument that is not an integer or half-integer: no triple of the symbol can couple (each j is half an
# integer by the definition of the angular momenta), so the symbol is 0
fn am_off(x) = is_numeric(x) and not is_integer(2*x)
rule six_j_symbol([j1_, j2_, j3_], [j4_, j5_, j6_]) := 0 when am_off(j1) or am_off(j2) or am_off(j3) or am_off(j4) or am_off(j5) or am_off(j6)

# Symbolic arguments (selection rules as conditions, each value sampled against the numeric rules):
# - one symbolic magnetic number with numeric momenta: the rule m = m1 + m2 forces its value, so the coefficient is
#   piecewise([[value at the forced number, symbol == forced number]], 0);
# - the stretched case j = j1 + j2, m = m1 + m2 with symbolic momenta (Varshalovich, Quantum Theory of Angular
#   Momentum, 8.5): <j1 m1 j2 m2 | J M> = sqrt((2 j1)! (2 j2)! (J + M)! (J - M)! / ((2 J)! (j1 + m1)! (j1 - m1)! (j2 + m2)!
#   (j2 - m2)!)), nonzero when j1 +- m1 and j2 +- m2 are nonnegative integers;
# - one symbolic entry of a 6j symbol: the triangle conditions bound it to a finite run of values, listed one by one.
fn am_momenta_numeric(j1, j2, j) = is_rational(j1) and is_rational(j2) and is_rational(j) and am_hint(j1) and am_hint(j2) and am_hint(j)
fn am_ms_numeric(m) = is_rational(m) and am_hint(m)
# which of the three magnetic numbers is the one symbol (0 when none or several); the others are numbers
fn am_forced_index(m1, m2, m) = {
  let sy = [is_symbol(m1) and am_ms_numeric(m2) and am_ms_numeric(m), is_symbol(m2) and am_ms_numeric(m1) and am_ms_numeric(m), is_symbol(m) and am_ms_numeric(m1) and am_ms_numeric(m2)]
  let i = select(range(3), k => sy[k])
  if length(i) == 1 then i[1] else 0
}
# the coefficient (sg = 1: Clebsch-Gordan with M = m; sg = -1: 3j symbol with M = -m) at the forced number
fn am_forced(sg, j1, m1, j2, m2, j, m) = {
  let k = am_forced_index(m1, m2, m)
  let v = if k == 1 then sg*m - m2 else if k == 2 then sg*m - m1 else sg*(m1 + m2)
  let a1 = if k == 1 then v else m1
  let a2 = if k == 2 then v else m2
  let a3 = if k == 3 then v else m
  let cg = if am_zero(j1, a1, j2, a2, j, sg*a3) then 0 else cg_value(j1, a1, j2, a2, j, sg*a3)
  let val = if sg == 1 or cg === 0 then cg else (-1)^(j1 - j2 - a3)/sqrt(2*j + 1)*cg
  if val === 0 then 0 else piecewise([[val, [m1, m2, m][k] == [a1, a2, a3][k]]], 0)
}
rule clebsch_gordan([j1_, m1_], [j2_, m2_], [j_, m_]) := am_forced(1, j1, m1, j2, m2, j, m) when am_momenta_numeric(j1, j2, j) and am_forced_index(m1, m2, m) > 0
rule three_j_symbol([j1_, m1_], [j2_, m2_], [j3_, m3_]) := am_forced(-1, j1, m1, j2, m2, j3, m3) when am_momenta_numeric(j1, j2, j3) and am_forced_index(m1, m2, m3) > 0
# the stretched case
fn am_stretch_sym(j1, m1, j2, m2, j, m) = not am_ready(j1, m1, j2, m2, j, m) and expand(j - j1 - j2) === 0 and expand(m - m1 - m2) === 0
fn am_stretch_cond(j1, m1, j2, m2) = element(j1 + m1, integers) and element(j1 - m1, integers) and element(j2 + m2, integers) and element(j2 - m2, integers) and j1 + m1 >= 0 and j1 - m1 >= 0 and j2 + m2 >= 0 and j2 - m2 >= 0
fn am_stretch_root(j1, m1, j2, m2, top) = sqrt(factorial(2*j1)*factorial(2*j2)*factorial(j1 + j2 + m1 + m2)*factorial(j1 + j2 - m1 - m2)/(factorial(top)*factorial(j1 + m1)*factorial(j1 - m1)*factorial(j2 + m2)*factorial(j2 - m2)))
rule clebsch_gordan([j1_, m1_], [j2_, m2_], [j_, m_]) := piecewise([[am_stretch_root(j1, m1, j2, m2, 2*(j1 + j2)), am_stretch_cond(j1, m1, j2, m2)]], 0) when am_stretch_sym(j1, m1, j2, m2, j, m)
rule three_j_symbol([j1_, m1_], [j2_, m2_], [j3_, m3_]) := piecewise([[(-1)^(j1 - j2 + m1 + m2)*am_stretch_root(j1, m1, j2, m2, 2*(j1 + j2) + 1), am_stretch_cond(j1, m1, j2, m2)]], 0) when am_stretch_sym(j1, m1, j2, m2, j3, -m3)
# 6j with one symbolic entry: the triples that hold it bound it to [lo, hi]; the values are those of the numeric rule
fn am6_triples(a) = [[a[1], a[2], a[3]], [a[1], a[5], a[6]], [a[4], a[2], a[6]], [a[4], a[5], a[3]]]
fn am6_ok(a) = {
  let sy = select(range(6), i => not is_numeric(a[i]))
  length(sy) == 1 and is_symbol(a[sy[1]]) and every(select(range(6), i => i != sy[1]), i => is_rational(a[i]) and am_hint(a[i]) and a[i] >= 0)
}
fn am6_value(a) = {
  let s = select(range(6), i => not is_numeric(a[i]))[1]
  let x = a[s]
  let ts = select(am6_triples(a), t => member(t, x))
  let rest = map(t => select(t, u => u !== x), ts)
  let lo = max(map(r => abs(r[1] - r[2]), rest))
  let hi = min(map(r => r[1] + r[2], rest))
  let rows = select(map(v => [six_j_symbol([if s == 1 then v else a[1], if s == 2 then v else a[2], if s == 3 then v else a[3]], [if s == 4 then v else a[4], if s == 5 then v else a[5], if s == 6 then v else a[6]]), x == v], if lo > hi then [] else range(lo, hi)), r => r[1] !== 0)
  if length(rows) == 0 then 0 else piecewise(rows, 0)
}
rule six_j_symbol([j1_, j2_, j3_], [j4_, j5_, j6_]) := am6_value([j1, j2, j3, j4, j5, j6]) when am6_ok([j1, j2, j3, j4, j5, j6])

# wigner_d([j, m1, m2], theta): the Wigner small d function d^j_(m2, m1)(theta) (Sakurai's convention, from the
# explicit sum over s of Wigner's formula); wigner_d([j, m1, m2], theta, phi): the same times exp(i m2 phi);
# wigner_d([j, m1, m2], psi, theta, phi): the Wigner D function exp(i m1 psi + i m2 phi) d^j_(m2, m1)(theta)
fn wd_small(j, mp, m, th) = {
  let lo = max(0, m - mp)
  let hi = min(j + m, j - mp)
  sqrt(factorial(j + mp)*factorial(j - mp)*factorial(j + m)*factorial(j - m))*sum(map(s => (-1)^(mp - m + s)/(factorial(j + m - s)*factorial(s)*factorial(mp - m + s)*factorial(j - mp - s))*cos(th/2)^(2*j + m - mp - 2*s)*sin(th/2)^(mp - m + 2*s), range(lo, hi)))
}
fn wd_ok(j, m1, m2) = is_rational(j) and is_rational(m1) and is_rational(m2) and am_hint(j) and am_hint(m1) and am_hint(m2) and j >= 0 and am_int(j - m1) and am_int(j + m1) and am_int(j - m2) and am_int(j + m2)
rule wigner_d([j_, m1_, m2_], th_) := wd_small(j, m2, m1, th) when wd_ok(j, m1, m2)
rule wigner_d([j_, m1_, m2_], th_, ph_) := exp(sqrt(-1)*m2*ph)*wd_small(j, m2, m1, th) when wd_ok(j, m1, m2)
rule wigner_d([j_, m1_, m2_], ps_, th_, ph_) := exp(sqrt(-1)*(m1*ps + m2*ph))*wd_small(j, m2, m1, th) when wd_ok(j, m1, m2)

# --- expressions: sides of relations, numerators and denominators, polynomial helpers ---

# apply_sides(f, r): the relation r (==, !=, <, <=, >, >=) with f applied to both sides; f is not simplified away
# (apply_sides(exp, log(x) == 2) is exp(log(x)) == exp(2) as the evaluator leaves it); lists thread
fn rel_head(r) = not is_atom(r) and length(r) == 2 and (head(r) === equal or head(r) === unequal or head(r) === less or head(r) === greater or head(r) === less_equal or head(r) === greater_equal)
rule apply_sides(f_, r_) := apply(head(r), [f(r[1]), f(r[2])]) when rel_head(r)
rule apply_sides(f_, rs_) := map(r => apply_sides(f, r), rs) when is_list(rs)
# through and, or, piecewise and conditional_expression (calc_side_map), to every side of a chain; true and false stay
rule apply_sides(f_, r_) := calc_side_map(r, q => calc_sides(q, f)) when not is_list(r) and not rel_head(r) and calc_side_arg(r)

# numerator_denominator(e): [numerator(e), denominator(e)]; a list gives the pair of each element
rule numerator_denominator(e_) := if is_list(e) then map(numerator_denominator, e) else [numerator(e), denominator(e)]

# is_rational_expression(e, x), (e, [x, y, ...]), (e): whether e is a quotient of polynomials in the variables (every
# variable of e when none is given)
fn rx_poly(e, vs) = if every(vs, v => free_of(e, v)) then true else if member(vs, e) then true else if is_atom(e) then false
  else if head(e) === add or head(e) === mul then every(map(i => rx_poly(e[i], vs), range(length(e))), x => x === true)
  else if head(e) === pow then (is_integer(e[2]) and e[2] >= 0 and rx_poly(e[1], vs))
  else false
fn rx_vars(v) = if is_list(v) then v else [v]
rule is_rational_expression(e_) := rx_poly(numerator(together(e)), variables(e, kernels: true)) and rx_poly(denominator(together(e)), variables(e, kernels: true))
rule is_rational_expression(e_, v_) := rx_poly(numerator(together(e)), rx_vars(v)) and rx_poly(denominator(together(e)), rx_vars(v))
# (e, vars, test): also every coefficient (a part free of the variables) passes test
fn rx_poly_t(e, vs, t) = if every(vs, v => free_of(e, v)) then t(e) === true else if member(vs, e) then true else if is_atom(e) then false
  else if head(e) === add or head(e) === mul then every(map(i => rx_poly_t(e[i], vs, t), range(length(e))), x => x === true)
  else if head(e) === pow then (is_integer(e[2]) and e[2] >= 0 and rx_poly_t(e[1], vs, t))
  else false
rule is_rational_expression(e_, v_, t_) := rx_poly_t(numerator(together(e)), rx_vars(v), t) and rx_poly_t(denominator(together(e)), rx_vars(v), t)

# the walkers of expand_numerator, expand_denominator and expand_all
fn ex_parts(e) = map(i => e[i], range(length(e)))
fn ex_numer(e) = if is_atom(e) then e
  else if head(e) === add then apply(add, map(ex_numer, ex_parts(e)))
  else if (head(e) === mul or head(e) === pow) and denominator(e) !== 1 then expand(numerator(e))/denominator(e)
  else apply(head(e), map(ex_numer, ex_parts(e)))
fn ex_denom(e) = if is_atom(e) then e
  else if head(e) === add then apply(add, map(ex_denom, ex_parts(e)))
  else if (head(e) === mul or head(e) === pow) and denominator(e) !== 1 then numerator(e)/expand(denominator(e))
  else apply(head(e), map(ex_denom, ex_parts(e)))
# a term of an expanded sum with its denominator expanded too (x^2/(y + z)^2 is x^2/(y^2 + 2 y z + z^2))
fn ex_den_term(t) = if is_atom(t) or not (head(t) === mul or head(t) === pow) then t else {
  let d = denominator(t)
  let de = expand(d)
  if d === 1 or de === d then t else numerator(t)/de
}
fn ex_den_terms(e) = if not is_atom(e) and head(e) === add then apply(add, map(ex_den_term, ex_parts(e))) else ex_den_term(e)
# ex_all_num(e): everything expanded but the denominators (the walk the transforms, quadrature and solvers use on
# their own terms)
fn ex_all_num(e) = if is_atom(e) then e else {
  let ps = map(ex_all_num, ex_parts(e))
  if head(e) === pow and is_integer(ps[2]) and ps[2] < 0 then expand(ps[1])^ps[2]
  else if head(e) === add or head(e) === mul or head(e) === pow then expand(apply(head(e), ps))
  else apply(head(e), ps)
}
# a compound head is expanded as well (((1 + a) (1 + b))(x) is (1 + a + b + a b)(x))
fn ex_all(e) = if is_atom(e) then e else {
  let ps = map(ex_all, ex_parts(e))
  if head(e) === pow and is_integer(ps[2]) and ps[2] < 0 then expand(ps[1]^(-ps[2]))^(-1)
  else if head(e) === add or head(e) === mul or head(e) === pow then ex_den_terms(expand(apply(head(e), ps)))
  else apply(ex_all(head(e)), ps)
}
# expand_all(e, patt): only the parts that hold patt expanded, by expand(., patt) (a part free of patt is a leaf)
fn ex_all_p(e, p) = if is_atom(e) or free_of(e, p) then e else {
  let ps = map(t => ex_all_p(t, p), ex_parts(e))
  if head(e) === add or head(e) === mul or head(e) === pow then expand(apply(head(e), ps), p)
  else apply(ex_all_p(head(e), p), ps)
}
# expand_numerator(e): the numerators of all fractions in e expanded; expand_denominator(e): the denominators;
# expand_all(e): everything expanded, inside function arguments too, numerators and denominators
rule expand_numerator(e_) := ex_numer(e)
rule expand_denominator(e_) := ex_denom(e)
rule expand_all(e_) := ex_all(e)
rule expand_all(e_, p_) := ex_all_p(e, p) when is_atom(p) or head(p) !== options

# expand(e, patt): e expanded with every part free of patt kept as it is: in the tree of sums, products and powers
# a subterm free of patt is a leaf, replaced by an opaque kernel ex_leaf(i) for the expansion and put back after
fn ex_leaves(e, p) = if is_atom(e) then []
  else if free_of(e, p) then [e]
  else if head(e) === add or head(e) === mul or head(e) === pow then flatten(map(t => ex_leaves(t, p), ex_parts(e)), 1)
  else [e]
rule expand(e_, p_) := {
  let ls = union(ex_leaves(e, p))
  let fwd = map(i => ls[i] -> ex_leaf(i), range(length(ls)))
  let back = map(i => ex_leaf(i) -> ls[i], range(length(ls)))
  rewrite(expand(rewrite(e, fwd)), back)
} when not is_list(e) and not (not is_atom(p) and head(p) === options)

# --- the modulus: m option of the expansion and fraction functions ---
# Over Z/m (m > 1, prime or not) a polynomial is expanded over the integers and its coefficients reduced to 0..m-1
# (reduction mod m is a ring map, so expanding first is expanding over Z/m; a rational coefficient needs its
# denominator invertible mod m). A fraction is its numerator and denominator reduced, then multiplied by the inverse
# of the denominator's leading coefficient (lex in the variables' canonical order) when that is a unit, so the
# denominator leads with 1.
fn md_only(o) = not is_atom(o) and head(o) === options and length(o) == 1 and o[1][1] === modulus and is_integer(o[1][2]) and o[1][2] > 1
fn md_m(o) = o[1][2]
# every rational number of e has a denominator that is a unit mod m
fn md_rats(e, m) = if is_atom(e) then (not is_rational(e) or is_integer(e) or gcd(denominator(e), m) == 1) else every(ex_parts(e), t => md_rats(t, m))
fn md_opt(e, o) = md_only(o) and md_rats(e, md_m(o))
fn md_red(p, m) = polynomial_mod(expand(p), m)
fn md_lc(d) = if is_number(d) then d else first(coefficient_rules(d, variables(d)))[2]
fn md_frac(n, d, m) = {
  let n1 = md_red(n, m)
  let d1 = md_red(d, m)
  let c = md_lc(d1)
  if is_integer(c) and c != 0 and c != 1 and gcd(c, m) == 1 then {
    let u = power_mod(c, -1, m)
    [md_red(n1*u, m), md_red(d1*u, m)]
  } else [n1, d1]
}
# a denominator that vanishes mod m (or a coefficient whose denominator is not a unit) leaves the call as it is
fn md_ints(p) = every(calc_terms(expand(p)), t => is_integer(calc_num_part(t)))
fn md_ok(e, m) = {
  let d = md_red(denominator(e), m)
  d !== 0 and md_ints(d) and md_ints(md_red(numerator(e), m))
}
fn ex_numer_m(e, m) = if is_atom(e) then e
  else if head(e) === add then apply(add, map(t => ex_numer_m(t, m), ex_parts(e)))
  else if (head(e) === mul or head(e) === pow) and denominator(e) !== 1 then md_red(numerator(e), m)/denominator(e)
  else if head(e) === mul or head(e) === pow then md_red(e, m)
  else apply(head(e), map(t => ex_numer_m(t, m), ex_parts(e)))
fn ex_denom_m(e, m) = if is_atom(e) then e
  else if head(e) === add then apply(add, map(t => ex_denom_m(t, m), ex_parts(e)))
  else if (head(e) === mul or head(e) === pow) and denominator(e) !== 1 then numerator(e)/md_red(denominator(e), m)
  else apply(head(e), map(t => ex_denom_m(t, m), ex_parts(e)))
fn ex_all_m(e, m) = if is_atom(e) then (if is_integer(e) then mod(e, m) else e) else {
  let ps = map(t => ex_all_m(t, m), ex_parts(e))
  if head(e) === pow and is_integer(e[2]) and e[2] < 0 then md_red(ps[1]^(-e[2]), m)^(-1)
  else if head(e) === add or head(e) === mul or head(e) === pow then md_red(apply(head(e), ps), m)
  else apply(head(e), ps)
}
rule expand_numerator(e_, o_) := ex_numer_m(e, md_m(o)) when md_opt(e, o)
rule expand_denominator(e_, o_) := ex_denom_m(e, md_m(o)) when md_opt(e, o)
rule expand_all(e_, o_) := ex_all_m(e, md_m(o)) when md_opt(e, o)
rule numerator(e_, o_) := md_frac(numerator(e), denominator(e), md_m(o))[1] when md_opt(e, o) and md_ok(e, md_m(o))
rule denominator(e_, o_) := md_frac(numerator(e), denominator(e), md_m(o))[2] when md_opt(e, o) and md_ok(e, md_m(o))
rule numerator_denominator(e_, o_) := map(t => numerator_denominator(t, o), e) when is_list(e) and md_only(o)
rule numerator_denominator(e_, o_) := md_frac(numerator(e), denominator(e), md_m(o)) when md_opt(e, o) and md_ok(e, md_m(o)) and not is_list(e)
rule coefficient_rules(p_, v_, o_) := coefficient_rules(md_red(p, md_m(o)), v) when md_opt(p, o) and denominator(p) === 1
rule monomial_list(p_, v_, o_) := monomial_list(md_red(p, md_m(o)), v) when md_opt(p, o) and denominator(p) === 1
# together(e, modulus: m) and cancel(e, modulus: m): the fraction over Z/m as above; for a prime m and a numerator
# and denominator in one variable their gcd over F_m is cancelled first (several variables: no gcd is taken, the
# value is the same)
fn md_uni(n, d) = {
  let vs = union(variables(n), variables(d))
  if length(vs) == 1 then vs[1] else none
}
fn md_together(e, m) = {
  let r = together(e)
  let n1 = md_red(numerator(r), m)
  let d1 = md_red(denominator(r), m)
  let x = md_uni(n1, d1)
  if x !== none and is_prime(m) and not is_number(d1) then {
    let g = polynomial_gcd(n1, d1, modulus: m)
    let f = md_frac(polynomial_quotient(n1, g, x, modulus: m), polynomial_quotient(d1, g, x, modulus: m), m)
    f[1]/f[2]
  } else {
    let f = md_frac(n1, d1, m)
    f[1]/f[2]
  }
}
# a written denominator whose coefficients are residues already (and monic) is kept as written: 1/(x (1 + x))
fn md_together_written(e, m) = {
  let r = md_together(e, m)
  let d = denominator(together(e))
  if not is_number(d) and md_red(d, m) === expand(d) and expand(denominator(r)) === expand(d) then numerator(r)/d else r
}
# det and inverse of an integer matrix modulo m: det(a) reduced; the inverse is the adjugate det(a) a^-1 times the
# inverse of det(a) modulo m, when gcd(det(a), m) = 1
fn md_int_matrix(a) = is_list(a) and length(a) > 0 and every(a, r => is_list(r) and length(r) == length(a) and every(r, is_integer))
rule det(a_, o_) := mod(det(a), md_m(o)) when md_only(o) and md_int_matrix(a)
rule inverse(a_, o_) := mod(expand(det(a)*inverse(a))*power_mod(det(a), -1, md_m(o)), md_m(o)) when md_only(o) and md_int_matrix(a) and gcd(det(a), md_m(o)) == 1
rule together(e_, o_) := md_together_written(e, md_m(o)) when md_opt(e, o) and md_ok(together(e), md_m(o))
rule cancel(e_, o_) := (if head(e) === add then apply(add, map(t => md_together_written(t, md_m(o)), ex_parts(e))) else md_together_written(e, md_m(o))) when md_opt(e, o) and md_ok(together(e), md_m(o))

# --- the trig: true option of the fraction and expansion functions ---
# The trigonometric and hyperbolic functions are read as rational functions of sin and cos (sinh and cosh):
# tan = sin/cos, sec = 1/cos, ... (tg_sc), with sums of arguments and multiple angles expanded (trig_expand) where
# the function expands or reduces fractions. The numerator and denominator of a fraction are then put in the normal
# form of the ideal (cos(u)^2 + sin(u)^2 - 1): {cos(u)^2 + sin(u)^2 - 1} is its Groebner basis for an order with
# cos(u) > sin(u), so the normal form is cos(u)^n rewritten through cos(u)^2 = 1 - sin(u)^2 down to degree <= 1 in
# cos(u); likewise cosh(u)^2 = 1 + sinh(u)^2 (Cox, Little, O'Shea, Ideals, Varieties, and Algorithms, 2.6).
fn tg_only(o) = not is_atom(o) and head(o) === options and length(o) == 1 and o[1][1] === trig and o[1][2] === true
fn tg_sc(e) = rewrite(e, [tan(u_) :> sin(u)/cos(u), cot(u_) :> cos(u)/sin(u), sec(u_) :> 1/cos(u), csc(u_) :> 1/sin(u),
  tanh(u_) :> sinh(u)/cosh(u), coth(u_) :> cosh(u)/sinh(u), sech(u_) :> 1/cosh(u), csch(u_) :> 1/sinh(u)])
fn tg_x(e) = expand(trig_expand(e))
fn tg_nf(p) = expand(rewrite(expand(p), [cos(u_)^k_ :> (if is_integer(k) and k >= 2 then cos(u)^mod(k, 2)*(1 - sin(u)^2)^quotient(k, 2) else cos(u)^k),
  cosh(u_)^k_ :> (if is_integer(k) and k >= 2 then cosh(u)^mod(k, 2)*(1 + sinh(u)^2)^quotient(k, 2) else cosh(u)^k)]))
fn tg_frac(e) = {
  let r = together(tg_sc(trig_expand(e)))
  cancel(tg_nf(numerator(r))/tg_nf(denominator(r)))
}
fn tg_numer(e) = if is_atom(e) then e
  else if head(e) === add then apply(add, map(tg_numer, ex_parts(e)))
  else if (head(e) === mul or head(e) === pow) and denominator(e) !== 1 then tg_x(numerator(e))/denominator(e)
  else apply(head(e), map(tg_numer, ex_parts(e)))
fn tg_denom(e) = if is_atom(e) then e
  else if head(e) === add then apply(add, map(tg_denom, ex_parts(e)))
  else if (head(e) === mul or head(e) === pow) and denominator(e) !== 1 then numerator(e)/tg_x(denominator(e))
  else apply(head(e), map(tg_denom, ex_parts(e)))
fn tg_all(e) = if is_atom(e) then e else {
  let ps = map(tg_all, ex_parts(e))
  if head(e) === pow and is_integer(ps[2]) and ps[2] < 0 then tg_x(ps[1])^ps[2]
  else tg_x(apply(head(e), ps))
}
rule expand(e_, o_) := tg_x(e) when tg_only(o)
rule expand_numerator(e_, o_) := tg_numer(e) when tg_only(o)
rule expand_denominator(e_, o_) := tg_denom(e) when tg_only(o)
rule expand_all(e_, o_) := tg_all(e) when tg_only(o)
rule numerator(e_, o_) := numerator(tg_sc(e)) when tg_only(o)
rule denominator(e_, o_) := denominator(tg_sc(e)) when tg_only(o)
rule numerator_denominator(e_, o_) := (if is_list(e) then map(t => numerator_denominator(t, trig: true), e) else [numerator(tg_sc(e)), denominator(tg_sc(e))]) when tg_only(o)
# factor, factor_square_free and their lists with trig: true. A polynomial in sines and cosines of linear arguments
# with rational coefficients (no constant term) is a Laurent polynomial in X_v = exp(i w_v v), w_v the gcd of the
# coefficients of the variable v in the arguments: sin(u) = (E - 1/E)/(2 i), cos(u) = (E + 1/E)/2 with E the
# monomial of u. Its numerator, real after taking out a power of i, is factored over the rationals. A factor f is
# reciprocal when prod X_v^(a_v) f(1/X) = +-f(X), a_v the sum of its least and largest degree in X_v; then
# f = prod X_v^(a_v/2) g with g a sum of exponentials exp(+-i theta) in pairs, that is of cosines or sines of the
# (half) angles theta. A factor that is not reciprocal is joined with the factor that is its reciprocal. The powers of
# the X_v left over must cancel; otherwise (or with arguments of another shape) the call is the plain factorisation.
fn tf_names() = [tf_x1, tf_x2, tf_x3, tf_x4]
fn tf_trig_ok(p) = free_of(p, tan) and free_of(p, cot) and free_of(p, sec) and free_of(p, csc) and free_of(p, sinh) and free_of(p, cosh) and free_of(p, tanh) and free_of(p, coth) and free_of(p, sech) and free_of(p, csch)
fn tf_args(p) = unique(map(t => t[1], cases([p], sin(_) | cos(_), inf)))
# the coefficient of v in the linear form u (no constant term), or failure
fn tf_lin(u, vs) = every(vs, v => is_rational(coefficient(u, v, 1))) and expand(u - fold((s, v) => s + coefficient(u, v, 1)*v, 0, vs)) === 0
fn tf_setup(p) = {
  let us = tf_args(p)
  let vs = variables(us)
  if length(us) == 0 or length(vs) == 0 or length(vs) > 4 or not every(us, u => tf_lin(u, vs)) then [] else {
    let ws = map(v => apply(gcd, select(map(u => coefficient(u, v, 1), us), c => c !== 0)), vs)
    let xs = take(tf_names(), length(vs))
    # E(u) = prod X_v^(c_v/w_v)
    let em = u => product(map(i => xs[i]^(coefficient(u, vs[i], 1)/ws[i]), range(length(vs))))
    let q = expand(rewrite(p, [sin(u_) :> (em(u) - 1/em(u))/(2*im), cos(u_) :> (em(u) + 1/em(u))/2]))
    [vs, ws, xs, together(q)]
  }
}
fn tf_low(f, x) = min(map(r => r[1][1], coefficient_rules(f, [x])))
fn tf_recip(f, xs) = expand(rewrite(f, map(x => x -> 1/x, xs))*product(map(x => x^(exponent(f, x) + tf_low(f, x)), xs)))
# the half-degree vector of a reciprocal factor and its form in sines and cosines: the terms c exp(i t) and
# c' exp(-i t) give (c + c') cos(t) + i (c - c') sin(t), with t the angle whose first variable has a positive
# coefficient
fn tf_angle(r, hs, vs, ws) = expand(fold((s, i) => s + ws[i]*(r[1][i] - hs[i])*vs[i], 0, range(length(vs))))
fn tf_orient(t, vs) = { let cs = select(map(v => coefficient(t, v, 1), vs), c => c !== 0); length(cs) > 0 and cs[1] > 0 }
fn tf_partner(ts, th) = fold((s, t) => s + (if expand(t[2] + th) === 0 then t[1] else 0), 0, ts)
fn tf_back(f, vs, ws, xs) = {
  let hs = map(x => (exponent(f, x) + tf_low(f, x))/2, xs)
  let ts = map(r => [r[2], tf_angle(r, hs, vs, ws)], coefficient_rules(f, xs))
  let c0 = fold((s, t) => s + (if t[2] === 0 then t[1] else 0), 0, ts)
  let pos = select(ts, t => t[2] !== 0 and tf_orient(t[2], vs))
  [hs, expand(c0 + fold((s, t) => s + (t[1] + tf_partner(ts, t[2]))*cos(t[2]) + im*(t[1] - tf_partner(ts, t[2]))*sin(t[2]), 0, pos))]
}
fn tf_numeric_part(t) = if is_number(t) then t else if not is_atom(t) and head(t) === mul then product(select(ex_parts(t), is_number)) else 1
# [constant, [[factor, multiplicity], ...]] or [] when the method does not apply
fn tf_factor_pairs(p, sq) = {
  let st = if tf_trig_ok(p) and not (free_of(p, sin) and free_of(p, cos)) then tf_setup(p) else []
  if length(st) == 0 then [] else {
    let vs = st[1]
    let ws = st[2]
    let xs = st[3]
    let r = st[4]
    let den = denominator(r)
    let dc = tf_numeric_part(den)
    let num0 = expand(numerator(r))
    let cs = map(t => t[2], coefficient_rules(num0, xs))
    let unit = if every(cs, c => im_part(c) === 0) then 1 else if every(cs, c => re(c) === 0) then im else 0
    if unit === 0 or not (expand(den/dc - product(map(x => x^exponent(den, x), xs))) === 0) then [] else {
      let fl = if sq then factor_square_free_list(expand(num0/unit)) else factor_list(expand(num0/unit))
      var c = unit*fl[1][1]/dc
      var mono = map(x => -exponent(den, x), xs)
      var out = []
      var todo = rest(fl)
      var ok = true
      while ok and length(todo) > 0 {
        let fe = first(todo)
        todo = rest(todo)
        let f = fe[1]
        if every(variables(f), v => member(xs, v)) and length(coefficient_rules(f, xs)) == 1 then {
          # a monomial factor
          mono = map(i => mono[i] + fe[2]*exponent(f, xs[i]), range(length(xs)))
          c = c*coefficient_rules(f, xs)[1][2]^fe[2]
        } else {
          let rc = tf_recip(f, xs)
          var g = 0
          if expand(rc - f) === 0 or expand(rc + f) === 0 then g = f else {
            let k = select(todo, h => h[2] == fe[2] and is_number(cancel(rc/h[1])))
            if length(k) > 0 then {
              g = expand(f*k[1][1])
              todo = select(todo, h => h !== k[1])
            } else ok = false
          }
          if ok then {
            let b = tf_back(g, vs, ws, xs)
            let k0 = tf_numeric_part(b[2])
            mono = map(i => mono[i] + fe[2]*b[1][i], range(length(xs)))
            c = c*k0^fe[2]
            out = append(out, [expand(b[2]/k0), fe[2]])
          }
        }
      }
      if ok and every(mono, m => m == 0) and free_of(out, exp) and free_of(c, tf_x1) then [c, out] else []
    }
  }
}
fn tf_product(pr) = pr[1]*product(map(q => q[1]^q[2], pr[2]))
fn tf_list(pr) = join([[pr[1], 1]], sort(pr[2]))
rule factor(p_, o_) := tf_product(tf_factor_pairs(p, false)) when tg_only(o) and length(tf_factor_pairs(p, false)) > 0
rule factor_square_free(p_, o_) := tf_product(tf_factor_pairs(p, true)) when tg_only(o) and length(tf_factor_pairs(p, true)) > 0
rule factor_list(p_, o_) := tf_list(tf_factor_pairs(p, false)) when tg_only(o) and length(tf_factor_pairs(p, false)) > 0
rule factor_square_free_list(p_, o_) := tf_list(tf_factor_pairs(p, true)) when tg_only(o) and length(tf_factor_pairs(p, true)) > 0

# extension: the fraction in lowest terms over the field: together, then numerator and denominator factored over it
# (the common factors cancel), the numerator expanded
# (automatic: the radicals of rationals in e)
fn ex_field(e, o) = if o[1][2] === automatic then unique(select(cases([e], pow(_, _), inf), t => is_rational(t[1]) and is_rational(t[2]) and not is_integer(t[2]))) else o[1][2]
fn ex_over(p, f) = if f === [] then factor(p) else factor(p, extension: f)
fn ex_frac(e, o) = {
  let r = together(e)
  let f = ex_field(e, o)
  expand(numerator(ex_over(numerator(r), f)/ex_over(denominator(r), f)))/denominator(ex_over(numerator(r), f)/ex_over(denominator(r), f))
}
fn ex_frac_ok(e, o) = ex_opt(o) and fsf_done(ex_over(numerator(together(e)), ex_field(e, o))) and fsf_done(ex_over(denominator(together(e)), ex_field(e, o)))
rule together(e_, o_) := ex_frac(e, o) when ex_frac_ok(e, o)
rule cancel(e_, o_) := (if head(e) === add then apply(add, map(t => ex_frac(t, o), ex_parts(e))) else ex_frac(e, o)) when ex_frac_ok(e, o)
rule together(e_, o_) := tg_frac(e) when tg_only(o)
rule cancel(e_, o_) := (if head(e) === add then apply(add, map(tg_frac, ex_parts(e))) else tg_frac(e)) when tg_only(o)
rule polynomial_quotient_remainder(p_, q_, x_, o_) := [polynomial_quotient(p, q, x, o), polynomial_remainder(p, q, x, o)] when md_only(o)
# the extended Euclidean algorithm in F_p[x] (p prime, one variable): the degree of r1 falls at every step, so at
# most degree(q) + 1 steps
fn md_univariate(p, q, x) = every(variables(p*q), v => v === x) and denominator(together(p)) === 1 and denominator(together(q)) === 1
rule polynomial_extended_gcd(p_, q_, x_, o_) := {
  let m = md_m(o)
  var r0 = md_red(p, m)
  var r1 = md_red(q, m)
  var s0 = 1
  var s1 = 0
  var t0 = 0
  var t1 = 1
  while r1 !== 0 {
    let qq = polynomial_quotient(r0, r1, x, o)
    let r2 = md_red(r0 - qq*r1, m)
    let s2 = md_red(s0 - qq*s1, m)
    let t2 = md_red(t0 - qq*t1, m)
    r0 = r1
    r1 = r2
    s0 = s1
    s1 = s2
    t0 = t1
    t1 = t2
  }
  if r0 === 0 then [0, [0, 0]] else {
    let u = power_mod(coefficient(r0, x, exponent(r0, x)), -1, m)
    [md_red(r0*u, m), [md_red(s0*u, m), md_red(t0*u, m)]]
  }
} when md_only(o) and is_prime(md_m(o)) and md_univariate(p, q, x)

# factor_square_free_list(p): [[c, 1], [f1, k1], ...], p = c f1^k1 ..., the factors square free and relatively prime,
# in order of increasing multiplicity
fn fsf_split(f) = if not is_atom(f) and head(f) === pow and is_integer(f[2]) then [f[1], f[2]] else [f, 1]
# a factor in one variable with a non-real coefficient (over the Gaussian rationals) is made monic, its leading
# coefficient going into the constant
fn fsf_monic(fe) = {
  let vs = variables(fe[1])
  if length(vs) == 1 and some(coefficient_list(fe[1], vs[1]), t => is_number(t) and not (im_part(t) === 0)) then {
    let lc = coefficient(fe[1], vs[1], exponent(fe[1], vs[1]))
    [lc^fe[2], [expand(fe[1]/lc), fe[2]]]
  } else [1, fe]
}
rule factor_square_free_list(p_) := fsf_list_of(factor_square_free(p), p)
# modulus: p (a prime, one variable): the factors of factor_square_free over F_p (no answer when it has none)
rule factor_square_free_list(p_, o_) := fsf_list_of(factor_square_free(p, o), p) when md_opt(p, o) and is_prime(md_m(o)) and fsf_done(factor_square_free(p, o))
# (the factors by degree, then in canonical order)
rule factor_list(p_, o_) := {
  let l = fsf_list_of(factor(p, o), p)
  let vs = variables(p)
  join([l[1]], sort_by(rest(l), q => [if length(vs) == 1 then exponent(q[1], vs[1]) else 0, q[1], q[2]]))
} when md_opt(p, o) and is_prime(md_m(o)) and fsf_done(factor(p, o))
# gaussian_integers: true: the factors of factor over the Gaussian rationals (a polynomial, one variable)
rule factor_list(p_, o_) := {
  let f = factor(p, o)
  let ps = map(fsf_split, if not is_atom(f) and head(f) === mul then apply(list, f) else [f])
  let cs = select(ps, q => is_number(q[1]))
  # each factor with a non-real coefficient made monic, its leading coefficient going into the constant
  let others = map(fsf_monic, select(ps, q => not is_number(q[1])))
  join([[expand(product(map(q => q[1]^q[2], cs))*product(map(first, others))), 1]], sort(map(last, others)))
} when gi_opt(o) and denominator(together(p)) === 1 and length(variables(p)) == 1 and fsf_done(factor(p, o))
# extension: an algebraic number, a list of them, or automatic (the algebraic numbers of p): the factors of factor
# over that field (a polynomial), in the order of factor_list
fn ex_alg(e) = e === automatic or (is_list(e) and length(e) > 0 and every(e, is_numeric)) or (not is_list(e) and is_numeric(e))
fn ex_opt(o) = not is_atom(o) and head(o) === options and length(o) == 1 and o[1][1] === extension and ex_alg(o[1][2])
fn ex_list(f, p) = { let l = fsf_list_of(f, p); join([l[1]], sort(rest(l))) }
rule factor_list(p_, o_) := ex_list(factor(p, o), p) when ex_opt(o) and denominator(together(p)) === 1 and fsf_done(factor(p, o))
rule factor_square_free_list(p_, o_) := ex_list(factor_square_free(p, o), p) when ex_opt(o) and denominator(together(p)) === 1 and fsf_done(factor_square_free(p, o))
# extension: a finite field F_(p^k): the factors of factor over it, the unit constant an element of the field, the
# factors by degree and then by their coefficients from the constant up
fn fe_opt(o) = not is_atom(o) and head(o) === options and length(o) == 1 and o[1][1] === extension and not is_atom(o[1][2]) and head(o[1][2]) === finite_field
fn fe_list(f, o) = {
  let l = fsf_list_of(f, 0)
  let one = finite_field_element(o[1][2], [1])
  join([[if is_number(l[1][1]) then l[1][1]*one else l[1][1], 1]], rest(l))
}
rule factor_list(p_, o_) := fe_list(factor(p, o), o) when fe_opt(o) and fsf_done(factor(p, o))
rule factor_square_free_list(p_, o_) := fe_list(factor_square_free(p, o), o) when fe_opt(o) and fsf_done(factor_square_free(p, o))
fn fsf_done(f) =is_atom(f) or not (head(f) === factor or head(f) === factor_square_free or head(f) === failure)
fn fsf_list_of(f, p) = {
  let ps = if not is_atom(f) and head(f) === mul then map(i => f[i], range(length(f))) else [f]
  let consts = select(ps, fsf_constant)
  let others = map(fe => fsf_monic(fsf_split(fe)), select(ps, q => not fsf_constant(q)))
  let c = (if length(consts) == 0 then 1 else product(consts))*product(map(first, others))
  join([[if is_number(c) then c*fsf_field_one(p) else c, 1]], sort_by(map(last, others), q => q[2]))
}
# over a finite field the constant is a field element
fn fsf_constant(q) = is_number(q) or (not is_atom(q) and head(q) === finite_field_element)
fn fsf_field_one(p) = {
  let es = cases([p], finite_field_element(_, _), inf)
  if length(es) == 0 then 1 else es[1]/es[1]
}

# factor_terms_list(p), (p, x), (p, [x, y, ...]): p as a list of factors: the integer content, the factor free of the
# variables (when they are given; the gcd of the coefficients of the variables) and the primitive polynomial
# (p, [x1, ..., xn]): after the factor free of all the xi come the factors free of x1, ..., x(n-1), then of x1, ...,
# x(n-2), and so on, and the rest last. Gaussian integer coefficients have a Gaussian content, its unit chosen so
# that the leading coefficient of the rest lies in the first quadrant (5 i x^2 + 10 is 5 i (x^2 - 2 i)).
# modulus: m reduces the coefficients and pulls out the leading coefficient when it is invertible modulo m;
# trig: true reduces the trigonometric products to multiple angles first.
fn ftl_coeffs(p, vs) = flatten(coefficient_list(expand(p), vs))
fn ftl_gauss_int(z) = is_integer(re(z)) and is_integer(im_part(z))
fn ftl_gauss_round(z) = round(re(z)) + im*round(im_part(z))
fn ftl_gauss_gcd(a, b) = if b === 0 then a else ftl_gauss_gcd(b, expand(a - b*ftl_gauss_round(a/b)))
fn ftl_unit(z) = if re(z) > 0 and im_part(z) >= 0 then 1 else if im_part(z) > 0 and re(z) <= 0 then im else if re(z) < 0 and im_part(z) <= 0 then -1 else -im
fn ftl_content(q, cs) =
  if every(cs, is_integer) then apply(gcd, cs)
  else if every(cs, ftl_gauss_int) then {
    let g = fold(ftl_gauss_gcd, 0, cs)
    let vs = variables(q, kernels: true)
    let lc = if length(vs) == 0 then q else first(select(reverse(cs), t => not (t === 0)))
    g*ftl_unit(lc/g)
  } else 1
rule factor_terms_list(p_) := {
  let q = expand(p)
  let vs = variables(q, kernels: true)
  let cs = if length(vs) == 0 then [q] else ftl_coeffs(q, vs)
  let c = ftl_content(q, cs)
  [c, expand(q/c)]
} when is_polynomial_expr(p)
rule factor_terms_list(p_, v_) := {
  let q = expand(p)
  let cs = flatten(coefficient_list(q, variables(q, kernels: true)))
  let c = ftl_content(q, cs)
  var r = expand(q/c)
  let vs = rx_vars(v)
  var out = [c]
  for j in range(length(vs), 1, -1) {
    let g = last(fold_list(polynomial_gcd, flatten(coefficient_list(r, take(vs, j)))))
    out = append(out, g)
    r = expand(cancel(r/g))
  }
  append(out, r)
} when is_polynomial_expr(p) and not (not is_atom(v) and head(v) === options)
rule factor_terms_list(p_, o_) := ftl_options(p, o) when not is_atom(o) and head(o) === options
fn ftl_options(p; modulus = 0, trig = false) =
  if trig === true then factor_terms_list(trig_reduce(p))
  else if is_integer(modulus) and modulus != 0 then {
    let q = polynomial_mod(expand(p), modulus)
    let vs = variables(q)
    let lc = if length(vs) == 0 then q else coefficient(q, vs[1], exponent(q, vs[1]))
    if is_integer(lc) and lc != 0 and gcd(lc, modulus) == 1 then [lc, polynomial_mod(expand(q*power_mod(lc, -1, modulus)), modulus)] else [1, q]
  } else factor_terms_list(p)
fn is_polynomial_expr(p) = rx_poly(p, variables(p, kernels: true))

# polynomial_quotient_remainder(p, q, x): [polynomial_quotient(p, q, x), polynomial_remainder(p, q, x)]
rule polynomial_quotient_remainder(p_, q_, x_) := [polynomial_quotient(p, q, x), polynomial_remainder(p, q, x)]

# polynomial_extended_gcd(p, q, x): [g, [s, t]] with g the monic gcd and g = s p + t q (by the extended Euclidean
# algorithm over the rational functions of the other variables)
rule polynomial_extended_gcd(p_, q_, x_) := {
  var r0 = p
  var r1 = q
  var s0 = 1
  var s1 = 0
  var t0 = 0
  var t1 = 1
  var steps = 0
  # cancel keeps the coefficients (rational functions of the other variables) in lowest terms, so that a zero
  # remainder is exactly 0 and the degree falls at each step; the step count only guards against a stall
  while r1 !== 0 and steps < 200 {
    steps = steps + 1
    let qq = polynomial_quotient(r0, r1, x)
    let r2 = expand(cancel(r0 - qq*r1))
    let s2 = expand(cancel(s0 - qq*s1))
    let t2 = expand(cancel(t0 - qq*t1))
    r0 = r1
    r1 = r2
    s0 = s1
    s1 = s2
    t0 = t1
    t1 = t2
  }
  let lc = last(coefficient_list(expand(r0), x))
  [cancel(r0/lc), [cancel(s0/lc), cancel(t0/lc)]]
} when not is_list(p) and not is_list(q)

# horner_form(p), (p, x), (p, [x, y, ...]): the nested form of the polynomial p, in the variables in turn
fn horner1(cs, x) = {
  # cs: coefficients, lowest degree first
  let nz = select(range(length(cs)), i => cs[i] !== 0)
  if length(nz) == 0 then 0 else {
    let first = nz[1]
    let rest_nz = rest(nz)
    if length(rest_nz) == 0 then (if first == 1 then cs[1] else cs[first]*x^(first - 1))
    else {
      let gap = rest_nz[1] - first
      let inner = horner1(drop(cs, rest_nz[1] - 1), x)
      let tail = if gap == 1 then x*inner else x^gap*inner
      if first == 1 then cs[1] + tail else if first == 2 then x*(cs[first] + tail) else x^(first - 1)*(cs[first] + tail)
    }
  }
}
# fractional powers of a variable x (x^(1/3) + x + x^(3/2)): with L the least common denominator of the exponents
# the polynomial is one in s = x^(1/L), nested in s and written back
fn horner_lcd(p, x) = apply(lcm, map(t => denominator(calc_xexp(t, x)), calc_terms(expand(p))))
fn horner_var(p, x, inner) = {
  let l = horner_lcd(p, x)
  if l === 1 then horner1(map(inner, coefficient_list(expand(p), x)), x)
  else {
    let s = calc_total(map(t => t/x^calc_xexp(t, x)*horner_s^(l*calc_xexp(t, x)), calc_terms(expand(p))))
    rewrite(horner1(map(inner, coefficient_list(s, horner_s)), horner_s), horner_s -> x^(1/l))
  }
}
fn horner_vars(p, vs) = if length(vs) == 0 then p else horner_var(p, vs[1], c => horner_vars(c, rest(vs)))
# the variables of a quotient: those of its numerator and denominator (a symbol in the denominator is one)
fn horner_auto_vars(p) = {
  let t = together(p)
  union(variables(numerator(t), kernels: true), variables(denominator(t), kernels: true))
}
rule horner_form(p_) := horner_form(p, horner_auto_vars(p)) when not is_list(p)
rule horner_form(p_, v_) := horner_form(p, v, v) when not is_list(p)
# horner_form(p, vn, vd): the numerator nested in the variables vn, the denominator in vd
rule horner_form(p_, vn_, vd_) := {
  let t = together(p)
  # a numerical denominator stays in the coefficients
  if is_number(denominator(t)) then horner_vars(p, rx_vars(vn)) else horner_vars(numerator(t), rx_vars(vn))/horner_vars(denominator(t), rx_vars(vd))
} when not is_list(p)

# coefficient_rules(p, [x, y, ...]): the rules {exponents} -> coefficient of the monomials of the polynomial p, in
# decreasing lexicographic order; monomial_list(p, vars): the terms (coefficient times monomial) in the same order
fn cr_expand(cs, depth, prefix) = if depth == 0 then (if cs === 0 then [] else [[prefix, cs]])
  else flat_map(i => cr_expand(cs[i], depth - 1, append(prefix, i - 1)), range(length(cs)))
fn cr_list(p, vs) = reverse(sort_by(cr_expand(coefficient_list(expand(p), vs), length(vs), []), t => t[1]))
rule coefficient_rules(p_, v_) := map(t => t[1] -> t[2], cr_list(p, rx_vars(v)))
rule coefficient_rules(p_) := coefficient_rules(p, variables(p, kernels: true))
rule monomial_list(p_, v_) := map(t => t[2]*product(map(i => rx_vars(v)[i]^t[1][i], range(length(rx_vars(v))))), cr_list(p, rx_vars(v)))
rule monomial_list(p_) := monomial_list(p, variables(p, kernels: true))
# coefficient_rules(p, vars, order), monomial_list(p, vars, order): the terms in decreasing order of the monomial
# order: "Lexicographic", "DegreeLexicographic", "DegreeReverseLexicographic" (also written in lower case with
# underscores), or a weight matrix w (exponent vectors e are compared by w.e, first row first; Cox, Little, O'Shea,
# Ideals, Varieties and Algorithms, ch. 2 section 4)
fn mo_name(o) = if is_string(o) then string_replace(to_lower(o), "_" -> "") else none
fn mo_matrix(o, n) = {
  let nm = mo_name(o)
  if nm === "lexicographic" or nm === "lex" then identity_matrix(n)
  else if nm === "degreelexicographic" or nm === "deglex" then join([map(i => 1, range(n))], identity_matrix(n))
  else if nm === "degreereverselexicographic" or nm === "degrevlex" then join([map(i => 1, range(n))], map(i => map(j => if i + j == n + 1 then -1 else 0, range(n)), range(n)))
  else if is_list(o) and length(o) > 0 and every(o, r => is_list(r) and length(r) == n and every(r, is_rational)) then o
  else none
}
fn mo_list(p, vs, o) = {
  let w = mo_matrix(o, length(vs))
  if w === none then none else reverse(sort_by(cr_expand(coefficient_list(expand(p), vs), length(vs), []), t => dot(w, t[1])))
}
rule coefficient_rules(p_, v_, o_) := map(t => t[1] -> t[2], mo_list(p, rx_vars(v), o)) when mo_list(p, rx_vars(v), o) !== none and not md_only(o)
rule monomial_list(p_, v_, o_) := map(t => t[2]*product(map(i => rx_vars(v)[i]^t[1][i], range(length(rx_vars(v))))), mo_list(p, rx_vars(v), o)) when mo_list(p, rx_vars(v), o) !== none and not md_only(o)

# symmetric_polynomial(k, [x1, ..., xn]): the elementary symmetric polynomial of degree k, the sum of the products of
# the k-element subsets
rule symmetric_polynomial(k_, xs_) := sum(map(s => product(s), select(subsets(xs), s => length(s) == k))) when is_integer(k) and k >= 0 and is_list(xs)

# residue(f, [x, a]): the coefficient of 1/(x - a) in the Laurent expansion of f around a (poles up to order 7)
# at an algebraic irrational point (a root object) the constant part of every argument is reduced first, so that a
# pole shows: gamma(u(x)) at a root of u(x) = -1 has the argument -1 + (...) t
fn rsd_num(e) = { let r = root_reduce(e); if not is_atom(r) and head(r) === root_reduce then e else r }
fn rsd_reduce(e) =
  if is_atom(e) then e
  else if is_numeric(e) then rsd_num(e)
  else {
    let e2 = if head(e) === add or head(e) === pow or head(e) === mul then expand(e) else e
    if is_atom(e2) then e2
    else if head(e2) === add then {
      let ts = apply(list, e2)
      rsd_num(total(select(ts, is_numeric))) + total(map(rsd_reduce, select(ts, u => not is_numeric(u))))
    } else apply(head(e2), map(rsd_reduce, apply(list, e2)))
  }
fn rsd_laurent(f, x, a) = {
  let g = rewrite(f, x -> a + rsd_t)
  normal(series(if is_numeric(a) and not is_rational(a) then rsd_reduce(g) else g, rsd_t, 0, 7))
}
# zeta has one pole, at 1, simple with residue 1 (DLMF 25.2.4): zeta(u(x)) with u(a) = 1 and u'(a) != 0 has the
# residue 1/u'(a) at a
rule residue(f_, [x_, a_]) := 1/rewrite(d(f[1], x), x -> a) when not is_atom(f) and head(f) === zeta and length(f) == 1 and rewrite(f[1], x -> a) === 1 and rewrite(d(f[1], x), x -> a) != 0
# an expansion that was not computed (a series left unevaluated) gives no residue: the call stays
rule residue(f_, [x_, a_]) := coefficient(rsd_laurent(f, x, a), rsd_t, -1) when not is_list(f) and free_of(rsd_laurent(f, x, a), series)

# --- the Gaussian integers: gaussian_integers: true of the number-theory functions ---
# A nonzero Gaussian integer z factors from its norm N = a^2 + b^2 (Hardy and Wright, An Introduction to the Theory of
# Numbers, 12.8; Cohen, A Course in Computational Algebraic Number Theory, 1.5.1): over a rational prime p | N lie
# 1 + i (p = 2, ramified), p itself (p = 3 mod 4, inert) or the two conjugate primes gcd(p, t + i) and its conjugate
# (p = 1 mod 4, split), t a square root of -1 mod p (t = c^((p - 1)/4) for a quadratic non-residue c). The exponent
# of each prime is found by exact division; what is left is a unit. Primes are taken in the first quadrant (re > 0,
# im >= 0) and listed by norm, then by real part.
fn gi_int(z) = is_number(z) and is_integer(re(z)) and is_integer(im_part(z))
fn gi_normsq(z) = re(z)^2 + im_part(z)^2
fn gi_assoc(z) = first(select([z, im*z, -z, -im*z], w => re(w) > 0 and im_part(w) >= 0))
fn gi_sqrt_m1(p) = {
  var c = 2
  while power_mod(c, (p - 1)/2, p) != p - 1 {
    c = c + 1
  }
  power_mod(c, (p - 1)/4, p)
}
fn gi_primes_over(p) =
  if p == 2 then [1 + im]
  else if mod(p, 4) == 3 then [p]
  else {
    let g = gi_assoc(ftl_gauss_gcd(p, gi_sqrt_m1(p) + im))
    [g, gi_assoc(conjugate(g))]
  }
# [unit, [[prime, exponent], ...]] of a nonzero Gaussian integer
fn gi_factor(z) = {
  var w = z
  var out = []
  for pe in factor_integer(gi_normsq(z)) {
    if pe[1] > 1 then {
      for q in gi_primes_over(pe[1]) {
        var k = 0
        while divisible(w, q) {
          w = expand(w/q)
          k = k + 1
        }
        if k > 0 then out = append(out, [q, k])
      }
    }
  }
  [w, sort_by(out, f => [gi_normsq(f[1]), re(f[1])])]
}
fn gi_opt(o) = not is_atom(o) and head(o) === options and length(o) == 1 and o[1][1] === gaussian_integers and o[1][2] === true
fn gi_arg(n) = gi_int(n) and n !== 0
fn gi_divisors(fs) = fold((ds, f) => flatten(map(d => map(k => d*f[1]^k, range(0, f[2])), ds), 1), [1], fs)
rule factor_integer(n_, o_) := { let f = gi_factor(n); if f[1] === 1 and length(f[2]) > 0 then f[2] else join([[f[1], 1]], f[2]) } when gi_opt(o) and gi_arg(n)
rule divisors(n_, o_) := sort_by(union(map(d => gi_assoc(expand(d)), gi_divisors(gi_factor(n)[2]))), d => [gi_normsq(d), re(d)]) when gi_opt(o) and gi_arg(n)
# sigma_k is multiplicative over the first-quadrant primes: the product of 1 + q^k + ... + q^(e k)
rule divisor_sigma(k_, n_, o_) := expand(product(map(f => total(map(j => f[1]^(j*k), range(0, f[2]))), gi_factor(n)[2]))) when gi_opt(o) and gi_arg(n) and is_integer(k)
rule prime_nu(n_, o_) := length(gi_factor(n)[2]) when gi_opt(o) and gi_arg(n)
rule prime_omega(n_, o_) := total(map(last, gi_factor(n)[2])) when gi_opt(o) and gi_arg(n)
rule liouville_lambda(n_, o_) := (-1)^total(map(last, gi_factor(n)[2])) when gi_opt(o) and gi_arg(n)
rule moebius_mu(n_, o_) := { let fs = gi_factor(n)[2]; if some(fs, f => f[2] > 1) then 0 else (-1)^length(fs) } when gi_opt(o) and gi_arg(n)
# z is composite when it has at least two prime factors with multiplicity: when it is neither a unit (norm 1) nor
# a Gaussian prime, which has a prime norm or is an associate of a rational prime p = 3 mod 4 (Hardy and Wright
# 12.8); no factoring is needed
fn gi_composite(z) = {
  let m = abs(re(z)) + abs(im_part(z))
  let nn = gi_normsq(z)
  nn > 1 and not is_prime(nn) and not (re(z)*im_part(z) == 0 and is_prime(m) and mod(m, 4) == 3)
}
rule is_composite(n_, o_) := gi_composite(n) when gi_opt(o) and gi_arg(n)
rule is_composite(ns_, o_) := map(n => is_composite(n, o), ns) when gi_opt(o) and is_list(ns)
rule is_prime_power(n_, o_) := length(gi_factor(n)[2]) == 1 when gi_opt(o) and gi_arg(n)
# --- mixed radix digits ---
# integer_digits(n, mixed_radix([b1, ..., bm])): the digits of n >= 0 in the radices b1 (most significant) to bm,
# taken from the last; b1 may be inf (no bound); what is left above the radices is one more leading digit, so the
# digits always give n back (n = d0 + bm (d1 + b(m-1) (d2 + ...)))
fn mr_digits(n, bs) = {
  var q = n
  var out = []
  for b in reverse(bs) {
    if b === inf then {
      out = prepend(out, q)
      q = 0
    } else {
      out = prepend(out, mod(q, b))
      q = quotient(q, b)
    }
  }
  if q > 0 then prepend(out, q) else out
}
fn mr_ok(n, r) = is_number(n) and is_integer(n) and n >= 0 and not is_atom(r) and head(r) === mixed_radix and length(r) == 1 and is_list(r[1]) and every(r[1], b => b === inf or (is_integer(b) and b > 1 or b === 1))
rule integer_digits(n_, r_) := mr_digits(n, r[1]) when mr_ok(n, r)
rule integer_length(n_, r_) := length(mr_digits(n, r[1])) when mr_ok(n, r)
# integer_string(n, "TraditionalChineseFinancial"), 0 <= n < 10^16: the financial numerals (code points of the
# digits 0 to 9 below), with the units ten, hundred, thousand in each group of four digits and the group units
# ten thousand, 10^8, 10^12 after a group that is not zero; a run of zeros before a nonzero digit is written as
# one zero, zeros at the end are not written (1950650 is 195 ten-thousands, zero, 650)
fn cnf_digit(d) = [38646, 22777, 36019, 21443, 32902, 20237, 38520, 26578, 25420, 29590][d + 1]
fn cnf_chars(m) = if m == 0 then [38646] else {
  let ds = integer_digits(m, 10)
  let n = length(ds)
  var out = []
  var zero = false
  for i in range(n) {
    let p = n - i + 1
    let u = mod(p - 1, 4)
    let g = quotient(p - 1, 4)
    if ds[i] == 0 then zero = true
    else {
      if zero then out = append(out, 38646)
      zero = false
      out = append(out, cnf_digit(ds[i]))
      if u > 0 then out = append(out, [25342, 20336, 20191][u])
    }
    if u == 0 and g > 0 and mod(quotient(m, 10^(4*g)), 10000) != 0 then out = append(out, [33836, 20740, 20806][g])
  }
  out
}
rule integer_string(n_, s_) := from_characters(cnf_chars(n)) when is_integer(n) and n >= 0 and n < 10^16 and s === "TraditionalChineseFinancial"

# integer_string(n, "JapaneseFinancial"), 0 <= n < 10^16: the formal (daiji) numerals of Japanese legal writing: 1, 2, 3,
# 5, 10 and 10^4 as the characters 1: U+58F1, 2: U+5F10, 3: U+53C2, 5: U+4F0D, 10: U+62FE and 10^4: U+842C, the other
# digits, hundred, thousand, 10^8 and 10^12 as in the ordinary numerals; every nonzero digit is written, also a 1 before a
# unit, and no zeros inside a number
fn jf_digit(d) = [38646, 22769, 24336, 21442, 22235, 20237, 20845, 19971, 20843, 20061][d + 1]
fn jf_chars(m) = if m == 0 then [38646] else {
  let ds = integer_digits(m, 10)
  let n = length(ds)
  var out = []
  for i in range(n) {
    let p = n - i + 1
    let u = mod(p - 1, 4)
    let g = quotient(p - 1, 4)
    if ds[i] != 0 then {
      out = append(out, jf_digit(ds[i]))
      if u > 0 then out = append(out, [25342, 30334, 21315][u])
    }
    if u == 0 and g > 0 and mod(quotient(m, 10^(4*g)), 10000) != 0 then out = append(out, [33836, 20740, 20806][g])
  }
  out
}
rule integer_string(n_, s_) := from_characters(jf_chars(n)) when is_integer(n) and n >= 0 and n < 10^16 and s === "JapaneseFinancial"

# integer_string(n, mixed_radix(bs)), (n, mixed_radix(bs), len): the digits as characters 0-9, a-z (radices up to
# 36), the last len of them (padded with 0)
fn mr_char(d) = if d < 10 then 48 + d else 87 + d
fn mr_pad(ds, len) = if length(ds) >= len then take(ds, -len) else join(constant_array(0, len - length(ds)), ds)
rule integer_string(n_, r_) := from_characters(map(mr_char, mr_digits(n, r[1]))) when mr_ok(n, r) and every(mr_digits(n, r[1]), d => d < 36)
rule integer_string(n_, r_, len_) := from_characters(map(mr_char, mr_pad(mr_digits(n, r[1]), len))) when mr_ok(n, r) and is_integer(len) and len >= 0 and every(mr_digits(n, r[1]), d => d < 36)

# a Gaussian integer that is not real is factored in Z[i] without the option
fn gi_complex(z) = gi_int(z) and im_part(z) != 0
rule divisor_sigma(k_, z_) := divisor_sigma(k, z, gaussian_integers: true) when gi_complex(z) and is_integer(k)
# the divisors of a Gaussian integer that is not real: one associate each (re > 0, im >= 0), in increasing order
rule divisors(z_) := sort(divisors(z, gaussian_integers: true)) when gi_complex(z)
# z^k modulo an integer m for a Gaussian integer z: the real and imaginary parts reduced at each squaring
fn gi_red(z, m) = mod(re(z), m) + im*mod(im_part(z), m)
fn gi_powmod(z, k, m) = {
  var r = gi_red(1, m)
  var b = gi_red(z, m)
  var e = k
  while e > 0 {
    if mod(e, 2) == 1 then r = gi_red(expand(r*b), m)
    b = gi_red(expand(b*b), m)
    e = quotient(e, 2)
  }
  r
}
rule power_mod(z_, k_, m_) := gi_powmod(z, k, m) when gi_complex(z) and is_integer(k) and k >= 0 and is_integer(m) and m > 0
rule liouville_lambda(z_) := liouville_lambda(z, gaussian_integers: true) when gi_complex(z)
rule moebius_mu(z_) := moebius_mu(z, gaussian_integers: true) when gi_complex(z)
rule factor_integer(z_) := factor_integer(z, gaussian_integers: true) when gi_complex(z)
rule prime_nu(z_) := prime_nu(z, gaussian_integers: true) when gi_complex(z)
# gcd and lcm of two Gaussian rationals (one not real): z = w/d with d the least common denominator of its parts and w
# a Gaussian integer; gcd(z1, z2) = gcd(w1, w2)/lcm(d1, d2), lcm(z1, z2) = lcm(w1, w2)/gcd(d1, d2) as for
# rationals, the Gaussian gcd by the Euclidean algorithm with the rounded quotient (Z[i] is Euclidean for the norm)
# and lcm(u, v) = u v/gcd(u, v), each normalised to its first-quadrant associate (re > 0, im >= 0)
fn gq_ok(zs) = every(zs, z => is_number(z) and is_exact(z) and is_rational(re(z)) and is_rational(im_part(z))) and some(zs, z => im_part(z) != 0)
fn gq_den(z) = lcm(denominator(re(z)), denominator(im_part(z)))
fn gq_norm1(z) = if z === 0 then 0 else gi_assoc(z)
fn gq_gcd2(u, v) = gq_norm1(ftl_gauss_gcd(u, v))
fn gq_lcm2(u, v) = if u === 0 or v === 0 then 0 else gq_norm1(expand(u*v/gq_gcd2(u, v)))
rule gcd(u_, v_) := gq_gcd2(expand(u*gq_den(u)), expand(v*gq_den(v)))/lcm(gq_den(u), gq_den(v)) when gq_ok([u, v])
rule lcm(u_, v_) := gq_lcm2(expand(u*gq_den(u)), expand(v*gq_den(v)))/gcd(gq_den(u), gq_den(v)) when gq_ok([u, v])
# sigma_k(n) for a k that is not a natural number (rational, negative or symbolic): the product over p^e || n of
# (p^(k (e + 1)) - 1)/(p^k - 1), the geometric sums 1 + p^k + ... + p^(e k) (Hardy and Wright 16.7)
rule divisor_sigma(k_, n_) := { if n == 1 then 1 else product(map(f => (f[1]^(k*(f[2] + 1)) - 1)/(f[1]^k - 1), factor_integer(n))) } when is_number(n) and is_integer(n) and n >= 1 and (not is_integer(k) or k < 0) and (is_rational(k) or not is_number(k)) and not is_list(k)
# gaussian_integers: false is the plain function
rule liouville_lambda(n_, o_) := liouville_lambda(n) when not is_atom(o) and head(o) === options and length(o) == 1 and o[1][1] === gaussian_integers and o[1][2] === false

# --- Riemann's R function and Dirichlet L-functions ---

# riemann_r(x): Riemann's prime counting function R(x) = 1 + the sum over k >= 1 of (ln x)^k / (k k! zeta(k + 1))
# (Gram's series, DLMF 27.12 / Riesel and Goehl); evaluated for inexact real or complex x > 0 at the precision of x,
# riemann_r(1) = 1; lists thread
rule riemann_r(xs_) := map(riemann_r, xs) when is_list(xs)
rule riemann_r(1) := 1
rule riemann_r(x_) := {
  let p = precision(x)
  let l = log(x)
  var s = 1
  var pw = 1
  var k = 1
  var go = true
  while go {
    pw = pw*l/k
    let t = pw/(k*n(zeta(k + 1), ceiling(p) + 8))
    s = s + t
    if k > abs(l) and abs(t) < 10^(-p)*abs(s) then go = false
    k = k + 1
    if k > 20000 then go = false
  }
  s
} when is_inexact(x) and is_number(x) and abs(x) > 0

# dc_phase(q, e, a, j): the exponent r (the value exp(2 pi i r)) of the Conrey character modulo the prime power q = p^e
# with label j at a, or null when a shares a factor with q (the character is 0 there)
fn dc_dlog(g, a, q) = {
  var v = 1
  var t = 0
  while v != mod(a, q) and t < q {
    v = mod(v*g, q)
    t = t + 1
  }
  t
}
fn dc_phase(p: Int, e: Int, a: Int, j: Int) = {
  let q = p^e
  if mod(a, p) == 0 then null
  else if p == 2 and e == 1 then 0
  else if p == 2 then {
    # a = (-1)^a1 5^a2 modulo 2^e
    let am = mod(a, q)
    let jm = mod(j, q)
    let sg = if mod(am, 4) == 1 then 0 else 1
    let sj = if mod(jm, 4) == 1 then 0 else 1
    let a5 = if sg == 1 then q - am else am
    let j5 = if sj == 1 then q - jm else jm
    let l5 = if e > 2 then mod(dc_dlog(5, a5, q)*dc_dlog(5, j5, q), 2^(e - 2))/2^(e - 2) else 0
    mod(sg*sj/2 + l5, 1)
  } else {
    let g = primitive_root(q)
    let ph = euler_phi(q)
    mod(dc_dlog(g, a, q)*dc_dlog(g, j, q), ph)/ph
  }
}

# dirichlet_chi(k, j, a): the value of the Dirichlet character of modulus k and Conrey label j at the integer a, as a
# phase exp(2 pi i r) with r exact (zero when gcd(a, k) > 1)
fn dirichlet_exponent(k: Int, j: Int, a: Int) = {
  var r = 0
  var zero = false
  for f in factor_integer(k) {
    let c = dc_phase(f[1], f[2], a, j)
    if c === null then zero = true else r = r + c
  }
  if zero then null else mod(r, 1)
}

# dirichlet_character(k, j, n): the value at the integer n of the character of modulus k and Conrey label j
# (gcd(j, k) = 1): 0 when gcd(n, k) > 1, else exp(2 pi i r) with the exponent of dirichlet_exponent; modulus 1 is the
# constant 1; lists of n thread
rule dirichlet_character(k_, j_, ns_) := map(n => dirichlet_character(k, j, n), ns) when is_list(ns)
rule dirichlet_character(1, j_, a_) := 1 when is_integer(j) and is_integer(a)
rule dirichlet_character(k_, j_, a_) := {
  let r = dirichlet_exponent(k, j, a)
  if r === null then 0 else exp(2*pi*sqrt(-1)*r)
} when is_integer(k) and k > 1 and is_integer(j) and gcd(j, k) == 1 and is_integer(a)

# dirichlet_l(k, j, s): the Dirichlet L-function of the character of modulus k and Conrey label j (gcd(j, k) = 1),
# k^(-s) times the sum over a of chi(a) zeta(s, a/k) (Hurwitz zeta values); k = 1 is the zeta function. Evaluated for
# inexact s at machine precision, symbolic otherwise; lists of s thread
rule dirichlet_l(k_, j_, ss_) := map(s => dirichlet_l(k, j, s), ss) when is_list(ss)
# a modulus and label written as integer-valued machine numbers (n of a call turns every number into one)
rule dirichlet_l(k_, j_, s_) := dirichlet_l(round(k), round(j), s) when is_number(k) and is_number(j) and (is_inexact(k) or is_inexact(j)) and is_real(k) and is_real(j) and k == round(k) and j == round(j) and not is_list(s)
rule dirichlet_l(1, 1, s_) := zeta(s) when not is_list(s)
rule dirichlet_l(k_, j_, s_) := {
  var tot = 0
  for a in range(k) {
    let r = dirichlet_exponent(k, j, a)
    if r !== null then tot = tot + exp(2*pi*sqrt(-1)*r)*zeta(s, a/k)
  }
  tot*k^(-s)
} when is_integer(k) and k > 1 and is_integer(j) and gcd(j, k) == 1 and (is_inexact(s) and is_number(s) or not is_atom(s) and (head(s) === interval or head(s) === centered_interval))

# --- Dirichlet series and Euler products of arithmetic functions ---
# sum(a(n)/n^s, [n, inf]) (or [n, 1, inf]) for the classical Dirichlet series, on their half plane of absolute
# convergence (a numeric s outside it leaves the sum as it is): mu -> 1/zeta(s), mu^2 -> zeta(s)/zeta(2s),
# lambda (Liouville) -> zeta(2s)/zeta(s), Lambda (von Mangoldt) -> -zeta'(s)/zeta(s), 2^omega -> zeta(s)^2/zeta(2s),
# phi -> zeta(s - 1)/zeta(s) (re(s) > 2), sigma_k -> zeta(s) zeta(s - k) (re(s) > max(1, 1 + re(k))), and
# sum(prime(n)^-s) = prime_zeta_p(s); the Euler products over the primes of 1 - p^-s, 1 + p^-s and their reciprocals
# (Apostol, Introduction to Analytic Number Theory, 11.4-11.6; Hardy and Wright, 17.1-17.7).
fn ds_iter(it) = is_list(it) and (length(it) == 2 and it[2] === inf or length(it) == 3 and it[2] === 1 and it[3] === inf)
fn ds_factors(f) = if not is_atom(f) and head(f) === mul then ex_parts(f) else [f]
fn ds_is_pow(t, n) = t === n or (not is_atom(t) and head(t) === pow and t[1] === n and free_of(t[2], n))
fn ds_exp(t, n) = if t === n then 1 else t[2]
fn ds_conv(s, b) = if is_numeric(s) then (if is_numeric(b) then n(re(s)) > n(b) else false) else true
fn ds_value(a, n, s) =
  if a === 1 then (if ds_conv(s, 1) then zeta(s) else null)
  else if a === moebius_mu(n) then (if ds_conv(s, 1) then 1/zeta(s) else null)
  else if a === moebius_mu(n)^2 then (if ds_conv(s, 1) then zeta(s)/zeta(2*s) else null)
  else if a === liouville_lambda(n) then (if ds_conv(s, 1) then zeta(2*s)/zeta(s) else null)
  else if a === mangoldt_lambda(n) then (if ds_conv(s, 1) then -rewrite(d(zeta(ds_tvar), ds_tvar), ds_tvar -> s)/zeta(s) else null)
  else if a === 2^prime_nu(n) then (if ds_conv(s, 1) then zeta(s)^2/zeta(2*s) else null)
  else if a === euler_phi(n) then (if ds_conv(s, 2) then zeta(s - 1)/zeta(s) else null)
  else if not is_atom(a) and head(a) === divisor_sigma and length(a) == 2 and a[2] === n and free_of(a[1], n) then
    (if ds_conv(s, if is_numeric(a[1]) then max(1, 1 + re(a[1])) else 1) then zeta(s)*zeta(s - a[1]) else null)
  else null
fn ds_sum(f, n) = {
  let fs = ds_factors(f)
  let ps = select(fs, t => ds_is_pow(t, n))
  let rest = select(fs, t => not ds_is_pow(t, n))
  let s = -apply(add, append(map(t => ds_exp(t, n), ps), 0))
  let a = apply(mul, append(rest, 1))
  if length(ps) == 0 and length(rest) == 1 and not is_atom(f) and head(f) === pow and not is_atom(f[1]) and f[1] === prime(n) and free_of(f[2], n) then
    (if ds_conv(-f[2], 1) then prime_zeta_p(-f[2]) else null)
  else if length(ps) == 0 then null
  else ds_value(a, n, s)
}
rule sum(f_, it_) := ds_sum(f, it[1]) when ds_iter(it) and ds_sum(f, it[1]) !== null
# --- sums of Bell and Stirling numbers and the alternating factorial ---
# bs_sum(f, it, asm): the closed form of sum(f, it) or null, for
#   sum(stirling_s2(n, k), [k, 0, n]) = bell_b(n) (the definition of the Bell numbers as row sums);
#   sum(k^n/factorial(k), [k, 0, inf]) = e bell_b(n) for an integer n >= 0 (Dobinski's formula, 1877);
#   sum(bell_b(n) x^n/factorial(n), [n, 0, inf]) = exp(exp(x) - 1) and sum(stirling_s2(n, m) x^n/factorial(n), [n, 0,
#   inf]) = (exp(x) - 1)^m/factorial(m) for an integer m >= 0 (the exponential generating functions; the series are
#   entire: Comtet, Advanced Combinatorics, 1974, sections 5.1 and 5.4);
#   sum((-1)^(n - k) factorial(k), [k, 1, n]) = alternating_factorial(n) (its definition).
fn bs_nonneg_int(n, asm) = if is_numeric(n) then is_integer(n) and n >= 0 else if asm === automatic then refine(element(n, integers) and n >= 0) === true else refine(element(n, integers) and n >= 0, asm) === true
fn bs_sum(f, it, asm) =
  if not (is_list(it) and (length(it) == 2 or length(it) == 3) and is_symbol(it[1])) then null else {
    let k = it[1]
    let lo = if length(it) == 2 then 1 else it[2]
    let hi = it[length(it)]
    if lo === 0 and not (hi === inf) and free_of(hi, k) and f === stirling_s2(hi, k) then bell_b(hi)
    else if lo === 1 and not (hi === inf) and free_of(hi, k) and f === factorial(k)*(-1)^(hi - k) then alternating_factorial(hi)
    else if lo === 0 and hi === inf then {
      let p = simplify(f*factorial(k))
      if not is_atom(p) and head(p) === pow and p[1] === k and free_of(p[2], k) and bs_nonneg_int(p[2], asm) then e*bell_b(p[2])
      else if not is_atom(p) and head(p) === mul and length(p) == 2 then {
        let b = select(apply(list, p), t => not is_atom(t) and (head(t) === bell_b or head(t) === stirling_s2))
        let w = select(apply(list, p), t => not is_atom(t) and head(t) === pow and t[2] === k and free_of(t[1], k))
        if length(b) == 1 and length(w) == 1 then {
          let x = w[1][1]
          if b[1] === bell_b(k) then exp(exp(x) - 1)
          else if head(b[1]) === stirling_s2 and length(b[1]) == 2 and b[1][1] === k and free_of(b[1][2], k) and bs_nonneg_int(b[1][2], asm) then (exp(x) - 1)^b[1][2]/factorial(b[1][2])
          else null
        } else null
      } else null
    } else null
  }
rule sum(f_, it_) := bs_sum(f, it, automatic) when bs_sum(f, it, automatic) !== null
rule sum(f_, it_, options(assumptions -> a_)) := bs_sum(f, it, a) when bs_sum(f, it, a) !== null
# the Euler products: the factor 1 + c p^e with c = 1 or -1, or its reciprocal
fn ep_prime_pow(t, n) = not is_atom(t) and head(t) === pow and t[1] === prime(n) and free_of(t[2], n)
fn ep_value(f, n) = {
  let inv = not is_atom(f) and head(f) === pow and f[2] === -1
  let g = if inv then f[1] else f
  let parts = if not is_atom(g) and head(g) === add and length(g) == 2 then ex_parts(g) else []
  let one = select(parts, t => t === 1)
  let others = select(parts, t => not (t === 1))
  if length(one) != 1 or length(others) != 1 then null else {
    let t = others[1]
    let neg = not is_atom(t) and head(t) === mul and length(t) == 2 and t[1] === -1 and ep_prime_pow(t[2], n)
    let pp = if neg then t[2] else t
    if not ep_prime_pow(pp, n) then null else {
      let s = -pp[2]
      if not ds_conv(s, 1) then null
      else if neg and inv then zeta(s)
      else if neg then 1/zeta(s)
      else if inv then zeta(2*s)/zeta(s)
      else zeta(s)/zeta(2*s)
    }
  }
}
rule product(f_, it_) := ep_value(f, it[1]) when ds_iter(it) and ep_value(f, it[1]) !== null

# --- integer_name(n, "Ordinal", language: "Spanish"): ordinals 1 to 999, hundreds, tens and units as separate words
# (the 10 to 19 as single words: décimo, undécimo, duodécimo, decimotercero, ...); the Real Academia's Ortografía
# lists these forms
fn es_units() = ["primero", "segundo", "tercero", "cuarto", "quinto", "sexto", "séptimo", "octavo", "noveno"]
fn es_teens() = ["décimo", "undécimo", "duodécimo", "decimotercero", "decimocuarto", "decimoquinto", "decimosexto", "decimoséptimo", "decimoctavo", "decimonoveno"]
fn es_tens() = ["", "vigésimo", "trigésimo", "cuadragésimo", "quincuagésimo", "sexagésimo", "septuagésimo", "octogésimo", "nonagésimo"]
fn es_hundreds() = ["centésimo", "ducentésimo", "tricentésimo", "cuadringentésimo", "quingentésimo", "sexcentésimo", "septingentésimo", "octingentésimo", "noningentésimo"]
fn es_ordinal(n) = {
  let h = quotient(n, 100)
  let r = mod(n, 100)
  let ws = join(
    if h > 0 then [es_hundreds()[h]] else [],
    if r >= 10 and r < 20 then [es_teens()[r - 9]] else join(if r >= 20 then [es_tens()[quotient(r, 10)]] else [], if mod(r, 10) > 0 then [es_units()[mod(r, 10)]] else []))
  string_join(riffle(ws, " "))
}
fn es_opt(o) = not is_atom(o) and head(o) === options and length(o) == 1 and o[1][1] === language and o[1][2] == "Spanish"
rule integer_name(n_, t_, o_) := es_ordinal(n) when es_opt(o) and t == "Ordinal" and is_integer(n) and n >= 1 and n <= 999

# --- complex_expand(e, z, target_functions: f): the parts re(z), im_part(z) of the complex variables written in the
# target functions: conjugate (re z = (z + conj z)/2, im z = (z - conj z)/(2 i), the hyperbolic functions of the
# imaginary argument turned into circular ones: cosh(w) = cos(i w), sinh(w) = -i sin(i w)) or [abs, arg] (re z =
# abs(z) cos(arg z), im z = abs(z) sin(arg z))
fn ce_tf(o) = not is_atom(o) and head(o) === options and length(o) == 1 and o[1][1] === target_functions
fn ce_ic(c) = expand(im*c)
fn ce_walk(t) = {
  if is_atom(t) then t
  else if head(t) === cosh and length(t) == 1 then cos(ce_ic(ce_walk(t[1])))
  else if head(t) === sinh and length(t) == 1 then -im*sin(ce_ic(ce_walk(t[1])))
  else apply(head(t), map(ce_walk, apply(list, t)))
}
fn ce_subst(r, z, tf) = {
  if tf === conjugate then ce_walk(rewrite(rewrite(r, re(z) -> (z + conjugate(z))/2), im_part(z) -> (z - conjugate(z))/(2*im)))
  else rewrite(rewrite(r, re(z) -> abs(z)*cos(arg(z))), im_part(z) -> abs(z)*sin(arg(z)))
}
fn ce_known(tf) = tf === conjugate or (is_list(tf) and length(tf) == 2 and tf[1] === abs and tf[2] === arg)
rule complex_expand(e_, z_, o_) := fold((r, v) => ce_subst(r, v, o[1][2]), complex_expand(e, z), if is_list(z) then z else [z]) when ce_tf(o) and ce_known(o[1][2]) and every(if is_list(z) then z else [z], is_symbol)
