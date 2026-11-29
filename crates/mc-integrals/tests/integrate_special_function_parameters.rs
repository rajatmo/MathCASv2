//! Antiderivatives of special functions with symbolic parameters (Lommel, inverse Weierstrass, elliptic log,
//! complete Carlson R_K) and the sinc kernel on prolate spheroidal functions. Each answer is checked without the
//! code that found it: the derivative of the antiderivative against the integrand at a point, and the difference
//! of its values against a quadrature of the integrand, both to 30 digits with the parameters at rational values.
mod common;
use common::Sys;

/// `[derivative residual, quadrature residual]` both below 10^-25.
const CHECK: &str = "chk(f_, x_, ps_) := {
  let F = integrate(f, x)
  let g = rewrite(f, ps)
  let G = rewrite(F, ps)
  let r1 = n(rewrite(d(G, x) - g, x -> 7/10), 30)
  let r2 = n(rewrite(G, x -> 9/10) - rewrite(G, x -> 3/10) - n_integrate(g, [x, 3/10, 9/10], working_precision: 30), 30)
  free_of(F, integrate) and abs(r1) < 10^-25 and abs(r2) < 10^-25
}";

fn checked(cases: &[&str]) {
    let mut s = Sys::new();
    s.run(CHECK);
    for c in cases {
        assert_eq!(s.run(c), "true", "{c}");
    }
}

#[test]
fn lommel_series_integrated_termwise() {
    checked(&[
        "chk(lommel_s1(m, n_u, x), x, [m -> 1/3, n_u -> 1/5])",
        "chk(x^(α - 1)*lommel_s1(m, n_u, x), x, [m -> 1/3, n_u -> 1/5, α -> 3/2])",
        "chk(lommel_t1(m, n_u, x), x, [m -> 1/3, n_u -> 1/5])",
        "chk(x^(α - 1)*lommel_t1(m, n_u, x), x, [m -> 1/3, n_u -> 1/5, α -> 3/2])",
        "chk(x^2*lommel_t1(m, n_u, x), x, [m -> 5/4, n_u -> 2/3])",
        "chk(lommel_s2(m, n_u, x), x, [m -> 1/3, n_u -> 1/5])",
    ]);
}

#[test]
fn lommel_forms() {
    let mut s = Sys::new();
    assert_eq!(
        s.run("integrate(lommel_t1(m, n_u, x), x) === hypergeometric_pfq([1, (1/2)*(2 + m)], [1 + (1/2)*(2 + m), (1/2)*(3 + m + n_u), (1/2)*(3 + m - n_u)], (1/4)*x^2)*x^(2 + m)/((2 + m)*(-n_u^2 + (1 + m)^2))"),
        "true"
    );
    // S with an integer nu: the Bessel part has no form here, the call stays
    assert_eq!(s.run("not free_of(integrate(lommel_s2(m, 2, x), x), integrate)"), "true");
}

#[test]
fn inverse_weierstrass_and_complete_carlson_by_parts() {
    checked(&[
        "chk(inverse_weierstrass_p(x, [g2, g3]), x, [g2 -> 2, g3 -> 3])",
        "chk(carlson_rk(x, y), x, [y -> 2])",
        "chk(carlson_rk(y, x), x, [y -> 2])",
    ]);
    let mut s = Sys::new();
    assert_eq!(
        s.run("integrate(inverse_weierstrass_p(x, [g2, g3]), x) === x*inverse_weierstrass_p(x, [g2, g3]) + weierstrass_zeta(inverse_weierstrass_p(x, [g2, g3]), [g2, g3])"),
        "true"
    );
}

#[test]
fn elliptic_log_with_its_second_coordinate_a_parameter() {
    // y is an independent argument: the derivative 1/(2 y) of the definition, checked by differentiation
    let mut s = Sys::new();
    s.run("F = integrate(elliptic_log([x, y], [a, b]), x)");
    assert_eq!(s.run("F === y*elliptic_log([x, y], [a, b])^2"), "true");
    assert_eq!(s.run("simplify(d(F, x) - elliptic_log([x, y], [a, b]))"), "0");
}

#[test]
fn sinc_kernel_on_prolate_spheroidal_functions() {
    let mut s = Sys::new();
    assert_eq!(
        s.run("integrate(sinc(c*(t - x))*spheroidal_ps(2, 0, c, x), [x, -1, 1]) === 2*spheroidal_s1(2, 0, c, 1)^2*spheroidal_ps(2, 0, c, t)"),
        "true"
    );
    // the eigenvalue relation against a quadrature (machine precision: the high-precision values near x = -1 are
    // not available)
    for (n, c, t) in [("2", "3/2", "3/10"), ("3", "5/2", "7/10"), ("0", "1", "-2/5")] {
        let src = format!(
            "abs(n_integrate(sinc({c}*({t} - x))*spheroidal_ps({n}, 0, {c}, x), [x, -1, 1]) - n(integrate(sinc(c*(t - x))*spheroidal_ps({n}, 0, c, x), [x, -1, 1]) /. [c -> {c}, t -> {t}])) < 10^-12"
        );
        assert_eq!(s.run(&src), "true", "{src}");
    }
    // a kernel of another frequency is not the eigenvalue relation
    assert_eq!(s.run("not free_of(integrate(sinc(2*(t - x))*spheroidal_ps(2, 0, 3, x), [x, -1, 1]), integrate)"), "true");
}

#[test]
fn inexact_parameters_give_the_numerical_integral() {
    let mut s = Sys::new();
    // the bilateral series continued off the unit circle; the value agrees with a quadrature of the same function
    s.run("v = integrate(bilateral_hypergeometric_pfq([0.5, 0.75], [0.25, 0.3], z), [z, 1/3, 1/2])");
    assert_eq!(s.run("abs(v - (1.3667012052596474 + 0.5738532675415955*im)) < 10^-12"), "true");
    assert_eq!(s.run("abs(v - n_integrate(bilateral_hypergeometric_pfq([0.5, 0.75], [0.25, 0.3], z), [z, 1/3, 1/2])) < 10^-10"), "true");
}
