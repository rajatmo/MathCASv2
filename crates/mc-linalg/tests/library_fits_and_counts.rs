//! Library functions of linear algebra and statistics: fit with norm functions and at a working precision, the
//! pseudo-inverse of a quantity matrix, bin_counts of a large grid as a sparse array.
mod common;
use common::Sys;

#[test]
fn fit_with_norm_functions() {
    let mut s = Sys::new();
    s.run("data = [[0, 1], [1, 0], [3, 2], [5, 4]]");
    // least absolute deviations: -1 + x (residuals 2, 0, 0, 0), the only line of sum 2 through two data points
    s.holds("abs(coefficient(fit(data, [1, x], x, norm_function: &(norm(&1, 1))), x, 0) + 1) < 1e-12");
    s.holds("abs(coefficient(fit(data, [1, x], x, norm_function: &(norm(&1, 1))), x, 1) - 1) < 1e-12");
    // Huber with M = 0.1: -0.8 + 0.95 x (the gradient 0.2 - 0.2 - 0.1 + 0.1 = 0 and -0.2 - 0.3 + 0.5 = 0)
    s.run("h = fit(data, [1, x], x, norm_function: [\"HuberPenalty\", 0.1])");
    s.holds("abs(coefficient(h, x, 0) + 0.8) < 1e-9 and abs(coefficient(h, x, 1) - 0.95) < 1e-9");
    // the inf-norm: 0.2 + 0.6 x (residuals 0.8, -0.8, 0, 0.8)
    s.run("c = fit(data, [1, x], x, norm_function: &(norm(&1, inf)))");
    s.holds("abs(coefficient(c, x, 0) - 0.2) < 1e-12 and abs(coefficient(c, x, 1) - 0.6) < 1e-12");
    // the 2-norm is least squares
    s.holds("fit(data, [1, x], x, norm_function: &(norm(&1))) === fit(data, [1, x], x)");
}

#[test]
fn fit_at_a_working_precision_with_a_vanishing_basis_function() {
    let mut s = Sys::new();
    s.run("data = [[-pi, 4], [-pi/2, 0], [0, 1], [pi/2, -1], [pi, -4]]");
    s.run("f = fit(n(data, 24), [sin(x/2), sin(x), sin(2x)], x)");
    s.holds("free_of(f, sin(2*x))");
    // -4 sin(x/2) + (2 sqrt(2) - 1/2) sin(x) by hand
    s.holds("abs(coefficient(f, sin(x), 1) - (2*sqrt(2) - 1/2)) < 1e-20 and abs(coefficient(f, sin(x/2), 1) + 4) < 1e-20");
}

#[test]
fn pseudo_inverse_of_quantities() {
    let mut s = Sys::new();
    assert_eq!(
        s.run("pseudo_inverse(quantity_array([[1, 2], [3, 4], [5, 6]], [\"Meters\", \"Seconds\"]))"),
        "[[quantity(-4/3, \"Meters\"^-1), quantity(-1/3, \"Meters\"^-1), quantity(2/3, \"Meters\"^-1)], [quantity(13/12, \"Seconds\"^-1), quantity(1/3, \"Seconds\"^-1), quantity(-5/12, \"Seconds\"^-1)]]"
    );
}

#[test]
fn bin_counts_of_a_large_grid_is_sparse() {
    let mut s = Sys::new();
    s.run("sp = sparse_array([[i_, i_] :> i, [i_, j_] when j == i + 1 :> i - 1], [100, 10], 3)");
    s.run("bc = bin_counts(sp)");
    assert_eq!(s.run("[head(bc), bc[2], bc[4][2][1], bc[4][3]]"), "[sparse_array, [4, 5, 4, 4, 4, 5, 6, 7, 8, 9], [0, 0, 1, 1, 11], [1, 1, 1, 90, 1, 1, 1, 1, 1, 1, 1]]");
    assert_eq!(s.run("total(bc[4][3])"), "100");
    // a small grid stays dense
    assert_eq!(s.run("bin_counts([[1, 2], [2, 3], [2.5, 3.5]])"), "[[0, 0, 0], [0, 1, 0], [0, 0, 2]]");
}
