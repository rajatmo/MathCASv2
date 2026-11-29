//! Laplace transforms of the Lommel functions s and t from their series term by term, checked against a
//! quadrature of the defining integral at rational parameters (truncated where the tail is below 10^-30).
mod common;
use common::Sys;

#[test]
fn lommel_s1_and_t1_transforms() {
    let mut s = Sys::new();
    assert_eq!(
        s.run("laplace_transform(lommel_t1(m, n_u, -t), t, z)"),
        "gamma(2 + m)*hypergeometric_pfq([1, (1/2)*(2 + m), (1/2)*(3 + m)], [(1/2)*(3 + m + n_u), (1/2)*(3 + m - n_u)], z^-2)*(-1)^(1 + m)*z^(-2 - m)/(-n_u^2 + (1 + m)^2)"
    );
    let cases = [
        // (transform, integrand at the parameters, transform variable)
        ("laplace_transform(lommel_t1(m, n_u, t), t, z)", "lommel_t1(1/3, 1/5, t)", "3"),
        ("laplace_transform(lommel_t1(m, n_u, 2*t), t, z)", "lommel_t1(1/3, 1/5, 2*t)", "5"),
        ("laplace_transform(lommel_s1(m, n_u, t), t, z)", "lommel_s1(1/3, 1/5, t)", "3"),
        ("laplace_transform(lommel_s1(m, n_u, 2*t), t, z)", "lommel_s1(1/3, 1/5, 2*t)", "3"),
    ];
    for (tr, f, z) in cases {
        let src = format!(
            "abs(n(rewrite({tr}, [m -> 1/3, n_u -> 1/5, z -> {z}]), 20) - n_integrate({f}*exp(-{z}*t), [t, 0, 40], working_precision: 20)) < 10^-12"
        );
        assert_eq!(s.run(&src), "true", "{src}");
    }
    // the condition re(m) > -2 on its bound: t^(m + 1) is not integrable at 0 for m = -2; just inside it is
    assert_eq!(s.run("free_of(laplace_transform(lommel_s1(-2, 1/2, t), t, z), hypergeometric_pfq)"), "true");
    let src = "abs(n(laplace_transform(lommel_s1(-19/10, 1/2, t), t, 3), 20) - n_integrate(lommel_s1(-19/10, 1/2, t)*exp(-3*t), [t, 0, 40], working_precision: 20)) < 10^-10";
    assert_eq!(s.run(src), "true", "{src}");
    // at -t: (-t)^(m + 1) = (-1)^(m + 1) t^(m + 1) on the principal branch
    let src = "abs(n(rewrite(laplace_transform(lommel_t1(m, n_u, -t), t, z), [m -> 1/3, n_u -> 1/5, z -> 3]), 20) - n_integrate(lommel_t1(1/3, 1/5, -t)*exp(-3*t), [t, 0, 40], working_precision: 20)) < 10^-12";
    assert_eq!(s.run(src), "true", "{src}");
}
