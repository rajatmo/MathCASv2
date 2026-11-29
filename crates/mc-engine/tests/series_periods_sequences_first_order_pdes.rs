//! Series orders through negative fractional powers, asin and acos at infinity in the form valid in every direction,
//! periods of Jacobi functions (also for a parameter above 1), signs and injectivity on the integers, rational
//! sequences as difference roots with values where the recurrence stops, and nonlinear first-order equations in
//! `d_solve`. Each answer is checked by another route: the numeric function, a shift by the period, the terms of the
//! sequence, substitution into the equation.
use mc_api::{Engine, StopFlag};
use mc_engine::CoreEngine;

fn ev(e: &mut CoreEngine, src: &str) -> String {
    e.eval(src, &StopFlag::new()).map(|r| r.printed).unwrap_or_else(|err| format!("error: {err:?}"))
}

#[test]
fn series_order_through_a_negative_fractional_power() {
    let mut e = CoreEngine::new();
    // erfi(sqrt(a))/sqrt(a) = (2/sqrt(pi)) sum a^k/(k! (2k + 1)): the a^3 term is 1/(21 sqrt(pi))
    let v = ev(&mut e, "series(erfi(sqrt(a))/sqrt(a), a, 0, 3)");
    assert!(v.contains("a^3") && v.contains("O(a^4)"), "{v}");
    assert_eq!(ev(&mut e, "series_coefficient(series(erfi(sqrt(a))/sqrt(a), a, 0, 3), 3) == 1/(21*sqrt(pi))"), "true");
}

#[test]
fn asin_and_acos_at_infinity_in_every_direction() {
    let mut e = CoreEngine::new();
    ev(&mut e, "s = normal(series(asin(x), x, inf, 5)); c = normal(series(acos(x), x, -inf, 5))");
    // above and below the real axis, on both sides, and on the imaginary axis: the error is of the order |x|^-6
    for p in ["30 + 20*im", "-40 - 9*im", "-35 + 12*im", "25*im", "-50", "60"] {
        let d = ev(&mut e, &format!("abs(n(rewrite(s, x -> {p}) - asin({p}), 30)) < 10^-7"));
        assert_eq!(d, "true", "asin at {p}");
        let d = ev(&mut e, &format!("abs(n(rewrite(c, x -> {p}) - acos({p}), 30)) < 10^-7"));
        assert_eq!(d, "true", "acos at {p}");
    }
}

#[test]
fn periods_of_jacobi_functions() {
    let mut e = CoreEngine::new();
    assert_eq!(ev(&mut e, "function_period(jacobi_cd(z/2, 2), z, complexes)"), "[4*elliptic_k(1/2)*2^(1/2), 4im*elliptic_k(-1)]");
    // the function repeats after each period and not after half of one
    for (f, m) in [("jacobi_cd(z/2, 2)", "complexes"), ("jacobi_sn(z, 1/2)", "complexes"), ("jacobi_cn(z, 1/3)", "complexes"), ("jacobi_sc(2*z, 3)", "complexes")] {
        ev(&mut e, &format!("ps = function_period({f}, z, {m}); g = z => {f}"));
        assert_eq!(ev(&mut e, "length(ps)"), "2", "{f}");
        for i in 1..=2 {
            assert_eq!(ev(&mut e, &format!("abs(n(g(3/10 + im/5 + ps[{i}]), 30) - n(g(3/10 + im/5), 30)) < 10^-20")), "true", "{f} period {i}");
            assert_eq!(ev(&mut e, &format!("abs(n(g(3/10 + im/5 + ps[{i}]/2), 30) - n(g(3/10 + im/5), 30)) > 10^-3")), "true", "{f} half period {i}");
        }
    }
    ev(&mut e, "p = function_period(jacobi_cn(3*z, 4), z); g = z => jacobi_cn(3*z, 4)");
    assert_eq!(ev(&mut e, "abs(n(g(3/10 + p), 30) - n(g(3/10), 30)) < 10^-20 and abs(n(g(3/10 + p/2), 30) - n(g(3/10), 30)) > 10^-3"), "true");
}

#[test]
fn signs_and_injectivity_on_the_integers() {
    let mut e = CoreEngine::new();
    assert_eq!(ev(&mut e, "function_sign((-1)^(x*y*(x + y)), [x, y], integers)"), "1");
    assert_eq!(ev(&mut e, "every(flatten(table((-1)^(x*y*(x + y)), [x, -6, 6], [y, -6, 6])), t => t == 1)"), "true");
    assert_eq!(ev(&mut e, "function_sign((-1)^(2*x + 1), x, integers)"), "-1");
    assert_eq!(ev(&mut e, "function_sign((-1)^(x*y + 1), [x, y], integers)"), "indeterminate");
    // x^2 + y^2 < 1 holds at the integer point (0, 0) only, where x > y fails: f >= 0 at every integer point of the
    // domain; compared with the grid
    assert_eq!(ev(&mut e, "function_sign([x^2 + y^2 - 1, x > y], [x, y], integers)"), "1");
    assert_eq!(ev(&mut e, "min(select(flatten(table(if x > y then x^2 + y^2 - 1 else null, [x, -20, 20], [y, -20, 20])), t => not (t === null)))"), "0");
    assert_eq!(ev(&mut e, "function_sign([x^2 + y^2 - 2, x > y], [x, y], integers)"), "indeterminate");
    assert_eq!(ev(&mut e, "function_sign([x^2 + y^2 + 1, x > y], [x, y], integers)"), "1");
    assert_eq!(ev(&mut e, "function_injective([sin(x), element(x, integers)], x)"), "true");
    assert_eq!(ev(&mut e, "function_injective([sin(x/2 + 1), element(x, integers)], x)"), "true");
    // cos(a x + b) repeats at integers m != n with m + n = -2 b/a when that is an integer
    assert_eq!(ev(&mut e, "function_injective([cos(x), element(x, integers)], x)"), "false");
    assert_eq!(ev(&mut e, "function_injective([cos(2*x + 3), element(x, integers)], x)"), "false");
    assert_eq!(ev(&mut e, "cos(2*(-1) + 3) == cos(2*(-2) + 3)"), "true");
}

#[test]
fn rational_sequences_with_values_where_the_recurrence_stops() {
    let mut e = CoreEngine::new();
    for t in ["(n + 1)/(n - 1)", "1/(n - 3)", "(n^2 - 4)/(n + 7)", "n/((n - 2)*(n + 3))"] {
        ev(&mut e, &format!("dr = difference_root_reduce({t}, n); t = n => {t}"));
        assert!(ev(&mut e, "head(head(dr))").contains("difference_root"), "{t}");
        // every integer where the term is defined, on both sides of the stops
        let ok = ev(&mut e, "every(select(range(-12, 12), j => is_numeric(check(t(j), null))), j => rewrite(dr, n -> j) == t(j))");
        assert_eq!(ok, "true", "{t}");
    }
    assert_eq!(
        ev(&mut e, "difference_root_reduce((n + 1)/(n - 1), n)"),
        "difference_root((FormalY, FormalN) => [(2 - FormalN - FormalN^2)*FormalY(FormalN) + (FormalN + FormalN^2)*FormalY(1 + FormalN) == 0, FormalY(-2) == 1/3, FormalY(0) == -1, FormalY(2) == 3])(n)"
    );
    // a recurrence whose normal form used to alternate in sign settles
    let v = ev(&mut e, "difference_root((FormalY, FormalN) => [(6 + 5*FormalN - 2*FormalN^2 - FormalN^3)*FormalY(FormalN) + (-4*FormalN + 3*FormalN^2 + FormalN^3)*FormalY(1 + FormalN) == 0, FormalY(0) == 1])");
    assert!(v.starts_with("difference_root("), "{v}");
}

#[test]
fn nonlinear_first_order_equations() {
    let mut e = CoreEngine::new();
    // u_x + u_y^2 = 1: the complete integral, substituted back
    ev(&mut e, "s = d_solve(d(u(x, y), x) + d(u(x, y), y)^2 == 1, u(x, y), [x, y]); w = rewrite(u(x, y), s[1])");
    assert_eq!(ev(&mut e, "expand(d(w, x) + d(w, y)^2)"), "1");
    ev(&mut e, "s = d_solve(d(u(x, y), x)*d(u(x, y), y) == 1, u, [x, y]); w = s[1][1][2](x, y)");
    assert_eq!(ev(&mut e, "simplify(d(w, x)*d(w, y))"), "1");
    // u_x - u u_y = 0: u = c(1)(y + x u) cannot be solved for u, and the failure says why
    let v = ev(&mut e, "d_solve(d(u(x, y), x) - u(x, y)*d(u(x, y), y) == 0, u(x, y), [x, y])");
    assert!(v.starts_with("failure(unsolved, solve"), "{v}");
    // the linear equations keep their general solutions
    assert_eq!(ev(&mut e, "d_solve(d(u(x, y), x) - x*d(u(x, y), y) == 0, u(x, y), [x, y])"), "[[u(x, y) -> c(1)(y + (1/2)*x^2)]]");
}

#[test]
fn coefficients_of_products_in_separate_variables() {
    let mut e = CoreEngine::new();
    // [x^m y^n] exp(x + y^2)/(1 + x) = (sum_(k <= m) (-1)^(m - k)/k!) / (n/2)! for even n: checked term by term
    ev(&mut e, "f = series_coefficient(exp(x + y^2)/(x + 1), [x, 0, m], [y, 0, n])");
    let ok = ev(&mut e, "every(flatten(table(simplify(function_expand(rewrite(f, [m -> i, n -> j]))) == if mod(j, 2) == 0 then sum((-1)^(i - k)/factorial(k), [k, 0, i])/factorial(j/2) else 0, [i, 0, 4], [j, 0, 5])), t => t === true)");
    assert_eq!(ok, "true");
    // sin(x + y^2)/(1 + x) against the coefficients of its double series
    ev(&mut e, "g = series_coefficient(sin(x + y^2)/(x + 1), [x, 0, m], [y, 0, n]); s = expand(normal(series(normal(series(sin(x + y^2)/(x + 1), x, 0, 4)), y, 0, 4)))");
    let ok = ev(&mut e, "every(flatten(table(abs(n(rewrite(g, [m -> i, n -> j]), 30) - coefficient(coefficient(s, x, i), y, j)) < 10^-20, [i, 0, 4], [j, 0, 4])), t => t === true)");
    assert_eq!(ok, "true");
    // apart over the constants of the coefficients (sqrt(2) and e are not variables)
    ev(&mut e, "r = (1 + e - n - e*n*2^(1/2))/((-1 + n)*(-1 + n*2^(1/2))); a = apart(r)");
    assert_eq!(ev(&mut e, "[head(a) === add, length(a), simplify(together(a - r))]"), "[true, 2, 0]");
}
