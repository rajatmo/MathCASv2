//! minimize in several variables where the infimum lies on a face of a strict constraint (not attained): the least
//! attained value elsewhere is not the minimum.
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
fn infimum_on_a_strict_face_is_not_a_minimum_elsewhere() {
    // the box (-1, 1] x (-1, 1]: a + b has infimum -2, not attained; the corner (1, 1) gives the maximum 2
    assert_eq!(ev("min_value([a + b, -1 < a and a <= 1 and -1 < b and b <= 1], [a, b])"), "-2");
    assert_eq!(ev("max_value([a + b, -1 < a and a <= 1 and -1 < b and b <= 1], [a, b])"), "2");
    // a floor over that box is not one value
    let r = ev("piecewise_expand(floor(1/2 - a/2 - b/2), assumptions: -1 < a and a <= 1 and -1 < b and b <= 1)");
    assert_ne!(r, "-1");
    assert_ne!(r, "0");
}

#[test]
fn no_real_instance_is_not_no_instance() {
    // exp(x) == -1 has no real point but the complex points i pi (2 c + 1)
    let r = ev("s = find_instance(exp(x) == -1, x); [length(s), abs(n(rewrite(exp(x) + 1, s[1]))) < 10^-12]");
    assert_eq!(r, "[1, true]");
    // an order relation makes the variable real
    assert_eq!(ev("find_instance(x^2 < 0, x)"), "[]");
}
