//! Sums of rational functions whose denominators are irreducible of degree 3 or more (root sums of digamma
//! values), sums of digamma functions of the index, and Khinchin's product. Each closed form is compared with the
//! terms added directly (or with values computed by an independent program at 30 digits).
use mc_api::{Engine, StopFlag};
use mc_engine::{CoreEngine, EngineConfig};

fn ev(src: &str) -> String {
    let mut e = CoreEngine::with_config(EngineConfig { threads: 1, ..EngineConfig::default() });
    match e.eval(src, &StopFlag::new()) {
        Ok(v) => v.printed,
        Err(err) => format!("error: {err}"),
    }
}

#[test]
fn cubic_denominator_finite_and_infinite() {
    let s = ev("sum(1/(k^3 + 11*k + 1), [k, 1, n])");
    assert!(s.starts_with("root_sum("), "{s}");
    for n in [1, 5, 9] {
        let d = ev(&format!("s = sum(1/(k^3 + 11*k + 1), [k, 1, n]); abs(n(rewrite(s, n -> {n}) - sum(1/(k^3 + 11*k + 1), [k, 1, {n}]), 30)) < 10^-25"));
        assert_eq!(d, "true", "n = {n}");
    }
    // to infinity: 0.154265690388071187858794963006 (an independent series summation at 30 digits)
    let inf = ev("abs(n(sum(1/(k^3 + 11*k + 1), [k, 1, inf]), 30) - 154265690388071187858794963006/10^30) < 10^-25");
    assert_eq!(inf, "true");
}

#[test]
fn quartic_denominator_with_a_numerator() {
    let d = ev("s = sum((k + 2)/(k^4 + k + 1), [k, 0, n]); abs(n(rewrite(s, n -> 7) - sum((k + 2)/(k^4 + k + 1), [k, 0, 7]), 30)) < 10^-25");
    assert_eq!(d, "true");
}

#[test]
fn digamma_of_the_index() {
    let d = ev("s = sum(digamma(i + 3), [i, 1, n]); abs(n(rewrite(s, n -> 6) - sum(digamma(i + 3), [i, 1, 6]), 30)) < 10^-25");
    assert_eq!(d, "true");
    let s = ev("s = sum(1/(1 + i + j), [i, n], [j, m]); abs(n(rewrite(s, [n -> 7, m -> 11]) - sum(1/(1 + i + j), [i, 1, 7], [j, 1, 11]), 30)) < 10^-25");
    assert_eq!(s, "true");
    assert!(!ev("sum(1/(1 + i + j), [i, n], [j, m])").contains("sum("));
}

#[test]
fn khinchin_product() {
    assert_eq!(ev("product((1 + 1/(k*(k + 2)))^log_base(2, k), [k, 1, inf])"), "khinchin");
    assert_eq!(ev("product((1 + 1/(k*(k + 2)))^log_base(2, k), [k, 2, inf])"), "khinchin");
    // another product is not taken for it
    assert!(ev("product((1 + 1/(k*(k + 3)))^log_base(2, k), [k, 1, inf])").contains("product("));
}

#[test]
fn second_solution_by_reduction_of_order() {
    // one hypergeometric solution (-1)^n (n - 1)!; the second (-1)^n (n - 1)! H(n - 1) by reduction of order
    let s = ev("r_solve(a(n + 2) + (2*n + 1)*a(n + 1) + n^2*a(n) == 0, a(n), n)");
    assert!(s.contains("harmonic_number"), "{s}");
    let chk = ev("g = rewrite(a(n), r_solve(a(n + 2) + (2*n + 1)*a(n + 1) + n^2*a(n) == 0, a(n), n)[1]); \
                  union(table(simplify(rewrite(g, [n -> k + 2, c(1) -> 3, c(2) -> 5]) + (2*k + 1)*rewrite(g, [n -> k + 1, c(1) -> 3, c(2) -> 5]) + k^2*rewrite(g, [n -> k, c(1) -> 3, c(2) -> 5])), [k, 1, 8]))");
    assert_eq!(chk, "[0]");
}

#[test]
fn fourth_order_with_characteristic_root_objects_and_a_power_source() {
    // the characteristic roots are root objects (their slot is no parameter of the check); 2^(3 k) is 8^k
    let s = ev("r_solve(y(k + 4) + 4*y(k + 2) - 3*y(k + 1) + 2*y(k) == (2*k^2 + 3*k - 4)*2^(3*k), y(k), k)");
    assert!(s.contains("(1/20295684250)*(67073224 + -58994085*k + 9374450*k^2)*8^k"), "{s}");
}
