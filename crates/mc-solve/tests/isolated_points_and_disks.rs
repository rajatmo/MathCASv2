//! Polynomial systems whose solutions are a curve and isolated points beside it (the answer may not depend on the
//! order of the unknowns), `reduce` of a variable bounded only through `abs` (a complex variable), and `solve` of a
//! disjunction with an order relation. Every answer is checked by substitution.
use mc_api::{Engine, StopFlag};
use mc_engine::{CoreEngine, EngineConfig};

fn ev(src: &str) -> String {
    let stop = StopFlag::new();
    let mut e = CoreEngine::with_config(EngineConfig { threads: 1, ..EngineConfig::default() });
    match e.eval(src, &stop) {
        Ok(v) => v.printed,
        Err(err) => format!("error: {err}"),
    }
}

#[test]
fn isolated_point_beside_a_line_in_both_orders() {
    for vars in ["[x, y]", "[y, x]"] {
        let s = ev(&format!("s = solve([x*(x - 1) == 0, x*y == 0], {vars}); sort(map(&(sort(&1)), s))"));
        assert_eq!(s, "[[x -> 0], [x -> 1, y -> 0]]", "unknowns {vars}");
        // every solution satisfies the equations (y free on the line)
        let r = ev(&format!("s = solve([x*(x - 1) == 0, x*y == 0], {vars}); map(&(expand(rewrite([x*(x - 1), x*y], &1))), s)"));
        assert_eq!(r, "[[0, 0], [0, 0]]");
    }
}

#[test]
fn planes_and_lines_in_three_unknowns() {
    let src = "s = solve([x*y == 0, x*z == 0, y*(y - 1) == 0], [x, y, z]); length(s)";
    assert_eq!(ev(src), "3");
    let r = ev("s = solve([x*y == 0, x*z == 0, y*(y - 1) == 0], [x, y, z]); union(map(&(expand(rewrite([x*y, x*z, y*(y - 1)], &1))), s))");
    assert_eq!(r, "[[0, 0, 0]]");
    // the line y = 0, z = 0 with x free is among them
    assert_eq!(ev("length(select(map(&(sort(&1)), solve([x*y == 0, x*z == 0, y*(y - 1) == 0], [x, y, z])), &(&1 === [y -> 0, z -> 0])))"), "1");
}

#[test]
fn abs_bound_keeps_the_variable_complex() {
    assert_eq!(ev("reduce(x^2 == -1 and abs(x) < 5, x) === (x == -im or x == im)"), "true");
    // the disk itself, in the real and imaginary parts
    let r = ev("r = reduce(abs(x) < 1, x); [rewrite(r, [re(x) -> 1/2, im_part(x) -> 1/2]), rewrite(r, [re(x) -> 3/4, im_part(x) -> 3/4])]");
    assert_eq!(r, "[true, false]");
}

#[test]
fn every_branch_of_a_product_log_family_in_a_disk() {
    // x == e^(1/x): 1/x = W_k(1) for every integer k, and every member lies in abs(x) < 5
    let r = ev("reduce(x == e^(1/x) and abs(x) < 5, x)");
    assert_eq!(r, "element(c(1), integers) and x == product_log(c(1), 1)^-1");
    let check = ev("table(n(abs(rewrite(x - e^(1/x), x -> product_log(k, 1)^-1)), 30) < 10^-25, [k, -4, 4])");
    assert_eq!(check, "[true, true, true, true, true, true, true, true, true]");
    // a disk that excludes members keeps the condition
    let small = ev("reduce(x == e^(1/x) and abs(x) < 1/10, x)");
    assert!(small.contains("abs(product_log(c(1), 1)^-1) < 1/10"), "{small}");
}

#[test]
fn disjunction_with_an_order_relation() {
    let src = "s = solve((x == 0 or abs(x) <= -1 or log(1 + abs(x)) - x*sin(x) == 0) and (-20 <= x and x <= 20), x, reals)";
    assert_eq!(ev(&format!("{src}; length(s)")), "15");
    let r = ev(&format!("{src}; max(map(&(abs(n(rewrite(log(1 + abs(x)) - x*sin(x), &1), 20))), s)) < 10^-12"));
    assert_eq!(r, "true");
}

#[test]
fn families_with_a_parameter_under_bounds_are_kept() {
    // the members asin(x) + 2 pi c(1) are not numbers: they cannot be placed between the bounds, and the answer is
    // the families with their conditions, never "no solution"
    let r = ev("s = solve(sin(y^2 - 1/2) == x and 0 < y and y < 1, y); length(s)");
    assert_eq!(r, "4");
    // every family satisfies the equation (at x = sin(1/4), c(1) = 0, 1)
    let v = ev("s = solve(sin(y^2 - 1/2) == x and 0 < y and y < 1, y); w = map(&(rewrite(y, &1)[1]), s); union(flatten(table(map(&(abs(n(rewrite(sin(&1^2 - 1/2) - x, [x -> sin(1/4), c(1) -> k]), 30)) < 10^-25), w), [k, 0, 1])))");
    assert_eq!(v, "[true]");
}
