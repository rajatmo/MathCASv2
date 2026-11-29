//! Linear recurrences without closed forms answered by `difference_root`, right-hand sides removed by their
//! annihilators, and indefinite sums of hypergeometric terms that Gosper's algorithm leaves open. Each answer is
//! compared term by term with the original recurrence run forward (`recurrence_table`) or with the summand.
mod common;
use common::Sys;

#[test]
fn r_solve_answers_with_difference_root() {
    let mut s = Sys::new();
    assert_eq!(
        s.run("r_solve(y(n + 3) + n*y(n + 2) + y(n) == factorial(n) and (y(0) == y(1) and y(1) == y(2) and y(2) == 1), y(n), n)"),
        "[[y(n) -> difference_root((FormalY, FormalN) => [(-1 - FormalN)*FormalY(FormalN) + FormalY(1 + FormalN) + (-FormalN - FormalN^2)*FormalY(2 + FormalN) + FormalY(4 + FormalN) == 0, FormalY(0) == 1, FormalY(1) == 1, FormalY(2) == 1, FormalY(3) == 0])(n)]]"
    );
    s.run("s6 = r_solve(y(n + 3) + n*y(n + 2) + y(n) == factorial(n) and (y(0) == y(1) and y(1) == y(2) and y(2) == 1), y(n), n)");
    assert_eq!(
        s.run("table(rewrite(y(n) /. s6[1], n -> k), [k, 0, 12]) - recurrence_table([y(n + 3) + n*y(n + 2) + y(n) == factorial(n), y(0) == 1, y(1) == 1, y(2) == 1], y, [n, 0, 12])"),
        "[0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]"
    );
    // linked values that never meet a known one, and too few values: unevaluated
    assert_eq!(s.run("free_of(r_solve(y(n + 2) + n*y(n + 1) + y(n) == factorial(n) and y(0) == y(1), y(n), n), difference_root)"), "true");
    assert_eq!(s.run("free_of(r_solve(y(n + 2) + n*y(n + 1) + y(n) == factorial(n) and y(0) == 1, y(n), n), difference_root)"), "true");
    // r_solve_value is asked by the library whether a closed form exists: no root object there
    assert_eq!(s.run("free_of(r_solve_value(y(n + 2) + n*y(n + 1) + y(n) == factorial(n) and y(0) == 1 and y(1) == 1, y(n), n), difference_root)"), "true");
}

#[test]
fn difference_root_right_hand_side_removed() {
    let mut s = Sys::new();
    assert_eq!(
        s.run("difference_root(((y, n) => [y(n + 1) - n*y(n) == factorial(n), y(1) == 1]))"),
        "difference_root((FormalY, FormalN) => [(FormalN + FormalN^2)*FormalY(FormalN) + (-2 - 2*FormalN)*FormalY(1 + FormalN) + FormalY(2 + FormalN) == 0, FormalY(1) == 1, FormalY(2) == 2])"
    );
    s.run("q = difference_root(((y, n) => [y(n + 1) - n*y(n) == factorial(n), y(1) == 1]))");
    // its terms are n!, the solution of the original recurrence
    assert_eq!(s.run("table(q(k) - factorial(k), [k, 1, 10])"), "[0, 0, 0, 0, 0, 0, 0, 0, 0, 0]");
    // a polynomial right-hand side stays
    assert_eq!(
        s.run("difference_root(((y, n) => [y(n + 1) - y(n) == n, y(0) == 1]))"),
        "difference_root((FormalY, FormalN) => [-FormalN - FormalY(FormalN) + FormalY(1 + FormalN) == 0, FormalY(0) == 1])"
    );
}

#[test]
fn indefinite_sums_of_hypergeometric_terms() {
    let mut s = Sys::new();
    assert_eq!(
        s.run("sum(factorial(n + 4)*2^n, n)"),
        "difference_root((FormalY, FormalN) => [(10 + 2*FormalN)*FormalY(FormalN) + (-11 - 2*FormalN)*FormalY(1 + FormalN) + FormalY(2 + FormalN) == 0, FormalY(-4) == 0, FormalY(-3) == 1/16])(n)"
    );
    s.run("S = sum(factorial(n + 4)*2^n, n)");
    // the difference of the sum is the summand, from its first term on
    assert_eq!(s.run("table(rewrite(S, n -> k + 1) - rewrite(S, n -> k) - factorial(k + 4)*2^k, [k, -4, 8])"), "[0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]");
    s.run("T = sum(factorial(n)*3^n, n)");
    assert_eq!(s.run("sum(factorial(n)*3^n, n)"), "difference_root((FormalY, FormalN) => [(3 + 3*FormalN)*FormalY(FormalN) + (-4 - 3*FormalN)*FormalY(1 + FormalN) + FormalY(2 + FormalN) == 0, FormalY(0) == 0, FormalY(1) == 1])(n)");
    assert_eq!(s.run("table(rewrite(T, n -> k + 1) - rewrite(T, n -> k) - factorial(k)*3^k, [k, 0, 8])"), "[0, 0, 0, 0, 0, 0, 0, 0, 0]");
    // Gosper's closed forms are untouched
    assert_eq!(s.run("sum(2^k*k, k)"), "(-2 + k)*2^k");
}
