//! The sectors of the expansions at infinity of Bessel-type functions and gamma quotients, checked against the
//! numeric values of the functions (the evaluators share no code with the expansions): inside the sector the relative
//! error at two points farther and farther out is small and falls; just outside it does not (the expansion at +inf is
//! not the function there). On the negative axis the series at -inf give the forms that hold there (the connection
//! formulas of DLMF 10.11, 10.34 and the reflection formula 5.5.3), checked the same way.
use mc_api::{Engine, StopFlag};
use mc_engine::{CoreEngine, EngineConfig};

fn engine() -> CoreEngine {
    CoreEngine::with_config(EngineConfig { threads: 1, ..EngineConfig::default() })
}

/// The relative error of `normal(series(f, x, x0, k))` against `value` (an expression of the point) at `x = s`, at 30
/// digits.
fn rel_err(e: &mut CoreEngine, f: &str, x0: &str, k: u32, value: &str, s: &str) -> f64 {
    let src = format!(
        "ss = normal(series({f}, x, {x0}, {k})); vv = n(rewrite({value}, [x -> ({s})]), 30); \
         n(abs(vv - n(rewrite(ss, [x -> ({s})]), 30))/abs(vv), 5)"
    );
    let got = e.eval(&src, &StopFlag::new()).map(|v| v.printed).unwrap_or_else(|err| format!("error: {err}"));
    got.trim_end_matches('.').parse::<f64>().unwrap_or_else(|_| panic!("{f} at {x0}, x = {s}: {got}"))
}

/// (function, order, two points inside the sector, two points outside it): inside the error falls below 1e-6, outside
/// it stays above 0.1 at both points.
#[test]
fn expansions_at_infinity_hold_in_their_sectors_only() {
    let mut e = engine();
    let cases: &[(&str, u32, [&str; 2], [&str; 2])] = &[
        // J, Y: |ph x| < pi (DLMF 10.17.3-4); outside: the negative axis itself, ph = pi
        ("bessel_j(1/3, x)", 3, ["100*exp(9*im*pi/10)", "1000*exp(9*im*pi/10)"], ["-100", "-1000"]),
        ("bessel_y(1/3, x)", 3, ["100*exp(-9*im*pi/10)", "1000*exp(-9*im*pi/10)"], ["-100", "-1000"]),
        // I: |ph x| < pi/2 (DLMF 10.40.1)
        ("bessel_i(1/3, x)", 3, ["100*exp(2*im*pi/5)", "1000*exp(2*im*pi/5)"], ["100*exp(3*im*pi/5)", "1000*exp(3*im*pi/5)"]),
        // Stirling's series of a gamma quotient: |ph x| < pi (DLMF 5.11.13); outside: the negative axis between poles
        ("pochhammer(x, 1/3)", 3, ["100*exp(9*im*pi/10)", "1000*exp(9*im*pi/10)"], ["-401/4", "-4001/4"]),
        ("beta(-1/2, x)", 3, ["100*exp(-9*im*pi/10)", "1000*exp(-9*im*pi/10)"], ["-401/4", "-4001/4"]),
        // Hermite functions: |ph x| < 3 pi/4 (U at infinity, DLMF 13.7.3 with 12.7.14)
        ("hermite_h(1/3, x)", 3, ["20*exp(7*im*pi/10)", "40*exp(7*im*pi/10)"], ["5*exp(17*im*pi/20)", "7*exp(17*im*pi/20)"]),
    ];
    let mut bad = vec![];
    for &(f, k, inside, outside) in cases {
        let (a, b) = (rel_err(&mut e, f, "inf", k, f, inside[0]), rel_err(&mut e, f, "inf", k, f, inside[1]));
        if !(b < a && b < 1e-6) {
            bad.push(format!("{f} inside: relative error {a} at {}, {b} at {}", inside[0], inside[1]));
        }
        let (c, d) = (rel_err(&mut e, f, "inf", k, f, outside[0]), rel_err(&mut e, f, "inf", k, f, outside[1]));
        if !(c > 0.1 && d > 0.1) {
            bad.push(format!("{f} outside: relative error {c} at {}, {d} at {} (expected no agreement)", outside[0], outside[1]));
        }
    }
    assert!(bad.is_empty(), "{}", bad.join("
"));
}

/// The series at -inf (the forms on the negative axis) against the values at -100 and -1000 (the Hankel functions
/// against J +- i Y there, which the evaluator gives directly).
#[test]
fn expansions_at_minus_infinity_against_values() {
    let mut e = engine();
    let cases: &[(&str, &str, &str, &str)] = &[
        ("bessel_j(1/3, x)", "bessel_j(1/3, x)", "-100", "-1000"),
        ("bessel_y(1/3, x)", "bessel_y(1/3, x)", "-100", "-1000"),
        ("bessel_i(1/3, x)", "bessel_i(1/3, x)", "-100", "-1000"),
        ("bessel_k(1/3, x)", "bessel_k(1/3, x)", "-100", "-1000"),
        ("hankel_h1(1/3, x)", "bessel_j(1/3, x) + im*bessel_y(1/3, x)", "-100", "-1000"),
        ("hankel_h2(1/3, x)", "bessel_j(1/3, x) - im*bessel_y(1/3, x)", "-100", "-1000"),
        ("bessel_j(2, x)", "bessel_j(2, x)", "-100", "-1000"),
        // between the poles of the gamma quotients (-100.25, -1000.25)
        ("pochhammer(x, 1/3)", "pochhammer(x, 1/3)", "-401/4", "-4001/4"),
        ("beta(-1/2, x)", "beta(-1/2, x)", "-401/4", "-4001/4"),
    ];
    let mut bad = vec![];
    for &(f, value, p1, p2) in cases {
        let (a, b) = (rel_err(&mut e, f, "-inf", 3, value, p1), rel_err(&mut e, f, "-inf", 3, value, p2));
        if !(b < a && b < 1e-9) {
            bad.push(format!("{f} at -inf: relative error {a} at {p1}, {b} at {p2}"));
        }
    }
    assert!(bad.is_empty(), "{}", bad.join("\n"));
}
