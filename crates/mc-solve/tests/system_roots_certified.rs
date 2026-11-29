//! Certified roots of square systems of analytic equations (root objects of a system, Krawczyk boxes in C^n), the
//! seeded search of find_instance in one and several unknowns, the region search, and the counts by a period and
//! of the Fresnel integrals. Every root is checked by substituting its value at 30 digits.
use mc_api::{Engine, StopFlag};
use mc_engine::CoreEngine;

fn ev(e: &mut CoreEngine, src: &str) -> String {
    let stop = StopFlag::new();
    match e.eval(src, &stop) {
        Ok(v) => v.printed,
        Err(err) => format!("error {err}"),
    }
}

/// The residuals `res` (a list of expressions in the unknowns) at the instance `inst` (rules), with its values at 40
/// digits put in, are below 10^-25.
fn small(e: &mut CoreEngine, res: &str, inst: &str) -> bool {
    ev(e, &format!("max(abs({res} /. n({inst}, 40))) < 10^-25")) == "true"
}

#[test]
fn find_instance_of_a_system() {
    let mut e = CoreEngine::new();
    ev(&mut e, "r = find_instance(gamma(x + y + 1) - sin(x * y) == 1 and erf(x^2 - y) - e^y - x + 4 == 0, [x, y])");
    let r = ev(&mut e, "r");
    assert!(r.starts_with("[[x -> root([[&("), "{r}");
    assert!(small(&mut e, "[gamma(x + y + 1) - sin(x*y) - 1, erf(x^2 - y) - e^y - x + 4]", "r[1]"));
    ev(&mut e, "r = find_instance(sin(x + y) == x * y + 1 and cos(x - y) == airy_ai(x * y) + 2, [x, y], 3)");
    let r = ev(&mut e, "r");
    assert!(r.contains("airy_ai"), "{r}");
    assert_eq!(ev(&mut e, "length(r)"), "3");
    for k in 1..=3 {
        assert!(small(&mut e, "[sin(x + y) - x*y - 1, cos(x - y) - airy_ai(x*y) - 2]", &format!("r[{k}]")));
    }
    // distinct instances
    assert_eq!(ev(&mut e, "length(union(n(r)))"), "3");
}

#[test]
fn root_object_of_a_system() {
    let mut e = CoreEngine::new();
    let o = "root([[&(-1 - &1*&2 + sin(&1 + &2)), &(-2 + cos(&1 - &2) - airy_ai(&1*&2))], [0.598 + 1.27*im, 0.531 - 0.16*im]], 1)";
    let r = ev(&mut e, o);
    // the start point is the machine point of the proved root
    assert!(r.contains("0.5979497570909443") && r.contains("1.2705733856994925") && r.contains("-0.16012535979852152") && r.ends_with("]], 1)"), "{r}");
    let v = ev(&mut e, &format!("n({o}, 30)"));
    assert!(v.contains("0.59794975709094428906048533100") && v.contains("1.27057338569949260324303530053"), "{v}");
    // a coordinate beyond the unknowns: unevaluated
    let bad = "root([[&(&1 - exp(&2)), &(&2 + 2 + &1^2)], [0.1, 0.1]], 3)";
    assert_eq!(ev(&mut e, bad), bad);
}

#[test]
fn real_roots_of_a_system_are_real() {
    let mut e = CoreEngine::new();
    let r = ev(&mut e, "n(find_instance(x^10000 == y^2 + 3 * y + 2 and y^10000 == z^2 + 3 * z + 2 and z^10000 == x^2 + 3 * x + 2, [x, y, z], 5))");
    assert!(r.starts_with("[[x -> -0.9992771085293738, y -> -0.9992771085293738, z -> -0.9992771085293738]"), "{r}");
}

#[test]
fn every_root_in_a_box() {
    let mut e = CoreEngine::new();
    // exp(x) == y, x + y == 3 in a box around the real root x = 0.79205996843..., and none in a box without one
    let r = ev(&mut e, "n_solve(exp(x) == y and x + y == 3 and (0 <= re(x) and re(x) <= 1) and (-1/2 <= im_part(x) and im_part(x) <= 1/2) and (2 <= re(y) and re(y) <= 3) and (-1/2 <= im_part(y) and im_part(y) <= 1/2), [x, y])");
    assert_eq!(r, "[[x -> 0.792059968430677, y -> 2.207940031569323]]");
    let r = ev(&mut e, "reduce(exp(x) == y and x + y == 3 and (2 <= re(x) and re(x) <= 3) and (0 <= im_part(x) and im_part(x) <= 1) and (0 <= re(y) and re(y) <= 1) and (0 <= im_part(y) and im_part(y) <= 1), [x, y])");
    assert_eq!(r, "false");
}

#[test]
fn find_instance_in_the_plane() {
    let mut e = CoreEngine::new();
    ev(&mut e, "r = find_instance(sin(fresnel_s(x) + bessel_j(3, x^2 - 1)) == 2^cos(x) - 3, x, 5)");
    let r = ev(&mut e, "r");
    assert!(r.starts_with("[[x -> root([&("), "{r}");
    for k in 1..=5 {
        assert!(small(&mut e, "[sin(fresnel_s(x) + bessel_j(3, x^2 - 1)) - 2^cos(x) + 3]", &format!("r[{k}]")));
    }
    assert_eq!(ev(&mut e, "length(union(n(r)))"), "5");
}

#[test]
fn counts_by_a_period_and_of_fresnel_integrals() {
    let mut e = CoreEngine::new();
    // 20 roots in each period [a, a + 4 pi), counted with multiplicity (triple roots at the multiples of 2 pi)
    assert_eq!(ev(&mut e, "count_roots(sin(z / 2)^5 + tan(4 * z)^3, [z, 0, 4*pi])"), "23");
    assert_eq!(ev(&mut e, "count_roots(sin(z / 2)^5 + tan(4 * z)^3, [z, 0, 10^10])"), "15915494310");
    assert_eq!(ev(&mut e, "count_roots(fresnel_c(x) - x - 1, [x, -2 - 2 * im, 2 + 2 * im])"), "5");
}
