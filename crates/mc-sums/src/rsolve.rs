//! `r_solve(eqs, a, n)` and `r_solve_value(eqs, a(n), n)` for one sequence `a`.
//!
//! The recurrence `sum_s c_s(n) a(n + s) = f(n)` (shifts any integers) is read with its initial values `a(k) == v`:
//!
//! - **first order** `a(n + 1) = r(n) a(n) + g(n)`: `a(n) = c(1) h(n) + h(n) sum_{k=0}^{n-1} g(k) / h(k + 1)` with
//!   `h(n) = prod_{k=1}^{n-1} r(k)` in closed form (`product`), the sum by `sum` (Gosper, geometric, ...);
//! - **constant coefficients**: the roots of the characteristic polynomial (the calculus crate's solver), and
//!   for the right side `f = sum b^n P(n)` a particular solution `b^n u(n)` with `u` a rational solution of
//!   `sum c_s b^s u(n + s) = P(n)` (Abramov), which covers the resonant cases without a special rule;
//! - **polynomial coefficients**: the hypergeometric solutions by Petkovšek's Hyper (a full basis is required) and
//!   the particular solution as above.
//!
//! A linear recurrence with no closed-form solution and as many initial values (links `a(0) == a(1)` resolved)
//! as its order is answered by `r_solve` with the `difference_root` it defines.
//!
//! Initial values fix the constants (`solve`). Every solution is substituted back into the recurrence at several
//! integers, with the constants and parameters given rational values, before it is returned. With a target
//! `a(5)` (or a list of such), `r_solve_value` iterates the recurrence from the initial values instead, which
//! also covers nonlinear recurrences.
use crate::cx::Sx;
use crate::{recur, some, sumfn, verify, w};
use mc_api::{names, Store, View, T};
use mc_eval::Res;
use mc_poly::work::Meter;

/// The highest order solved.
const MAX_ORDER: i64 = 12;
/// The most steps of an iteration.
const MAX_STEPS: i64 = 10_000;

/// The equations, flattened from lists and `and`.
fn flatten<'h>(sx: &Sx<'_, '_, '_, 'h>, t: T<'h>, out: &mut Vec<T<'h>>) {
    let h = sx.h();
    match h.view(t) {
        View::App { head, args } if head == sx.sym(names::LIST) || head == sx.sym("and") => {
            for &a in args {
                flatten(sx, a, out);
            }
        }
        _ => out.push(t),
    }
}

/// Every occurrence `a(arg)` in `t`: `(arg, term)`.
fn occurrences<'h>(sx: &Sx<'_, '_, '_, 'h>, t: T<'h>, a: T<'h>) -> Vec<(T<'h>, T<'h>)> {
    let h = sx.h();
    let mut out = vec![];
    let mut stack = mc_api::walk::Walk::new(t);
    while let Some(u) = stack.pop() {
        if let View::App { head, args } = h.view(u) {
            if head == a {
                if let &[x] = args {
                    if !out.iter().any(|o: &(T<'h>, T<'h>)| o.1 == u) {
                        out.push((x, u));
                    }
                    continue;
                }
            }
            stack.push(head);
            stack.extend_from_slice(args);
        }
    }
    out
}

/// `t` with the subterms equal to a `from` replaced.
fn replace<'h>(sx: &Sx<'_, '_, '_, 'h>, t: T<'h>, pairs: &[(T<'h>, T<'h>)]) -> T<'h> {
    if let Some(&(_, to)) = pairs.iter().find(|p| p.0 == t) {
        return to;
    }
    let h = sx.h();
    match h.view(t) {
        View::App { head, args } => {
            let new: Vec<T<'h>> = args.iter().map(|&x| replace(sx, x, pairs)).collect();
            if new.as_slice() == args {
                t
            } else {
                h.app(head, &new)
            }
        }
        _ => t,
    }
}

/// The parsed problem.
struct Problem<'h> {
    /// `l - r` of the recurrence
    diff: T<'h>,
    /// the shifts and their occurrences `(s, a(n + s))`
    shifts: Vec<(i64, T<'h>)>,
    /// initial values `(k, v)`
    inits: Vec<(T<'h>, T<'h>)>,
}

fn problem<'h>(sx: &mut Sx<'_, '_, '_, 'h>, eqs: T<'h>, a: T<'h>, n: T<'h>) -> Res<Option<Problem<'h>>> {
    let h = sx.h();
    let mut all = vec![];
    flatten(sx, eqs, &mut all);
    let mut rec = None;
    let mut inits = vec![];
    let mut links = vec![];
    for e in all {
        let View::App { head, args: &[l, r] } = h.view(e) else { return Ok(None) };
        if head != sx.sym("equal") {
            return Ok(None);
        }
        let occ = occurrences(sx, e, a);
        if occ.is_empty() {
            return Ok(None);
        }
        if occ.iter().any(|o| !sx.free(o.0, n)) {
            if rec.is_some() {
                return Ok(None);
            }
            rec = Some((l, r, occ));
        } else {
            let (k, v) = match (h.view(l), h.view(r)) {
                (View::App { head: hl, args: &[k] }, _) if hl == a && sx.free(r, a) => (k, r),
                (_, View::App { head: hr, args: &[k] }) if hr == a && sx.free(l, a) => (k, l),
                // a(0) == a(1): a link between two values, resolved below
                (View::App { head: hl, args: &[k1] }, View::App { head: hr, args: &[k2] }) if hl == a && hr == a => {
                    links.push((k1, k2));
                    continue;
                }
                _ => return Ok(None),
            };
            inits.push((k, v));
        }
    }
    // the linked values take the value of a known one (a(0) == a(1), a(1) == 1)
    while !links.is_empty() {
        let before = links.len();
        links.retain(|&(k1, k2)| {
            let v1 = inits.iter().find(|i| i.0 == k1).map(|i| i.1);
            let v2 = inits.iter().find(|i| i.0 == k2).map(|i| i.1);
            match (v1, v2) {
                (Some(_), Some(_)) => false,
                (Some(v), None) => {
                    inits.push((k2, v));
                    false
                }
                (None, Some(v)) => {
                    inits.push((k1, v));
                    false
                }
                (None, None) => true,
            }
        });
        if links.len() == before {
            return Ok(None);
        }
    }
    let (l, r, occ) = some!(rec);
    let mut shifts = vec![];
    for (arg, term) in occ {
        let s = sx.sub(arg, n)?;
        let s = sx.ev("expand", &[s])?;
        let s = some!(sx.as_int(s));
        shifts.push((s, term));
    }
    let diff = sx.sub(l, r)?;
    Ok(Some(Problem { diff, shifts, inits }))
}

/// What is asked for.
#[derive(Clone, Copy)]
enum Target<'h> {
    /// `a(n)`
    Applied,
    /// `a`
    Function,
    /// `a(3)` or `[a(3), a(4)]`
    Points(T<'h>),
}

/// `r_solve` (`value` false) or `r_solve_value`.
pub fn r_solve<'h>(
    sx: &mut Sx<'_, '_, '_, 'h>,
    eqs: T<'h>,
    target: T<'h>,
    n: T<'h>,
    value: bool,
    gen: Option<T<'h>>,
    m: &mut Meter,
) -> Res<Option<T<'h>>> {
    let h = sx.h();
    if !matches!(h.view(n), View::Sym(_)) {
        return Ok(None);
    }
    // the sequence and the target
    let (a, tgt) = match h.view(target) {
        View::Sym(_) => (target, Target::Function),
        View::App { head, args: &[x] } if matches!(h.view(head), View::Sym(_)) => {
            if x == n {
                (head, Target::Applied)
            } else if value && sx.free(x, n) {
                (head, Target::Points(target))
            } else {
                return Ok(None);
            }
        }
        View::App { head, args } if value && head == sx.sym(names::LIST) && !args.is_empty() => {
            let View::App { head: a0, .. } = h.view(args[0]) else { return Ok(None) };
            (a0, Target::Points(target))
        }
        _ => return Ok(None),
    };
    let p = some!(problem(sx, eqs, a, n)?);
    if let Target::Points(pts) = tgt {
        return iterate(sx, &p, a, n, pts);
    }
    let sols = match general(sx, &p, a, n, gen, m)? {
        Some(s) => s,
        None => match quadratic(sx, &p, n, gen)? {
            Some(s) => s,
            // r_solve only: the library asks r_solve_value whether a closed form exists
            None if !value => vec![some!(holonomic(sx, &p, n)?)],
            None => return Ok(None),
        },
    };
    let mut out = vec![];
    for s in sols {
        let v = match tgt {
            Target::Function => sx.call("fn", &[sx.list(&[n]), s]),
            _ => s,
        };
        out.push(v);
    }
    if value {
        return Ok(Some(match out.as_slice() {
            [s] => *s,
            _ => sx.list(&out),
        }));
    }
    let lhs = match tgt {
        Target::Function => a,
        _ => sx.call_term(a, &[n]),
    };
    let rules: Vec<T<'h>> = out.iter().map(|&s| sx.list(&[sx.rule(lhs, s)])).collect();
    Ok(Some(sx.list(&rules)))
}

/// A linear recurrence without a closed-form solution, with the values at as many consecutive integers as its
/// order: the sequence the recurrence and the values define, `difference_root(...)(n)` (which writes the recurrence
/// in its normal form; a right-hand side that is not a polynomial is removed by its annihilator there). Its terms
/// come from the recurrence itself, so it is an answer, not the problem restated.
fn holonomic<'h>(sx: &mut Sx<'_, '_, '_, 'h>, p: &Problem<'h>, n: T<'h>) -> Res<Option<T<'h>>> {
    let h = sx.h();
    let lo = some!(p.shifts.iter().map(|s| s.0).min());
    let hi = some!(p.shifts.iter().map(|s| s.0).max());
    let order = hi - lo;
    if !(1..=MAX_ORDER).contains(&order) || p.inits.len() as i64 != order {
        return Ok(None);
    }
    // linear: every coefficient free of the sequence
    let terms: Vec<T<'h>> = p.shifts.iter().map(|s| s.1).collect();
    for &t in &terms {
        let k = sx.ev("d", &[p.diff, t])?;
        if terms.iter().any(|&u| !sx.free(k, u)) {
            return Ok(None);
        }
    }
    // the values at consecutive integers
    let mut ks = vec![];
    for &(k, _) in &p.inits {
        ks.push(some!(sx.as_int(k)));
    }
    ks.sort_unstable();
    if ks.windows(2).any(|w| w[1] != w[0] + 1) {
        return Ok(None);
    }
    let (fy, fnn) = (sx.sym("FormalY"), sx.sym("FormalN"));
    let mut pairs = vec![];
    for &(s, t) in &p.shifts {
        let arg = sx.plus(fnn, s)?;
        pairs.push((t, h.app(fy, &[arg])));
    }
    let diff = replace(sx, p.diff, &pairs);
    let diff = sx.subst(diff, n, fnn)?;
    let mut body = vec![sx.call("equal", &[diff, sx.int(0)])];
    for &(k, v) in &p.inits {
        body.push(sx.call("equal", &[h.app(fy, &[k]), v]));
    }
    let f = sx.call("fn", &[sx.list(&[fy, fnn]), sx.list(&body)]);
    let root = sx.ev("difference_root", &[f])?;
    if !matches!(h.view(root), View::App { head, .. } if head == sx.sym("difference_root")) {
        return Ok(None);
    }
    Ok(Some(h.app(root, &[n])))
}

impl<'h> Sx<'_, '_, '_, 'h> {
    /// `f(args)` for a head term.
    fn call_term(&self, f: T<'h>, args: &[T<'h>]) -> T<'h> {
        self.h().app(f, args)
    }
}

/// `recurrence_table(eqs, a, [n, nmin, nmax(, step)])`: the values by iteration.
pub fn table<'h>(sx: &mut Sx<'_, '_, '_, 'h>, eqs: T<'h>, a: T<'h>, spec: T<'h>) -> Res<Option<T<'h>>> {
    let h = sx.h();
    if !matches!(h.view(a), View::Sym(_)) {
        return Ok(None);
    }
    let s = some!(sx.as_list(spec)).to_vec();
    // `[n, nmax]` starts at the first initial value (the recurrence's own start, 1 when there is none)
    let first_init = match s.first() {
        Some(&n0) if matches!(h.view(n0), View::Sym(_)) => match problem(sx, eqs, a, n0)? {
            Some(p) => p.inits.iter().filter_map(|(k, _)| sx.as_int(*k)).min().unwrap_or(1),
            None => 1,
        },
        _ => 1,
    };
    let (n, lo, hi, st) = match s.as_slice() {
        [n, b] => (*n, Some(first_init), sx.as_int(*b), 1),
        [n, a0, b] => (*n, sx.as_int(*a0), sx.as_int(*b), 1),
        [n, a0, b, c] => (*n, sx.as_int(*a0), sx.as_int(*b), some!(sx.as_int(*c))),
        _ => return Ok(None),
    };
    let (lo, hi) = (some!(lo), some!(hi));
    if st < 1 || hi < lo || hi - lo > MAX_STEPS || !matches!(h.view(n), View::Sym(_)) {
        return Ok(None);
    }
    let p = some!(problem(sx, eqs, a, n)?);
    let pts: Vec<T<'h>> = (lo..=hi).step_by(st as usize).map(|j| h.app(a, &[sx.int(j)])).collect();
    let pl = sx.list(&pts);
    iterate(sx, &p, a, n, pl)
}

/// One recurrence of a system: the sequence it determines at its highest shift, that value as a function of the
/// others (in the placeholders), and the occurrences `(sequence, shift, placeholder)` it reads.
struct Step<'h> {
    lead: T<'h>,
    lead_shift: i64,
    value: T<'h>,
    reads: Vec<(T<'h>, i64, T<'h>)>,
}

/// `recurrence_table(eqs, a, spec, dependent_variables: [a, b, ...])` and `recurrence_table(eqs, [a, b, ...], spec)`:
/// a system of recurrences, each equation solved for the one occurrence of highest shift (a single sequence there),
/// run forward from the initial values `a(k) == v`. A list of sequences gives the list `[a(k), b(k), ...]` for each
/// k. `None` when an equation has no unique highest occurrence, is not solvable for it, or a value is never reached.
pub fn table_system<'h>(sx: &mut Sx<'_, '_, '_, 'h>, eqs: T<'h>, target: T<'h>, spec: T<'h>, deps: Option<T<'h>>) -> Res<Option<T<'h>>> {
    let h = sx.h();
    let wanted: Vec<T<'h>> = match sx.as_list(target) {
        Some(xs) => xs.to_vec(),
        None => vec![target],
    };
    let mut seqs: Vec<T<'h>> = match deps {
        Some(d) => match sx.as_list(d) {
            Some(xs) => xs.to_vec(),
            None => vec![d],
        },
        None => wanted.clone(),
    };
    for &w in &wanted {
        if !seqs.contains(&w) {
            seqs.push(w);
        }
    }
    if seqs.iter().any(|&s| !matches!(h.view(s), View::Sym(_))) || seqs.len() > 32 {
        return Ok(None);
    }
    let s = some!(sx.as_list(spec)).to_vec();
    let n = match s.first() {
        Some(&n0) if matches!(h.view(n0), View::Sym(_)) => n0,
        _ => return Ok(None),
    };
    let mut all = vec![];
    flatten(sx, eqs, &mut all);
    let mut known: rustc_hash::FxHashMap<(T<'h>, i64), T<'h>> = Default::default();
    let mut steps: Vec<Step<'h>> = vec![];
    for (ei, e) in all.into_iter().enumerate() {
        let View::App { head, args: &[l, r] } = h.view(e) else { return Ok(None) };
        if head != sx.sym("equal") {
            return Ok(None);
        }
        let mut occ: Vec<(T<'h>, T<'h>, T<'h>)> = vec![];
        for &f in &seqs {
            for (arg, term) in occurrences(sx, e, f) {
                occ.push((f, arg, term));
            }
        }
        if occ.is_empty() {
            return Ok(None);
        }
        if occ.iter().all(|o| sx.free(o.1, n)) {
            // an initial value a(k) == v
            let (k, v) = match (h.view(l), h.view(r)) {
                (View::App { head: hl, args: &[k] }, _) if seqs.contains(&hl) => ((hl, k), r),
                (_, View::App { head: hr, args: &[k] }) if seqs.contains(&hr) => ((hr, k), l),
                _ => return Ok(None),
            };
            if seqs.iter().any(|&f| !occurrences(sx, v, f).is_empty()) {
                return Ok(None);
            }
            known.insert((k.0, some!(sx.as_int(k.1))), v);
            continue;
        }
        let mut reads = vec![];
        let mut pairs = vec![];
        for (i, &(f, arg, term)) in occ.iter().enumerate() {
            let d = sx.sub(arg, n)?;
            let d = sx.ev("expand", &[d])?;
            let shift = some!(sx.as_int(d));
            let y = sx.sym(&format!("rsolve$s{ei}_{i}"));
            reads.push((f, shift, y));
            pairs.push((term, y));
        }
        let top = reads.iter().map(|r| r.1).max().unwrap_or(0);
        let leads: Vec<usize> = (0..reads.len()).filter(|&i| reads[i].1 == top).collect();
        let [li] = leads.as_slice() else { return table_joint(sx, eqs, target, &seqs, &wanted, n, &s) };
        let (lead, lead_shift, ly) = reads.remove(*li);
        let d = sx.sub(l, r)?;
        let d = replace(sx, d, &pairs);
        let eq = sx.call("equal", &[d, sx.int(0)]);
        let sol = sx.ev("solve", &[eq, ly])?;
        let sols = some!(sx.as_list(sol)).to_vec();
        let [one] = sols.as_slice() else { return Ok(None) };
        let rule = some!(sx.as_list(*one).and_then(|r| r.first().copied()));
        let View::App { args: &[_, value], .. } = h.view(rule) else { return Ok(None) };
        steps.push(Step { lead, lead_shift, value, reads });
    }
    if steps.is_empty() || known.is_empty() {
        return Ok(None);
    }
    let first = known.keys().map(|k| k.1).min().unwrap_or(1);
    let (lo, hi, st) = match s.as_slice() {
        [_, b] => (first, some!(sx.as_int(*b)), 1),
        [_, a0, b] => (some!(sx.as_int(*a0)), some!(sx.as_int(*b)), 1),
        [_, a0, b, c] => (some!(sx.as_int(*a0)), some!(sx.as_int(*b)), some!(sx.as_int(*c))),
        _ => return Ok(None),
    };
    if st < 1 || hi < lo || hi - lo > MAX_STEPS {
        return Ok(None);
    }
    // n runs upward; at each n every step whose inputs are known gives its value (repeated while one does, as a step
    // may read a value another gives at the same n)
    let max_shift = steps.iter().flat_map(|s| s.reads.iter().map(|r| r.1).chain([s.lead_shift])).max().unwrap_or(0);
    let min_shift = steps.iter().flat_map(|s| s.reads.iter().map(|r| r.1).chain([s.lead_shift])).min().unwrap_or(0);
    let n0 = first - max_shift;
    let n1 = hi - min_shift;
    if n1 - n0 > 2 * MAX_STEPS {
        return Ok(None);
    }
    for nv in n0..=n1 {
        loop {
            let mut progress = false;
            for stp in &steps {
                sx.cx.tick(1)?;
                let at = nv + stp.lead_shift;
                if at > hi || known.contains_key(&(stp.lead, at)) {
                    continue;
                }
                let mut rules = vec![sx.rule(n, sx.int(nv))];
                let mut ready = true;
                for &(f, sh, y) in &stp.reads {
                    match known.get(&(f, nv + sh)) {
                        Some(&v) => rules.push(sx.rule(y, v)),
                        None => {
                            ready = false;
                            break;
                        }
                    }
                }
                if !ready {
                    continue;
                }
                let v = sx.subst_all(stp.value, &rules)?;
                if sx.bad(v) || sx.cost(v) > 100_000 {
                    return Ok(None);
                }
                known.insert((stp.lead, at), v);
                progress = true;
            }
            if !progress {
                break;
            }
        }
    }
    let mut rows = vec![];
    for k in (lo..=hi).step_by(st as usize) {
        let mut row = vec![];
        for &w in &wanted {
            row.push(*some!(known.get(&(w, k))));
        }
        rows.push(if sx.as_list(target).is_some() { sx.list(&row) } else { row[0] });
    }
    Ok(Some(sx.list(&rows)))
}

/// `r_solve(eqs, [a, b, ...], n)` for a system with a constraint, an equation in which every sequence occurs at n
/// itself (`y(n) + 2 z(n) == 1`): the constraint is solved for one sequence f, f(n + k) = v(n + k) is put into the
/// other equations (the initial values of f leave), the smaller system is solved, and f follows from v. The answer
/// is kept only when every equation of the system, the initial values among them, holds for it identically after
/// substitution. `None` otherwise.
pub fn constrained<'h>(sx: &mut Sx<'_, '_, '_, 'h>, eqs: T<'h>, target: T<'h>, n: T<'h>) -> Res<Option<T<'h>>> {
    let h = sx.h();
    let Some(seqs) = sx.as_list(target).map(|s| s.to_vec()) else { return Ok(None) };
    if seqs.len() < 2 || seqs.iter().any(|&s| !matches!(h.view(s), View::Sym(_))) || !matches!(h.view(n), View::Sym(_)) {
        return Ok(None);
    }
    let mut all = vec![];
    flatten(sx, eqs, &mut all);
    for (ci, &c) in all.iter().enumerate() {
        let occ: Vec<(T<'h>, T<'h>, T<'h>)> =
            seqs.iter().flat_map(|&f| occurrences(sx, c, f).into_iter().map(move |(arg, term)| (f, arg, term))).collect();
        if occ.len() < 2 || occ.iter().any(|o| o.1 != n) {
            continue;
        }
        let View::App { head, args: &[l, r] } = h.view(c) else { continue };
        if head != sx.sym("equal") {
            continue;
        }
        for &(f, _, term) in &occ {
            let u = sx.sym("rsolve$c");
            let d = sx.sub(l, r)?;
            let d = replace(sx, d, &[(term, u)]);
            let sol = sx.ev("solve", &[sx.call("equal", &[d, sx.int(0)]), u])?;
            let Some(&[one]) = sx.as_list(sol) else { continue };
            let Some(&[rule]) = sx.as_list(one) else { continue };
            let View::App { args: &[_, v], .. } = h.view(rule) else { continue };
            if !occurrences(sx, v, f).is_empty() || !sx.free(v, u) {
                continue;
            }
            // the other equations with f(arg) = v(arg); f's initial values dropped
            let mut rest = vec![];
            for (ei, &e) in all.iter().enumerate() {
                if ei == ci {
                    continue;
                }
                let fo = occurrences(sx, e, f);
                if fo.is_empty() {
                    rest.push(e);
                    continue;
                }
                if fo.iter().all(|o| sx.free(o.0, n)) && seqs.iter().filter(|&&g| g != f).all(|&g| occurrences(sx, e, g).is_empty()) {
                    continue;
                }
                let mut pairs = vec![];
                for (arg, t) in fo {
                    pairs.push((t, sx.subst(v, n, arg)?));
                }
                rest.push(replace(sx, e, &pairs));
            }
            let others: Vec<T<'h>> = seqs.iter().copied().filter(|&g| g != f).collect();
            let call = sx.call("r_solve", &[sx.list(&rest), sx.list(&others), n]);
            let r = sx.eval(call)?;
            let Some(&[s1]) = sx.as_list(r) else { return Ok(None) };
            let Some(rules) = sx.as_list(s1).map(|x| x.to_vec()) else { return Ok(None) };
            let fv = sx.ev("rewrite", &[v, sx.list(&rules)])?;
            let fv = sx.ev("simplify", &[fv])?;
            if others.iter().any(|&g| !occurrences(sx, fv, g).is_empty()) {
                return Ok(None);
            }
            let ffn = sx.call("fn", &[sx.list(&[n]), fv]);
            let mut full = rules.clone();
            full.push(sx.rule(f, ffn));
            // the check: every equation true after substitution
            let back = sx.ev("rewrite", &[sx.list(&all), sx.list(&full)])?;
            let back = sx.ev("simplify", &[back])?;
            let ok = sx.as_list(back).is_some_and(|xs| xs.iter().all(|&x| sx.is_true(x)));
            if !ok {
                return Ok(None);
            }
            let mut ordered = vec![];
            for &g in &seqs {
                let found = full.iter().copied().find(|&r| matches!(h.view(r), View::App { args: &[a, _], .. } if a == g));
                ordered.push(some!(found));
            }
            return Ok(Some(sx.list(&[sx.list(&ordered)])));
        }
    }
    Ok(None)
}

/// A system in which some equation has several occurrences of highest shift (`y(n + 1) + z(n + 1) == ...`, or a
/// constraint `y(n) + 2 z(n) == 1` that holds at every n): the values at each index k are found together, from
/// every equation instantiated so that its highest shift lands on k, the values below k already known, by
/// `solve` for the unknown values at k. `None` unless each step has exactly one solution.
/// An occurrence of a sequence in a recurrence: the sequence, its shift and the placeholder standing for it.
type Occurrence<'h> = (T<'h>, i64, T<'h>);

#[allow(clippy::too_many_arguments)]
fn table_joint<'h>(
    sx: &mut Sx<'_, '_, '_, 'h>,
    eqs: T<'h>,
    target: T<'h>,
    seqs: &[T<'h>],
    wanted: &[T<'h>],
    n: T<'h>,
    s: &[T<'h>],
) -> Res<Option<T<'h>>> {
    let h = sx.h();
    let mut all = vec![];
    flatten(sx, eqs, &mut all);
    let mut known: rustc_hash::FxHashMap<(T<'h>, i64), T<'h>> = Default::default();
    // each recurrence: its difference with the occurrences replaced by placeholders, its highest shift, and the
    // occurrences (sequence, shift, placeholder)
    let mut recs: Vec<(T<'h>, i64, Vec<Occurrence<'h>>)> = vec![];
    for (ei, e) in all.into_iter().enumerate() {
        let View::App { head, args: &[l, r] } = h.view(e) else { return Ok(None) };
        if head != sx.sym("equal") {
            return Ok(None);
        }
        let mut occ: Vec<(T<'h>, T<'h>, T<'h>)> = vec![];
        for &f in seqs {
            for (arg, term) in occurrences(sx, e, f) {
                occ.push((f, arg, term));
            }
        }
        if occ.is_empty() {
            return Ok(None);
        }
        if occ.iter().all(|o| sx.free(o.1, n)) {
            let (k, v) = match (h.view(l), h.view(r)) {
                (View::App { head: hl, args: &[k] }, _) if seqs.contains(&hl) => ((hl, k), r),
                (_, View::App { head: hr, args: &[k] }) if seqs.contains(&hr) => ((hr, k), l),
                _ => return Ok(None),
            };
            if seqs.iter().any(|&f| !occurrences(sx, v, f).is_empty()) {
                return Ok(None);
            }
            known.insert((k.0, some!(sx.as_int(k.1))), v);
            continue;
        }
        let mut reads = vec![];
        let mut pairs = vec![];
        for (i, &(f, arg, term)) in occ.iter().enumerate() {
            let d = sx.sub(arg, n)?;
            let d = sx.ev("expand", &[d])?;
            let shift = some!(sx.as_int(d));
            let y = sx.sym(&format!("rsolve$j{ei}_{i}"));
            reads.push((f, shift, y));
            pairs.push((term, y));
        }
        let top = reads.iter().map(|r| r.1).max().unwrap_or(0);
        let d = sx.sub(l, r)?;
        let d = replace(sx, d, &pairs);
        recs.push((d, top, reads));
    }
    if recs.is_empty() || known.is_empty() {
        return Ok(None);
    }
    let first = known.keys().map(|k| k.1).min().unwrap_or(1);
    let (lo, hi, st) = match s {
        [_, b] => (first, some!(sx.as_int(*b)), 1),
        [_, a0, b] => (some!(sx.as_int(*a0)), some!(sx.as_int(*b)), 1),
        [_, a0, b, c] => (some!(sx.as_int(*a0)), some!(sx.as_int(*b)), some!(sx.as_int(*c))),
        _ => return Ok(None),
    };
    if st < 1 || hi < lo || lo < first || hi - first > MAX_STEPS {
        return Ok(None);
    }
    let unknown_syms: Vec<T<'h>> = (0..seqs.len()).map(|i| sx.sym(&format!("rsolve$u{i}"))).collect();
    for k in first..=hi {
        let missing: Vec<usize> = (0..seqs.len()).filter(|&i| !known.contains_key(&(seqs[i], k))).collect();
        if missing.is_empty() {
            continue;
        }
        let mut inst = vec![];
        for (d, top, reads) in &recs {
            sx.cx.tick(1)?;
            let nv = k - top;
            let mut rules = vec![sx.rule(n, sx.int(nv))];
            let mut ok = true;
            for &(f, sh, y) in reads {
                let at = nv + sh;
                match known.get(&(f, at)) {
                    Some(&v) => rules.push(sx.rule(y, v)),
                    None if at == k => {
                        let i = some!(seqs.iter().position(|&g| g == f));
                        rules.push(sx.rule(y, unknown_syms[i]));
                    }
                    None => {
                        ok = false;
                        break;
                    }
                }
            }
            if ok {
                let v = sx.subst_all(*d, &rules)?;
                inst.push(sx.call("equal", &[v, sx.int(0)]));
            }
        }
        if inst.is_empty() {
            return Ok(None);
        }
        let vars: Vec<T<'h>> = missing.iter().map(|&i| unknown_syms[i]).collect();
        let sol = sx.ev("solve", &[sx.list(&inst), sx.list(&vars)])?;
        let sols = some!(sx.as_list(sol)).to_vec();
        let [one] = sols.as_slice() else { return Ok(None) };
        let rules = some!(sx.as_list(*one)).to_vec();
        for &i in &missing {
            let mut val = None;
            for &r in &rules {
                if let View::App { args: &[lhs, rhs], .. } = h.view(r) {
                    if lhs == unknown_syms[i] {
                        val = Some(rhs);
                    }
                }
            }
            let v = some!(val);
            if sx.bad(v) || sx.cost(v) > 100_000 || unknown_syms.iter().any(|&u| !sx.free(v, u)) {
                return Ok(None);
            }
            known.insert((seqs[i], k), v);
        }
    }
    let mut rows = vec![];
    for k in (lo..=hi).step_by(st as usize) {
        let mut row = vec![];
        for &w in wanted {
            row.push(*some!(known.get(&(w, k))));
        }
        rows.push(if sx.as_list(target).is_some() { sx.list(&row) } else { row[0] });
    }
    Ok(Some(sx.list(&rows)))
}

/// `a(k)` at integer points by running the recurrence from the initial values.
fn iterate<'h>(sx: &mut Sx<'_, '_, '_, 'h>, p: &Problem<'h>, a: T<'h>, n: T<'h>, pts: T<'h>) -> Res<Option<T<'h>>> {
    let lo = p.shifts.iter().map(|s| s.0).min().unwrap_or(0);
    let hi = p.shifts.iter().map(|s| s.0).max().unwrap_or(0);
    let order = hi - lo;
    if order <= 0 || order > MAX_ORDER {
        return Ok(None);
    }
    // the recurrence solved for the highest shift: y_hi in terms of y_lo..y_{hi-1}
    let ys: Vec<T<'h>> = (0..=order).map(|i| sx.sym(&format!("rsolve$y{i}"))).collect();
    let pairs: Vec<(T<'h>, T<'h>)> = p.shifts.iter().map(|&(s, t)| (t, ys[(s - lo) as usize])).collect();
    let d = replace(sx, p.diff, &pairs);
    let d = sx.eval(d)?;
    let eq = sx.call("equal", &[d, sx.int(0)]);
    let top = ys[order as usize];
    let sol = sx.ev("solve", &[eq, top])?;
    let sols = some!(sx.as_list(sol)).to_vec();
    let [one] = sols.as_slice() else { return Ok(None) };
    let rule = some!(sx.as_list(*one).and_then(|r| r.first().copied()));
    let View::App { args: &[_, step], .. } = sx.h().view(rule) else { return Ok(None) };
    // the initial values: consecutive integers
    let mut known: Vec<(i64, T<'h>)> = vec![];
    for &(k, v) in &p.inits {
        known.push((some!(sx.as_int(k)), v));
    }
    known.sort_by_key(|x| x.0);
    let first = some!(known.first()).0;
    let mut vals: Vec<T<'h>> = vec![];
    for (i, &(k, v)) in known.iter().enumerate() {
        if k != first + i as i64 {
            return Ok(None);
        }
        vals.push(v);
    }
    if (vals.len() as i64) < order {
        return Ok(None);
    }
    let want: Vec<T<'h>> = match sx.as_list(pts) {
        Some(xs) => xs.to_vec(),
        None => vec![pts],
    };
    let mut idx = vec![];
    for &w in &want {
        let View::App { head, args: &[x] } = sx.h().view(w) else { return Ok(None) };
        if head != a {
            return Ok(None);
        }
        let x = some!(sx.as_int(x));
        if x < first || x - first > MAX_STEPS {
            return Ok(None);
        }
        idx.push(x);
    }
    let last = *idx.iter().max().unwrap_or(&first);
    let mut j = first + vals.len() as i64;
    while j <= last {
        sx.cx.tick(1)?;
        // n with n + hi = j
        let nv = j - hi;
        let mut rules = vec![sx.rule(n, sx.int(nv))];
        for i in 0..order {
            let at = (j - order + i - first) as usize;
            rules.push(sx.rule(ys[i as usize], vals[at]));
        }
        let v = sx.subst_all(step, &rules)?;
        if sx.bad(v) || sx.cost(v) > 100_000 {
            return Ok(None);
        }
        vals.push(v);
        j += 1;
    }
    let out: Vec<T<'h>> = idx.iter().map(|&x| vals[(x - first) as usize]).collect();
    Ok(Some(match sx.as_list(pts) {
        Some(_) => sx.list(&out),
        None => out[0],
    }))
}

/// The general solution with the initial values applied.
fn general<'h>(sx: &mut Sx<'_, '_, '_, 'h>, p: &Problem<'h>, a: T<'h>, n: T<'h>, gen: Option<T<'h>>, m: &mut Meter) -> Res<Option<Vec<T<'h>>>> {
    let lo = p.shifts.iter().map(|s| s.0).min().unwrap_or(0);
    let hi = p.shifts.iter().map(|s| s.0).max().unwrap_or(0);
    let order = hi - lo;
    if order <= 0 || order > MAX_ORDER {
        return Ok(None);
    }
    // linear: diff = sum c_s y_s + rest
    let ys: Vec<T<'h>> = (0..=order).map(|i| sx.sym(&format!("rsolve$y{i}"))).collect();
    let pairs: Vec<(T<'h>, T<'h>)> = p.shifts.iter().map(|&(s, t)| (t, ys[(s - lo) as usize])).collect();
    let d = replace(sx, p.diff, &pairs);
    let d = sx.eval(d)?;
    let mut cs = vec![];
    for &y in &ys {
        let c = sx.ev("d", &[d, y])?;
        if ys.iter().any(|&w| !sx.free(c, w)) {
            return Ok(None);
        }
        cs.push(c);
    }
    let zeros: Vec<T<'h>> = ys.iter().map(|&y| sx.rule(y, sx.int(0))).collect();
    let rest = sx.subst_all(d, &zeros)?;
    // linearity check
    let mut lin = vec![rest];
    for (c, y) in cs.iter().zip(&ys) {
        lin.push(sx.mul(&[*c, *y])?);
    }
    let lsum = sx.add(&lin)?;
    let chk = sx.sub(d, lsum)?;
    let chk = sx.ev("expand", &[chk])?;
    if chk != sx.int(0) {
        return Ok(None);
    }
    // re-index so that the lowest shift is 0: p_i(n) = c_{lo+i}(n - lo), f(n) = -rest(n - lo)
    let nl = sx.plus(n, -lo)?;
    let mut ps = vec![];
    for c in cs {
        ps.push(sx.subst(c, n, nl)?);
    }
    let rest = sx.subst(rest, n, nl)?;
    let f = sx.mul(&[sx.int(-1), rest])?;
    let f = sx.ev("expand", &[f])?;
    if ps[0] == sx.int(0) || ps[order as usize] == sx.int(0) {
        return Ok(None);
    }
    let constant = |i: usize, sx: &Sx<'_, '_, '_, 'h>| -> T<'h> {
        match gen {
            Some(g) => sx.h().app(g, &[sx.int(i as i64)]),
            None => sx.call("c", &[sx.int(i as i64)]),
        }
    };
    let homogeneous = sx.int(0) == f;
    // the homogeneous solutions
    let basis: Vec<T<'h>> = if order == 1 {
        // h(n) = prod_{k=1}^{n-1} r(k)
        let r = sx.div(ps[0], ps[1])?;
        let r = sx.mul(&[sx.int(-1), r])?;
        let kk = sx.sym("rsolve$k");
        let rk = sx.subst(r, n, kk)?;
        let nm1 = sx.plus(n, -1)?;
        let spec = sx.list(&[kk, sx.int(1), nm1]);
        let hn = sx.ev("product", &[rk, spec])?;
        if sx.contains_any(hn, &["product"]) || sx.bad(hn) {
            return Ok(None);
        }
        vec![hn]
    } else if ps.iter().all(|&c| sx.free(c, n)) {
        // the calculus crate's characteristic roots
        let mut terms = vec![];
        for (i, &c) in ps.iter().enumerate() {
            let ni = sx.plus(n, i as i64)?;
            terms.push(sx.mul(&[c, sx.call_term(a, &[ni])])?);
        }
        let lhs = sx.add(&terms)?;
        let eq = sx.call("equal", &[lhs, sx.int(0)]);
        let an = sx.call_term(a, &[n]);
        let marker = sx.rule(sx.sym("rsolve$inner"), sx.sym(names::TRUE));
        let opts = sx.call("options", &[marker]);
        let r = sx.ev("r_solve", &[eq, an, n, opts])?;
        let s = some!(sx.as_list(r).and_then(|l| l.first().copied()));
        let s = some!(sx.as_list(s).and_then(|l| l.first().copied()));
        let View::App { args: &[_, g], .. } = sx.h().view(s) else { return Ok(None) };
        // split the combination into its basis: the coefficient of each c(i)
        let mut b = vec![];
        for i in 1..=order as usize {
            let ci = sx.call("c", &[sx.int(i as i64)]);
            let bi = sx.ev("d", &[g, ci])?;
            b.push(bi);
        }
        b
    } else {
        match hyper_basis(sx, &ps, n, order as usize, m)? {
            Some(b) => b,
            None => match crate::rclassic::kstep_basis(sx, &ps, n)? {
                Some(b) => b,
                None => some!(crate::rclassic::classical_basis(sx, &ps, n)?),
            },
        }
    };
    if basis.len() != order as usize {
        return Ok(None);
    }
    // a particular solution
    let part = if homogeneous {
        sx.int(0)
    } else if order == 1 {
        // h(n) sum_{k=0}^{n-1} g(k) / h(k + 1), g = f / p_1
        let g = sx.div(f, ps[1])?;
        let kk = sx.sym("rsolve$j");
        let gk = sx.subst(g, n, kk)?;
        let k1 = sx.plus(kk, 1)?;
        let hk1 = sx.subst(basis[0], n, k1)?;
        let term = sx.div(gk, hk1)?;
        let nm1 = sx.plus(n, -1)?;
        let spec = sx.list(&[kk, sx.int(0), nm1]);
        let term = sx.ev("simplify", &[term])?;
        let s = sx.ev("sum", &[term, spec])?;
        sx.trace("r_solve particular sum", s);
        if sx.contains_any(s, &["sum"]) {
            return Ok(None);
        }
        sx.mul(&[basis[0], s])?
    } else {
        some!(particular(sx, &ps, f, n, m)?)
    };
    let part = sumfn::tidy(sx, part)?;
    let mut terms = vec![part];
    for (i, &b) in basis.iter().enumerate() {
        terms.push(sx.mul(&[constant(i + 1, sx), b])?);
    }
    let g = sx.add(&terms)?;
    sx.trace("r_solve general", g);
    // the constants from the initial values
    let consts: Vec<T<'h>> = (1..=order as usize).map(|i| constant(i, sx)).collect();
    let sols = if p.inits.is_empty() {
        vec![g]
    } else {
        let mut eqs = vec![];
        for &(k, v) in &p.inits {
            let at = sx.subst(g, n, k)?;
            eqs.push(sx.call("equal", &[at, v]));
        }
        let el = sx.list(&eqs);
        let cl = sx.list(&consts);
        let s = sx.ev("solve", &[el, cl])?;
        let items = some!(sx.as_list(s)).to_vec();
        let mut out = vec![];
        for rs in items {
            let rules = some!(sx.as_list(rs)).to_vec();
            let v = sx.subst_all(g, &rules)?;
            out.push(sumfn::tidy(sx, v)?);
        }
        out
    };
    // every solution satisfies the recurrence at a few integers
    for &s in &sols {
        sx.trace("r_solve check", s);
        if !check(sx, &ps, f, s, n, &consts)? {
            sx.trace("r_solve check failed", s);
            return Ok(None);
        }
    }
    Ok(Some(sols))
}

/// A first-order quadratic recurrence `c1 y(n + 1) + k2 y(n)^2 + k1 y(n) + k0 = 0` (coefficients free of `n`) with
/// an orbit in closed form ([`crate::rclassic::quadratic_orbit`]), checked by substitution at several integers.
fn quadratic<'h>(sx: &mut Sx<'_, '_, '_, 'h>, p: &Problem<'h>, n: T<'h>, gen: Option<T<'h>>) -> Res<Option<Vec<T<'h>>>> {
    let lo = p.shifts.iter().map(|s| s.0).min().unwrap_or(0);
    let hi = p.shifts.iter().map(|s| s.0).max().unwrap_or(0);
    if hi - lo != 1 || p.inits.len() > 1 {
        return Ok(None);
    }
    let ys = [sx.sym("rsolve$q0"), sx.sym("rsolve$q1")];
    let pairs: Vec<(T<'h>, T<'h>)> = p.shifts.iter().map(|&(s, t)| (t, ys[(s - lo) as usize])).collect();
    let d = replace(sx, p.diff, &pairs);
    let d = sx.ev("expand", &[d])?;
    let c1 = sx.ev("d", &[d, ys[1]])?;
    if c1 == sx.int(0) || !sx.free(c1, ys[0]) || !sx.free(c1, ys[1]) || !sx.free(c1, n) {
        return Ok(None);
    }
    let lin = sx.mul(&[c1, ys[1]])?;
    let rest = sx.sub(d, lin)?;
    let rest = sx.ev("expand", &[rest])?;
    if !sx.free(rest, ys[1]) || !sx.free(rest, n) {
        return Ok(None);
    }
    let mut k = vec![];
    for e in 0..=2 {
        k.push(sx.ev("coefficient", &[rest, ys[0], sx.int(e)])?);
    }
    let sq = sx.pow(ys[0], sx.int(2))?;
    let back = sx.mul(&[k[2], sq])?;
    let back1 = sx.mul(&[k[1], ys[0]])?;
    let back = sx.add(&[back, back1, k[0]])?;
    let chk = sx.sub(rest, back)?;
    let chk = sx.ev("expand", &[chk])?;
    if chk != sx.int(0) || k[2] == sx.int(0) || k.iter().any(|&c| !sx.free(c, ys[0])) {
        return Ok(None);
    }
    // y(n + 1) = alpha y(n)^2 + beta y(n) + gamma
    let mut coef = [k[2], k[1], k[0]];
    for c in coef.iter_mut() {
        let q = sx.div(*c, c1)?;
        *c = sx.mul(&[sx.int(-1), q])?;
    }
    let cst = match gen {
        Some(g) => sx.h().app(g, &[sx.int(1)]),
        None => sx.call("c", &[sx.int(1)]),
    };
    let init = p.inits.first().copied();
    let Some(y) = crate::rclassic::quadratic_orbit(sx, coef, n, init, cst)? else { return Ok(None) };
    // substitution at integers (the constant a rational number)
    let third = sx.div(sx.int(1), sx.int(3))?;
    let yc = sx.subst(y, cst, third)?;
    let zero = sx.int(0);
    let start: i64 = init.and_then(|(k0, _)| sx.as_int(k0)).unwrap_or_default();
    let mut agreed = 0;
    for nv in start..start + 4 {
        sx.cx.tick(1)?;
        let a0 = sx.subst(yc, n, sx.int(nv))?;
        let a1 = sx.subst(yc, n, sx.int(nv + 1))?;
        let r = sx.subst_all(d, &[sx.rule(ys[0], a0), sx.rule(ys[1], a1)])?;
        match verify::equal(sx, r, zero)? {
            Some(true) => agreed += 1,
            Some(false) => return Ok(None),
            None => {}
        }
    }
    if let Some((k0, v)) = init {
        let at = sx.subst(y, n, k0)?;
        if verify::equal(sx, at, v)? != Some(true) {
            return Ok(None);
        }
    }
    Ok(if agreed >= 2 { Some(vec![y]) } else { None })
}

/// A basis of hypergeometric solutions by Hyper (all `order` of them, else `None`).
fn hyper_basis<'h>(sx: &mut Sx<'_, '_, '_, 'h>, ps: &[T<'h>], n: T<'h>, order: usize, m: &mut Meter) -> Res<Option<Vec<T<'h>>>> {
    let zv = sx.sym("hyper$z");
    let ring = w!(sx, sx.ring(ps, &[n, zv], m));
    if !sx.clean(&ring, &[n]) {
        return Ok(None);
    }
    let nvar = some!(ring.var(n));
    // polynomial coefficients: clear the denominators
    let mut rfs = vec![];
    for &c in ps {
        rfs.push(some!(w!(sx, sx.read(c, &ring, m))));
    }
    let mut den = crate::rf::zc(ring.nvars(), 1);
    for r in &rfs {
        den = w!(sx, crate::rf::lcm(&den, &r.den, m));
    }
    let mut coefs = vec![];
    for r in &rfs {
        let q = w!(sx, crate::rf::div(&den, &r.den, m));
        coefs.push(w!(sx, r.num.mul(&q, m)));
    }
    let sols = some!(sumfn::solve_recurrence(sx, &coefs, nvar, &ring, n, m)?);
    if sols.len() == 1 && order == 2 {
        // one hypergeometric solution of a second-order recurrence: the other by reduction of order
        let Some(second) = reduction_of_order(sx, ps, sols[0], n)? else { return Ok(None) };
        return Ok(Some(vec![sols[0], second]));
    }
    if sols.len() < order {
        return Ok(None);
    }
    Ok(Some(sols[..order].to_vec()))
}

/// d'Alembert's reduction of order for `p0 y(n) + p1 y(n + 1) + p2 y(n + 2) = 0` with a known solution h: with
/// y = h z and w(n) = z(n + 1) - z(n), the recurrence becomes p2(n) h(n + 2) w(n + 1) = p0(n) h(n) w(n) (h solves
/// it, so the terms in z(n + 1) cancel), a first-order recurrence with the rational ratio
/// r(n) = p0(n) h(n) / (p2(n) h(n + 2)); then w(n) = prod_{k=1}^{n-1} r(k), z(n) = sum_{j=1}^{n-1} w(j), and the
/// second solution is h(n) z(n) (Petkovsek, Wilf and Zeilberger, *A = B*, 1996, section 8.3; the caller checks the
/// basis by substitution). `None` when r is not rational or the product or sum has no closed form.
fn reduction_of_order<'h>(sx: &mut Sx<'_, '_, '_, 'h>, ps: &[T<'h>], h0: T<'h>, n: T<'h>) -> Res<Option<T<'h>>> {
    let n2 = sx.plus(n, 2)?;
    let h2 = sx.subst(h0, n, n2)?;
    let q = sx.div(h0, h2)?;
    let q = sx.ev("function_expand", &[q])?;
    let q = sx.ev("simplify", &[q])?;
    let r = sx.mul(&[ps[0], q])?;
    let r = sx.div(r, ps[2])?;
    let r = sx.ev("simplify", &[r])?;
    if !crate::hyper::rational_in(sx, r, n)? {
        return Ok(None);
    }
    let kk = sx.sym("rsolve$k");
    let rk = sx.subst(r, n, kk)?;
    let jj = sx.sym("rsolve$j");
    let jm1 = sx.plus(jj, -1)?;
    let spec = sx.list(&[kk, sx.int(1), jm1]);
    let w = sx.ev("product", &[rk, spec])?;
    if sx.contains_any(w, &["product"]) || sx.bad(w) {
        return Ok(None);
    }
    let nm1 = sx.plus(n, -1)?;
    let spec = sx.list(&[jj, sx.int(1), nm1]);
    let z = sx.ev("sum", &[w, spec])?;
    if sx.contains_any(z, &["sum"]) || sx.bad(z) {
        return Ok(None);
    }
    let y = sx.mul(&[h0, z])?;
    Ok(Some(sumfn::tidy(sx, y)?))
}

/// A particular solution of `sum_i p_i(n) y(n + i) = f(n)`: `f` split into terms `b^n P(n)` with `P` rational, each
/// solved by `b^n u(n)` with `u` a rational solution of `sum_i p_i(n) b^i u(n + i) = P(n)`.
fn particular<'h>(sx: &mut Sx<'_, '_, '_, 'h>, ps: &[T<'h>], f: T<'h>, n: T<'h>, m: &mut Meter) -> Res<Option<T<'h>>> {
    let h = sx.h();
    let parts: Vec<T<'h>> = match h.view(f) {
        View::App { head, args } if head == sx.sym(names::ADD) => args.to_vec(),
        _ => vec![f],
    };
    // group by the base b
    let mut groups: Vec<(T<'h>, Vec<T<'h>>)> = vec![];
    for t in parts {
        // c^(a n) with integers c, a as (c^a)^n (2^(3 n) is the term 8^n; the quotient 2^(3 n)/8^n is not
        // simplified to 1)
        let t = integer_base_powers(sx, t, n)?;
        let r = some!(crate::hyper::ratio(sx, t, n)?);
        let r = sx.ev("simplify", &[r])?;
        let ring = w!(sx, sx.ring(&[r], &[n], m));
        if !sx.clean(&ring, &[n]) {
            return Ok(None);
        }
        let rf = some!(w!(sx, sx.read(r, &ring, m)));
        let v = some!(ring.var(n));
        let (dn, dd) = (crate::rf::deg(&rf.num, v), crate::rf::deg(&rf.den, v));
        if dn != dd {
            return Ok(None);
        }
        let ln = w!(sx, sx.pterm(&crate::rf::lcoeff(&rf.num, v), &ring, m));
        let ld = w!(sx, sx.pterm(&crate::rf::lcoeff(&rf.den, v), &ring, m));
        let b = sx.div(ln, ld)?;
        let bn = sx.pow(b, n)?;
        let pp = sx.div(t, bn)?;
        let pp = sx.ev("simplify", &[pp])?;
        if !crate::hyper::rational_in(sx, pp, n)? {
            return Ok(None);
        }
        match groups.iter_mut().find(|g| g.0 == b) {
            Some(g) => g.1.push(pp),
            None => groups.push((b, vec![pp])),
        }
    }
    let mut out = vec![];
    for (b, pts) in groups {
        let pp = sx.add(&pts)?;
        let mut qs = vec![];
        for (i, &c) in ps.iter().enumerate() {
            let bi = sx.pow(b, sx.int(i as i64))?;
            qs.push(sx.mul(&[c, bi])?);
        }
        let mut terms = qs.clone();
        terms.push(pp);
        let zv = sx.sym("hyper$z");
        let ring = w!(sx, sx.ring(&terms, &[n, zv], m));
        if !sx.clean(&ring, &[n]) {
            return Ok(None);
        }
        let nvar = some!(ring.var(n));
        let mut rfs = vec![];
        for &c in &qs {
            rfs.push(some!(w!(sx, sx.read(c, &ring, m))));
        }
        let mut den = crate::rf::zc(ring.nvars(), 1);
        for r in &rfs {
            den = w!(sx, crate::rf::lcm(&den, &r.den, m));
        }
        let mut coefs = vec![];
        for r in &rfs {
            let q = w!(sx, crate::rf::div(&den, &r.den, m));
            coefs.push(w!(sx, r.num.mul(&q, m)));
        }
        let prf = some!(w!(sx, sx.read(pp, &ring, m)));
        let prf = w!(sx, prf.mul_poly(&den, m));
        let (part, _) = some!(w!(sx, recur::rational_solutions(&coefs, Some(&prf), nvar, m)));
        let u = some!(part);
        let ut = w!(sx, sx.term(&u, &ring, m));
        let bn = sx.pow(b, n)?;
        out.push(sx.mul(&[bn, ut])?);
    }
    Ok(Some(sx.add(&out)?))
}

/// Does `s(n)` satisfy `sum_i p_i(n) s(n + i) = f(n)` at a few integers (constants and parameters rational)?
fn check<'h>(sx: &mut Sx<'_, '_, '_, 'h>, ps: &[T<'h>], f: T<'h>, s: T<'h>, n: T<'h>, consts: &[T<'h>]) -> Res<bool> {
    let mut rules = vec![];
    for (i, &c) in consts.iter().enumerate() {
        rules.push(sx.rule(c, sx.int(2 + i as i64)));
    }
    let s = sx.subst_all(s, &rules)?;
    let mut params = verify::symbols(sx, s, &[n]);
    for &c in ps.iter().chain(std::iter::once(&f)) {
        for x in verify::symbols(sx, c, &[n]) {
            if !params.contains(&x) {
                params.push(x);
            }
        }
    }
    let mut agreed = 0;
    for nv in 2..12i64 {
        sx.cx.tick(1)?;
        let mut terms = vec![];
        let mut ok = true;
        for (i, &c) in ps.iter().enumerate() {
            let ci = sx.subst(c, n, sx.int(nv))?;
            let si = sx.subst(s, n, sx.int(nv + i as i64))?;
            if sx.bad(ci) || sx.bad(si) {
                ok = false;
                break;
            }
            terms.push(sx.mul(&[ci, si])?);
        }
        if !ok {
            continue;
        }
        let lhs = sx.add(&terms)?;
        let fv = sx.subst(f, n, sx.int(nv))?;
        let lhs = verify::at_params(sx, lhs, &params, nv as usize)?;
        let fv = verify::at_params(sx, fv, &params, nv as usize)?;
        match verify::equal(sx, lhs, fv)? {
            Some(true) => agreed += 1,
            Some(false) => return Ok(false),
            None => {}
        }
        if agreed >= 4 {
            break;
        }
    }
    Ok(agreed >= 2)
}

/// `t` with every power `c^(a n)` (c and a integers) written `(c^a)^n`.
fn integer_base_powers<'h>(sx: &mut Sx<'_, '_, '_, 'h>, t: T<'h>, n: T<'h>) -> Res<T<'h>> {
    let h = sx.h();
    let pow = sx.sym(names::POW);
    let mul = sx.sym(names::MUL);
    let r = mc_numfn::replace(h, t, &mut |u| {
        let View::App { head, args: &[c, e] } = h.view(u) else { return None };
        if head != pow || !matches!(h.view(c), View::Int(_)) {
            return None;
        }
        let View::App { head: mh, args: &[a, x] } = h.view(e) else { return None };
        let View::Int(k) = h.view(a) else { return None };
        if mh != mul || x != n || !(2..=64).contains(&k) {
            return None;
        }
        Some(h.app(pow, &[h.app(pow, &[c, a]), n]))
    });
    sx.eval(r)
}

