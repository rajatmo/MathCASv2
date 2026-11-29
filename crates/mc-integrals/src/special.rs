//! Antiderivatives of special functions with symbolic parameters, from their defining series integrated term by
//! term or from their derivative identities read backwards. Every answer goes through the portfolio's check by
//! differentiation like any other.
//!
//! - **Lommel functions** `x^b s_(mu, nu)(x)` and `x^b t_(mu, nu)(x)`: the series (DLMF 11.9.3)
//!   `s_(mu, nu)(x) = x^(mu + 1) sum_k (-x^2)^k/prod_(i=0..k) ((mu + 2 i + 1)^2 - nu^2)`, with
//!   `prod_(i=1..k) ((mu + 2 i + 1)^2 - nu^2) = 4^k ((mu - nu + 3)/2)_k ((mu + nu + 3)/2)_k` and
//!   `1/(g + 2 k) = (1/g) (g/2)_k/(g/2 + 1)_k` (`g = mu + b + 2`), integrates to
//!   `x^g/(g ((mu + 1)^2 - nu^2)) 2F3(1, g/2; (mu - nu + 3)/2, (mu + nu + 3)/2, g/2 + 1; -x^2/4)`; the modified
//!   series `t` (all terms positive) the same with `x^2/4`.
//! - **`S_(mu, nu)`** through `S = s + 2^(mu - 1) Gamma((mu - nu + 1)/2) Gamma((mu + nu + 1)/2) (sin((mu - nu) pi/2)
//!   J_nu - cos((mu - nu) pi/2) Y_nu)` (DLMF 11.9.5) with `Y_nu = (cos(nu pi) J_nu - J_(-nu))/sin(nu pi)`
//!   (DLMF 10.2.3), so that the Bessel part is `csc(nu pi) (cos((mu - nu) pi/2) J_(-nu) - cos((mu + nu) pi/2) J_nu)`,
//!   and `∫ x^b J_nu dx = x^(b + nu + 1)/(2^nu Gamma(nu + 1) (b + nu + 1)) 1F2((b + nu + 1)/2; nu + 1,
//!   (b + nu + 3)/2; -x^2/4)` term by term (DLMF 10.2.2); for a non-integer `nu` (a symbolic `nu` is taken as
//!   generic).
//! - **`inverse_weierstrass_p(x, [g2, g3])`** by parts: with `u = wp^(-1)(x)`, `wp(u) = x` and
//!   `zeta' = -wp` (DLMF 23.2.8), `∫ u dx = x u - ∫ wp(u) du = x u + zeta(u)`.
//! - **`elliptic_log([x, y], [a, b])`** in `x` with `y` a parameter: the derivative is `1/(2 y)` (the integrand of
//!   its definition, from infinity to x), so `∫ L dx = y L^2`.
//! - **`carlson_rk(x, y)`** in either argument: `R_K = (2/pi) R_F(0, x, y)` and with `m = 1 - x/y`,
//!   `R_F(0, x, y) = K(m)/sqrt(y)`, `R_G(0, x, y) = sqrt(y) E(m)/2` (DLMF 19.25.1); `∫ K dm = 2 (E - (1 - m) K)`
//!   (from DLMF 19.4.1) gives `∫ R_K dx = 2 x R_K - (4/pi) sqrt(y) E(1 - x/y)`.
use super::{args_of, is_free};
use mc_calculus::common::call_of;
use mc_calculus::term::Build;
use mc_api::{Store, View, T};
use mc_eval::{NativeCx, Res};

/// An antiderivative of `f` in `x` from the table of special functions, or `None`.
pub fn antiderivative<'h>(cx: &mut NativeCx<'_, '_, 'h>, b: &Build<'h>, f: T<'h>, x: T<'h>) -> Res<Option<T<'h>>> {
    cx.tick(1)?;
    let fs = match args_of(b, f, b.hd.mul) {
        Some(fs) => fs.to_vec(),
        None => vec![f],
    };
    // x^p times one special function g
    let mut p = b.zero();
    let mut g = None;
    for &t in &fs {
        if t == x {
            p = b.add(&[p, b.one()]);
            continue;
        }
        if let Some([base, e]) = args_of(b, t, b.hd.pow) {
            if *base == x && is_free(b, *e, x) {
                p = b.add(&[p, *e]);
                continue;
            }
        }
        if g.is_some() {
            return Ok(None);
        }
        g = Some(t);
    }
    let Some(g) = g else { return Ok(None) };
    let Some((name, args)) = call_of(b, g) else { return Ok(None) };
    let plain = b.is_zero(p);
    Ok(match (name.as_str(), args) {
        ("lommel_s1", &[mu, nu, u]) if u == x && free2(b, mu, nu, x) => lommel_small(b, mu, nu, p, x, -1),
        ("lommel_t1", &[mu, nu, u]) if u == x && free2(b, mu, nu, x) => lommel_small(b, mu, nu, p, x, 1),
        ("lommel_s2", &[mu, nu, u]) if u == x && free2(b, mu, nu, x) => lommel_big(b, mu, nu, p, x),
        ("inverse_weierstrass_p", &[u, gs]) if u == x && plain && is_free(b, gs, x) => {
            let w = b.call("inverse_weierstrass_p", &[x, gs]);
            Some(b.add(&[b.mul(&[x, w]), b.call("weierstrass_zeta", &[w, gs])]))
        }
        ("elliptic_log", &[pt, ab]) if plain && is_free(b, ab, x) => match b.heap().view(pt) {
            View::App { head, args: &[u, y] } if b.sym_of(head) == Some(b.hd.list) && u == x && is_free(b, y, x) => {
                Some(b.mul(&[y, b.powi(g, 2)]))
            }
            _ => None,
        },
        ("carlson_rk", &[s, t]) if plain => {
            let (v, w) = if s == x && is_free(b, t, x) {
                (s, t)
            } else if t == x && is_free(b, s, x) {
                (t, s)
            } else {
                return Ok(None);
            };
            let pi = b.heap().sym_term(b.heap().sym("pi"));
            let e = b.call("elliptic_e", &[b.sub(b.one(), b.div(v, w))]);
            Some(b.sub(b.mul(&[b.int(2), v, g]), b.mul(&[b.int(4), b.pow(pi, b.int(-1)), b.pow(w, b.rat(1, 2)), e])))
        }
        _ => None,
    })
}

/// The finite sinc kernel on the angular prolate spheroidal functions (Slepian and Pollak, "Prolate spheroidal wave
/// functions, Fourier analysis and uncertainty I", Bell Syst. Tech. J. 40 (1961), eq. 3 and 11; DLMF 30.15.6):
/// `∫_(-1)^1 sin(c (t - x))/(pi (t - x)) PS_n(x) dx = (2 c/pi) R_n^(1)(c, 1)^2 PS_n(t)` for `m = 0`, so with the
/// kernel `sin(c (t - x))/(c (t - x))` the integral is `2 spheroidal_s1(n, 0, c, 1)^2 spheroidal_ps(n, 0, c, t)`.
pub fn sinc_kernel<'h>(cx: &mut NativeCx<'_, '_, 'h>, b: &Build<'h>, f: T<'h>, x: T<'h>, lo: T<'h>, hi: T<'h>) -> Res<Option<T<'h>>> {
    if lo != b.int(-1) || hi != b.one() {
        return Ok(None);
    }
    let Some(fs) = args_of(b, f, b.hd.mul) else { return Ok(None) };
    let ps = fs.iter().copied().find(|&g| {
        matches!(call_of(b, g), Some((n, &[k, m, c, u])) if n == "spheroidal_ps" && u == x && b.is_zero(m) && is_free(b, k, x) && is_free(b, c, x))
    });
    let Some(ps) = ps else { return Ok(None) };
    let Some((_, &[n, m, c, _])) = call_of(b, ps) else { return Ok(None) };
    if !matches!(b.heap().view(n), View::Int(k) if k >= 0) && b.ar.num(n).is_some() {
        return Ok(None);
    }
    let rest = b.div(f, ps);
    let Some(sin) = fs.iter().copied().find(|&g| matches!(call_of(b, g), Some((s, &[u])) if s == "sin" && !is_free(b, u, x))) else { return Ok(None) };
    let Some((_, &[u])) = call_of(b, sin) else { return Ok(None) };
    // u = k (x - t) with k = c or -c
    let k = mc_calculus::common::apply(cx, b, "d", &[u, x])?;
    if !is_free(b, k, x) || b.is_zero(k) {
        return Ok(None);
    }
    let same = mc_calculus::common::apply(cx, b, "simplify", &[b.sub(b.powi(k, 2), b.powi(c, 2))])?;
    if !b.is_zero(same) {
        return Ok(None);
    }
    let t = mc_calculus::common::apply(cx, b, "simplify", &[b.sub(x, b.div(u, k))])?;
    if !is_free(b, t, x) {
        return Ok(None);
    }
    let left = mc_calculus::common::apply(cx, b, "simplify", &[b.sub(b.mul(&[rest, u]), sin)])?;
    if !b.is_zero(left) {
        return Ok(None);
    }
    let s1 = b.call("spheroidal_s1", &[n, m, c, b.one()]);
    Ok(Some(b.mul(&[b.int(2), b.powi(s1, 2), b.call("spheroidal_ps", &[n, m, c, t])])))
}

fn free2<'h>(b: &Build<'h>, mu: T<'h>, nu: T<'h>, x: T<'h>) -> bool {
    is_free(b, mu, x) && is_free(b, nu, x)
}

/// Is `t` an exact integer (a number known to be one)?
fn is_int<'h>(b: &Build<'h>, t: T<'h>) -> bool {
    matches!(b.heap().view(t), View::Int(_) | View::BigInt { .. })
}

/// Is `t` an integer <= 0?
fn non_positive_int<'h>(b: &Build<'h>, t: T<'h>) -> bool {
    match b.heap().view(t) {
        View::Int(v) => v <= 0,
        View::BigInt { neg, .. } => neg,
        _ => false,
    }
}

/// `∫ x^p s_(mu, nu)(x) dx` (`sign` -1) or `∫ x^p t_(mu, nu)(x) dx` (`sign` 1).
fn lommel_small<'h>(b: &Build<'h>, mu: T<'h>, nu: T<'h>, p: T<'h>, x: T<'h>, sign: i64) -> Option<T<'h>> {
    let g = b.add(&[mu, p, b.int(2)]);
    let den = b.sub(b.powi(b.add(&[mu, b.one()]), 2), b.powi(nu, 2));
    if b.is_zero(g) || b.is_zero(den) {
        return None;
    }
    let half = b.rat(1, 2);
    let lo1 = b.mul(&[half, b.add(&[mu, b.neg(nu), b.int(3)])]);
    let lo2 = b.mul(&[half, b.add(&[mu, nu, b.int(3)])]);
    if non_positive_int(b, lo1) || non_positive_int(b, lo2) {
        return None;
    }
    let g2 = b.mul(&[half, g]);
    let z = b.mul(&[b.rat(sign, 4), b.powi(x, 2)]);
    let f = b.call("hypergeometric_pfq", &[b.call("list", &[b.one(), g2]), b.call("list", &[lo1, lo2, b.add(&[g2, b.one()])]), z]);
    Some(b.div(b.mul(&[b.pow(x, g), f]), b.mul(&[g, den])))
}

/// `∫ x^p J_nu(x) dx` by the series, or `None` when `p + nu + 1` is 0 or `nu` a negative integer.
fn bessel_j_power<'h>(b: &Build<'h>, nu: T<'h>, p: T<'h>, x: T<'h>) -> Option<T<'h>> {
    let e = b.add(&[p, nu, b.one()]);
    if b.is_zero(e) || non_positive_int(b, b.add(&[nu, b.one()])) {
        return None;
    }
    let half = b.rat(1, 2);
    let a = b.mul(&[half, e]);
    let f = b.call(
        "hypergeometric_pfq",
        &[b.call("list", &[a]), b.call("list", &[b.add(&[nu, b.one()]), b.add(&[a, b.one()])]), b.mul(&[b.rat(-1, 4), b.powi(x, 2)])],
    );
    let den = b.mul(&[b.pow(b.int(2), nu), b.call("gamma", &[b.add(&[nu, b.one()])]), e]);
    Some(b.div(b.mul(&[b.pow(x, e), f]), den))
}

/// `∫ x^p S_(mu, nu)(x) dx`: the `s` part and the Bessel part (non-integer `nu`).
fn lommel_big<'h>(b: &Build<'h>, mu: T<'h>, nu: T<'h>, p: T<'h>, x: T<'h>) -> Option<T<'h>> {
    if is_int(b, nu) {
        return None;
    }
    let half = b.rat(1, 2);
    let g1 = b.mul(&[half, b.add(&[mu, b.neg(nu), b.one()])]);
    let g2 = b.mul(&[half, b.add(&[mu, nu, b.one()])]);
    if non_positive_int(b, g1) || non_positive_int(b, g2) {
        return None;
    }
    let small = lommel_small(b, mu, nu, p, x, -1)?;
    let jp = bessel_j_power(b, nu, p, x)?;
    let jm = bessel_j_power(b, b.neg(nu), p, x)?;
    let pi = b.heap().sym_term(b.heap().sym("pi"));
    let c = b.mul(&[b.pow(b.int(2), b.sub(mu, b.one())), b.call("gamma", &[g1]), b.call("gamma", &[g2])]);
    let cos_of = |t: T<'h>| b.call("cos", &[b.mul(&[half, pi, t])]);
    let bes = b.sub(b.mul(&[cos_of(b.sub(mu, nu)), jm]), b.mul(&[cos_of(b.add(&[mu, nu])), jp]));
    let csc = b.call("csc", &[b.mul(&[nu, pi])]);
    Some(b.add(&[small, b.mul(&[c, csc, bes])]))
}
