//! Matrix functions of rational matrices whose characteristic polynomial has an irreducible factor of degree 5 or
//! more: the Lagrange-Sylvester form in root sums, checked against the machine and 40-digit computations.
mod common;
use common::Sys;
use std::time::{Duration, Instant};

#[test]
fn matrix_log_of_an_order_8_matrix_in_root_sums() {
    let mut s = Sys::new();
    s.run("mat = [[0, 0, 0, -2, -2, 0, 2, -1], [0, -2, 4, 2, -2, 2, 5, 2], [4, 0, 0, 2, 4, -3, -2, 6], [-2, -2, 2, -2, -1, -4, 0, 2], [0, -2, 2, -1, 0, 2, -2, -2], [0, -4, 1, 2, -2, 2, -4, 0], [0, 1, 0, 0, 2, 0, -4, 0], [-1, 0, -2, 0, 0, 0, -4, -2]]");
    let t = Instant::now();
    s.run("ml = matrix_log(mat)");
    assert!(t.elapsed() < Duration::from_secs(5), "{:?}", t.elapsed());
    s.holds("not free_of(ml, root_sum)");
    // the values against the logarithm of the machine matrix and of the 40-digit matrix
    s.holds("max(abs(flatten(n(ml) - matrix_log(n(mat))))) < 1e-10");
    s.holds("max(abs(flatten(n(ml, 30) - matrix_log(n(mat, 40))))) < 1e-25");
    s.holds("max(abs(flatten(matrix_exp(n(ml)) - mat))) < 1e-9");
    // the cell that reads it: an undefined mexp1 is not the logarithm
    assert_eq!(s.run("is_matrix(mat, is_number) and precision(mat) == inf and mexp1 === matrix_log(mat)"), "false");
}

#[test]
fn matrix_exp_of_an_order_5_matrix_in_root_sums() {
    let mut s = Sys::new();
    // x^5 - x - 1 (irreducible) is the characteristic polynomial of the companion matrix
    s.run("c = [[0, 0, 0, 0, 1], [1, 0, 0, 0, 1], [0, 1, 0, 0, 0], [0, 0, 1, 0, 0], [0, 0, 0, 1, 0]]");
    s.run("me = matrix_function(exp, c)");
    s.holds("not free_of(me, root_sum)");
    s.holds("max(abs(flatten(n(me, 30) - matrix_exp(n(c, 40))))) < 1e-25");
}
