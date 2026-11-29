//! Polynomial maps of the real plane `F = (f1, f2): R^2 -> R^2`, possibly with real parameters, by the Jacobian.
//!
//! - **Hadamard's global inverse theorem** (Hadamard 1906; see Plastock, "Homeomorphisms between Banach spaces",
//!   Trans. AMS 200 (1974), and Krantz and Parks, "The Implicit Function Theorem", Birkhaeuser 2002, Theorem 6.2.4):
//!   a C^1 map of R^n whose Jacobian determinant never vanishes and which is proper (preimages of bounded sets are
//!   bounded) is a diffeomorphism of R^n onto R^n, hence a bijection.
//! - **Properness** by elimination: with `p = u - f1(x, y)`, `q = v - f2(x, y)`, the resultant `R(x) = res_y(p, q)`
//!   lies in the ideal (p, q), so it vanishes at the first coordinate of every preimage of (u, v). When the highest
//!   power of x whose coefficient in R is not identically zero has a coefficient that is a nonzero constant (free of
//!   u and v), the Cauchy bound of the roots of R bounds x on preimages of a bounded set; the same with `res_x`
//!   bounds y. With parameters this is a condition on them (the leading coefficient may drop for special values).
//! - **The local degree**: an injective continuous map of R^2 is open (Brouwer's invariance of domain), a
//!   homeomorphism onto its image, so its local degree is the same at every point; at a point where the Jacobian
//!   determinant is nonzero the local degree is its sign. A Jacobian that takes both signs therefore proves that the
//!   map is not injective (and not bijective).
//!
//! Each condition is decided by `resolve` over the reals (the Jacobian conditions are sentences in two variables
//! whatever the number of parameters); the answer is given only when the parameter conditions of the two cases
//! cover every parameter value (checked by `resolve` of the universal closure), so it is exact.
use super::sets;
use super::spec::{Dom, Spec};
use crate::term::Build;
use mc_api::{names, Store, View, T};
use mc_eval::{NativeCx, Res};

/// The parameter conditions where the map is proved bijective and where it is proved not injective; `None` when
/// the method does not apply or a condition is not decided. Both are `true`/`false` without parameters.
pub(super) fn plane_map<'h>(cx: &mut NativeCx<'_, '_, 'h>, b: &Build<'h>, s: &Spec<'h>, ps: &[T<'h>]) -> Res<Option<(T<'h>, T<'h>)>> {
    if s.dom != Dom::Reals || s.cond.is_some() || s.ycond.is_some() || s.vars.len() != 2 || s.comps.len() != 2 || !s.vector {
        return Ok(None);
    }
    let mut all = s.vars.clone();
    all.extend_from_slice(ps);
    if s.comps.iter().any(|&f| sets::poly_degree(b, f, &all).is_none()) {
        return Ok(None);
    }
    // a linear map is decided by its rank elsewhere
    if s.comps.iter().all(|&f| sets::poly_degree(b, f, &s.vars).is_some_and(|d| d < 2)) {
        return Ok(None);
    }
    let (x, y) = (s.vars[0], s.vars[1]);
    let (f1, f2) = (s.comps[0], s.comps[1]);
    let d = |cx: &mut NativeCx<'_, '_, 'h>, f: T<'h>, v: T<'h>| cx.eval(b.call("d", &[f, v]));
    let (a11, a12, a21, a22) = (d(cx, f1, x)?, d(cx, f1, y)?, d(cx, f2, x)?, d(cx, f2, y)?);
    let jac = cx.eval(b.call("expand", &[b.sub(b.mul(&[a11, a22]), b.mul(&[a12, a21]))]))?;
    let xy = cx.list(&[x, y]);
    let zero = b.zero();
    let Some(pos) = decided(cx, b, b.call("for_all", &[xy, b.compare("greater", jac, zero)]))? else { return Ok(None) };
    let Some(neg) = decided(cx, b, b.call("for_all", &[xy, b.compare("less", jac, zero)]))? else { return Ok(None) };
    let both = b.call("and", &[b.call("exists", &[xy, b.compare("greater", jac, zero)]), b.call("exists", &[xy, b.compare("less", jac, zero)])]);
    let Some(fold) = decided(cx, b, both)? else { return Ok(None) };
    // properness, only where the Jacobian keeps one strict sign
    let definite = cx.eval(b.call("or", &[pos, neg]))?;
    let good = if cx.is_false(definite) {
        definite
    } else {
        let h = b.heap();
        let (u, v) = (h.sym_term(h.sym("u$hadamard")), h.sym_term(h.sym("v$hadamard")));
        let p = b.sub(u, f1);
        let q = b.sub(v, f2);
        let rx = cx.eval(b.call("resultant", &[p, q, y]))?;
        let ry = cx.eval(b.call("resultant", &[p, q, x]))?;
        let Some(bx) = bounded_roots(cx, b, rx, x, &[u, v])? else { return Ok(None) };
        let Some(by) = bounded_roots(cx, b, ry, y, &[u, v])? else { return Ok(None) };
        cx.eval(b.call("and", &[definite, bx, by]))?
    };
    // exact only when the two cases cover every parameter value
    let cover = cx.eval(b.call("or", &[good, fold]))?;
    if !cx.is_true(cover) {
        if ps.is_empty() {
            return Ok(None);
        }
        let all_ps = cx.list(ps);
        if decided(cx, b, b.call("for_all", &[all_ps, cover]))?.is_none_or(|c| !cx.is_true(c)) {
            return Ok(None);
        }
    }
    let good = tidy(cx, b, good, ps)?;
    let fold = tidy(cx, b, fold, ps)?;
    Ok(Some((good, fold)))
}

/// Surjectivity of a map of the plane whose components are homogeneous polynomials of one degree `d >= 1`: as
/// `F(l p) = l^d F(p)`, the image is the cone `{m F(p): m >= 0}` over the points `F(s, 1)`, `F(-s, -1)`, `F(1, 0)`,
/// `F(-1, 0)` (every point of the plane is a multiple of one of `(s, 1)`, `(1, 0)`, by a positive factor up to the
/// sign of the point). The map is onto exactly when every direction is such a point times a positive number:
/// for the directions `(w, 1)`, `(w, -1)`, `(1, 0)`, `(-1, 0)`, some point `P` with `P1 v - P2 u == 0` and
/// `P1 u + P2 v > 0`. Four sentences in `w`, `s` and the parameters instead of one in `u`, `v`, `x`, `y`. The exact
/// condition on the parameters, or `None`.
pub(super) fn homogeneous_onto<'h>(cx: &mut NativeCx<'_, '_, 'h>, b: &Build<'h>, s: &Spec<'h>, ps: &[T<'h>]) -> Res<Option<T<'h>>> {
    if s.dom != Dom::Reals || s.cond.is_some() || s.ycond.is_some() || s.vars.len() != 2 || s.comps.len() != 2 || !s.vector {
        return Ok(None);
    }
    let mut all = s.vars.clone();
    all.extend_from_slice(ps);
    if s.comps.iter().any(|&f| sets::poly_degree(b, f, &all).is_none()) {
        return Ok(None);
    }
    let Some(d) = sets::poly_degree(b, s.comps[0], &s.vars).filter(|&d| d >= 2) else { return Ok(None) };
    let h = b.heap();
    let rule = |a: T<'h>, c: T<'h>| h.call(h.sym(names::RULE), &[a, c]);
    let (x, y) = (s.vars[0], s.vars[1]);
    let l = h.sym_term(h.sym("l$hadamard"));
    for &f in &s.comps {
        let scaled = cx.eval(h.call(h.sym("rewrite"), &[f, cx.list(&[rule(x, b.mul(&[l, x])), rule(y, b.mul(&[l, y]))])]))?;
        let diff = cx.eval(b.call("expand", &[b.sub(scaled, b.mul(&[b.powi(l, d as i64), f]))]))?;
        if !b.is_zero(diff) || b.is_zero(f) {
            return Ok(None);
        }
    }
    let (sv, w) = (h.sym_term(h.sym("s$hadamard")), h.sym_term(h.sym("w$hadamard")));
    let at = |cx: &mut NativeCx<'_, '_, 'h>, px: T<'h>, py: T<'h>| -> Res<(T<'h>, T<'h>)> {
        let rl = cx.list(&[rule(x, px), rule(y, py)]);
        let a = cx.eval(h.call(h.sym("rewrite"), &[s.comps[0], rl]))?;
        let c = cx.eval(h.call(h.sym("rewrite"), &[s.comps[1], rl]))?;
        Ok((a, c))
    };
    let one = b.one();
    let m1 = b.int(-1);
    let points = [at(cx, sv, one)?, at(cx, b.neg(sv), m1)?, at(cx, one, b.zero())?, at(cx, m1, b.zero())?];
    let mut conds = vec![];
    for (u, v) in [(w, one), (w, m1), (one, b.zero()), (m1, b.zero())] {
        let alts: Vec<T<'h>> = points
            .iter()
            .map(|&(p1, p2)| {
                let cross = b.sub(b.mul(&[p1, v]), b.mul(&[p2, u]));
                let dot = b.add(&[b.mul(&[p1, u]), b.mul(&[p2, v])]);
                b.call("and", &[b.compare("equal", cross, b.zero()), b.compare("greater", dot, b.zero())])
            })
            .collect();
        let ex = b.call("exists", &[sv, b.call("or", &alts)]);
        let sentence = if u == w { b.call("for_all", &[w, ex]) } else { ex };
        let Some(c) = decided(cx, b, sentence)? else { return Ok(None) };
        conds.push(c);
    }
    let c = cx.eval(b.call("and", &conds))?;
    Ok(Some(tidy(cx, b, c, ps)?))
}

/// The exact condition on the parameters under which `P = Q + c` has no real zero, where `Q` is a nonzero form
/// (homogeneous polynomial) of degree `d` in two variables and `c` is free of them; `None` for other `P`. A form
/// of odd degree takes every real value (`Q(-p) = -Q(p)`, scaling); one of even degree takes every value of the
/// signs it takes (`Q(l p) = l^d Q(p)`), and it is `>= 0` everywhere exactly when `Q(t, 1) >= 0` for every `t` and
/// `Q(1, 0) >= 0`. So: `c > 0` and `Q >= 0`, or `c < 0` and `Q <= 0` (a sentence in `t` and the parameters instead
/// of one in both variables).
pub(super) fn form_without_zero<'h>(cx: &mut NativeCx<'_, '_, 'h>, b: &Build<'h>, p: T<'h>, vars: &[T<'h>]) -> Res<Option<T<'h>>> {
    let [x, y] = vars else { return Ok(None) };
    let h = b.heap();
    let rule = |a: T<'h>, c: T<'h>| h.call(h.sym(names::RULE), &[a, c]);
    let at = |cx: &mut NativeCx<'_, '_, 'h>, t: T<'h>, px: T<'h>, py: T<'h>| -> Res<T<'h>> {
        let rl = cx.list(&[rule(*x, px), rule(*y, py)]);
        cx.eval(b.call("expand", &[h.call(h.sym("rewrite"), &[t, rl])]))
    };
    let p = cx.eval(b.call("expand", &[p]))?;
    let Some(d) = sets::poly_degree(b, p, vars).filter(|&d| d >= 1) else { return Ok(None) };
    let c = at(cx, p, b.zero(), b.zero())?;
    let q = cx.eval(b.call("expand", &[b.sub(p, c)]))?;
    let l = h.sym_term(h.sym("l$hadamard"));
    let scaled = at(cx, q, b.mul(&[l, *x]), b.mul(&[l, *y]))?;
    let diff = cx.eval(b.call("expand", &[b.sub(scaled, b.mul(&[b.powi(l, d as i64), q]))]))?;
    if !b.is_zero(diff) || b.is_zero(q) {
        return Ok(None);
    }
    if d % 2 == 1 {
        return Ok(Some(cx.bool(false)));
    }
    let t = h.sym_term(h.sym("t$hadamard"));
    let qt = at(cx, q, t, b.one())?;
    let q10 = at(cx, q, b.one(), b.zero())?;
    let zero = b.zero();
    let mut sides = vec![];
    for (rel, csign) in [("greater_equal", "greater"), ("less_equal", "less")] {
        let line = on_line(cx, b, qt, t, rel)?;
        let Some(on_line) = decided(cx, b, line)? else { return Ok(None) };
        sides.push(b.call("and", &[b.compare(csign, c, zero), on_line, b.compare(rel, q10, zero)]));
    }
    Ok(Some(cx.eval(b.call("or", &sides))?))
}

/// `for_all([x, y], Q rel 0)` for a form `Q` of even degree in the two variables, as a sentence in one variable:
/// `Q(x, y) = y^d Q(x/y, 1)` for `y != 0` and `Q(x, 0) = x^d Q(1, 0)` with `x^d, y^d >= 0`, so it is
/// `for_all(t, Q(t, 1) rel 0) and Q(1, 0) rel 0` (`rel` one of `>=`, `<=`, `==`). `None` for other `Q`.
pub(super) fn form_sentence<'h>(cx: &mut NativeCx<'_, '_, 'h>, b: &Build<'h>, q: T<'h>, rel: &str, vars: &[T<'h>]) -> Res<Option<T<'h>>> {
    let [x, y] = vars else { return Ok(None) };
    if !matches!(rel, "greater_equal" | "less_equal" | "equal") {
        return Ok(None);
    }
    let h = b.heap();
    let rule = |a: T<'h>, c: T<'h>| h.call(h.sym(names::RULE), &[a, c]);
    let at = |cx: &mut NativeCx<'_, '_, 'h>, t: T<'h>, px: T<'h>, py: T<'h>| -> Res<T<'h>> {
        let rl = cx.list(&[rule(*x, px), rule(*y, py)]);
        cx.eval(b.call("expand", &[h.call(h.sym("rewrite"), &[t, rl])]))
    };
    let q = cx.eval(b.call("expand", &[q]))?;
    let Some(d) = sets::poly_degree(b, q, vars).filter(|&d| d >= 2 && d % 2 == 0) else { return Ok(None) };
    let l = h.sym_term(h.sym("l$hadamard"));
    let scaled = at(cx, q, b.mul(&[l, *x]), b.mul(&[l, *y]))?;
    let diff = cx.eval(b.call("expand", &[b.sub(scaled, b.mul(&[b.powi(l, d as i64), q]))]))?;
    if !b.is_zero(diff) {
        return Ok(None);
    }
    let t = h.sym_term(h.sym("t$hadamard"));
    let qt = at(cx, q, t, b.one())?;
    let q10 = at(cx, q, b.one(), b.zero())?;
    let line = on_line(cx, b, qt, t, rel)?;
    Ok(Some(b.call("and", &[line, b.compare(rel, q10, b.zero())])))
}

/// `for_all(t, q rel 0)`; for `q` with even powers of `t` only, `for_all(s, s >= 0 implies q(s) rel 0)` with
/// `s = t^2` (half the degree, which the decomposition feels most).
fn on_line<'h>(cx: &mut NativeCx<'_, '_, 'h>, b: &Build<'h>, q: T<'h>, t: T<'h>, rel: &str) -> Res<T<'h>> {
    let plain = b.call("for_all", &[t, b.compare(rel, q, b.zero())]);
    let Some(cs) = coeffs(cx, b, q, t)? else { return Ok(plain) };
    if cs.len() < 3 || cs.iter().skip(1).step_by(2).any(|&c| !b.is_zero(c)) {
        return Ok(plain);
    }
    let h = b.heap();
    let sv = h.sym_term(h.sym("s$hadamard"));
    let terms: Vec<T<'h>> = cs.iter().step_by(2).enumerate().map(|(k, &c)| b.mul(&[c, b.powi(sv, k as i64)])).collect();
    let qs = cx.eval(b.add(&terms))?;
    Ok(b.call("for_all", &[sv, b.call("implies", &[b.compare("greater_equal", sv, b.zero()), b.compare(rel, qs, b.zero())])]))
}

/// A condition in the parameters in cylindrical form (`reduce` over the reals), or itself.
fn tidy<'h>(cx: &mut NativeCx<'_, '_, 'h>, b: &Build<'h>, c: T<'h>, ps: &[T<'h>]) -> Res<T<'h>> {
    if ps.is_empty() || cx.is_true(c) || cx.is_false(c) {
        return Ok(c);
    }
    let h = b.heap();
    let r = cx.eval(b.call("reduce", &[c, cx.list(ps), h.sym_term(h.sym("reals"))]))?;
    Ok(if sets::is_head(b, r, "reduce") || sets::is_head(b, r, names::FAILURE) { c } else { r })
}

/// `resolve(sentence, reals)` when it gives a quantifier-free answer.
fn decided<'h>(cx: &mut NativeCx<'_, '_, 'h>, b: &Build<'h>, sentence: T<'h>) -> Res<Option<T<'h>>> {
    let h = b.heap();
    let r = cx.eval(b.call("resolve", &[sentence, h.sym_term(h.sym("reals"))]))?;
    if ["resolve", names::FAILURE, "for_all", "exists"].iter().any(|n| sets::is_head(b, r, n)) || mentions_quantifier(b, r) {
        return Ok(None);
    }
    Ok(Some(r))
}

fn mentions_quantifier<'h>(b: &Build<'h>, t: T<'h>) -> bool {
    let h = b.heap();
    let mut stack = mc_api::walk::Walk::new(t);
    while let Some(u) = stack.pop() {
        if let View::App { head, args } = h.view(u) {
            if b.sym_of(head).is_some_and(|s| matches!(h.sym_name(s).as_str(), "for_all" | "exists" | "resolve")) {
                return true;
            }
            stack.extend(args.iter().copied());
        }
    }
    false
}

/// The condition on the parameters under which the highest power of `x` in `r` whose coefficient is not
/// identically zero in `ws` has a coefficient free of `ws` and nonzero (then the real roots of `r` in `x` are
/// bounded for bounded `ws`). `None` when `r` is not a polynomial that can be read.
fn bounded_roots<'h>(cx: &mut NativeCx<'_, '_, 'h>, b: &Build<'h>, r: T<'h>, x: T<'h>, ws: &[T<'h>]) -> Res<Option<T<'h>>> {
    let r = cx.eval(b.call("expand", &[r]))?;
    let Some(cs) = coeffs(cx, b, r, x)? else { return Ok(None) };
    let mut cases = vec![];
    // the coefficients of the higher powers, all of whose coefficients in ws must vanish
    let mut higher: Vec<T<'h>> = vec![];
    for &c in cs.iter().rev() {
        let Some(parts) = coeffs_in(cx, b, c, ws)? else { return Ok(None) };
        let (c0, rest) = parts.split_first().expect("a constant term");
        let mut k: Vec<T<'h>> = higher.iter().map(|&g| b.compare("equal", g, b.zero())).collect();
        k.extend(rest.iter().map(|&g| b.compare("equal", g, b.zero())));
        k.push(b.compare("unequal", *c0, b.zero()));
        cases.push(cx.eval(b.call("and", &k))?);
        higher.extend(parts);
        if cases.last().is_some_and(|&c| cx.is_true(c)) {
            break;
        }
    }
    let or = cx.eval(b.call("or", &cases))?;
    Ok(Some(or))
}

/// The coefficients of `t` in `x`, lowest first.
fn coeffs<'h>(cx: &mut NativeCx<'_, '_, 'h>, b: &Build<'h>, t: T<'h>, x: T<'h>) -> Res<Option<Vec<T<'h>>>> {
    if b.is_zero(t) {
        return Ok(Some(vec![t]));
    }
    let cl = cx.eval(b.call("coefficient_list", &[t, x]))?;
    Ok(cx.as_list(cl).map(|v| v.to_vec()).filter(|v| !v.is_empty()))
}

/// The coefficients of `t` as a polynomial in `ws`, the constant term first (then the others in any order).
fn coeffs_in<'h>(cx: &mut NativeCx<'_, '_, 'h>, b: &Build<'h>, t: T<'h>, ws: &[T<'h>]) -> Res<Option<Vec<T<'h>>>> {
    let Some((&w, rest)) = ws.split_first() else { return Ok(Some(vec![t])) };
    let Some(cs) = coeffs(cx, b, t, w)? else { return Ok(None) };
    let mut out = vec![];
    let mut tail = vec![];
    for (i, &c) in cs.iter().enumerate() {
        let Some(sub) = coeffs_in(cx, b, c, rest)? else { return Ok(None) };
        if i == 0 {
            out.extend(sub);
        } else {
            tail.extend(sub);
        }
    }
    out.extend(tail);
    Ok(Some(out))
}
