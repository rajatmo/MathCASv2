//! Universal quantifiers refuted by the behaviour of a polynomial at infinity.
//!
//! In `for_all(t, A1 and ... and Ak)`, an atom `p rel 0` with `p` a polynomial in `t` of degree `d >= 1` whose
//! leading coefficient `c` is a nonzero number has, for `|t|` large, the sign of `c` as `t -> inf` and of
//! `c (-1)^d` as `t -> -inf`, whatever the other variables are (the lower coefficients are fixed once they are).
//! When one of these signs violates `rel` (`p <= 0` with a positive sign at either end), the atom fails for some
//! `t`, so the conjunction does, so the universal formula is `false` at every point of the other variables. The
//! formula is rewritten with `false` there (and the function form of a decomposition read as its formula), which
//! the quantifiers and connectives then simplify. This settles sentences whose decomposition in all their
//! variables is far too large (`exists(z, for_all(t, t x y <= 1 + t^3 and ...))`: `-t^3` is positive for
//! `t -> -inf`). The argument is the leading-term bound of Cauchy for the roots of a polynomial.
use crate::front::Front;
use mc_api::{names, Store, View, T};
use mc_eval::{NativeCx, Res};

/// The formula with every universally quantified conjunction refuted at infinity replaced by `false` (and the
/// function forms by their formulas); `None` when nothing was refuted.
pub(crate) fn refute<'h>(cx: &mut NativeCx<'_, '_, 'h>, fr: &Front<'h>, t: T<'h>) -> Res<Option<T<'h>>> {
    let mut changed = false;
    let r = walk(cx, fr, t, &mut changed, 0)?;
    Ok(changed.then_some(r))
}

fn walk<'h>(cx: &mut NativeCx<'_, '_, 'h>, fr: &Front<'h>, t: T<'h>, changed: &mut bool, depth: usize) -> Res<T<'h>> {
    let h = cx.heap();
    if depth > 100 {
        return Ok(t);
    }
    let Some((n, args)) = fr.head(t) else { return Ok(t) };
    match (n.as_str(), args) {
        ("and" | "or" | "not" | "implies" | "xor" | "equivalent" | "nand" | "nor", _) => {
            let mut out = Vec::with_capacity(args.len());
            for &a in args {
                out.push(walk(cx, fr, a, changed, depth + 1)?);
            }
            Ok(h.call(h.sym(&n), &out))
        }
        ("cylindrical_decomposition", [f, _, md]) if matches!(h.view(*md), View::Str("Function")) => {
            walk(cx, fr, *f, changed, depth + 1)
        }
        ("exists" | "for_all", [v, body]) => {
            let body = walk(cx, fr, *body, changed, depth + 1)?;
            if n == "for_all" {
                if let Some(vs) = fr.qvars(*v) {
                    for &x in &vs {
                        if fails_at_infinity(cx, fr, body, x)? {
                            *changed = true;
                            return Ok(h.sym_term(h.sym("false")));
                        }
                    }
                }
            }
            Ok(h.call(h.sym(&n), &[*v, body]))
        }
        _ => Ok(t),
    }
}

/// Does some conjunct of `body` fail for `x` large in absolute value, whatever the other variables are?
fn fails_at_infinity<'h>(cx: &mut NativeCx<'_, '_, 'h>, fr: &Front<'h>, body: T<'h>, x: T<'h>) -> Res<bool> {
    let h = cx.heap();
    let parts: Vec<T<'h>> = match fr.head(body) {
        Some((n, args)) if n == "and" => args.to_vec(),
        _ => vec![body],
    };
    for p in parts {
        let Some((rel, [l, r])) = fr.head(p) else { continue };
        // the signs that violate the relation `l - r rel 0`
        let bad: &[i32] = match rel.as_str() {
            "less" | "less_equal" => &[1],
            "greater" | "greater_equal" => &[-1],
            _ => continue,
        };
        let d = cx.eval(h.call(h.sym("expand"), &[h.call(h.sym(names::ADD), &[*l, h.call(h.sym(names::MUL), &[h.int(-1), *r])])]))?;
        if cx.eval(h.call(h.sym("is_polynomial"), &[d, x]))? != h.sym_term(h.sym("true")) {
            continue;
        }
        let cl = cx.eval(h.call(h.sym("coefficient_list"), &[d, x]))?;
        let Some(cs) = fr.list(cl) else { continue };
        if cs.len() < 2 {
            continue;
        }
        let lead = cs[cs.len() - 1];
        let deg = cs.len() - 1;
        // a rational number, not zero
        if !matches!(h.view(lead), View::Int(_) | View::BigInt { .. } | View::Rational { .. }) {
            continue;
        }
        let sign = match h.view(cx.eval(h.call(h.sym("sign"), &[lead]))?) {
            View::Int(s) if s == 1 || s == -1 => s as i32,
            _ => continue,
        };
        let at_minus = if deg % 2 == 0 { sign } else { -sign };
        if bad.contains(&sign) || bad.contains(&at_minus) {
            return Ok(true);
        }
    }
    Ok(false)
}
