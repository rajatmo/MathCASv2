//! The natives: `resolve`, `exists`, `for_all`, `cylindrical_decomposition`, the several-variable path of
//! `find_instance`, and [`reduce_reals`] for `mc-solve`'s `reduce`.
use crate::cad::{decompose, Coord, Limits, Outcome};
use crate::front::Front;
use crate::output::{leaves, Writer};
use mc_algebra::realroot::{rational_real_roots, RealAlg};
use mc_api::{names, Store, View, T};
use mc_arith::num::{Int, Rat, StopScope};
use mc_eval::{Abort, Native, NativeCx, Reply, Res};
use mc_poly::work::{Halt, Meter, Work, WorkResult};
use std::cmp::Ordering;
use std::sync::atomic::{AtomicBool, Ordering as AO};
use std::sync::Arc;

/// The evaluator's fuel and interrupt as a work budget, also polling `mc-arith`'s stop flag.
pub(crate) struct Tick<'c, 'a, 'k, 'h> {
    pub cx: &'c mut NativeCx<'a, 'k, 'h>,
    pub stop: &'c AtomicBool,
    pub abort: Option<Abort>,
}

impl Work for Tick<'_, '_, '_, '_> {
    fn charge(&mut self, units: u64) -> WorkResult<()> {
        if self.stop.load(AO::Relaxed) {
            // raised with the evaluator's interrupt, which the fuel poll has not seen yet: the stop is the abort (a
            // caller that sees no abort tries its next method with the number kernels returning arbitrary values)
            if self.cx.stopped() {
                self.abort = Some(mc_eval::Abort::Limit);
            }
            return Err(Halt::Stopped);
        }
        match self.cx.tick(units) {
            Ok(()) => Ok(()),
            Err(a) => {
                self.abort = Some(a);
                Err(Halt::Stopped)
            }
        }
    }
}

/// Run `f` with a meter on the evaluator's fuel; an interrupt is the evaluator's abort, an exceeded memory limit
/// `None`.
pub(crate) fn metered<'h, X>(
    cx: &mut NativeCx<'_, '_, 'h>,
    stop: &Arc<AtomicBool>,
    f: impl FnOnce(&mut Meter) -> WorkResult<X>,
) -> Res<Option<X>> {
    let _scope = StopScope::enter(Some(stop));
    // decompositions inside lift in parallel under this budget (roadmap item 16A)
    let _offer = crate::par::Offer::new(cx.budget(&[stop]), stop);
    let mut tick = Tick { cx, stop, abort: None };
    let r = {
        let mut m = Meter::new(&mut tick);
        f(&mut m)
    };
    match r {
        Ok(x) => Ok(Some(x)),
        Err(Halt::Stopped) => match tick.abort {
            Some(a) => Err(a),
            // stopped by the number kernels' flag, which is raised with the evaluator's interrupt before the fuel
            // refill sees it: the evaluation stops too (an answer `None` would send the caller on to its next method
            // with the kernels returning arbitrary values, which may never end)
            None if tick.cx.stopped() => Err(Abort::Limit),
            None => Ok(None),
        },
        Err(Halt::Memory) => Ok(None),
    }
}

/// How a decomposition is written.
#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Style {
    /// `reduce`: cylindrical, single points substituted
    Reduce,
    /// `cylindrical_decomposition`: cylindrical
    Cylindrical,
    /// `resolve`: sign conditions when they separate, else cylindrical
    Resolve,
}

/// The decomposition of `cond` with the free variables `free` (after any parameters), written in `style`;
/// `None` when the formula is not a real polynomial formula or the decomposition did not finish. The answer is
/// checked at the rational sample points of the free cells before it is returned (decision CAD.7).
pub fn solve_formula<'h>(
    cx: &mut NativeCx<'_, '_, 'h>,
    stop: &Arc<AtomicBool>,
    cond: T<'h>,
    free: &[T<'h>],
    style: Style,
) -> Res<Option<T<'h>>> {
    solve_formula_within(cx, stop, cond, free, style, &Limits::default())
}

/// [`solve_formula`] within the limits `lim`.
pub fn solve_formula_within<'h>(
    cx: &mut NativeCx<'_, '_, 'h>,
    stop: &Arc<AtomicBool>,
    cond: T<'h>,
    free: &[T<'h>],
    style: Style,
    lim: &Limits,
) -> Res<Option<T<'h>>> {
    let h = cx.heap();
    let r = metered(cx, stop, |m| -> WorkResult<Option<(T<'h>, Vec<T<'h>>, Outcome)>> {
        let fr = Front::new(h);
        let Ok(mut p) = fr.problem(cond, free, m)? else { return Ok(None) };
        // for_all of one polynomial inequality: a sum-of-squares certificate first (decision CAD.9)
        if let Some(true) = crate::sos::sentence(&p.prob, m)? {
            return Ok(Some((Writer::new(h, &[], m)?.bool(true), vec![], Outcome::closed(&p.prob, true))));
        }
        if let Some(q) = crate::vs::eliminate(&p.prob, m)? {
            p.vars.truncate(q.nv);
            p.prob = q;
        }
        let Ok(o) = decompose(&p.prob, lim, &mut |_, _| {}, m)? else { return Ok(None) };
        let w = Writer::new(h, &p.vars, m)?;
        let t = match style {
            Style::Resolve => match w.sign_formula(&o, m)? {
                Some(t) => t,
                None => w.cylindrical(&o, m)?,
            },
            _ => w.cylindrical(&o, m)?,
        };
        Ok(Some((t, p.vars[..p.prob.nfree].to_vec(), o)))
    })?;
    let Some(Some((t, vars, o))) = r else { return Ok(None) };
    let mut t = cx.eval(t)?;
    // reduce of a finite set of two or more rational points without parameters: each point written out (decision
    // CAD.23)
    if style == Style::Reduce && o.truth.is_none() && o.problem.nfree == free.len() && vars.len() == free.len() {
        let mut pts = vec![];
        let rational = |pts: &Vec<Vec<Coord>>| pts.iter().all(|p| p.iter().all(|c| c.as_rat().is_some()));
        if points(&o.cells, &mut vec![], vars.len(), &mut pts) && pts.len() >= 2 && pts.len() <= 64 && rational(&pts) {
            let mut cases = vec![];
            for pt in &pts {
                let mut eqs = vec![];
                for (&x, c) in vars.iter().zip(pt) {
                    let Some(v) = coord_term(cx, stop, c)? else { return Ok(Some(t)) };
                    eqs.push(h.call(h.sym("equal"), &[x, v]));
                }
                cases.push(h.call(h.sym("and"), &eqs));
            }
            t = cx.eval(h.call(h.sym("or"), &cases))?;
        }
    }
    if !check(cx, t, &vars, &o)? {
        return Ok(None);
    }
    Ok(Some(t))
}

/// Does the answer `t` have the truth of each free cell at its sample point (the cells whose coordinates are all
/// rational; at most 64)? Undecided evaluations are skipped.
pub(crate) fn check<'h>(cx: &mut NativeCx<'_, '_, 'h>, t: T<'h>, vars: &[T<'h>], o: &Outcome) -> Res<bool> {
    let h = cx.heap();
    if o.truth.is_some() || vars.is_empty() {
        return Ok(true);
    }
    let w = Writer::new_unmetered(h, vars);
    // the points first, then their evaluations in parallel (roadmap item 16A), in order until a mismatch
    let mut pts: Vec<(T<'h>, bool)> = vec![];
    for (pt, truth) in leaves(o) {
        if pts.len() >= 64 {
            break;
        }
        let Some(vals) = pt.iter().map(Coord::as_rat).collect::<Option<Vec<Rat>>>() else { continue };
        let rules: Vec<T<'h>> = vars.iter().zip(&vals).map(|(&x, q)| h.call(h.sym(names::RULE), &[x, w.rat(q)])).collect();
        pts.push((cx.list(&rules), truth));
    }
    let ok = cx.par_until(pts.len(), &|ok: &bool| !*ok, &|cx, i| {
        let (rl, truth) = pts[i];
        let h = cx.heap();
        let v = cx.eval(h.call(h.sym("rewrite"), &[t, rl]))?;
        Ok(!((truth && cx.is_false(v)) || (!truth && cx.is_true(v))))
    })?;
    Ok(ok.iter().all(|&k| k))
}

/// `reduce(cond, [x, y, ...], reals)` and `reduce` of quantified formulas: the cylindrical form of the solution set.
pub fn reduce_reals<'h>(cx: &mut NativeCx<'_, '_, 'h>, stop: &Arc<AtomicBool>, cond: T<'h>, vars: &[T<'h>]) -> Res<Option<T<'h>>> {
    solve_formula(cx, stop, cond, vars, Style::Reduce)
}

/// The functions of this crate.
#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Kind {
    /// `resolve`
    Resolve,
    /// `exists`
    Exists,
    /// `for_all`
    ForAll,
    /// `cylindrical_decomposition`
    Cylindrical,
    /// `cad$stats(formula, free variables, method, virtual substitution)`: measurements (internal)
    Stats,
}

/// A native of this crate.
pub struct CadNative {
    /// which function
    pub kind: Kind,
    /// `mc-arith`'s stop flag
    pub stop: Arc<AtomicBool>,
}

impl Native for CadNative {
    fn call<'h>(&self, cx: &mut NativeCx<'_, '_, 'h>, _t: T<'h>, args: &[T<'h>]) -> Res<Reply<'h>> {
        match self.kind {
            Kind::Exists | Kind::ForAll => quantifier(cx, self.kind == Kind::Exists, args),
            Kind::Resolve => resolve(cx, &self.stop, args),
            Kind::Stats => stats(cx, &self.stop, args),
            Kind::Cylindrical => {
                let h = cx.heap();
                let (c, xs, mode) = match args {
                    [c, xs] => (*c, *xs, None),
                    [c, xs, md] => match h.view(*md) {
                        View::Str(s) => (*c, *xs, Some(s.to_string())),
                        _ => return Ok(Reply::Decline),
                    },
                    _ => return Ok(Reply::Decline),
                };
                let fr = Front::new(h);
                let Some(vs) = fr.qvars(xs) else { return Ok(Reply::Decline) };
                if matches!(mode.as_deref(), None | Some("Function")) {
                    if let Some(b) = propositional_constant(&fr, c) {
                        return Ok(Reply::Done(h.sym_term(h.sym(if b { names::TRUE } else { names::FALSE }))));
                    }
                }
                // the function form of a decomposition inside: the formula it stands for, decided within a bound on
                // the cells (left unevaluated, it was declined at once)
                let lim = if has_function_form(&fr, c) { Limits { max_cells: FUNCTION_CELLS, fuel: Some(FUNCTION_FUEL), ..Limits::default() } } else { Limits::default() };
                match mode.as_deref() {
                    None => {}
                    // the function object of the set is not built; a set that is everything or empty is the constant
                    // formula: two sentences, each within a bound on the cells
                    Some("Function") => {
                        // universal quantifiers refuted at infinity: the simpler formula (a constant when nothing is
                        // left)
                        if let Some(c2) = crate::infinity::refute(cx, &fr, c)? {
                            let c2 = cx.eval(c2)?;
                            if cx.is_true(c2) || cx.is_false(c2) {
                                return Ok(Reply::Done(c2));
                            }
                        }
                        let lim = Limits { max_cells: FUNCTION_CELLS, fuel: Some(FUNCTION_FUEL), ..Limits::default() };
                        let xs = cx.list(&vs);
                        for (q, b) in [("for_all", true), ("exists", false)] {
                            let s = h.call(h.sym(q), &[xs, c]);
                            if let Some(t) = solve_formula_within(cx, &self.stop, s, &[], Style::Resolve, &lim)? {
                                if (b && cx.is_true(t)) || (!b && cx.is_false(t)) {
                                    return Ok(Reply::Done(t));
                                }
                            }
                        }
                        // the same sentences by instances of their quantifiers (a proof in one direction each)
                        for (q, b) in [("for_all", true), ("exists", false)] {
                            let s = h.call(h.sym(q), &[xs, c]);
                            if crate::relax::decide(cx, &self.stop, s)? == Some(b) {
                                return Ok(Reply::Done(cx.bool(b)));
                            }
                        }
                        return Ok(Reply::Decline);
                    }
                    Some(s) => {
                        let Some(md) = crate::topology::Mode::named(s) else { return Ok(Reply::Decline) };
                        return Ok(match crate::topology::modes(cx, &self.stop, c, &vs, md)? {
                            Some(t) => Reply::Done(t),
                            None => Reply::Decline,
                        });
                    }
                }
                if let Some(t) = solve_formula_within(cx, &self.stop, c, &vs, Style::Cylindrical, &lim)? {
                    return Ok(Reply::Done(t));
                }
                // coefficients that are real constants other than rationals: as parameters near their values
                Ok(match crate::constants::decompose_with_constants(cx, &self.stop, c, &vs)? {
                    Some(t) => Reply::Done(t),
                    None => Reply::Decline,
                })
            }
        }
    }
}

/// The cells a decomposition of a formula with the function form of a decomposition in it may build.
const FUNCTION_CELLS: usize = 3000;
/// The work (units of the evaluator's fuel) such a decomposition may take.
const FUNCTION_FUEL: u64 = 3_000;

/// The most distinct subformulas a propositional check reads (2^12 rows of the truth table).
const PROPOSITIONAL_LEAVES: usize = 12;

/// The value of a formula that is a propositional tautology or contradiction in its subformulas: the maximal
/// subformulas that are not `and`, `or`, `not`, `implies`, `xor`, `nand`, `nor` or `equivalent` (relations, quantified
/// formulas; the function form of a decomposition stands for its formula) are propositional variables, the same term
/// the same variable, and every row of the truth table gives the same value. `None` otherwise or with more than
/// [`PROPOSITIONAL_LEAVES`] subformulas. (f or not f is true whatever f is, so no decomposition is needed.)
fn propositional_constant<'h>(fr: &Front<'h>, t: T<'h>) -> Option<bool> {
    #[derive(Debug)]
    enum P {
        C(bool),
        V(usize),
        And(Vec<P>),
        Or(Vec<P>),
        Not(Box<P>),
        Xor(Vec<P>),
        Eqv(Vec<P>),
    }
    fn read<'h>(fr: &Front<'h>, t: T<'h>, leaves: &mut Vec<T<'h>>, depth: usize) -> Option<P> {
        if depth > 200 {
            return None;
        }
        let h = fr.ar.store();
        let all = |args: &[T<'h>], leaves: &mut Vec<T<'h>>| args.iter().map(|&a| read(fr, a, leaves, depth + 1)).collect::<Option<Vec<P>>>();
        if let Some((n, args)) = fr.head(t) {
            match (n.as_str(), args) {
                ("and", _) => return Some(P::And(all(args, leaves)?)),
                ("or", _) => return Some(P::Or(all(args, leaves)?)),
                ("not", [a]) => return Some(P::Not(Box::new(read(fr, *a, leaves, depth + 1)?))),
                ("nand", _) => return Some(P::Not(Box::new(P::And(all(args, leaves)?)))),
                ("nor", _) => return Some(P::Not(Box::new(P::Or(all(args, leaves)?)))),
                ("xor", _) => return Some(P::Xor(all(args, leaves)?)),
                ("equivalent", _) => return Some(P::Eqv(all(args, leaves)?)),
                ("implies", [a, b]) => return Some(P::Or(vec![P::Not(Box::new(read(fr, *a, leaves, depth + 1)?)), read(fr, *b, leaves, depth + 1)?])),
                ("cylindrical_decomposition", [f, _, md]) if matches!(h.view(*md), View::Str("Function")) => return read(fr, *f, leaves, depth + 1),
                _ => {}
            }
        }
        match fr.sym_name(t).as_deref() {
            Some(names::TRUE) => return Some(P::C(true)),
            Some(names::FALSE) => return Some(P::C(false)),
            _ => {}
        }
        let k = match leaves.iter().position(|&l| l == t) {
            Some(k) => k,
            None => {
                leaves.push(t);
                leaves.len() - 1
            }
        };
        (k < PROPOSITIONAL_LEAVES).then_some(P::V(k))
    }
    fn eval(p: &P, row: u32) -> bool {
        match p {
            P::C(b) => *b,
            P::V(k) => row >> k & 1 == 1,
            P::And(v) => v.iter().all(|q| eval(q, row)),
            P::Or(v) => v.iter().any(|q| eval(q, row)),
            P::Not(q) => !eval(q, row),
            P::Xor(v) => v.iter().filter(|q| eval(q, row)).count() % 2 == 1,
            P::Eqv(v) => {
                let mut it = v.iter().map(|q| eval(q, row));
                match it.next() {
                    Some(b) => it.all(|c| c == b),
                    None => true,
                }
            }
        }
    }
    let mut leaves = vec![];
    let p = read(fr, t, &mut leaves, 0)?;
    let first = eval(&p, 0);
    (1..1u32 << leaves.len()).all(|row| eval(&p, row) == first).then_some(first)
}

/// Does the formula hold `cylindrical_decomposition(f, vars, "Function")`?
fn has_function_form<'h>(fr: &Front<'h>, t: T<'h>) -> bool {
    let h = fr.ar.store();
    let mut stack = mc_api::walk::Walk::new(t);
    while let Some(u) = stack.pop() {
        if let View::App { head, args } = h.view(u) {
            if fr.sym_name(head).as_deref() == Some("cylindrical_decomposition") && args.len() == 3 {
                return true;
            }
            stack.extend(args.iter().copied());
        }
    }
    false
}

/// `exists(x, body)`, `exists([x, y], body)`, `exists(x, cond, body)`: variables that do not occur are dropped, a
/// quantifier over nothing is its body; otherwise the formula stays (it is resolved by `resolve` and `reduce`).
fn quantifier<'h>(cx: &mut NativeCx<'_, '_, 'h>, exists: bool, args: &[T<'h>]) -> Res<Reply<'h>> {
    let h = cx.heap();
    let fr = Front::new(h);
    let (vs, rest) = match args {
        [v, b] => (*v, vec![*b]),
        [v, c, b] => (*v, vec![*c, *b]),
        _ => return Ok(Reply::Decline),
    };
    let Some(vars) = fr.qvars(vs) else { return Ok(Reply::Decline) };
    let body = *rest.last().expect("a body");
    if cx.is_true(body) || cx.is_false(body) {
        // exists(x, false) and for_all(x, true) are themselves; over a nonempty domain the other two are too
        return Ok(Reply::Done(body));
    }
    let used: Vec<T<'h>> = vars.iter().copied().filter(|&x| rest.iter().any(|&b| mentions(h, b, x))).collect();
    if used.len() == vars.len() {
        return Ok(Reply::Decline);
    }
    if used.is_empty() {
        let b = if rest.len() == 2 {
            if exists {
                h.call(h.sym("and"), &rest)
            } else {
                h.call(h.sym("implies"), &rest)
            }
        } else {
            body
        };
        return Ok(Reply::Again(b));
    }
    let name = if exists { "exists" } else { "for_all" };
    let v = if used.len() == 1 { used[0] } else { cx.list(&used) };
    let mut a = vec![v];
    a.extend(rest);
    Ok(Reply::Again(h.call(h.sym(name), &a)))
}

fn mentions<'h>(h: &'h impl Store, t: T<'h>, x: T<'h>) -> bool {
    let mut stack = mc_api::walk::Walk::new(t);
    while let Some(u) = stack.pop() {
        if u == x {
            return true;
        }
        if let View::App { head, args } = h.view(u) {
            stack.push(head);
            stack.extend(args.iter().copied());
        }
    }
    false
}

/// Does a formula have an inequality (which makes its variables real)?
fn has_inequality<'h>(fr: &Front<'h>, t: T<'h>) -> bool {
    let mut stack = mc_api::walk::Walk::new(t);
    let h = fr.ar.store();
    while let Some(u) = stack.pop() {
        if let Some((n, args)) = fr.head(u) {
            if matches!(n.as_str(), "less" | "less_equal" | "greater" | "greater_equal") {
                return true;
            }
            if n == "element" && args.len() == 2 && fr.sym_name(args[1]).as_deref() == Some("reals") {
                return true;
            }
            stack.extend(args.iter().copied());
        } else if let View::App { args, .. } = h.view(u) {
            stack.extend(args.iter().copied());
        }
    }
    false
}

/// `resolve(formula)`, `resolve(formula, reals)`, `resolve(formula, complexes)`: the formula without quantifiers.
fn resolve<'h>(cx: &mut NativeCx<'_, '_, 'h>, stop: &Arc<AtomicBool>, args: &[T<'h>]) -> Res<Reply<'h>> {
    let h = cx.heap();
    let fr = Front::new(h);
    let (f, dom) = match args {
        [f] => (*f, None),
        [f, d] => (*f, fr.sym_name(*d)),
        _ => return Ok(Reply::Decline),
    };
    if !fr.has_quantifier(f) {
        return Ok(Reply::Done(f));
    }
    if let Some(b) = propositional_constant(&fr, f) {
        return Ok(Reply::Done(h.sym_term(h.sym(if b { names::TRUE } else { names::FALSE }))));
    }
    if dom.as_deref() == Some("integers") {
        return Ok(match crate::integers::resolve_integers(cx, stop, f)? {
            Some(t) => Reply::Done(t),
            None => Reply::Decline,
        });
    }
    // booleans: each quantifier over truth values is the disjunction (exists) or conjunction (for_all) of its two
    // instances
    if dom.as_deref() == Some("booleans") {
        return Ok(match boolean_instances(cx, f, 0) {
            Some(t) => Reply::Again(t),
            None => Reply::Decline,
        });
    }
    // a signed real domain: the reals with the sign condition on every variable, bound or free
    let signed = match dom.as_deref() {
        Some("positive_reals") => Some("greater"),
        Some("negative_reals") => Some("less"),
        Some("nonnegative_reals") => Some("greater_equal"),
        Some("nonpositive_reals") => Some("less_equal"),
        _ => None,
    };
    if let Some(rel) = signed {
        let mut free = vec![];
        free_variables(&fr, f, &mut vec![], &mut free);
        let g = restrict(cx, f, rel);
        let mut parts: Vec<T<'h>> = free.iter().map(|&v| h.call(h.sym(rel), &[v, h.int(0)])).collect();
        parts.push(g);
        let c = if parts.len() == 1 { parts[0] } else { h.call(h.sym("and"), &parts) };
        return Ok(Reply::Again(h.call(h.sym("resolve"), &[c, h.sym_term(h.sym("reals"))])));
    }
    let reals = match dom.as_deref() {
        Some("reals") => true,
        Some("complexes") => false,
        // the real and the complex algebraic numbers are elementary substructures of the reals and the complex
        // numbers (Tarski, Robinson): the same sentences hold, and the same quantifier-free equivalents
        None | Some("algebraics") => has_inequality(&fr, f),
        _ => return Ok(Reply::Decline),
    };
    if !reals {
        return Ok(match crate::complex::resolve(cx, stop, f)? {
            Some(t) => Reply::Done(t),
            None => Reply::Done(unresolved(cx, f)),
        });
    }
    // points in regions: the regions' membership conditions
    let f = match crate::recast::regions(cx, &fr, f)? {
        Some(g) => g,
        None => f,
    };
    Ok(match solve_formula(cx, stop, f, &[], Style::Resolve)? {
        Some(t) => Reply::Done(t),
        // a sentence with a non-polynomial equation: a proved sign change is a witness
        None => match crate::witness::exists_by_sign_change(cx, f)? {
            Some(true) => Reply::Done(cx.bool(true)),
            _ => {
                // a sentence with functions that are not polynomial: polynomial relaxations of their values
                let mut free = vec![];
                free_variables(&fr, f, &mut vec![], &mut free);
                let decided = if free.is_empty() { crate::relax::decide(cx, stop, f)? } else { None };
                match decided {
                    Some(b) => Reply::Done(cx.bool(b)),
                    None => Reply::Done(unresolved(cx, f)),
                }
            }
        },
    })
}

/// The variables of a quantifier: one symbol or a list of symbols.
fn bound_of<'h>(fr: &Front<'h>, v: T<'h>) -> Vec<T<'h>> {
    match fr.list(v) {
        Some(vs) => vs.to_vec(),
        None => vec![v],
    }
}

/// The symbols of `f` that are not bound by a quantifier, in order of appearance (constants and heads left out).
fn free_variables<'h>(fr: &Front<'h>, f: T<'h>, bound: &mut Vec<T<'h>>, out: &mut Vec<T<'h>>) {
    const CONSTANTS: [&str; 11] = ["pi", "e", "im", "true", "false", "inf", "euler_gamma", "golden_ratio", "catalan", "degree", "khinchin"];
    if let Some(name) = fr.sym_name(f) {
        if !CONSTANTS.contains(&name.as_str()) && !bound.contains(&f) && !out.contains(&f) {
            out.push(f);
        }
        return;
    }
    let Some((name, args)) = fr.head(f) else { return };
    if matches!(name.as_str(), "exists" | "for_all") && !args.is_empty() {
        let vs = bound_of(fr, args[0]);
        let n = bound.len();
        bound.extend(vs);
        for &a in &args[1..] {
            free_variables(fr, a, bound, out);
        }
        bound.truncate(n);
        return;
    }
    for &a in args.iter() {
        free_variables(fr, a, bound, out);
    }
}

/// Every quantifier of `f` restricted by the relation `rel` to 0 of its variables: exists(v, c) is
/// exists(v, rel(v) and c), for_all(v, c) is for_all(v, rel(v) implies c).
fn restrict<'h>(cx: &mut NativeCx<'_, '_, 'h>, f: T<'h>, rel: &str) -> T<'h> {
    let h = cx.heap();
    let fr = Front::new(h);
    let Some((name, args)) = fr.head(f) else { return f };
    let args: Vec<T<'h>> = args.to_vec();
    let View::App { head, .. } = h.view(f) else { return f };
    let inner: Vec<T<'h>> = args.iter().map(|&a| restrict(cx, a, rel)).collect();
    if matches!(name.as_str(), "exists" | "for_all") && inner.len() == 2 {
        let vs = bound_of(&fr, args[0]);
        let mut conds: Vec<T<'h>> = vs.iter().map(|&v| h.call(h.sym(rel), &[v, h.int(0)])).collect();
        let c = if conds.len() == 1 { conds.remove(0) } else { h.call(h.sym("and"), &conds) };
        let body = if name == "exists" { h.call(h.sym("and"), &[c, inner[1]]) } else { h.call(h.sym("implies"), &[c, inner[1]]) };
        return h.app(head, &[args[0], body]);
    }
    h.app(head, &inner)
}

/// The quantifiers of `f` over truth values written out: exists(p, c) is c[p -> true] or c[p -> false], for_all the
/// conjunction; `None` past a depth of 16 variables.
fn boolean_instances<'h>(cx: &mut NativeCx<'_, '_, 'h>, f: T<'h>, depth: usize) -> Option<T<'h>> {
    let h = cx.heap();
    let fr = Front::new(h);
    let Some((name, args)) = fr.head(f) else { return Some(f) };
    let args: Vec<T<'h>> = args.to_vec();
    let View::App { head, .. } = h.view(f) else { return Some(f) };
    if matches!(name.as_str(), "exists" | "for_all") && args.len() == 2 {
        let vs = bound_of(&fr, args[0]);
        if depth + vs.len() > 16 {
            return None;
        }
        let mut cur = vec![boolean_instances(cx, args[1], depth + vs.len())?];
        for &v in &vs {
            let mut next = vec![];
            for &c in &cur {
                for val in ["true", "false"] {
                    let rule = h.call(h.sym(names::RULE), &[v, h.sym_term(h.sym(val))]);
                    next.push(h.call(h.sym("rewrite"), &[c, rule]));
                }
            }
            cur = next;
        }
        return Some(h.call(h.sym(if name == "exists" { "or" } else { "and" }), &cur));
    }
    let mut inner = vec![];
    for &a in &args {
        inner.push(boolean_instances(cx, a, depth)?);
    }
    Some(h.app(head, &inner))
}

/// A formula `resolve` could not eliminate: itself, with the variables of each quantifier as a list (the
/// reference's form of an unresolved formula).
fn unresolved<'h>(cx: &mut NativeCx<'_, '_, 'h>, f: T<'h>) -> T<'h> {
    // shared subterms rewritten once
    let fr = Front::new(cx.heap());
    unresolved_in(cx, &fr, f, &mut mc_api::walk::memo())
}

/// The most parts of a conjunction or disjunction flattened by [`unresolved`] (a shared formula flattened would have
/// exponentially many; past this it stays nested, which is the same formula).
const MAX_FLAT: usize = 1 << 16;

fn unresolved_in<'h>(cx: &mut NativeCx<'_, '_, 'h>, fr: &Front<'h>, f: T<'h>, memo: &mut mc_api::walk::Memo<T<'h>, T<'h>>) -> T<'h> {
    if let Some(&r) = memo.get(&f) {
        return r;
    }
    let r = unresolved_node(cx, fr, f, memo);
    memo.insert(f, r);
    r
}

fn unresolved_node<'h>(cx: &mut NativeCx<'_, '_, 'h>, fr: &Front<'h>, f: T<'h>, memo: &mut mc_api::walk::Memo<T<'h>, T<'h>>) -> T<'h> {
    let h = cx.heap();
    match h.view(f) {
        View::App { head, args } => {
            let new: Vec<T<'h>> = args.iter().map(|&a| unresolved_in(cx, fr, a, memo)).collect();
            let quant = matches!(fr.head(f).map(|x| x.0).as_deref(), Some("exists" | "for_all"));
            let mut new = new;
            if quant && !new.is_empty() && fr.list(new[0]).is_none() {
                new[0] = cx.list(&[new[0]]);
            }
            // nested conjunctions and disjunctions flattened
            if let Some((name @ ("and" | "or"), _)) = fr.head(f).as_ref().map(|(n, a)| (n.as_str(), a)) {
                let mut flat = vec![];
                for &a in &new {
                    match fr.head(a) {
                        Some((n2, inner)) if n2 == name => flat.extend_from_slice(inner),
                        _ => flat.push(a),
                    }
                }
                if flat.len() > MAX_FLAT {
                    return h.app(head, &new);
                }
                return h.app(head, &flat);
            }
            h.app(head, &new)
        }
        _ => f,
    }
}

/// `find_instance(cond, [x, y, ...])` and `find_instance(cond, vars, reals)` for real polynomial conditions: the
/// sample point of a true cell of the decomposition (the first one found; every coordinate certified); `[]` when
/// there is none. Other calls go to the wrapped native.
pub struct FindInstance {
    /// the previous native
    pub inner: Box<dyn Native>,
    /// `mc-arith`'s stop flag
    pub stop: Arc<AtomicBool>,
}

impl Native for FindInstance {
    fn call<'h>(&self, cx: &mut NativeCx<'_, '_, 'h>, t: T<'h>, args: &[T<'h>]) -> Res<Reply<'h>> {
        // sums of squares, primes, integer subsets, bounded integer problems with other functions
        if let Some(r) = crate::instances::find(cx, &self.stop, args)? {
            return Ok(Reply::Done(r));
        }
        if let Some(r) = find_instance(cx, &self.stop, args)? {
            return Ok(Reply::Done(r));
        }
        let r = self.inner.call(cx, t, args)?;
        // equations with analytic functions over the complex numbers: the unknowns fixed one by one; also when the
        // method before found no point (it searches the reals: sin(x) == 3 has complex solutions)
        let none = matches!(&r, Reply::Done(v) if cx.as_list(*v).is_some_and(|l| l.is_empty()));
        if matches!(r, Reply::Decline) || none {
            if let Some(s) = crate::analytic::find(cx, args, none)? {
                return Ok(Reply::Done(s));
            }
        }
        if matches!(r, Reply::Decline) {
            if let Some(s) = complex_quantified(cx, &self.stop, args)? {
                return Ok(Reply::Done(s));
            }
        }
        if matches!(r, Reply::Decline) {
            // one integer variable that no other path took: the search
            let h = cx.heap();
            let fr = Front::new(h);
            let n = match args {
                [_, _, _] => Some(1),
                [_, _, _, k] => match h.view(*k) {
                    View::Int(k) if (1..=10_000).contains(&k) => Some(k as usize),
                    _ => None,
                },
                _ => None,
            };
            if let (Some(n), [c, x, d, ..]) = (n, args) {
                if fr.sym_name(*d).as_deref() == Some("integers") && !fr.has_quantifier(*c) {
                    // the integer solver proves there is none when the problem is bounded and searched completely
                    // (`x^2 < 2 and x > 1`); a point it finds is left to the search below, which keeps its order
                    if let Some(vars) = fr.qvars(*x).filter(|v| v.len() == 1) {
                        if let Some(s) = crate::integers::find_integers(cx, &self.stop, *c, &vars, n)? {
                            if cx.as_list(s).is_some_and(|l| l.is_empty()) {
                                return Ok(Reply::Done(s));
                            }
                        }
                    }
                    if let Some(s) = one_integer(cx, *c, *x, n)? {
                        return Ok(Reply::Done(s));
                    }
                }
            }
        }
        Ok(r)
    }
}

/// The largest coordinate of the integer points [`complex_quantified`] tries.
const GRID_RADIUS: i64 = 3;

/// `find_instance(cond, vars)` of a quantified condition without inequalities (over the complex numbers): the
/// quantifiers eliminated (decision CAD.13), then the integer points of the variables by increasing largest
/// coordinate (each coordinate in the order 0, -1, 1, -2, 2, ...; at most [`GRID_RADIUS`]), the first at which the
/// quantifier-free condition evaluates to `true` (exactly, so the instance is proved). No claim when none is found.
fn complex_quantified<'h>(cx: &mut NativeCx<'_, '_, 'h>, stop: &Arc<AtomicBool>, args: &[T<'h>]) -> Res<Option<T<'h>>> {
    let h = cx.heap();
    let fr = Front::new(h);
    let [c, xs] = args else { return Ok(None) };
    if !fr.has_quantifier(*c) || has_inequality(&fr, *c) {
        return Ok(None);
    }
    let Some(vars) = fr.qvars(*xs) else { return Ok(None) };
    if vars.is_empty() || vars.len() > 4 {
        return Ok(None);
    }
    let Some(q) = crate::complex::resolve(cx, stop, *c)? else { return Ok(None) };
    if fr.has_quantifier(q) {
        return Ok(None);
    }
    if cx.is_false(q) {
        return Ok(Some(cx.list(&[])));
    }
    // the free symbols of the condition must be listed variables
    let mut free = vec![];
    free_variables(&fr, q, &mut vec![], &mut free);
    if free.iter().any(|v| !vars.contains(v)) {
        return Ok(None);
    }
    let order: Vec<i64> = (0..=GRID_RADIUS).flat_map(|k| if k == 0 { vec![0] } else { vec![-k, k] }).collect();
    for r in 0..=GRID_RADIUS {
        // the points of largest coordinate r, lexicographic in `order`
        let ring: Vec<i64> = order.iter().copied().filter(|v| v.abs() <= r).collect();
        let n = vars.len();
        let total = ring.len().pow(n as u32);
        for idx in 0..total {
            let mut k = idx;
            let mut pt = vec![0i64; n];
            for j in (0..n).rev() {
                pt[j] = ring[k % ring.len()];
                k /= ring.len();
            }
            if pt.iter().all(|v| v.abs() < r) {
                continue;
            }
            let rules: Vec<T<'h>> = vars.iter().zip(&pt).map(|(&x, &v)| h.call(h.sym(names::RULE), &[x, h.int(v)])).collect();
            let rl = cx.list(&rules);
            let v = cx.eval(h.call(h.sym("rewrite"), &[q, rl]))?;
            if cx.is_true(v) {
                return Ok(Some(cx.list(&[rl])));
            }
        }
    }
    Ok(None)
}

fn find_instance<'h>(cx: &mut NativeCx<'_, '_, 'h>, stop: &Arc<AtomicBool>, args: &[T<'h>]) -> Res<Option<T<'h>>> {
    let h = cx.heap();
    let fr = Front::new(h);
    let count = |t: T<'h>| match h.view(t) {
        View::Int(k) if (1..=10_000).contains(&k) => Some(k as usize),
        _ => None,
    };
    // `... and element(x | y, integers)` covering every variable: the integer search, the element conjunct dropped
    if let [c, x] = args {
        if let (View::App { head, args: cs }, Some(vars)) = (h.view(*c), fr.qvars(*x)) {
            if fr.sym_name(head).as_deref() == Some("and") {
                let mut ints = Vec::new();
                let mut rest = Vec::new();
                for &k in cs {
                    match h.view(k) {
                        View::App { head: e, args: &[v, d] } if fr.sym_name(e).as_deref() == Some("element") && fr.sym_name(d).as_deref() == Some("integers") => {
                            match h.view(v) {
                                View::App { head: alt, args: vs } if fr.sym_name(alt).as_deref() == Some("alternatives") => ints.extend_from_slice(vs),
                                _ => ints.push(v),
                            }
                        }
                        _ => rest.push(k),
                    }
                }
                if !ints.is_empty() && !rest.is_empty() && vars.iter().all(|v| ints.contains(v)) {
                    let c2 = if rest.len() == 1 { rest[0] } else { h.app(head, &rest) };
                    return find_instance(cx, stop, &[c2, *x, h.sym_term(h.sym("integers"))]);
                }
            }
        }
    }
    let (cond, xs, n) = match args {
        [c, x] if has_inequality(&fr, *c) => (*c, *x, 1),
        [c, x, d] if fr.sym_name(*d).as_deref() == Some("reals") => (*c, *x, 1),
        [c, x, k] if has_inequality(&fr, *c) && count(*k).is_some() => (*c, *x, count(*k).unwrap_or(1)),
        [c, x, d, k] if fr.sym_name(*d).as_deref() == Some("reals") && count(*k).is_some() => (*c, *x, count(*k).unwrap_or(1)),
        [c, x, d] | [c, x, d, _] if fr.sym_name(*d).as_deref() == Some("integers") => {
            let n = match args.get(3) {
                Some(&k) => match count(k) {
                    Some(n) => n,
                    None => return Ok(None),
                },
                None => 1,
            };
            let Some(vars) = fr.qvars(*x) else { return Ok(None) };
            if vars.len() < 2 || fr.has_quantifier(*c) {
                return Ok(None);
            }
            return crate::integers::find_integers(cx, stop, *c, &vars, n);
        }
        _ => return Ok(None),
    };
    let Some(vars) = fr.qvars(xs) else { return Ok(None) };
    if n > 1 {
        return find_several(cx, stop, cond, &vars, n);
    }
    if vars.len() < 2 && fr.list(xs).is_none() && !fr.has_quantifier(cond) {
        // one variable with the domain named: the real solution set, its rational points first
        if args.len() >= 3 {
            return one_real(cx, cond, xs, n);
        }
        return Ok(None);
    }
    let r = metered(cx, stop, |m| -> WorkResult<Option<Option<Vec<Coord>>>> {
        let Ok(p) = fr.problem(cond, &vars, m)? else { return Ok(None) };
        // every listed variable must be in the problem, no parameter
        if p.prob.nfree != vars.len() {
            return Ok(None);
        }
        let mut prob = p.prob.clone();
        // a variable that an equation determines linearly goes last: its sections over rational points are
        // rational (decision CAD.11)
        let nf = prob.nfree;
        let linear = (0..nf).rev().find(|&j| {
            prob.atoms.iter().any(|a| {
                a.rel == crate::formula::Rel::Eq && {
                    let cs = crate::poly::coeffs(&a.num, j);
                    cs.len() == 2 && cs[1].is_constant()
                }
            })
        });
        let mut order: Vec<usize> = (0..prob.nv).collect();
        if let Some(j) = linear.filter(|&j| j + 1 < nf) {
            order.remove(j);
            order.insert(nf - 1, j);
            let mut perm = vec![0; prob.nv];
            for (newi, &old) in order.iter().enumerate() {
                perm[old] = newi;
            }
            for a in prob.atoms.iter_mut() {
                a.num = a.num.permute(&perm);
                a.den = a.den.permute(&perm);
            }
        }
        // the free variables become existential (outermost); the witness is the first true cell's sample point
        let mut q = vec![crate::formula::Quant::Exists; prob.nfree];
        q.extend(prob.quants.iter().copied());
        prob.quants = q;
        let nfree = prob.nfree;
        prob.nfree = 0;
        let lim = Limits::default();
        let Ok(o) = crate::cad::decompose_witness(&prob, &lim, nfree, m)? else { return Ok(None) };
        // back to the variables' order
        Ok(Some(o.map(|w| {
            let mut out = vec![Coord::Rat(Rat::from_i64(0)); nfree];
            for (newi, c) in w.into_iter().enumerate() {
                if newi < nfree {
                    out[order[newi]] = c;
                }
            }
            out
        })))
    })?;
    let Some(Some(w)) = r else { return Ok(None) };
    let Some(coords) = w else { return Ok(Some(cx.list(&[]))) };
    let mut rules = vec![];
    for (i, &x) in vars.iter().enumerate() {
        let v = match coords.get(i) {
            Some(c) => coord_term(cx, stop, c)?,
            None => Some(h.int(0)),
        };
        let Some(v) = v else { return Ok(None) };
        rules.push(h.call(h.sym(names::RULE), &[x, v]));
    }
    let r = cx.list(&rules);
    Ok(Some(cx.list(&[r])))
}

/// `find_instance(cond, x, reals)` and `(cond, x, reals, n)` in one variable: the real solution set from `reduce`;
/// a finite set gives its points, the rational ones first (in the order of `reduce`, then the others), `[]` for none;
/// otherwise one point of the set by the two-argument form (only for n = 1). `None` when neither answers.
fn one_real<'h>(cx: &mut NativeCx<'_, '_, 'h>, cond: T<'h>, x: T<'h>, n: usize) -> Res<Option<T<'h>>> {
    let h = cx.heap();
    if !matches!(h.view(x), View::Sym(_)) {
        return Ok(None);
    }
    let r = cx.eval(h.call(h.sym("reduce"), &[cond, x, h.sym_term(h.sym("reals"))]))?;
    if r == h.sym_term(h.sym(names::FALSE)) {
        return Ok(Some(cx.list(&[])));
    }
    let name = |t: T<'h>| match h.view(t) {
        View::App { head, .. } => match h.view(head) {
            View::Sym(s) => Some(h.sym_name(s).to_string()),
            _ => None,
        },
        _ => None,
    };
    let parts: Vec<T<'h>> = match (name(r).as_deref(), h.view(r)) {
        (Some("or"), View::App { args, .. }) => args.to_vec(),
        _ => vec![r],
    };
    let mut points = vec![];
    for p in &parts {
        match (name(*p).as_deref(), h.view(*p)) {
            (Some("equal"), View::App { args: &[a, v], .. }) if a == x => points.push(v),
            _ => {
                points.clear();
                break;
            }
        }
    }
    if !points.is_empty() {
        let rational = |v: T<'h>| matches!(h.view(v), View::Int(_) | View::BigInt { .. } | View::Rational { .. });
        let (mut first, rest): (Vec<T<'h>>, Vec<T<'h>>) = points.into_iter().partition(|&v| rational(v));
        first.extend(rest);
        let out: Vec<T<'h>> = first.into_iter().take(n).map(|v| cx.list(&[h.call(h.sym(names::RULE), &[x, v])])).collect();
        return Ok(Some(cx.list(&out)));
    }
    if n != 1 || matches!(name(r).as_deref(), Some("reduce" | names::FAILURE)) {
        return Ok(None);
    }
    let s = cx.eval(h.call(h.sym("find_instance"), &[cond, x]))?;
    Ok(cx.as_list(s).is_some().then_some(s))
}

/// The most integers that [`one_integer`] tries.
const ONE_INTEGER_SEARCH: i64 = 20_000;

/// `find_instance(cond, x, integers, n)` in one variable: the integers 0, 1, -1, 2, -2, ... up to
/// [`ONE_INTEGER_SEARCH`] in absolute value, each checked by evaluating the condition there (only `true` counts), the
/// first `n` that satisfy it. The condition may hold any function that evaluates at integers (`prime_pi`, `mod`,
/// `next_prime`). `None` when fewer than `n` are found: no claim is made beyond the bound.
fn one_integer<'h>(cx: &mut NativeCx<'_, '_, 'h>, cond: T<'h>, x: T<'h>, n: usize) -> Res<Option<T<'h>>> {
    let h = cx.heap();
    let x = match cx.as_list(x) {
        Some(&[v]) => v,
        _ => x,
    };
    if !matches!(h.view(x), View::Sym(_)) {
        return Ok(None);
    }
    // a list of conditions is their conjunction
    let cond = match cx.as_list(cond) {
        Some(cs) => h.call(h.sym("and"), cs),
        None => cond,
    };
    let mut out = vec![];
    for k in 0..=2 * ONE_INTEGER_SEARCH {
        cx.tick(1)?;
        let v = if k % 2 == 1 { (k + 1) / 2 } else { -(k / 2) };
        let rule = cx.list(&[h.call(h.sym(names::RULE), &[x, h.int(v)])]);
        let t = cx.eval(h.call(h.sym("rewrite"), &[cond, rule]))?;
        if cx.is_true(t) {
            out.push(rule);
            if out.len() == n {
                return Ok(Some(cx.list(&out)));
            }
        }
    }
    Ok(None)
}

/// `find_instance(cond, vars, n)` over the reals: the sample points of up to `n` true cells, when every true cell
/// is a point (a finite solution set, listed completely in the order of the decomposition); `None` otherwise.
fn find_several<'h>(cx: &mut NativeCx<'_, '_, 'h>, stop: &Arc<AtomicBool>, cond: T<'h>, vars: &[T<'h>], n: usize) -> Res<Option<T<'h>>> {
    let h = cx.heap();
    let fr = Front::new(h);
    // the points of a finite solution set (all of them), or the sample points of true cells of positive dimension
    // (each satisfies the formula, which is invariant on a cell); for more of the latter the formula is decomposed
    // again with the rational first coordinates found so far excluded, which splits their cells
    let mut pts: Vec<Vec<Coord>> = vec![];
    let mut excluded: Vec<T<'h>> = vec![];
    let mut complete = false;
    for _ in 0..n.min(8) {
        let f = if excluded.is_empty() {
            cond
        } else {
            let mut parts = vec![cond];
            parts.extend(excluded.iter().copied());
            h.call(h.sym("and"), &parts)
        };
        let r = metered(cx, stop, |m| -> WorkResult<Option<(bool, Vec<Vec<Coord>>)>> {
            let Ok(p) = fr.problem(f, vars, m)? else { return Ok(None) };
            if p.prob.nfree != vars.len() {
                return Ok(None);
            }
            let Ok(o) = decompose(&p.prob, &Limits::default(), &mut |_, _| {}, m)? else { return Ok(None) };
            if o.truth == Some(false) {
                return Ok(Some((true, vec![])));
            }
            let mut found = vec![];
            if points(&o.cells, &mut vec![], vars.len(), &mut found) {
                return Ok(Some((true, found)));
            }
            found.clear();
            samples(&o.cells, &mut vec![], vars.len(), n, &mut found);
            Ok(Some((false, found)))
        })?;
        let Some(Some((finite, found))) = r else { return Ok(None) };
        if finite && excluded.is_empty() {
            pts = found;
            complete = true;
            break;
        }
        let before = pts.len();
        for p in found {
            if pts.len() < n && !pts.iter().any(|q| same_point(q, &p)) {
                pts.push(p);
            }
        }
        if pts.len() >= n || pts.len() == before {
            break;
        }
        // exclude the rational first coordinates seen
        let w = Writer::new_unmetered(h, &[]);
        excluded = vec![];
        let mut firsts: Vec<&Rat> = vec![];
        for p in &pts {
            if let Some(Coord::Rat(q)) = p.first() {
                if !firsts.contains(&q) {
                    firsts.push(q);
                    excluded.push(h.call(h.sym("unequal"), &[vars[0], w.rat(q)]));
                }
            }
        }
        if excluded.is_empty() {
            break;
        }
    }
    if pts.len() < n && !complete {
        return Ok(None);
    }
    let mut out = vec![];
    for pt in pts.into_iter().take(n) {
        let mut rules = vec![];
        for (&x, c) in vars.iter().zip(&pt) {
            let Some(v) = coord_term(cx, stop, c)? else { return Ok(None) };
            rules.push(h.call(h.sym(names::RULE), &[x, v]));
        }
        out.push(cx.list(&rules));
    }
    Ok(Some(cx.list(&out)))
}

/// The sample points of the true cells when each is a point (sections at every level); `false` when a true cell
/// has positive dimension.
fn points(cells: &[crate::cad::Cell], pre: &mut Vec<Coord>, n: usize, out: &mut Vec<Vec<Coord>>) -> bool {
    use crate::cad::Truth;
    for c in cells {
        if c.truth == Truth::False {
            continue;
        }
        if !c.section {
            return false;
        }
        pre.push(c.coord.clone());
        let ok = match c.truth {
            Truth::True => {
                if pre.len() == n {
                    out.push(pre.clone());
                    true
                } else {
                    false
                }
            }
            _ => points(&c.children, pre, n, out),
        };
        pre.pop();
        if !ok {
            return false;
        }
    }
    true
}

/// Are two sample points equal (coordinates compared exactly)?
fn same_point(a: &[Coord], b: &[Coord]) -> bool {
    let mut w = mc_poly::work::Unlimited;
    let mut m = Meter::new(&mut w);
    a.len() == b.len()
        && a.iter().zip(b).all(|(x, y)| {
            let mut x = match x {
                Coord::Rat(q) => RealAlg::rational(q),
                Coord::Alg(r) => r.clone(),
            };
            let mut y = match y {
                Coord::Rat(q) => RealAlg::rational(q),
                Coord::Alg(r) => r.clone(),
            };
            matches!(x.compare(&mut y, &mut m), Ok(Ordering::Equal))
        })
}

/// The sample points of up to `n` true cells, in the order of the decomposition; a cell true below the last level
/// holds on its whole cylinder, so its point is completed with zeros.
fn samples(cells: &[crate::cad::Cell], pre: &mut Vec<Coord>, nv: usize, n: usize, out: &mut Vec<Vec<Coord>>) {
    use crate::cad::Truth;
    for c in cells {
        if out.len() >= n {
            return;
        }
        pre.push(c.coord.clone());
        match c.truth {
            Truth::True => {
                let mut p = pre.clone();
                p.resize(nv, Coord::Rat(Rat::from_i64(0)));
                out.push(p);
            }
            Truth::Mixed if pre.len() < nv => samples(&c.children, pre, nv, n, out),
            _ => {}
        }
        pre.pop();
    }
}

/// A coordinate as a term: a rational, a quadratic radical, or a root object.
pub(crate) fn coord_term<'h>(cx: &mut NativeCx<'_, '_, 'h>, stop: &Arc<AtomicBool>, c: &Coord) -> Res<Option<T<'h>>> {
    let h = cx.heap();
    let w = Writer::new_unmetered(h, &[]);
    match c {
        Coord::Rat(q) => Ok(Some(w.rat(q))),
        Coord::Alg(a) => {
            if let Some(q) = a.as_rat() {
                return Ok(Some(w.rat(&q)));
            }
            let a = a.clone();
            let r = metered(cx, stop, |m| -> WorkResult<Option<T<'h>>> { real_alg_term(&w, &a, m) })?;
            match r.flatten() {
                Some(t) => Ok(Some(cx.eval(t)?)),
                None => Ok(None),
            }
        }
    }
}

/// A real algebraic number as a term: its index among the real roots of its minimal polynomial.
pub(crate) fn real_alg_term<'h>(w: &Writer<'h>, a: &RealAlg, m: &mut Meter) -> WorkResult<Option<T<'h>>> {
    let p: Vec<Rat> = a.poly.iter().map(|c| Rat::from_int(c.to_int())).collect();
    let roots = rational_real_roots(&p, m)?;
    let mut me = a.clone();
    let mut k = None;
    for (j, (r, _)) in roots.into_iter().enumerate() {
        let mut r = r;
        if me.compare(&mut r, m)? == Ordering::Equal {
            k = Some(j + 1);
            break;
        }
    }
    let Some(k) = k else { return Ok(None) };
    let x = w.slot();
    let nv = 1;
    let poly = mc_poly::Poly::from_dense(nv, 0, &a.poly);
    let w1 = Writer::new(w.ar.store(), &[x], m)?;
    let info = crate::cad::FacInfo { fac: 0, nroots: if a.poly.len() == 3 { 2 } else { 0 }, lc_sign: 1, degree: a.poly.len() - 1 };
    let _ = Int::from_i64(0);
    Ok(Some(w1.root(&poly, 0, k, Some(&info), m)?))
}

/// `not(exists(x, phi))` is `for_all(x, not phi)` and `not(for_all(x, phi))` is `exists(x, not phi)`; other calls
/// go to the wrapped native.
pub struct NotQuantifier {
    /// the previous native
    pub inner: Box<dyn Native>,
}

impl Native for NotQuantifier {
    fn call<'h>(&self, cx: &mut NativeCx<'_, '_, 'h>, t: T<'h>, args: &[T<'h>]) -> Res<Reply<'h>> {
        if let [a] = args {
            let h = cx.heap();
            let fr = Front::new(h);
            if let Some((name, qa)) = fr.head(*a) {
                let flip = match name.as_str() {
                    "exists" => Some("for_all"),
                    "for_all" => Some("exists"),
                    _ => None,
                };
                if let (Some(other), true) = (flip, qa.len() >= 2) {
                    let mut b = qa.to_vec();
                    let last = b.len() - 1;
                    b[last] = h.call(h.sym("not"), &[b[last]]);
                    return Ok(Reply::Again(h.call(h.sym(other), &b)));
                }
            }
        }
        self.inner.call(cx, t, args)
    }
}

/// `cad$stats(formula, [x, ...], "lazard" | "brown", true | false)`: `[factors, cells, microseconds, truth]` of the
/// decomposition with the given operator, with or without virtual substitution first (for measurements; the
/// truth is `true`, `false` or `null` for formulas with free variables).
fn stats<'h>(cx: &mut NativeCx<'_, '_, 'h>, stop: &Arc<AtomicBool>, args: &[T<'h>]) -> Res<Reply<'h>> {
    let h = cx.heap();
    let [c, xs, meth, vs] = args else { return Ok(Reply::Decline) };
    let fr = Front::new(h);
    let free = match fr.list(*xs) {
        Some(v) => v.to_vec(),
        None => return Ok(Reply::Decline),
    };
    let method = match h.view(*meth) {
        View::Str("brown") => crate::project::Method::Brown,
        _ => crate::project::Method::Lazard,
    };
    let use_vs = cx.is_true(*vs);
    let t0 = std::time::Instant::now();
    let r = metered(cx, stop, |m| -> WorkResult<Option<(usize, usize, Option<bool>)>> {
        let Ok(mut p) = fr.problem(*c, &free, m)? else { return Ok(None) };
        if use_vs {
            if let Some(q) = crate::vs::eliminate(&p.prob, m)? {
                p.prob = q;
            }
        }
        let lim = Limits { method, max_cells: 20_000, max_factors: 120, ..Limits::default() };
        let Ok(o) = decompose(&p.prob, &lim, &mut |_, _| {}, m)? else { return Ok(None) };
        Ok(Some((o.basis.facs.len(), o.ncells, o.truth)))
    })?;
    let us = t0.elapsed().as_micros() as i64;
    let Some(Some((f, n, t))) = r else { return Ok(Reply::Decline) };
    let tt = match t {
        Some(b) => cx.bool(b),
        None => cx.null(),
    };
    Ok(Reply::Done(cx.list(&[h.int(f as i64), h.int(n as i64), h.int(us), tt])))
}
