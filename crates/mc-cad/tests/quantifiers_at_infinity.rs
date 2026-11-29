//! Universal quantifiers refuted by the leading term of a polynomial atom (the function form of a decomposition).
use mc_api::{Engine, StopFlag};
use mc_engine::CoreEngine;
use std::time::{Duration, Instant};

fn ev(e: &mut CoreEngine, src: &str) -> String {
    e.eval(src, &StopFlag::new()).map(|r| r.printed).unwrap_or_else(|err| format!("error: {err:?}"))
}

#[test]
fn universal_conjunction_fails_at_minus_infinity() {
    let mut e = CoreEngine::new();
    ev(&mut e, "f = cylindrical_decomposition(x*y*t <= t^3 + 1 and z <= t*z^2 + 2*x*t - y*z, [x, y, z, t], \"Function\");");
    let t = Instant::now();
    // t x y - t^3 - 1 <= 0 fails for t -> -inf whatever x, y, z are (t = -(2 + |x y|) is a witness), so
    // for_all(t, f) is false everywhere
    assert_eq!(ev(&mut e, "cylindrical_decomposition(exists(z, for_all(t, f)), [x, y], \"Function\")"), "false");
    assert!(t.elapsed() < Duration::from_secs(5), "took {:?}", t.elapsed());
    // not refuted: t^2 + x >= 0 holds for large |t|; the call stays as it is (no function object is built)
    let got = ev(&mut e, "cylindrical_decomposition(for_all(t, t^2 + x >= 0), [x], \"Function\")");
    assert_ne!(got, "false");
}
