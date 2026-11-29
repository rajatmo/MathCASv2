//! `factor_list`, `factor_square_free_list` and the one-argument `minimal_polynomial` over a finite field.
use mc_api::{Engine, StopFlag};

fn ev(src: &str) -> String {
    let mut e = mc_engine::CoreEngine::new();
    let stop = StopFlag::new();
    e.eval(src, &stop).map(|r| r.printed).unwrap_or_else(|err| format!("error: {err:?}"))
}

#[test]
fn factor_list_over_an_extension_field() {
    // the constant is a field element; the product of the factors gives the polynomial back
    assert_eq!(ev("F = finite_field(17, 3); l = factor_list(x^3 + 5*x + 19, extension: F); [length(l), expand(product(map(q => q[1]^q[2], l))) == x^3 + 5*x + 19]"), "[4, true]");
    assert_eq!(ev("F = finite_field(17, 3); l = factor_list(x^3 + 5*x + 19, extension: F); every(rest(l), q => q[2] == 1 and degree(q[1], x) == 1)"), "true");
    assert_eq!(ev("F = finite_field(17, 3); first(first(factor_list(x^3 + 5*x + 19, extension: F))) == F(1)"), "true");
}

#[test]
fn square_free_list_in_characteristic_two() {
    // x^4 + 1 = (x + 1)^4 over GF(2^3)
    assert_eq!(ev("F = finite_field(2, 3); l = factor_square_free_list(x^4 + 1, extension: F); [length(l), l[2][2], expand(l[2][1]^4) == x^4 + 1]"), "[2, 4, true]");
}

#[test]
fn minimal_polynomial_as_a_function_of_the_slot() {
    // the one-argument form is the pure function; applied to x it is the polynomial of the two-argument form
    assert_eq!(ev("F = finite_field(17, 6); a = F(123); minimal_polynomial(a)(x) == minimal_polynomial(a, x)"), "true");
    // every conjugate of a is a root
    assert_eq!(ev("F = finite_field(17, 6); a = F(123); p = minimal_polynomial(a, x); every(range(0, 5), k => expand(rewrite(p, x -> frobenius_automorphism(a, k))) == F(0))"), "true");
}
