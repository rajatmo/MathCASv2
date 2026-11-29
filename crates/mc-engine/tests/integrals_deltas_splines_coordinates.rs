//! Integrals and transforms checked by routes that share no code with how they are computed: an antiderivative by
//! differentiation, numbers against values computed independently at 30 digits (quadrature of the defining
//! integral, a Bromwich integral on two lines, the roots of the delta's argument by Newton's method), a spline's
//! exact integral against quadrature of its values, a change of coordinates against the original integral.
use mc_api::{Engine, StopFlag};
use mc_engine::CoreEngine;

fn ev(e: &mut CoreEngine, src: &str) -> String {
    e.eval(src, &StopFlag::new()).map(|r| r.printed).unwrap_or_else(|err| format!("error: {err:?}"))
}

fn holds(e: &mut CoreEngine, src: &str) {
    assert_eq!(ev(e, src), "true", "{src}");
}

#[test]
fn exponential_over_a_shifted_linear_factor() {
    let mut e = CoreEngine::new();
    let v = ev(&mut e, "integrate(exp(u)/(u + a), u)");
    assert!(v.contains("exp_integral_ei") && !v.contains("integrate"), "{v}");
    holds(&mut e, "simplify(d(integrate(exp(u)/(u + a), u), u) - exp(u)/(u + a)) === 0");
    holds(&mut e, "simplify(d(integrate(exp(2*u)/(3*u - 1), u), u) - exp(2*u)/(3*u - 1)) === 0");
}

#[test]
fn quadrature_beyond_the_machine_range() {
    let mut e = CoreEngine::new();
    // mpmath at 40 digits, the peak at t = 1 split out: 1.2372749029472463985918316546748e1301
    holds(&mut e, "abs(n_integrate(exp(-3000*(t^2 - 2*t))/(t^2 + 1), [t, 0, 3])/(12372749029472463985918316546748*10^1270) - 1) < 10^-12");
}

#[test]
fn delta_of_a_transcendental_argument_on_the_line() {
    let mut e = CoreEngine::new();
    // zeros 0 and -0.739085133215160641655 (x + cos x), slopes 1 and r (1 - sin r): 1.80844549406104453977
    holds(&mut e, "abs(integrate(dirac_delta(x^2 + x*cos(x)), [x, -inf, inf]) - 18084454940610445397693900334/10^28) < 10^-14");
}

#[test]
fn two_sided_inverse_of_a_gaussian_over_s() {
    let mut e = CoreEngine::new();
    // the Bromwich integral on re(s) = 1/2 and on re(s) = -1/2 (mpmath): 1.58864401490566677620584190975
    holds(&mut e, "abs(inverse_bilateral_laplace_transform(11*(exp(s^2) - 1)/s, s, -1.5) - 1.5886440149056668) < 10^-12");
}

#[test]
fn hilbert_transform_through_the_derivative() {
    let mut e = CoreEngine::new();
    // H(acot)(s) = -(1/2) log(1 + s^-2): its own Hilbert transform -acot back is checked by quadrature at s = 0.7
    holds(&mut e, "simplify(inverse_hilbert_transform(acot(t), t, s) - log(1 + s^-2)/2) === 0");
    holds(&mut e, "{ let g = rewrite(hilbert_transform(acot(t), t, s), s -> 7/10); let q = (n_integrate(acot(t)/(7/10 - t), [t, -inf, 0, 7/10 - 10^-6]) + n_integrate(acot(t)/(7/10 - t), [t, 7/10 + 10^-6, inf]))/pi; abs(n(g) - q) < 10^-4 }");
}

#[test]
fn exact_integral_of_a_spline() {
    let mut e = CoreEngine::new();
    ev(&mut e, "ifun = interpolation([[0, 0], [1, 1], [2, 3], [3, 4], [4, 3], [5, 0]]); null");
    holds(&mut e, "abs(integrate(ifun(x), [x, 0, 5]) - n_integrate(ifun(x), [x, 0, 1, 2, 3, 4, 5])) < 10^-12");
    holds(&mut e, "abs(integrate(ifun(x), [x, 1/2, 7/2]) - n_integrate(ifun(x), [x, 1/2, 1, 2, 3, 7/2])) < 10^-12");
    holds(&mut e, "abs(integrate(ifun(x), [x, 7/2, 1/2]) + integrate(ifun(x), [x, 1/2, 7/2])) < 10^-14");
}

#[test]
fn named_coordinates_of_the_plane() {
    let mut e = CoreEngine::new();
    assert_eq!(
        ev(&mut e, "integrate_change_variables(inactive(integrate)(x^2 + y^2, [x, 0, 1], [y, 0, sqrt(1 - x^2)]), [r, θ], \"Cartesian\" -> \"Polar\")"),
        "inactive(integrate)(r^3, [r, 0, 1], [θ, 0, (1/2)*pi])"
    );
    holds(&mut e, "activate(integrate_change_variables(inactive(integrate)(x^2 + y^2, [x, 0, 1], [y, 0, sqrt(1 - x^2)]), [r, θ], \"Cartesian\" -> \"Polar\")) === integrate(x^2 + y^2, [x, 0, 1], [y, 0, sqrt(1 - x^2)])");
    assert_eq!(
        ev(&mut e, "integrate_change_variables(inactive(n_integrate)(sqrt(x^2 + y^2), [x, 0, 2], [y, -sqrt(4 - x^2), 0]), [r, θ], \"Cartesian\" -> \"Polar\")"),
        "inactive(n_integrate)(r^2, [r, 0, 2], [θ, (-1/2)*pi, 0])"
    );
    // a triangle is no polar rectangle: unevaluated
    let v = ev(&mut e, "integrate_change_variables(inactive(integrate)(x, [x, 0, 1], [y, 0, x]), [r, θ], \"Cartesian\" -> \"Polar\")");
    assert!(v.starts_with("integrate_change_variables("), "{v}");
    holds(&mut e, "{ let w = integrate_change_variables(inactive(integrate)(x + y, x, y), [u, v], \"Cartesian\" -> \"PlanarParabolic\"); simplify(w[1] - ((u^2 - v^2)/2 + u*v)*(u^2 + v^2)) === 0 }");
}
