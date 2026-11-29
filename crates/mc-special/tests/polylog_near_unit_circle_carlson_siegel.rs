//! Values that each come from one route, checked by another that shares no code with it: the polylogarithm of an
//! integer order on 0.9 <= |z| <= 1.1 (the expansion about z = 1 in log z) against Euler's reflection and Landen's
//! identity, whose other terms lie inside the unit disc or beyond 1.1 (the defining series and the inversion
//! formula); R_F(x, y, y) as an arccosine against the numeric evaluator of R_F; a theta characteristic [0, b] as a
//! shift of the argument against the lattice sum written out.
use mc_api::{Engine, StopFlag};
use mc_engine::{CoreEngine, EngineConfig};

fn engine() -> CoreEngine {
    CoreEngine::with_config(EngineConfig { threads: 1, ..EngineConfig::default() })
}

fn ev(e: &mut CoreEngine, src: &str) -> String {
    e.eval(src, &StopFlag::new()).map(|v| v.printed).unwrap_or_else(|err| format!("error: {err}"))
}

/// The modulus of the difference of two 30-digit values (each side evaluated on its own), below `tol`.
fn agree(e: &mut CoreEngine, a: &str, b: &str, tol: f64) {
    let src = format!("{{ aa = n({a}, 30); bb = n({b}, 30); n(abs(aa - bb), 5) }}");
    let got = ev(e, &src);
    let v = if got.starts_with("ball(") {
        // ball(mid, rad): the upper end
        let inner = got.trim_start_matches("ball(").trim_end_matches(')');
        let mut it = inner.split(", ");
        let m: f64 = it.next().unwrap().parse().unwrap();
        let r: f64 = it.next().unwrap().parse().unwrap();
        m.abs() + r
    } else {
        got.trim_end_matches('.').parse::<f64>().unwrap_or_else(|_| panic!("{a} against {b}: {got}"))
    };
    assert!(v < tol, "{a} against {b}: difference {got}");
}

#[test]
fn dilogarithm_near_the_unit_circle_by_reflection() {
    let mut e = engine();
    // Li2(z) + Li2(1 - z) = pi^2/6 - log(z) log(1 - z) (DLMF 25.12.6)
    for z in ["-1 + im/10", "1 + im/10", "9/10*exp(2*im)", "21/20*exp(-im)", "101/100 + im/10^5", "99/100*im"] {
        agree(&mut e, &format!("polylog(2, {z})"), &format!("pi^2/6 - log({z})*log(1 - ({z})) - polylog(2, 1 - ({z}))"), 1e-29);
    }
    // z real above 1: the value below the cut (imaginary part -pi log z), log(1 - z) = log(z - 1) + i pi
    for z in ["101/100", "11/10", "21/20", "1 + 1/10^6"] {
        agree(&mut e, &format!("polylog(2, {z})"), &format!("pi^2/6 - log({z})*(log({z} - 1) + im*pi) - polylog(2, 1 - ({z}))"), 1e-29);
    }
}

#[test]
fn trilogarithm_near_the_unit_circle_by_landen_and_inversion() {
    let mut e = engine();
    // Li3(z) + Li3(1 - z) + Li3(1 - 1/z) = zeta(3) + log^3 z/6 + pi^2/6 log z - log^2 z log(1 - z)/2
    for z in ["-1 + im/10", "1 + im/10", "9/10*exp(2*im)", "21/20*exp(-im)"] {
        agree(
            &mut e,
            &format!("polylog(3, {z})"),
            &format!(
                "zeta(3) + log({z})^3/6 + pi^2/6*log({z}) - log({z})^2*log(1 - ({z}))/2 - polylog(3, 1 - ({z})) - polylog(3, 1 - 1/({z}))"
            ),
            1e-29,
        );
    }
    // z real above 1: Li3(z) = Li3(1/z) - pi^2/6 L - L^3/6 with L = log(-z) = log z + i pi below the cut
    for z in ["101/100", "21/20"] {
        agree(
            &mut e,
            &format!("polylog(3, {z})"),
            &format!("polylog(3, 1/({z})) - pi^2/6*(log({z}) + im*pi) - (log({z}) + im*pi)^3/6"),
            1e-29,
        );
    }
}

#[test]
fn integer_orders_on_the_annulus_end_and_match_machine_values() {
    let mut e = engine();
    // around the annulus 0.9 <= |z| <= 1.1 and on its edges, several orders: a value at 30 digits that agrees with
    // the machine evaluator (its own code) to machine accuracy, every call quickly
    for n in [2, 3, 4, 7] {
        for z in ["-1 + im/10", "9/10", "-9/10", "11/10*im", "-11/10", "exp(3*im)", "101/100", "999/1000*exp(im/2)"] {
            let t = std::time::Instant::now();
            let got = ev(&mut e, &format!("n(abs(polylog({n}, n({z}, 30)) - polylog({n}, n({z})))/abs(polylog({n}, n({z}))), 3)"));
            assert!(t.elapsed().as_secs_f64() < 5.0, "polylog({n}, {z}) took {:?}", t.elapsed());
            let v: f64 = got.trim_end_matches('.').parse().unwrap_or_else(|_| panic!("polylog({n}, {z}): {got}"));
            assert!(v < 1e-13, "polylog({n}, {z}): {got}");
        }
    }
}

#[test]
fn carlson_rf_with_two_equal_arguments_is_an_arccosine() {
    let mut e = engine();
    let f = ev(&mut e, "carlson_rf(x, 2, 2)");
    assert!(f.contains("acos") && !f.contains("carlson"), "{f}");
    let g = ev(&mut e, "carlson_rf(x, 2 + 3*im, 2 + 3*im)");
    assert!(g.contains("acos") && !g.contains("carlson"), "{g}");
    // the closed form at points all over the plane (both sides of the negative axis, the ray x/y > 1, near y)
    for y in ["2", "2 + 3*im", "1/2 - im", "-1 - im/100", "7*im"] {
        for x in ["1/2", "3", "5 + im", "-1 + im/3", "-1 - im/3", "-3 + im/10^12", "-3 - im/10^12", "7 - 4*im", "1/1000"] {
            agree(&mut e, &format!("rewrite(carlson_rf(xx, {y}, {y}), xx -> {x})"), &format!("carlson_rf(n({x}, 40), n({y}, 40), n({y}, 40))"), 1e-28);
        }
    }
    // the closed form only for an exact pair that is not a real number <= 0
    assert_eq!(ev(&mut e, "carlson_rf(x, -2, -2)"), "carlson_rf(-2, -2, x)");
    assert_eq!(ev(&mut e, "carlson_rf(x, y, y)"), "carlson_rf(x, y, y)");
}

#[test]
fn regularized_pfq_of_a_matrix_is_taken_elementwise() {
    let mut e = engine();
    let m = ev(&mut e, "hypergeometric_pfq_regularized([1/2, 2/3, 3/4], [4/5, 5/6], [[1/2, -1], [0, 1/2]])");
    assert!(m.starts_with("[[") && m.matches("hypergeometric_pfq_regularized").count() == 3, "{m}");
    agree(&mut e, "hypergeometric_pfq_regularized([1/2, 2/3, 3/4], [4/5, 5/6], [[1/2, -1], [0, 1/2]])[2][1]", "1/(gamma(4/5)*gamma(5/6))", 1e-29);
    // each entry against the series summed directly (z = 1/2 inside the disc)
    agree(
        &mut e,
        "hypergeometric_pfq_regularized([1/2, 2/3, 3/4], [4/5, 5/6], [[1/2, -1], [0, 1/2]])[1][1]",
        "sum(pochhammer(1/2, k)*pochhammer(2/3, k)*pochhammer(3/4, k)/(gamma(4/5 + k)*gamma(5/6 + k)*factorial(k))/2^k, [k, 0, 200])",
        1e-29,
    );
}

#[test]
fn weierstrass_p_of_its_inverse_is_the_argument() {
    let mut e = engine();
    assert_eq!(ev(&mut e, "weierstrass_p(inverse_weierstrass_p(x, [g2, g3]), [g2, g3])"), "x");
    // other invariants: no simplification
    assert!(ev(&mut e, "weierstrass_p(inverse_weierstrass_p(x, [g2, g3]), [g2, 1])").contains("inverse_weierstrass_p"));
    // the antiderivative differentiates back to the integrand
    let got = ev(&mut e, "full_simplify(d(integrate(inverse_weierstrass_p(x, [g2, g3]), x), x))");
    assert_eq!(got, "inverse_weierstrass_p(x, [g2, g3])");
    // and numerically: p(p^-1(x)) = x at a point, by the evaluators
    agree(&mut e, "weierstrass_p(inverse_weierstrass_p(n(7/5, 40), [2, 3]), [2, 3])", "7/5", 1e-29);
}

#[test]
fn modified_lommel_functions_at_large_arguments_end_and_do_not_lose_their_digits() {
    let mut e = engine();
    // every call ends quickly; beyond the reach of the series the call stays (it used to run for ever at 1e5)
    for src in ["lommel_t1(1/2, 1/3, 100000.)", "lommel_t2(1/2, 1/3, 100000.)", "lommel_t2(1/2, 1/3, 1000.)", "lommel_t1(1/2, 1/3, 1000.)"] {
        let t = std::time::Instant::now();
        let got = ev(&mut e, src);
        assert!(t.elapsed().as_secs_f64() < 5.0, "{src} took {:?}", t.elapsed());
        // T is about z^(mu - 1): a value far from that size is cancellation noise (1.1e130 for the second at 1000.)
        if src.starts_with("lommel_t2") && !got.contains("lommel_t2") {
            let v: f64 = got.parse().unwrap();
            assert!(v.abs() < 1.0, "{src}: {got}");
        }
    }
    // T(mu, nu, z) ~ z^(mu - 1) (1 + ((mu - 1)^2 - nu^2)/z^2 + ...) (DLMF 11.9.ii, the modified form): at z = 500 the
    // next term is about 1.4e-11 of the value
    for z in ["300.", "500."] {
        let got = ev(&mut e, &format!("abs(lommel_t2(1/2, 1/3, {z})/({z}^(-1/2)*(1 + (1/4 - 1/9)/{z}^2)) - 1)"));
        let v: f64 = got.parse().unwrap_or_else(|_| panic!("{z}: {got}"));
        assert!(v < 2e-10, "{z}: {got}");
    }
}

#[test]
fn jacobi_epsilon_beyond_the_period_rectangle_against_quadrature_of_dn_squared() {
    let mut e = engine();
    // E(u | m) = integral of dn^2 from 0 to u along the segment (no pole of dn on these segments), machine accuracy
    for (re, im) in [("2*k + 3/10", "3*kp + 1/5"), ("-3*k", "5/2*kp"), ("1/2", "-7/2*kp"), ("4*k + 1/10", "kp/3"), ("3/10", "2/5")] {
        let src = format!(
            "{{ m = 1/3; k = n(elliptic_k(m)); kp = n(elliptic_k(1 - m)); u = {re} + im*({im}); \
             abs(jacobi_epsilon(u, m) - n_integrate(u*jacobi_dn(t*u, m)^2, [t, 0, 1]))/abs(jacobi_epsilon(u, m)) }}"
        );
        let got = ev(&mut e, &src);
        let v: f64 = got.parse().unwrap_or_else(|_| panic!("{re} + i {im}: {got}"));
        assert!(v < 1e-10, "{re} + i ({im}): {got}");
    }
}

#[test]
fn two_infinite_arguments_have_no_one_ray_value() {
    let mut e = engine();
    // a joint limit that does not exist (elliptic_f along phi = m grows, along phi = m^(1/4) goes to 0): the call stays
    for f in ["elliptic_f", "gamma", "gamma_regularized", "bessel_k", "inverse_jacobi_sn", "elliptic_pi"] {
        for (a, b) in [("inf", "inf"), ("-inf", "inf"), ("inf", "-inf"), ("inf", "complex_infinity")] {
            let src = format!("{f}({a}, {b})");
            let got = ev(&mut e, &src);
            assert!(got.contains(&format!("{f}(")) && got.contains("inf"), "{src}: {got}");
        }
    }
    // one infinite argument keeps its value
    assert_eq!(ev(&mut e, "elliptic_f(2, inf)"), "0");
    assert_eq!(ev(&mut e, "gamma(2, inf)"), "0");
    assert_eq!(ev(&mut e, "bessel_k(1/3, inf)"), "0");
}

#[test]
fn coulomb_f_at_infinity_is_its_leading_order() {
    let mut e = engine();
    let a = ev(&mut e, "asymptotic(coulomb_f(l, h, r), r -> inf)");
    assert!(a.starts_with("sin(") && !a.contains("cos"), "{a}");
    // F - sin(theta) = O(1/r) (the next terms are eta/(2r) sin and (l(l+1) + eta^2)/(2r) cos, DLMF 33.11): the largest
    // error over a few points near r = 1e4 is a fifth or less of that near 1e3, and r times it is below that size
    for (l, h) in [("0", "1/2"), ("2", "-3/2")] {
        let worst = |e: &mut CoreEngine, r: f64| -> f64 {
            let mut w = 0.0f64;
            for dr in [0.0, 0.37, 0.81, 1.23] {
                let src = format!(
                    "abs(coulomb_f({l}, {h}, {x}) - rewrite(asymptotic(coulomb_f({l}, hh, rr), rr -> inf), [hh -> {h}, rr -> {x}]))",
                    x = format!("{:.2}", r + dr)
                );
                let got = ev(e, &src);
                w = w.max(got.parse::<f64>().unwrap_or_else(|_| panic!("{l}, {h}, {r}: {got}")));
            }
            w
        };
        let (e3, e4) = (worst(&mut e, 1000.0), worst(&mut e, 10000.0));
        let size: f64 = ev(&mut e, &format!("n((abs({h}) + {l}*({l} + 1) + ({h})^2)/2)")).parse().unwrap();
        assert!(e4 < e3 / 5.0 && e3 * 1000.0 < 1.1 * size && e4 * 10000.0 < 1.1 * size, "l = {l}, eta = {h}: {e3} at 1e3, {e4} at 1e4");
    }
}

#[test]
fn theta_characteristic_without_a_first_row_shifts_the_argument() {
    let mut e = engine();
    // (the test engine prints the unit as 1im)
    let got = ev(&mut e, "siegel_theta([[0, 0], [a, b]], [[im, 1/2], [1/2, im]], [0, 0])").replace("1im", "im");
    assert_eq!(got, "siegel_theta([[im, 1/2], [1/2, im]], [a, b])");
    agree(
        &mut e,
        "siegel_theta([[0, 0], [1/3, 1/5]], [[im, 1/2], [1/2, im]], [1/7, 0])",
        "total(flatten(table(exp(pi*im*dot([j, k], dot([[im, 1/2], [1/2, im]], [j, k])) + 2*pi*im*dot([j, k], [1/3 + 1/7, 1/5])), j, range(-9, 9), k, range(-9, 9))))",
        1e-29,
    );
}
