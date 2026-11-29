//! Second-order equations solved by special functions (Coulomb, Mathieu in algebraic form, spheroidal, Gauss after
//! a power substitution) and linear problems answered by `differential_root`: each solution substituted back into
//! its equation at a point with rational parameters (30 digits), each root object compared with a numerical
//! solution of the original problem or with the closed form of the problem.
mod common;
use common::Sys;

fn all_true(setup: &[&str], cases: &[&str]) {
    let mut s = Sys::new();
    for c in setup {
        s.run(c);
    }
    for c in cases {
        assert_eq!(s.run(c), "true", "{c}");
    }
}

#[test]
fn coulomb_wave_equation() {
    let mut s = Sys::new();
    assert_eq!(
        s.run("d_solve([y''(r) + (1 - (2*η)/r - (l*(l + 1))/r^2)*y(r) == 0], y(r), r)"),
        "[[y(r) -> c(1)*coulomb_f(l, η, r) + c(2)*coulomb_g(l, η, r)]]"
    );
    // k^2 = 4: the functions of 2 r with eta/2
    assert_eq!(
        s.run("d_solve(y''(r) + (4 - 3/r - 2/r^2)*y(r) == 0, y(r), r)"),
        "[[y(r) -> c(1)*coulomb_f(1, 3/4, 2*r) + c(2)*coulomb_g(1, 3/4, 2*r)]]"
    );
    all_true(
        &["s1 = d_solve_value(y''(r) + (1 - 2*η/r - l*(l + 1)/r^2)*y(r) == 0, y(r), r)", "s2 = d_solve_value(y''(r) + (4 - 3/r - 2/r^2)*y(r) == 0, y(r), r)"],
        &[
            "abs(n(rewrite(d(s1, [r, 2]) + (1 - 2*η/r - l*(l + 1)/r^2)*s1, [c(1) -> 1/3, c(2) -> 2/7, η -> 1/2, l -> 1, r -> 7/10]), 30)) < 10^-25",
            "abs(n(rewrite(d(s2, [r, 2]) + (4 - 3/r - 2/r^2)*s2, [c(1) -> 1/3, c(2) -> 2/7, r -> 7/10]), 30)) < 10^-25",
        ],
    );
}

#[test]
fn mathieu_equation_in_algebraic_form() {
    let mut s = Sys::new();
    assert_eq!(
        s.run("d_solve((b + a*x)*y(x) + (-1 + 2*x)*y'(x) + 2*(-1 + x)*x*y''(x) == 0, y(x), x)"),
        "[[y(x) -> c(1)*mathieu_c(-2*b - a, (1/2)*a, acos(x^(1/2))) + c(2)*mathieu_s(-2*b - a, (1/2)*a, acos(x^(1/2)))]]"
    );
    all_true(
        &["s = d_solve_value((b + a*x)*y(x) + (-1 + 2*x)*y'(x) + 2*(-1 + x)*x*y''(x) == 0, y(x), x)"],
        &["abs(n(rewrite((b + a*x)*s + (-1 + 2*x)*d(s, x) + 2*(-1 + x)*x*d(s, [x, 2]), [c(1) -> 1/3, c(2) -> 2/7, a -> 3/5, b -> 1/4, x -> 3/10]), 30)) < 10^-25"],
    );
}

#[test]
fn spheroidal_equation_with_its_eigenvalue() {
    let mut s = Sys::new();
    assert_eq!(
        s.run("d_solve((1 - x^2)*y''(x) - 2*x*y'(x) + (spheroidal_eigenvalue(n_u, m, c) + c^2*(1 - x^2) - m^2/(1 - x^2))*y(x) == 0, y(x), x)"),
        "[[y(x) -> c(1)*spheroidal_ps(n_u, m, c, x) + c(2)*spheroidal_qs(n_u, m, c, x)]]"
    );
    // another value of lambda: no solution in these functions
    assert_eq!(s.run("head(d_solve((1 - x^2)*y''(x) - 2*x*y'(x) + (5 + c^2*(1 - x^2) - m^2/(1 - x^2))*y(x) == 0, y(x), x)) === d_solve"), "true");
    // the first solution substituted back (spheroidal_qs has no numerical values to check)
    all_true(
        &["s = d_solve_value((1 - x^2)*y''(x) - 2*x*y'(x) + (spheroidal_eigenvalue(n_u, m, c) + c^2*(1 - x^2) - m^2/(1 - x^2))*y(x) == 0, y(x), x)"],
        &["abs(n(rewrite((1 - x^2)*d(s, [x, 2]) - 2*x*d(s, x) + (spheroidal_eigenvalue(n_u, m, c) + c^2*(1 - x^2) - m^2/(1 - x^2))*s, [c(1) -> 1, c(2) -> 0, n_u -> 3, m -> 1, c -> 3/2, x -> 3/10]), 20)) < 10^-15"],
    );
}

#[test]
fn gauss_equation_after_a_power_substitution() {
    all_true(
        &["sg = d_solve_value((1 - a^2*z^(2*r))*w''(z) - (-1 + r + 2*s + (1 + r - 2*s)*a^2*z^(2*r))*w'(z)/z + a^2*r^2*z^(-2 + 2*r)*L*w(z) == 0, w(z), z)"],
        &[
            "free_of(sg, d_solve) and not free_of(sg, hypergeometric_2f1)",
            "abs(n(rewrite((1 - a^2*z^(2*r))*d(sg, [z, 2]) - (-1 + r + 2*s + (1 + r - 2*s)*a^2*z^(2*r))*d(sg, z)/z + a^2*r^2*z^(-2 + 2*r)*L*sg, [c(1) -> 1/3, c(2) -> 2/7, a -> 3/5, r -> 3/4, s -> 1/7, L -> 5/3, z -> 2/5]), 30)) < 10^-25",
        ],
    );
}

#[test]
fn linear_problems_without_closed_forms_give_differential_root() {
    let mut s = Sys::new();
    assert_eq!(
        s.run("d_solve(y'''(x) - x^2*y'(x) - y(x) - cos(x) == 0 and y(0) == 0 and y'(0) == 1 and y''(0) == 0, y, x)"),
        "[[y -> differential_root((FormalY, FormalX) => [-FormalY(FormalX) + (-2 - FormalX^2)*FormalY'(FormalX) + (-1 - 4*FormalX)*FormalY''(FormalX) + (1 - FormalX^2)*FormalY'''(FormalX) + derivative(5)(FormalY)(FormalX) == 0, FormalY(0) == 0, FormalY'(0) == 1, FormalY''(0) == 0, FormalY'''(0) == 1, FormalY''''(0) == 1])]]"
    );
    all_true(
        &[
            "s5 = d_solve(y'''(x) - x^2*y'(x) - y(x) - cos(x) == 0 and y(0) == 0 and y'(0) == 1 and y''(0) == 0, y, x)",
            "s6 = n_dsolve(y'''(x) - x^2*y'(x) - y(x) - cos(x) == 0 and y(0) == 0 and y'(0) == 1 and y''(0) == 0, y, [x, 0, 1])",
        ],
        &["abs((y /. s5[1])(0.7) - (y /. s6[1])(0.7)) < 10^-6"],
    );
    // d_solve_value is asked by the library whether a closed form exists: no root object there
    assert_eq!(
        s.run("free_of(d_solve_value(y'''(x) - x^2*y'(x) - y(x) - cos(x) == 0 and y(0) == 0 and y'(0) == 1 and y''(0) == 0, y(x), x), differential_root)"),
        "true"
    );
    // without all the values at one point: unevaluated
    assert_eq!(
        s.run("free_of(d_solve(y'''(x) - x^2*y'(x) - y(x) - cos(x) == 0 and y(0) == 0 and y'(1) == 1 and y''(0) == 0, y, x), differential_root)"),
        "true"
    );
}

#[test]
fn right_hand_sides_removed_by_their_annihilators() {
    let mut s = Sys::new();
    assert_eq!(
        s.run("differential_root(((y, x) => [y'(x) - y(x) - cos(x) == 0, y(0) == 1]))"),
        "differential_root((FormalY, FormalX) => [-FormalY(FormalX) + FormalY'(FormalX) - FormalY''(FormalX) + FormalY'''(FormalX) == 0, FormalY(0) == 1, FormalY'(0) == 2, FormalY''(0) == 2])"
    );
    // a polynomial right-hand side stays
    assert_eq!(
        s.run("differential_root(((y, x) => [x + y(x) + y'(x) == 0, y(0) == 1]))"),
        "differential_root((FormalY, FormalX) => [FormalX + FormalY(FormalX) + FormalY'(FormalX) == 0, FormalY(0) == 1])"
    );
    // the values against the closed form of the problem
    all_true(
        &["h = differential_root(((y, x) => [y'(x) - y(x) - cos(x) == 0, y(0) == 1]))", "k = differential_root(((y, x) => [y''(x) + y(x) - exp(2*x)*x == 0, y(0) == 1, y'(0) == 0]))"],
        &[
            "abs(h(0.7) - n((3*exp(7/10) + sin(7/10) - cos(7/10))/2)) < 10^-10",
            "abs(k(0.7) - n(rewrite(d_solve_value([y''(x) + y(x) - exp(2*x)*x == 0, y(0) == 1, y'(0) == 0], y(x), x), x -> 7/10))) < 10^-10",
        ],
    );
}

#[test]
fn derivatives_of_differential_root_in_a_parameter() {
    // y' + a y + x = 0, y(0) = 1 has the closed form ex: the derivatives in a against those of ex
    all_true(
        &["f = differential_root(((y, x) => [x + a*y(x) + y'(x) == 0, y(0) == 1]))", "ex = (1 - 1/a^2)*exp(-a*x) - x/a + 1/a^2"],
        &[
            "head(head(d(f(x), a))) === differential_root",
            "abs(rewrite(d(f(x), a), [a -> 0.6, x -> 0.7]) - n(rewrite(d(ex, a), [a -> 3/5, x -> 7/10]))) < 10^-10",
            "abs(rewrite(d(f(x), x, a), [a -> 0.6, x -> 0.7]) - n(rewrite(d(ex, x, a), [a -> 3/5, x -> 7/10]))) < 10^-10",
            "abs(rewrite(d(f(x), a, x), [a -> 0.6, x -> 0.7]) - n(rewrite(d(ex, x, a), [a -> 3/5, x -> 7/10]))) < 10^-10",
            "abs(rewrite(d(f(x), [a, 2]), [a -> 0.6, x -> 0.7]) - n(rewrite(d(ex, [a, 2]), [a -> 3/5, x -> 7/10]))) < 10^-10",
            "abs(rewrite(d(f(x), [a, 2]), [a -> 1.3, x -> -0.4]) - n(rewrite(d(ex, [a, 2]), [a -> 13/10, x -> -2/5]))) < 10^-10",
        ],
    );
    // a parameter in the values only: y' + x y = 0, y(0) = b, so dy/db = exp(-x^2/2)
    all_true(
        &["u = differential_root(((y, x) => [y'(x) + x*y(x) == 0, y(0) == b]))"],
        &["abs(rewrite(d(u(x), b), x -> 0.9) - n(exp(-81/200))) < 10^-10"],
    );
}
