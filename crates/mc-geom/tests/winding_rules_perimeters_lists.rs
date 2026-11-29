//! The winding rule "at least twice", perimeters of parametric regions with a parameter over the whole line and of
//! star-shaped implicit regions, measures of lists of regions, and images of ellipses under affine maps.
//!
//! The values are checked against computations that do not use the code under test: the inner pentagon of the star
//! by the shoelace formula on the crossing points of its edges (computed here), the rose's perimeter by its closed
//! form 6 E(8/9) (E the complete elliptic integral of the second kind, parameter m), the lemniscate's by its
//! closed form 2 sqrt(2) times the lemniscate constant, the cardioid's (8) and the ellipse's matrix by hand.
use mc_api::{Engine, StopFlag};
use mc_engine::CoreEngine;

fn eval(e: &mut CoreEngine, src: &str) -> String {
    e.eval(src, &StopFlag::new()).map(|v| v.printed).unwrap_or_else(|err| format!("error: {err}"))
}

fn number(e: &mut CoreEngine, src: &str) -> f64 {
    let s = eval(e, src);
    s.parse::<f64>().unwrap_or_else(|_| panic!("{src} gave {s}"))
}

/// The crossing of the segments p1 p2 and p3 p4.
fn cross(p1: [f64; 2], p2: [f64; 2], p3: [f64; 2], p4: [f64; 2]) -> [f64; 2] {
    let d = (p2[0] - p1[0]) * (p4[1] - p3[1]) - (p2[1] - p1[1]) * (p4[0] - p3[0]);
    let t = ((p3[0] - p1[0]) * (p4[1] - p3[1]) - (p3[1] - p1[1]) * (p4[0] - p3[0])) / d;
    [p1[0] + t * (p2[0] - p1[0]), p1[1] + t * (p2[1] - p1[1])]
}

#[test]
fn two_rule_is_the_inner_pentagon_of_a_star() {
    let s = [[0.35, 0.2], [0.9, 0.75], [0.1, 0.55], [0.9, 0.35], [0.42, 0.9]];
    // the inner pentagon's corners: edge k crosses edge k + 2
    let edge = |k: usize| (s[k % 5], s[(k + 1) % 5]);
    let corners: Vec<[f64; 2]> = (0..5)
        .map(|k| {
            let (a, b) = edge(k);
            let (c, d) = edge(k + 2);
            cross(a, b, c, d)
        })
        .collect();
    // their angular order about the centre, then the shoelace formula
    let cx = corners.iter().map(|p| p[0]).sum::<f64>() / 5.0;
    let cy = corners.iter().map(|p| p[1]).sum::<f64>() / 5.0;
    let mut cs = corners.clone();
    cs.sort_by(|p, q| (p[1] - cy).atan2(p[0] - cx).total_cmp(&(q[1] - cy).atan2(q[0] - cx)));
    let area = 0.5 * (0..5).map(|i| cs[i][0] * cs[(i + 1) % 5][1] - cs[(i + 1) % 5][0] * cs[i][1]).sum::<f64>().abs();
    let mut e = CoreEngine::new();
    let star = "[[0.35, 0.2], [0.9, 0.75], [0.1, 0.55], [0.9, 0.35], [0.42, 0.9]]";
    for rule in ["\"TwoRule\"", "two_rule"] {
        let got = number(&mut e, &format!("area(winding_polygon({star}, {rule}))"));
        assert!((got - area).abs() < 1e-12, "{rule}: {got} vs {area}");
    }
    // the same star in the plane z = 0.2 of space: the pentagon there; a triangle in space winds once: nothing
    let s3 = "[[0.35, 0.2, 0.2], [0.9, 0.75, 0.2], [0.1, 0.55, 0.2], [0.9, 0.35, 0.2], [0.42, 0.9, 0.2]]";
    let got = number(&mut e, &format!("area(winding_polygon({s3}, \"TwoRule\"))"));
    assert!((got - area).abs() < 1e-12, "space: {got} vs {area}");
    assert_eq!(eval(&mut e, "winding_polygon([[1, 0, 0, 3], [1, 1, 1, 3], [2/3, 1/3, 2/3, 3], [0, 0, 1, 3]], \"TwoRule\")"), "empty_region(4)");
    // the string names of the other rules are the symbols' rules
    assert_eq!(eval(&mut e, &format!("winding_polygon({star}, \"EvenOddRule\") == winding_polygon({star}, even_odd_rule)")), "true");
}

#[test]
fn perimeter_with_a_parameter_over_the_real_line() {
    let mut e = CoreEngine::new();
    assert_eq!(eval(&mut e, "perimeter(parametric_region([r*(1 - t^2)/(1 + t^2), 2*r*t/(1 + t^2)], [t, [r, 0, 1]]))"), "2*pi");
}

#[test]
fn perimeter_of_star_shaped_implicit_regions() {
    let mut e = CoreEngine::new();
    // the rose r = -sin(3 theta): 6 E(8/9) = 6.682446610277629 (mpmath, 30 digits: 6.68244661027762911506)
    let rose = number(&mut e, "perimeter(implicit_region(x^4 + 3*x^2*y + 2*x^2*y^2 - y^3 + y^4 <= 0, [x, y]))");
    assert!((rose - 6.682_446_610_277_629).abs() < 1e-10, "{rose}");
    // the lemniscate r^2 = 2 sin(2 theta): 2 sqrt(2) times the lemniscate constant 2.622057554292119... (R falls to 0
    // like a square root: the place of that zero is known to a rounding of theta, so about 1e-8 is reached)
    let lem = number(&mut e, "perimeter(implicit_region((x^2 + y^2)^2 <= 4*x*y, [x, y]))");
    assert!((lem - 2.0 * 2f64.sqrt() * 2.622_057_554_292_119_8).abs() < 5e-8, "{lem}");
    // the cardioid r = 1 + cos(theta): 8
    let car = number(&mut e, "perimeter(implicit_region((x^2 + y^2 - x)^2 <= x^2 + y^2, [x, y]))");
    assert!((car - 8.0).abs() < 1e-10, "{car}");
    // two disjoint disks are not star-shaped about any one point: no answer
    assert!(eval(&mut e, "perimeter(implicit_region(((x - 3)^2 + y^2 - 1)*((x + 3)^2 + y^2 - 1) <= 0 and x^2 + y^2 >= 4, [x, y]))").starts_with("perimeter("));
}

#[test]
fn measures_of_a_list_of_regions() {
    let mut e = CoreEngine::new();
    assert_eq!(eval(&mut e, "area([polygon([[0, 0], [1, 0], [0, 1]]), disk([0, 0], 2)])"), "[1/2, 4*pi]");
    assert_eq!(eval(&mut e, "volume([ball(), cuboid([0, 0, 0], [1, 2, 3])])"), "[(4/3)*pi, 6]");
    // points and disks together: each its own area
    assert_eq!(eval(&mut e, "area([point([0, 0]), disk()])"), "[0, pi]");
}

#[test]
fn transformed_ellipse_is_an_ellipsoid() {
    let mut e = CoreEngine::new();
    // semi-axes 2 and sqrt(2) turned by 45 degrees: R diag(4, 2) R^T = [[3, 1], [1, 3]]
    assert_eq!(eval(&mut e, "rotation_transform(pi/4)(disk([0, 0], [2, sqrt(2)]))"), "ellipsoid([0, 0], [[3, 1], [1, 3]])");
    assert_eq!(eval(&mut e, "area(rotation_transform(pi/4)(disk([0, 0], [2, sqrt(2)])))"), "2*pi*2^(1/2)");
}
