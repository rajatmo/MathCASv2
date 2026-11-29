//! Angular momentum coefficients with symbolic arguments (selection rules as conditions, sampled against the
//! numeric rule), the conditional limit of a periodic continued fraction and Spanish ordinal names.
use mc_api::{Engine, StopFlag};

fn ev(src: &str) -> String {
    let mut e = mc_engine::CoreEngine::new();
    let stop = StopFlag::new();
    e.eval(src, &stop).map(|r| r.printed).unwrap_or_else(|err| format!("error: {err:?}"))
}

#[test]
fn one_symbolic_magnetic_number_is_forced() {
    assert_eq!(ev("clebsch_gordan([5, 0], [4, m], [1, 0])"), "piecewise([[(1/33)*165^(1/2), m == 0]], 0)");
    // a forced number that breaks the rules (|m| > j) gives 0 for every m
    assert_eq!(ev("clebsch_gordan([1, 0], [1, m], [1, 5])"), "0");
    assert_eq!(ev("three_j_symbol([1, 0], [1, m], [1, 0])"), "0");
}

#[test]
fn stretched_coupling_agrees_with_the_numeric_rule_at_samples() {
    // on the bounds (m1 = -j1, m2 = j2), inside, and with half-integers
    for (j1, m1, j2, m2) in [("1", "-1", "2", "2"), ("1", "0", "2", "1"), ("1/2", "1/2", "3/2", "-1/2"), ("2", "2", "1", "-1"), ("0", "0", "1/2", "1/2")] {
        let sym = format!("rewrite(clebsch_gordan([j1, m1], [j2, m2], [j1 + j2, m1 + m2]), [j1 -> {j1}, m1 -> {m1}, j2 -> {j2}, m2 -> {m2}])");
        let num = format!("clebsch_gordan([{j1}, {m1}], [{j2}, {m2}], [{j1} + {j2}, {m1} + {m2}])");
        assert_eq!(ev(&format!("simplify({sym} - {num})")), "0", "{j1} {m1} {j2} {m2}");
        let sym3 = format!("rewrite(three_j_symbol([j1, m1], [j2, m2], [j1 + j2, -m1 - m2]), [j1 -> {j1}, m1 -> {m1}, j2 -> {j2}, m2 -> {m2}])");
        let num3 = format!("three_j_symbol([{j1}, {m1}], [{j2}, {m2}], [{j1} + {j2}, -({m1}) - ({m2})])");
        assert_eq!(ev(&format!("simplify({sym3} - {num3})")), "0", "3j {j1} {m1} {j2} {m2}");
    }
    // off the conditions the value is 0: m1 beyond j1, and a non-integer j1 + m1
    assert_eq!(ev("rewrite(clebsch_gordan([j1, m1], [j2, m2], [j1 + j2, m1 + m2]), [j1 -> 1, m1 -> 2, j2 -> 1, m2 -> 0])"), "0");
    assert_eq!(ev("rewrite(clebsch_gordan([j1, m1], [j2, m2], [j1 + j2, m1 + m2]), [j1 -> 1, m1 -> 1/2, j2 -> 1, m2 -> 0])"), "0");
}

#[test]
fn six_j_with_one_symbolic_entry_lists_the_allowed_values() {
    assert_eq!(
        ev("six_j_symbol([1, 2, 3], [2, m, 2])"),
        "piecewise([[(1/105)*21^(1/2), m == 1], [(-1/35)*14^(1/2), m == 2], [(2/35)*6^(1/2), m == 3]], 0)"
    );
    // outside the triangle conditions nothing is allowed
    assert!(ev("six_j_symbol([1, 1, 1], [1, 1, m])").starts_with("piecewise("));
}

#[test]
fn periodic_continued_fraction_condition() {
    assert_eq!(
        ev("continued_fraction_k(a, [n, 1, inf], generate_conditions: true)"),
        "conditional_expression(2/(a + (4 + a^2)^(1/2)), abs(a - (4 + a^2)^(1/2)) - abs(a + (4 + a^2)^(1/2)) < 0)"
    );
    // the limit is the fixed point of z = 1/(a + z)
    assert_eq!(ev("simplify(2/(3 + (4 + 3^2)^(1/2)) - 1/(3 + 2/(3 + (4 + 3^2)^(1/2))))"), "0");
}

#[test]
fn spanish_ordinal_names() {
    assert_eq!(ev("integer_name(185, \"Ordinal\", language: \"Spanish\")"), "\"centésimo octogésimo quinto\"");
    assert_eq!(ev("integer_name(10, \"Ordinal\", language: \"Spanish\")"), "\"décimo\"");
    assert_eq!(ev("integer_name(999, \"Ordinal\", language: \"Spanish\")"), "\"noningentésimo nonagésimo noveno\"");
}
