//! Partial differential equations for `u(x, y)`.
//!
//! - First order, linear: `a u_x + b u_y + c u = f` by characteristics. The characteristic equation
//!   `y' = b/a` is solved by the first-order solver; its constant gives the characteristic variable `xi(x, y)`;
//!   along a characteristic the equation is the linear ODE `a u' + c u = f`, whose constant becomes an arbitrary
//!   function `c(1)(xi)`.
//! - Second order, constant coefficients, homogeneous and without lower-order terms:
//!   `A u_xx + B u_xy + C u_yy = 0` with two distinct roots of `A l^2 + B l + C` gives
//!   `c(1)(y + l1 x) + c(2)(y + l2 x)` (the wave equation among them).
use super::{first, Cx, Out, Sol};
use mc_calculus::common::is_free;
use mc_api::{Store, View, T};
use mc_eval::Res;

/// The orders `(i, j)` of `t` when it is `u(x, y)` or `derivative(i, j)(u)(x, y)`.
fn occurrence<'h>(c: &Cx<'_, '_, '_, '_, 'h>, t: T<'h>, u: T<'h>, vars: &[T<'h>]) -> Option<(i64, i64)> {
    let b = c.b;
    let h = b.heap();
    let View::App { head, args } = h.view(t) else { return None };
    if args != vars {
        return None;
    }
    if head == u {
        return Some((0, 0));
    }
    let (orders, f) = b.as_derivative(head)?;
    match orders.as_slice() {
        &[i, j] if f == u => Some((i, j)),
        _ => None,
    }
}

/// Solve the PDE (no conditions).
pub(crate) fn solve<'h>(c: &mut Cx<'_, '_, '_, '_, 'h>, all: &[T<'h>], u: T<'h>, vars: &[T<'h>]) -> Res<Option<Out<'h>>> {
    let b = c.b;
    let h = b.heap();
    let [eq] = all else { return Ok(None) };
    let [x, y] = vars else { return Ok(None) };
    let (x, y) = (*x, *y);
    // occurrences
    let mut occ: Vec<((i64, i64), T<'h>)> = vec![];
    let mut stack = mc_api::walk::Walk::new(*eq);
    while let Some(t) = stack.pop() {
        if let Some(o) = occurrence(c, t, u, vars) {
            if !occ.iter().any(|p| p.1 == t) {
                occ.push((o, t));
            }
            continue;
        }
        if let View::App { head, args } = h.view(t) {
            if head == u || b.as_derivative(head).is_some_and(|d| d.1 == u) {
                // u at other arguments
                return Ok(None);
            }
            stack.push(head);
            stack.extend(args.iter().copied());
        }
    }
    let order = occ.iter().map(|o| o.0 .0 + o.0 .1).max().unwrap_or(0);
    let syms: Vec<(T<'h>, (i64, i64))> = occ.iter().map(|o| (c.sym(&format!("d_solve·u{}{}", o.0 .0, o.0 .1)), o.0)).collect();
    let pairs: Vec<(T<'h>, T<'h>)> = occ.iter().zip(&syms).map(|(o, s)| (o.1, s.0)).collect();
    let View::App { args: &[l, r], .. } = h.view(*eq) else { return Ok(None) };
    let diff = c.eval(super::replace_terms(b, b.sub(l, r), &pairs))?;
    let diff = c.expand(diff)?;
    let sym_of = |o: (i64, i64)| syms.iter().find(|s| s.1 == o).map(|s| s.0);
    let all_syms: Vec<T<'h>> = syms.iter().map(|s| s.0).collect();
    // linear: coefficients free of the symbols
    let coef = |c: &mut Cx<'_, '_, '_, '_, 'h>, o: (i64, i64)| -> Res<Option<T<'h>>> {
        let Some(s) = sym_of(o) else { return Ok(Some(c.b.zero())) };
        let d = c.d(diff, s)?;
        let d = c.simp(d)?;
        Ok(if c.free_all(d, &all_syms) { Some(d) } else { None })
    };
    let zeros: Vec<T<'h>> = all_syms.iter().map(|&s| c.rule(s, b.zero())).collect();
    let f0 = c.subst(diff, &zeros)?;
    let f = c.simp(b.neg(f0))?;
    let sol = if order == 1 {
        let (Some(a), Some(bb), Some(cc)) = (coef(c, (1, 0))?, coef(c, (0, 1))?, coef(c, (0, 0))?) else {
            return nonlinear_first_order(c, *eq, diff, u, x, y, &syms);
        };
        if a == b.zero() && bb == b.zero() {
            return Ok(None);
        }
        let s = if a != b.zero() {
            first_order(c, x, y, a, bb, cc, f)?
        } else {
            // a u_x absent: the roles of x and y swapped
            first_order(c, y, x, bb, a, cc, f)?
        };
        let Some(s) = s else { return Ok(None) };
        s
    } else if order == 2 {
        if syms.iter().any(|s| s.1 .0 + s.1 .1 < 2) || f != b.zero() {
            return Ok(None);
        }
        let (Some(aa), Some(bb), Some(cc)) = (coef(c, (2, 0))?, coef(c, (1, 1))?, coef(c, (0, 2))?) else { return Ok(None) };
        if !c.free_all(aa, &[x, y]) || !c.free_all(bb, &[x, y]) || !c.free_all(cc, &[x, y]) || aa == b.zero() {
            return Ok(None);
        }
        // F(y + l x): F'' (A l^2 + B l + C) = 0
        let Some(rts) = super::linear::roots(c, &[cc, bb, aa])? else { return Ok(None) };
        let [(l1, 1), (l2, 1)] = rts.as_slice() else { return Ok(None) };
        let t1 = h.app(c.constant(1), &[c.eval(b.add(&[y, b.mul(&[*l1, x])]))?]);
        let t2 = h.app(c.constant(2), &[c.eval(b.add(&[y, b.mul(&[*l2, x])]))?]);
        c.eval(b.add(&[t1, t2]))?
    } else {
        return Ok(None);
    };
    // check: the residual simplifies to 0 (arbitrary functions stay symbolic)
    let mut rules = vec![];
    for s in &syms {
        let (i, j) = s.1;
        let mut dv = sol;
        if i > 0 {
            dv = c.dn(dv, x, i as usize)?;
        }
        if j > 0 {
            dv = c.dn(dv, y, j as usize)?;
        }
        rules.push(c.rule(s.0, dv));
    }
    let res = c.subst(diff, &rules)?;
    if !c.is_zero(res)? {
        let e = c.expand(res)?;
        if !c.is_zero(e)? {
            return Ok(None);
        }
    }
    Ok(Some(Out::Sols(vec![vec![sol]])))
}

/// First-order equations that are not linear (Lagrange and Charpit; Sneddon, Elements of Partial Differential
/// Equations, ch. 2, sections 4 and 10-13):
/// - quasilinear and homogeneous with coefficients of u alone, `a(u) u_x + b(u) u_y = 0`: u is constant along
///   the straight characteristics `y - (b/a) x = const`, so the general solution is the implicit relation
///   `u = c(1)(y - x b(u)/a(u))`, handed to `solve` for u (which says why when it cannot be solved);
/// - `F(u_x, u_y) = 0` without x, y or u: the complete integral `u = c(1) + a x + b(a) y` of Charpit's method
///   (from `complete_integral`), checked by substitution.
fn nonlinear_first_order<'h>(
    c: &mut Cx<'_, '_, '_, '_, 'h>,
    eq: T<'h>,
    diff: T<'h>,
    u: T<'h>,
    x: T<'h>,
    y: T<'h>,
    syms: &[(T<'h>, (i64, i64))],
) -> Res<Option<Out<'h>>> {
    let b = c.b;
    let h = b.heap();
    let sym_of = |o: (i64, i64)| syms.iter().find(|s| s.1 == o).map(|s| s.0);
    let (Some(p), Some(q)) = (sym_of((1, 0)), sym_of((0, 1))) else { return Ok(None) };
    let s0 = sym_of((0, 0));
    let uxy = h.app(u, &[x, y]);
    let a = c.d(diff, p)?;
    let a = c.simp(a)?;
    let bq = c.d(diff, q)?;
    let bq = c.simp(bq)?;
    let pq = [p, q, x, y];
    if c.free_all(a, &pq) && c.free_all(bq, &pq) {
        // quasilinear: the rest must vanish
        let zeros = [c.rule(p, b.zero()), c.rule(q, b.zero())];
        let rest = c.subst(diff, &zeros)?;
        if !c.is_zero(rest)? {
            return Ok(None);
        }
        let Some(s0) = s0 else { return Ok(None) };
        let back = |c: &mut Cx<'_, '_, '_, '_, 'h>, t: T<'h>| c.subst(t, &[c.rule(s0, uxy)]);
        let xi = if !c.is_zero(a)? {
            let r = back(c, b.div(bq, a))?;
            c.simp(b.sub(y, b.mul(&[r, x])))?
        } else if !c.is_zero(bq)? {
            let r = back(c, b.div(a, bq))?;
            c.simp(b.sub(x, b.mul(&[r, y])))?
        } else {
            return Ok(None);
        };
        let c1 = c.constant(1);
        let implicit = c.equal(uxy, h.app(c1, &[xi]));
        let solved = c.ev("solve", &[implicit, uxy])?;
        // a failure says why the relation cannot be solved for u; solutions are not taken without a check
        return Ok(if c.head_is(solved, "failure") { Some(Out::Term(solved)) } else { None });
    }
    // F(p, q) = 0
    let mut others = vec![x, y];
    others.extend(s0);
    if !c.free_all(diff, &others) {
        return Ok(None);
    }
    let ci = c.ev("complete_integral", &[eq, uxy, c.list(&[x, y])])?;
    let Some(outer) = c.items(ci) else { return Ok(None) };
    let [first] = outer.as_slice() else { return Ok(None) };
    let Some(inner) = c.items(*first) else { return Ok(None) };
    let [rule] = inner.as_slice() else { return Ok(None) };
    let View::App { args: &[lhs, sol], .. } = h.view(*rule) else { return Ok(None) };
    if lhs != uxy || !c.head_is(*rule, mc_api::names::RULE) {
        return Ok(None);
    }
    // the check: the equation holds identically in the constants
    let dx = c.d(sol, x)?;
    let dy = c.d(sol, y)?;
    let mut rules = vec![c.rule(p, dx), c.rule(q, dy)];
    if let Some(s0) = s0 {
        rules.push(c.rule(s0, sol));
    }
    let res = c.subst(diff, &rules)?;
    let res = c.expand(res)?;
    if !c.is_zero(res)? {
        return Ok(None);
    }
    Ok(Some(Out::Sols(vec![vec![sol]])))
}

/// `a u_x + b u_y + c u = f` by characteristics (x the parameter along them).
fn first_order<'h>(c: &mut Cx<'_, '_, '_, '_, 'h>, x: T<'h>, y: T<'h>, a: T<'h>, bb: T<'h>, cc: T<'h>, f: T<'h>) -> Res<Option<T<'h>>> {
    let b = c.b;
    let w = c.sym("d_solve·w·pde");
    let s = c.sym("d_solve·s·pde");
    let c1 = c.constant(1);
    // the characteristics: w' = b/a
    let g = c.simp(b.div(bb, a))?;
    let g = c.subst(g, &[c.rule(y, w)])?;
    c.depth += 1;
    let ch = first::explicit(c, x, w, g);
    c.depth -= 1;
    let Some(ch) = ch? else { return Ok(None) };
    // xi(x, w): the constant of the characteristic through (x, w); W(x, s): the characteristic of constant s
    let (xi, wx) = match ch.as_slice() {
        [Sol::E(e)] => {
            let eq = c.equal(*e, w);
            let Some(v) = c.solve_for(eq, c1)? else { return Ok(None) };
            let [xi] = v.as_slice() else { return Ok(None) };
            (*xi, c.subst(*e, &[c.rule(c1, s)])?)
        }
        _ => return Ok(None),
    };
    let xi = c.simp(xi)?;
    // along it: a u' + c u = f with w = W(x, s)
    let on = |c: &mut Cx<'_, '_, '_, '_, 'h>, t: T<'h>| -> Res<T<'h>> {
        let t = c.subst(t, &[c.rule(y, wx)])?;
        c.simp(t)
    };
    let a1 = on(c, a)?;
    let c0 = on(c, cc)?;
    let f1 = on(c, f)?;
    c.depth += 1;
    let r = super::linear::solve(c, &[c0, a1], f1, x);
    c.depth -= 1;
    let Some(sol) = r? else { return Ok(None) };
    // the constant becomes an arbitrary function of xi, s becomes xi
    let h = b.heap();
    let fxi = h.app(c1, &[xi]);
    let sol = super::replace_terms(b, sol, &[(c1, fxi)]);
    let sol = c.subst(sol, &[c.rule(s, xi)])?;
    let sol = c.subst(sol, &[c.rule(w, y)])?;
    let sol = c.simp(sol)?;
    if is_free(b, sol, h.sym_term(h.sym("c"))) && is_free(b, sol, c.gen) {
        return Ok(None);
    }
    Ok(Some(sol))
}
