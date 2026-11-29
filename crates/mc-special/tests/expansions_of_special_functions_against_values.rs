//! Expansions of special functions at infinity, at logarithmic points and in a parameter, with symbolic parameters,
//! and limits along a ray, each checked against the numeric values of the functions at 30 digits (the evaluators,
//! quadrature or the series kernels' Taylor coefficients, which share no code with the expansions): the relative
//! error at two points, the second nearer the expansion point, is small and falls.
use mc_api::{Engine, StopFlag};
use mc_engine::{CoreEngine, EngineConfig};

fn engine() -> CoreEngine {
    CoreEngine::with_config(EngineConfig { threads: 1, ..EngineConfig::default() })
}

fn eval(e: &mut CoreEngine, src: &str) -> String {
    e.eval(src, &StopFlag::new()).map(|v| v.printed).unwrap_or_else(|err| format!("error: {err}"))
}

fn num(s: &str, what: &str) -> f64 {
    s.trim_end_matches('.').parse::<f64>().unwrap_or_else(|_| panic!("{what}: {s}"))
}

/// The relative error of `normal(s)` (s the series given as source, in the variable v) against `f` at `v = p`.
fn rel_err(e: &mut CoreEngine, f: &str, s: &str, v: &str, p: &str) -> f64 {
    let src = format!(
        "ss = normal({s}); vv = n(rewrite({f}, [{v} -> ({p})]), 30); \
         n(abs(vv - n(rewrite(ss, [{v} -> ({p})]), 30))/abs(vv), 5)"
    );
    num(&eval(e, &src), &format!("{s} at {v} = {p}"))
}

#[test]
fn expansions_agree_with_values() {
    let mut e = engine();
    // (function, series, variable, far point, near point, bound at the near point)
    let cases: &[(&str, &str, &str, &str, &str, f64)] = &[
        // DLMF 28.8.1 extended by the perturbation series: a_nu(q) for 1 < nu < 2 has s = 3
        ("mathieu_characteristic_a(4/3, q)", "series(mathieu_characteristic_a(4/3, q), q, inf, 3)", "q", "100", "400", 1e-11),
        ("mathieu_characteristic_a(2, q)", "series(mathieu_characteristic_a(2, q), q, inf, 3)", "q", "100", "400", 1e-10),
        ("mathieu_characteristic_b(2, q)", "series(mathieu_characteristic_b(2, q), q, inf, 3)", "q", "100", "400", 1e-10),
        ("barnes_g(x)", "series(barnes_g(x), x, inf, 2)", "x", "20", "40", 1e-6),
        ("hyperfactorial(x)", "series(hyperfactorial(x), x, inf, 3)", "x", "20", "40", 1e-9),
        ("log_integral(x)", "series(log_integral(x), x, 0, 2, assumptions: x > 0)", "x", "10^-20", "10^-40", 1e-8),
        ("log_integral(x)", "series(log_integral(x), x, inf, 1)", "x", "10^20", "10^40", 1e-7),
        // the asymptotic inversion: the error falls like log(L)/L^2, L = log(2/(pi x^2))
        ("inverse_erfc(x)", "series(inverse_erfc(x), x, 0, 1, assumptions: x > 0)", "x", "10^-20", "10^-100", 1e-4),
        ("inverse_jacobi_dn(3/2, m)", "series(inverse_jacobi_dn(3/2, m), m, 0, 1)", "m", "10^-3", "10^-5", 1e-10),
        ("inverse_jacobi_dn(5, m)", "series(inverse_jacobi_dn(5, m), m, 1, 1)", "m", "1 - 10^-3", "1 - 10^-5", 1e-10),
        ("inverse_jacobi_nd(2/3, m)", "series(inverse_jacobi_nd(2/3, m), m, 0, 1)", "m", "10^-3", "10^-5", 1e-10),
        ("inverse_jacobi_nd(1/5, m)", "series(inverse_jacobi_nd(1/5, m), m, 1, 1)", "m", "1 - 10^-3", "1 - 10^-5", 1e-10),
        // symbolic parameters, then numbers
        ("lommel_s2(3/10, 2/5, z)", "rewrite(series(lommel_s2(mu, nu, z), z, 0, 3), [mu -> 3/10, nu -> 2/5])", "z", "1/10", "1/100", 1e-9),
        ("lommel_s2(-7/10, 1/3, z)", "rewrite(series(lommel_s2(mu, nu, z), z, 0, 3), [mu -> -7/10, nu -> 1/3])", "z", "1/10", "1/100", 1e-9),
        ("lommel_t2(3/10, 2/5, z)", "rewrite(series(lommel_t2(mu, nu, z), z, 0, 3), [mu -> 3/10, nu -> 2/5])", "z", "1/10", "1/100", 1e-9),
        ("bilateral_hypergeometric_pfq([1/2, 3/4], [1/4, 1/3], z)", "series(bilateral_hypergeometric_pfq([1/2, 3/4], [1/4, 1/3], z), z, 0, 1)", "z", "1/100", "1/1000", 1e-2),
        ("bilateral_hypergeometric_pfq([1/2, 3/4], [1/4, 1/3], z)", "series(bilateral_hypergeometric_pfq([1/2, 3/4], [1/4, 1/3], z), z, 0, 1)", "z", "im/100", "im/1000", 1e-2),
        ("bilateral_hypergeometric_pfq([1/2], [1/3], z)", "series(bilateral_hypergeometric_pfq([1/2], [1/3], z), z, inf, 1)", "z", "100", "1000", 1e-2),
        ("bilateral_hypergeometric_pfq([1/2], [1/3], z)", "series(bilateral_hypergeometric_pfq([1/2], [1/3], z), z, inf, 1)", "z", "100*im", "1000*im", 1e-2),
        ("hypergeometric_pfq([1/3, 1/2, 1/5], [2, 7/3], z)", "series(hypergeometric_pfq([1/3, 1/2, 1/5], [2, 7/3], z), z, inf, 2)", "z", "-100", "-1000", 1e-5),
        ("fox_h([[[1/3, 1]], []], [[[1/5, 1/2]], []], z)", "series(fox_h([[[1/3, 1]], []], [[[1/5, 1/2]], []], z), z, inf, 2)", "z", "100", "1000", 1e-9),
        ("coulomb_f(1, 1/2, z)", "series(coulomb_f(1, 1/2, z), z, inf, 3)", "z", "100", "1000", 1e-12),
    ];
    let mut bad = vec![];
    for &(f, s, v, far, near, bound) in cases {
        let (a, b) = (rel_err(&mut e, f, s, v, far), rel_err(&mut e, f, s, v, near));
        if !(b < a && b < bound) {
            bad.push(format!("{s}: relative error {a} at {far}, {b} at {near} (bound {bound})"));
        }
    }
    assert!(bad.is_empty(), "{}", bad.join("\n"));
}

/// The inverse functions in the parameter hold for v > 1 (dn) and 0 < v < 1 (nd) and say so; the leading terms of
/// the asymptotic forms.
#[test]
fn conditions_and_leading_terms() {
    let mut e = engine();
    let c = eval(&mut e, "series(inverse_jacobi_dn(x, m), m, 0, 0)");
    assert!(c.starts_with("conditional_expression(") && c.ends_with("x > 1)"), "{c}");
    let c = eval(&mut e, "series(inverse_jacobi_dn(x, m), m, 0, 0, assumptions: x > 1)");
    assert!(!c.contains("conditional_expression"), "{c}");
    let a = eval(&mut e, "asymptotic(fox_h([[[a1, 1]], []], [[[b1, 1/2]], []], z), z -> inf)");
    assert_eq!(a, "gamma(b1 + (1/2)*(1 - a1))*z^(-1 + a1)");
    let a = eval(&mut e, "asymptotic(table(jacobi_dn(u + (2*r + 1)*im*elliptic_k(1 - m) + 2*s*elliptic_k(m), m), r, range(-1, 1), s, range(-1, 1)), u -> 0)");
    // (the test engine prints im as 1im)
    assert_eq!(a.replace("1im", "im"), "[[im/u, im/u, im/u], [-im/u, -im/u, -im/u], [im/u, im/u, im/u]]");
    let a = eval(&mut e, "limit(hypergeometric_u(a, b, x), x -> inf)");
    assert_eq!(a, "conditional_expression(0, re(a) > 0)");
    // U(1/2, 1 + 2i, x) ~ x^(-1/2): small at 10^12 for a complex b
    let u = num(&eval(&mut e, "n(abs(hypergeometric_u(1/2, 1 + 2*im, 10^12)), 10)"), "U");
    assert!(u < 2e-6, "{u}");
}

/// Jacobi's epsilon at the poles u0 = 2 s K + (2 r + 1) i K' of the lattice: the difference of the expansion at two
/// points against the integral of dn^2 between them (quadrature at 30 digits), the error falling with the interval.
#[test]
fn jacobi_epsilon_at_lattice_poles_against_quadrature() {
    let mut e = engine();
    let mut bad = vec![];
    for u0 in ["-2*elliptic_k(1/3) - im*elliptic_k(2/3)", "2*elliptic_k(1/3) + 3*im*elliptic_k(2/3)"] {
        let err = |e: &mut CoreEngine, a: &str, b: &str| {
            let src = format!(
                "s = normal(series(jacobi_epsilon(u + {u0}, 1/3), u, 0, 4)); \
                 q = n_integrate(jacobi_dn({u0} + t, 1/3)^2, [t, {a}, {b}], working_precision: 30); \
                 n(abs(n(rewrite(s, u -> {b}) - rewrite(s, u -> {a}), 30) - q)/abs(q), 5)"
            );
            num(&eval(e, &src), u0)
        };
        let (x, y) = (err(&mut e, "1/100", "1/10"), err(&mut e, "1/1000", "1/100"));
        if !(y < x && y < 1e-10) {
            bad.push(format!("{u0}: {x} on [1/100, 1/10], {y} on [1/1000, 1/100]"));
        }
        // the constant: against the integral of dn^2 from 0 along the straight path (no pole on it); the machine value
        // of jacobi_epsilon is not used (it is off by a period at 2K + 3iK' + 1/100: -94.28 - 0.77i against 102.87 + 2.30i)
        let d = num(&eval(&mut e, &format!("s = normal(series(jacobi_epsilon(u + {u0}, 1/3), u, 0, 4)); w = 1/100 + {u0};             q = n_integrate(jacobi_dn(t*w, 1/3)^2*w, [t, 0, 1], working_precision: 30); n(abs(n(rewrite(s, u -> 1/100), 30) - q)/abs(q), 5)")), u0);
        if d > 1e-12 {
            bad.push(format!("{u0}: constant off by {d}"));
        }
    }
    assert!(bad.is_empty(), "{}", bad.join("\n"));
}

/// The general coefficient of exp of a rational function (a difference_root) against the Taylor coefficients.
#[test]
fn holonomic_coefficients_against_taylor() {
    let mut e = engine();
    for f in ["exp(1/(x^2 + 1))", "exp(x/(1 - x))", "exp(x^2/(1 - x^3))"] {
        let d = eval(&mut e, &format!("c = series_coefficient({f}, [x, 0, n]); simplify(map(k => rewrite(c, n -> k), range(0, 12)) - map(k => series_coefficient({f}, [x, 0, k]), range(0, 12)))"));
        assert_eq!(d, "[0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]", "{f}");
    }
}

/// The one-sided limits of F(phi | m), m > 1, along a vertical ray through a point of the real axis on the cut,
/// against the values at phi0 +- 10^-30 i (the evaluator's complex path).
#[test]
fn elliptic_f_limits_along_rays_against_values() {
    let mut e = engine();
    let cases = [
        ("2 + e1*im", "2", "from_above", "2 + 10^-30*im"),
        ("2 + e1*im", "2", "from_below", "2 - 10^-30*im"),
        ("5 - e1*im", "3", "from_above", "5 - 10^-30*im"),
        ("5 - e1*im", "3", "from_below", "5 + 10^-30*im"),
        ("-2 + e1*im", "2", "from_below", "-2 - 10^-30*im"),
        ("-2 + e1*im", "2", "from_above", "-2 + 10^-30*im"),
    ];
    for (p, m, dir, at) in cases {
        let d = num(&eval(&mut e, &format!("n(abs(elliptic_f({at}, {m}) - limit(elliptic_f({p}, {m}), e1 -> 0, direction: {dir})), 10)")), p);
        assert!(d < 1e-28, "{p}, {m}, {dir}: {d}");
    }
}
