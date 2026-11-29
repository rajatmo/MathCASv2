//! A held `d(f)` without a variable inside an expression that is differentiated (the Jacobian of find_root, d of a
//! sum): no internal failure, the derivative is declined and the caller goes on.
use mc_api::{Engine, StopFlag};
use mc_engine::{CoreEngine, EngineConfig};

#[test]
fn held_derivative_without_variable_is_declined_not_a_fault() {
    let mut e = CoreEngine::with_config(EngineConfig { threads: 1, ..EngineConfig::default() });
    for src in [
        "find_root(d(elliptic_theta(3, x, 1/2)) == 0, [x, 2])",
        "find_root(d(sin(x)) == 1/2, [x, 1])",
        "d(x*d(sin(x)), x)",
    ] {
        let got = e.eval(src, &StopFlag::new()).map(|v| v.printed).unwrap_or_else(|err| format!("error: {err}"));
        assert!(!got.contains("internal") && !got.contains("no entry found"), "{src}: {got}");
    }
}
