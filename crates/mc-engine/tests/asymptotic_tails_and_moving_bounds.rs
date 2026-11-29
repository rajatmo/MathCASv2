//! Tail expansions of sums from the ratio of consecutive terms, products of factorials through the Barnes
//! G-function, ranges cut by a condition on the variable, unevaluated integrals and inverse Laplace transforms in
//! `asymptotic`, joint limits at infinity decided by dominated monomials, and Gauss's limit for gamma. Each value is
//! checked against a direct computation (partial sums, exact products, closed forms) rather than against itself.
use mc_api::{Engine, StopFlag};
use mc_engine::CoreEngine;
use std::time::{Duration, Instant};

fn ev(e: &mut CoreEngine, src: &str) -> String {
    e.eval(src, &StopFlag::new()).map(|r| r.printed).unwrap_or_else(|err| format!("error: {err:?}"))
}

#[test]
fn tails_from_the_ratio_of_terms() {
    let mut e = CoreEngine::new();
    let t0 = Instant::now();
    // 1/k!: F(k) = sum_(j = 1)^(k - 1) 1/j!, two terms; the error at k = 30 is far below the tail 1/30!
    let v = ev(&mut e, "ff = asymptotic_sum(1/factorial(k), k, [k, inf, 2]); ff");
    assert!(v.contains("-1 + e"), "{v}");
    assert_eq!(ev(&mut e, "abs(n(rewrite(ff, k -> 30) - sum(1/factorial(j), [j, 1, 29]), 60)*factorial(30)) < 10^-2"), "true");
    // a geometric term with a rational factor: Euler's transformation, three terms; F(k + 1) - F(k) - f is of the
    // order exp(-5 k) k^-5
    let v = ev(&mut e, "gg = asymptotic_sum(exp(-5*k)/(k + 1)^2, k, [k, inf, 3]); gg");
    assert!(v.contains("polylog(2, exp(-5))"), "{v}");
    assert_eq!(ev(&mut e, "abs(n((rewrite(gg, k -> 41) - rewrite(gg, k -> 40) - exp(-200)/41^2)*exp(200)*40^5, 60)) < 10^-4"), "true");
    // a definite sum to n - 1: the constant is the whole sum, the tail one term
    let v = ev(&mut e, "hh = asymptotic_sum(1/(e^(7*k)*(k + 1)), [k, 1, n - 1], [n, inf, 1]); hh");
    assert!(v.contains("log(1 - exp(-7))"), "{v}");
    assert_eq!(ev(&mut e, "abs(n(rewrite(hh, n -> 12) - sum(1/(e^(7*k)*(k + 1)), [k, 1, 11]), 60)*exp(84)) < 10^-2"), "true");
    // a factorial ratio with a geometric factor: three terms, checked at k = 40
    let v = ev(&mut e, "pp = asymptotic_sum(2^k*k/factorial(k), k, [k, inf, 3]); pp");
    assert!(!v.contains("failure"), "{v}");
    assert_eq!(ev(&mut e, "abs(n((rewrite(pp, k -> 40) - sum(2^j*j/factorial(j), [j, 1, 39]))*factorial(40)/(40*2^40), 60)) < 10^-3"), "true");
    // a ratio that is not rational in k: no answer
    assert!(ev(&mut e, "asymptotic_sum(exp(-k)/sqrt(k), k, [k, inf, 2])").starts_with("failure("));
    assert!(t0.elapsed() < Duration::from_secs(120), "took {:?}", t0.elapsed());
}

#[test]
fn products_of_factorials_and_moving_bounds() {
    let mut e = CoreEngine::new();
    let t0 = Instant::now();
    assert!(ev(&mut e, "product(factorial(k)*k^2, [k, 1, n])").contains("barnes_g(2 + n)"));
    assert_eq!(ev(&mut e, "rewrite(product(factorial(k)*k^2, [k, 1, n]), n -> 6) - product(factorial(k)*k^2, [k, 1, 6])"), "0");
    // the leading term: the quotient by the exact product is 1 - 1/(4 n) + ...
    let v = ev(&mut e, "lp = asymptotic_product(factorial(k)*k^2, [k, 1, n], n -> inf); lp");
    assert!(v.contains("glaisher"), "{v}");
    assert_eq!(ev(&mut e, "abs(n(rewrite(lp, n -> 1000)/product(factorial(k)*k^2, [k, 1, 1000]), 30) - 1 + 1/4000) < 10^-6"), "true");
    // P(X > 2) for X Poisson with mean m, in powers of m: 1 - exp(-m) (1 + m + m^2/2)
    assert_eq!(
        ev(&mut e, "asymptotic_sum(boole(x > 2)*pdf(poisson_distribution(m), x), [x, -inf, inf], [m, 0, 7]) - normal(series(1 - exp(-m)*(1 + m + m^2/2), m, 0, 7))"),
        "0"
    );
    // a bound 3 a that moves with the parameter
    assert_eq!(
        ev(&mut e, "expand(asymptotic_integrate(boole(x > 3*a)*pdf(normal_distribution(), x), [x, -inf, inf], [a, 0, 3]) - normal(series(erfc(3*a/sqrt(2))/2, a, 0, 3)))"),
        "0"
    );
    assert!(t0.elapsed() < Duration::from_secs(120), "took {:?}", t0.elapsed());
}

#[test]
fn asymptotic_of_held_integrals_transforms_and_limits() {
    let mut e = CoreEngine::new();
    let t0 = Instant::now();
    assert_eq!(ev(&mut e, "asymptotic(integrate(x^x, x), x -> 0)"), "x");
    // Watson's lemma backwards; the inverse transform of s^(-5/2) is t^(3/2)/gamma(5/2)
    assert_eq!(ev(&mut e, "expand(asymptotic(inverse_laplace_transform(1/(s*sqrt(s^3 + 1)), s, t), t -> 0) - 4*t^(3/2)/(3*sqrt(pi)))"), "0");
    assert_eq!(
        ev(&mut e, "expand(asymptotic(inverse_laplace_transform(1/(s*sqrt(s^3 + 1)), s, t), [t, 0, 5]) - (4*t^(3/2)/(3*sqrt(pi)) - 16*t^(9/2)/(945*sqrt(pi))))"),
        "0"
    );
    assert_eq!(ev(&mut e, "asymptotic_equivalent(x^2 + 5*x + y^2, x^2 + y^2, [x, y] -> [inf, inf])"), "true");
    assert_eq!(ev(&mut e, "asymptotic_less(x*y, x^2*y + y^3, [x, y] -> [inf, inf])"), "true");
    assert_eq!(ev(&mut e, "limit(n^x*factorial(n)/pochhammer(x, n + 1), n -> inf)"), "gamma(x)");
    // at x = 7/3 and n = 2000 the quotient is gamma(7/3) (1 + O(1/n))
    assert_eq!(ev(&mut e, "abs(n(2000^(7/3)*factorial(2000)/pochhammer(7/3, 2001)/gamma(7/3), 30) - 1) < 10^-2"), "true");
    let v = ev(&mut e, "hs = series(hyper_harmonic_number(1/3, n), n, inf, 2); hs");
    assert!(v.contains("log(n)"), "{v}");
    assert_eq!(ev(&mut e, "abs((n(rewrite(hs, n -> 10^6), 40) - n(gamma(10^6 + 1/3)/(gamma(10^6 + 1)*gamma(1/3))*(digamma(10^6 + 1/3) - digamma(1/3)), 40))*10^16) < 1"), "true");
    // machine numbers beyond the overflow of gamma: the quotient at 30 digits, rounded back
    assert_eq!(ev(&mut e, "abs(hyper_harmonic_number(1/3, 10.^6) - n(gamma(10^6 + 1/3)/(gamma(10^6 + 1)*gamma(1/3))*(digamma(10^6 + 1/3) - digamma(1/3)), 40)) < 10^-18"), "true");
    assert!(t0.elapsed() < Duration::from_secs(120), "took {:?}", t0.elapsed());
}
