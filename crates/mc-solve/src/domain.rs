//! `solve(eqs, xs, domain)` and equations combined with conditions (decision 3B.20).
//!
//! The conjuncts of `eqs` (an `and` or a list) are split into equations and conditions (inequalities, `!=`,
//! `element(...)`, conditions on parameters). The equations are solved as by `solve(eqs, xs)`, then each solution is
//! kept when its values are in the domain (`reals`, `integers`, `rationals`, `complexes`, decided by `element`) and
//! the conditions hold at it. No condition is dropped: one that is false at a solution removes it, one that is not
//! decided there (a condition on parameters, a membership of a value that is not decided) stays with the solution as
//! `conditional_expression(value, condition)`, and when the equations are not solved the call fails with the
//! reason. Membership of a root object (an exact algebraic number of degree at least 2) is decided exactly: it is
//! real when its index is at most the number of real roots (isolated exactly), and never an integer, a rational or a
//! prime. Only the facts of an enclosing `assuming` that are not decided leave a solution as it is. Over the
//! integers, when the equations cannot be solved (or there are none) and the conditions bound every unknown, the box
//! is searched (at most [`MAX_BOX`] points).
use mc_api::{names, Store, View, T};
use mc_eval::{NativeCx, Res};

thread_local! {
    /// Set while `solve` over the integers asks `reduce` (which may call `solve` again).
    static IN_INTEGER_REDUCE: std::cell::Cell<bool> = const { std::cell::Cell::new(false) };
}

/// The most points of a box searched over the integers.
pub const MAX_BOX: i64 = 200_000;

/// The domains `solve` accepts as a third argument.
const DOMAINS: [&str; 4] = ["reals", "integers", "rationals", "complexes"];

/// The conjuncts of an `and` or a list (nested ones flattened). A nested conjunction met again (a shared subterm)
/// is not opened again: its conjuncts are there already, and a shared term stands for exponentially many copies.
fn conjuncts<'h>(h: &'h impl Store, t: T<'h>, out: &mut Vec<T<'h>>) {
    conjuncts_in(h, t, out, &mut mc_api::walk::seen());
}

fn conjuncts_in<'h>(h: &'h impl Store, t: T<'h>, out: &mut Vec<T<'h>>, opened: &mut mc_api::walk::Seen<T<'h>>) {
    match h.view(t) {
        View::App { head, args } if matches!(h.view(head), View::Sym(s) if h.sym_name(s) == "and" || h.sym_name(s) == names::LIST) => {
            if !opened.insert(t) {
                return;
            }
            for &a in args {
                conjuncts_in(h, a, out, opened);
            }
        }
        _ => out.push(t),
    }
}

/// The name of the head of a call with a symbol head.
fn head_name<'h>(h: &'h impl Store, t: T<'h>) -> Option<String> {
    match h.view(t) {
        View::App { head, .. } => match h.view(head) {
            View::Sym(s) => Some(h.sym_name(s).to_string()),
            _ => None,
        },
        _ => None,
    }
}

/// `solve` with a domain or conditions; `None` when the call is a plain one (for the solver itself).
pub fn solve<'h>(cx: &mut NativeCx<'_, '_, 'h>, args: &[T<'h>]) -> Res<Option<T<'h>>> {
    let h = cx.heap();
    let (args, no_facts) = strip_no_facts(h, args);
    let (eqs, xs, dom) = match args {
        [e, x, d] => match h.view(*d) {
            View::Sym(s) if DOMAINS.contains(&h.sym_name(s).as_str()) => (*e, *x, Some(h.sym_name(s).to_string())),
            _ => return Ok(None),
        },
        [e, x] => (*e, *x, None),
        _ => return Ok(None),
    };
    let mut parts = vec![];
    conjuncts(h, eqs, &mut parts);
    // quantified formulas: reduce eliminates the quantifiers (item 11B), its answer as rules
    if parts.iter().any(|&p| matches!(head_name(h, p).as_deref(), Some("exists" | "for_all"))) {
        let vars: Vec<T<'h>> = match cx.as_list(xs) {
            Some(v) => v.to_vec(),
            None => vec![xs],
        };
        let mut a = vec![eqs, xs];
        if let Some(d) = &dom {
            a.push(h.sym_term(h.sym(d)));
        }
        let r = cx.eval(h.call(h.sym("reduce"), &a))?;
        return Ok(Some(condition_as_rules(cx, r, &vars).unwrap_or_else(|| failure_unsolved(h, "the quantified formula does not reduce to equations"))));
    }
    // a disjunction (under `and` or alone): the union of the solutions of its branches (disjunctive normal form)
    if parts.iter().any(|&p| head_name(h, p).as_deref() == Some("or")) {
        let mut branches: Vec<Vec<T<'h>>> = vec![vec![]];
        for &p in &parts {
            let alts: Vec<T<'h>> = match h.view(p) {
                View::App { args, .. } if head_name(h, p).as_deref() == Some("or") => args.to_vec(),
                _ => vec![p],
            };
            let mut next = vec![];
            for br in &branches {
                for &a in &alts {
                    let mut b = br.clone();
                    conjuncts(h, a, &mut b);
                    next.push(b);
                }
            }
            branches = next;
            if branches.len() > 64 {
                return Ok(None);
            }
        }
        let mut out: Vec<T<'h>> = vec![];
        for br in branches {
            let cond = h.call(h.sym("and"), &br);
            let mut a = vec![cond, xs];
            if let Some(d) = &dom {
                a.push(h.sym_term(h.sym(d)));
            }
            if no_facts {
                a.push(no_facts_option(h));
            }
            let r = cx.eval(h.call(h.sym("solve"), &a))?;
            let Some(items) = cx.as_list(r) else { return Ok(None) };
            for &s in items {
                if !out.contains(&s) {
                    out.push(s);
                }
            }
        }
        sort_by_value(cx, &mut out)?;
        return Ok(Some(cx.list(&out)));
    }
    // an expression that is no relation or logical formula stands for `expression == 0` (as `solve` reads it
    // without assumptions), so that the assumptions filter its solutions too
    let vars: Vec<T<'h>> = match cx.as_list(xs) {
        Some(v) => v.to_vec(),
        None => vec![xs],
    };
    let parts: Vec<T<'h>> = parts
        .into_iter()
        .map(|p| {
            let relation = matches!(
                head_name(h, p).as_deref(),
                Some("equal" | "unequal" | "less" | "less_equal" | "greater" | "greater_equal" | "or" | "not" | "xor" | "implies" | "element" | "not_element" | "exists" | "for_all" | "boole" | "and")
            ) || matches!(h.view(p), View::Sym(s) if matches!(h.sym_name(s).as_str(), "true" | "false"));
            if relation || !mentions(h, p, &vars) {
                p
            } else {
                h.call(h.sym("equal"), &[p, h.int(0)])
            }
        })
        .collect();
    let (equations, mut conds): (Vec<T<'h>>, Vec<T<'h>>) = parts.into_iter().partition(|&p| head_name(h, p).as_deref() == Some("equal"));
    // the conditions given with the equations (the facts of the context come after them)
    let given = conds.len();
    // inside assuming: the facts about the unknowns are conditions too
    let facts = if no_facts { vec![] } else { cx.assumptions().to_vec() };
    for f in facts {
        let mut fs = vec![];
        conjuncts(h, f, &mut fs);
        conds.extend(fs.into_iter().filter(|&c| mentions(h, c, &vars) && head_name(h, c).as_deref() != Some("equal")));
    }
    if vars.iter().any(|v| !matches!(h.view(*v), View::Sym(_))) {
        return Ok(None);
    }
    // radicals of the unknowns: the solver's squaring may add roots; each is checked against the equations
    let radical = !no_facts && equations.iter().any(|&e| has_radical(h, e, &vars));
    if dom.is_none() && conds.is_empty() {
        if !radical {
            return Ok(None);
        }
        let eq_list = cx.list(&equations);
        let var_list = cx.list(&vars);
        let r = cx.eval(h.call(h.sym("solve"), &[eq_list, var_list, no_facts_option(h)]))?;
        let Some(items) = cx.as_list(r) else { return Ok(Some(r)) };
        let items = items.to_vec();
        let mut kept = vec![];
        for s in items {
            if !spurious(cx, &equations, &vars, s)? {
                kept.push(s);
            }
        }
        return Ok(Some(cx.list(&kept)));
    }
    let dom = dom.unwrap_or_else(|| "complexes".to_string());
    let strict = dom == "integers" || dom == "rationals";
    // the inner calls solve over the reals: real branches of the inverse functions (decision 11C.9)
    // an order relation on an unknown (0 < x) makes it real as well: the complex branches (acoth(c) + i pi c(1))
    // would ignore the condition; one on its modulus or parts only (abs(z) < 3, im_part(z) > 0) does not
    let ordered = conds.iter().any(|&c| {
        matches!(head_name(h, c).as_deref(), Some("less" | "greater" | "less_equal" | "greater_equal")) && mentions_outside_parts(h, c, &vars)
            || real_membership(h, c, &vars)
    });
    let real_mode = dom != "complexes" || ordered;
    // the solutions are filtered by the conditions: every branch of product_log is a candidate
    let real = crate::front::Settings { reals: Some(real_mode), all_branches: Some(true), ..Default::default() };
    let _real = crate::front::Scope::enter(&real);
    let mut sols: Option<Vec<T<'h>>> = None;
    // fewer equations than unknowns with conditions p != q: the Rabinowitsch variable z with (p - q) z == 1 removes
    // the components where p == q from the solution (decision 11C.15); z is dropped from the solutions
    let mut extra_vars = vec![];
    let mut equations = equations;
    if !equations.is_empty() && equations.len() < vars.len() {
        for (i, &c) in conds.iter().enumerate() {
            if head_name(h, c).as_deref() != Some("unequal") {
                continue;
            }
            let View::App { args: &[l, r], .. } = h.view(c) else { continue };
            if !mentions(h, c, &vars) {
                continue;
            }
            let z = h.sym_term(h.sym(&format!("solve`z{i}")));
            let d = h.call(h.sym(names::ADD), &[l, h.call(h.sym(names::MUL), &[h.int(-1), r])]);
            equations.push(h.call(h.sym("equal"), &[h.call(h.sym(names::MUL), &[d, z]), h.int(1)]));
            extra_vars.push(z);
        }
    }
    if !equations.is_empty() {
        // the Rabinowitsch variables first: they are eliminated, the unknowns stay free
        let mut all_vars = extra_vars.clone();
        all_vars.extend(vars.iter().copied());
        let eq_list = cx.list(&equations);
        let var_list = cx.list(&all_vars);
        let r = cx.eval(h.call(h.sym("solve"), &[eq_list, var_list, no_facts_option(h)]))?;
        if let Some(items) = cx.as_list(r) {
            if items.iter().all(|s| cx.as_list(*s).is_some()) {
                let mut kept = vec![];
                for &s in items {
                    let rules: Vec<T<'h>> = cx
                        .as_list(s)
                        .unwrap_or(&[])
                        .iter()
                        .copied()
                        .filter(|&r| !matches!(h.view(r), View::App { args: &[a, _], .. } if extra_vars.contains(&a)))
                        .collect();
                    kept.push(cx.list(&rules));
                }
                sols = Some(kept);
            }
        }
        equations.truncate(equations.len() - extra_vars.len());
    }
    // families with a generated parameter, one unknown bounded to a finite real interval: the members in it
    if let ([x], Some(ss)) = (vars.as_slice(), sols.as_ref()) {
        if let (Some(a), Some(b)) = real_bounds(cx, *x, &conds, real_mode)? {
            let ss = ss.clone();
            sols = Some(expand_families(cx, ss, a, b, None, &conds)?);
        } else {
            // a finite strip of the real part (0 <= re(x) < pi): the members whose real part lies in it
            let rex = h.call(h.sym("re"), &[*x]);
            if let (Some(a), Some(b)) = real_bounds(cx, rex, &conds, false)? {
                let ss = sols.clone().unwrap_or_default();
                sols = Some(expand_families(cx, ss, a, b, Some("re"), &conds)?);
            } else if !real_mode {
                // a disk (abs(z) < r): the members whose modulus is at most r
                let absx = h.call(h.sym("abs"), &[*x]);
                if let (_, Some(b)) = real_bounds(cx, absx, &conds, false)? {
                    let ss = sols.clone().unwrap_or_default();
                    sols = Some(expand_families(cx, ss, 0.0, b, Some("abs"), &conds)?);
                }
            }
        }
    }
    // one equation that is not polynomial in one unknown the conditions bound to a finite real interval: the real
    // roots there, numerically (decision IOSYM.3), with the solutions found
    let mut sort_real = false;
    if let ([x], [eq], false) = (vars.as_slice(), equations.as_slice(), strict) {
        if let View::App { args: &[l, r], .. } = h.view(*eq) {
            let f = cx.eval(h.call(h.sym(names::ADD), &[l, h.call(h.sym(names::MUL), &[h.int(-1), r])]))?;
            if transcendental(h, f, *x) {
                if let (Some(a), Some(b)) = real_bounds(cx, *x, &conds, real_mode)? {
                    let found = crate::interval::roots(cx, f, *x, a, b)?;
                    let mut all = sols.take().unwrap_or_default();
                    let mut known = vec![];
                    for &s in &all {
                        known.push(numeric_value(cx, s)?);
                    }
                    for v in found {
                        let rule = h.call(h.sym(names::RULE), &[*x, v]);
                        let s = cx.list(&[rule]);
                        let nv = numeric_value(cx, s)?;
                        // (a numeric root of a double root is off by about the square root of the precision)
                        if nv.is_some() && known.iter().any(|k| k.is_some_and(|k| (k - nv.unwrap()).abs() <= 1e-7 * (1.0 + k.abs()))) {
                            continue;
                        }
                        known.push(nv);
                        all.push(s);
                    }
                    sols = Some(all);
                    sort_real = true;
                }
            }
        }
    }
    // a parametric solution (fewer rules than unknowns, or values in the unknowns) over the integers: the box
    if strict {
        if let Some(ss) = &sols {
            let parametric = ss.iter().any(|&s| {
                let rules = cx.as_list(s).unwrap_or(&[]);
                rules.len() < vars.len() || rules.iter().any(|&r| matches!(h.view(r), View::App { args: &[_, v], .. } if mentions(h, v, &vars)))
            });
            if parametric {
                sols = None;
            }
        }
    }
    let Some(sols) = sols else {
        // over the integers: a search of the box the conditions and equations give, else reduce over the integers
        // (through its public entry; item 11B) with its answer as rules
        if dom == "integers" {
            if let Some(r) = search_box(cx, &vars, &equations, &conds)? {
                return Ok(Some(r));
            }
            // (once: reduce over the integers may come back here through solve)
            if !IN_INTEGER_REDUCE.with(|f| f.get()) {
                let all: Vec<T<'h>> = equations.iter().chain(conds.iter()).copied().collect();
                let conj = if all.len() == 1 { all[0] } else { h.call(h.sym("and"), &all) };
                let var_list = cx.list(&vars);
                IN_INTEGER_REDUCE.with(|f| f.set(true));
                let r = cx.eval(h.call(h.sym("reduce"), &[conj, var_list, h.sym_term(h.sym("integers"))]));
                IN_INTEGER_REDUCE.with(|f| f.set(false));
                let r = r?;
                if let Some(rules) = condition_as_rules(cx, r, &vars) {
                    return Ok(Some(rules));
                }
                // families with a parameter (the Pell family x + y sqrt(d) = (x1 + y1 sqrt(d))^c(1)): the conditions
                // on the parameter as conditional_expression on each value
                if let Some(rules) = condition_as_conditional_rules(cx, r, &vars)? {
                    return Ok(Some(rules));
                }
            }
            return Ok(Some(failure_unsolved(h, "no method found for these equations over the integers")));
        }
        // over the reals: an absolute value split into its two cases
        if dom == "reals" {
            if let Some(r) = split_abs(cx, eqs, xs)? {
                return Ok(Some(r));
            }
        }
        // over the complexes, one equation in exponentials of the unknown in a strip of its real part: the roots
        // of the equation in y = e^x in the annulus, as families
        if let ([x], [eq], "complexes") = (vars.as_slice(), equations.as_slice(), dom.as_str()) {
            if let View::App { args: &[l, r], .. } = h.view(*eq) {
                let f = cx.eval(h.call(h.sym(names::ADD), &[l, h.call(h.sym(names::MUL), &[h.int(-1), r])]))?;
                let complex = crate::front::Settings { reals: Some(false), ..Default::default() };
                let _complex = crate::front::Scope::enter(&complex);
                if let Some(r) = crate::strip::solve(cx, f, *x, &conds)? {
                    return Ok(Some(r));
                }
            }
        }
        // the plain solve's answer (a failure says why); with conditions given, the solutions could not be checked
        // against them: a failure that says so, never the solutions of the equations alone
        if equations.is_empty() {
            return Ok(None);
        }
        let eq_list = cx.list(&equations);
        let var_list = cx.list(&vars);
        let r = cx.eval(h.call(h.sym("solve"), &[eq_list, var_list, no_facts_option(h)]))?;
        if given > 0 && head_name(h, r).as_deref() != Some(names::FAILURE) {
            return Ok(Some(failure_unsolved(h, "the solutions of the equations are not found in a form the conditions can be applied to")));
        }
        return Ok(Some(r));
    };
    let mut kept = vec![];
    let mut complex_values = false;
    // one decider for every solution's conditions (its memo is shared); its arithmetic flag is never raised, the
    // native's stop scope polls the engine's
    let flag = std::sync::Arc::new(std::sync::atomic::AtomicBool::new(false));
    let mut decider: Option<mc_decide::Decider<'h>> = None;
    'sol: for s in sols {
        cx.tick(1)?;
        // over the integers and rationals, a membership or condition that stays undecided only because the value
        // has free parameters (`element(sqrt(-y), rationals)`): a condition on the parameters kept with the solution
        let mut pending: Vec<T<'h>> = vec![];
        let with_params = |t: T<'h>| {
            let mut ps = vec![];
            symbols(h, t, &vars, &mut ps);
            !ps.is_empty()
        };
        // the values in the domain
        if dom != "complexes" {
            for &rule in cx.as_list(s).unwrap_or(&[]) {
                let View::App { args: &[_, v], .. } = h.view(rule) else { continue };
                // a root object of a polynomial with numbers for coefficients: real exactly when its value is (the
                // real roots are isolated exactly, decision 3B.8)
                if dom == "reals" && is_root_object(h, v) {
                    let nv = cx.eval(h.call(h.sym("n"), &[v]))?;
                    match h.view(nv) {
                        View::Real(_) | View::Int(_) => continue,
                        View::Ball { .. } => continue,
                        _ => {
                            if head_name(h, nv).as_deref() == Some("root") {
                                // not evaluated: undecided
                            } else {
                                continue 'sol;
                            }
                        }
                    }
                }
                let e = cx.eval(h.call(h.sym("element"), &[v, h.sym_term(h.sym(&dom))]))?;
                let truth = if cx.is_true(e) {
                    Some(true)
                } else if cx.is_false(e) {
                    Some(false)
                } else {
                    membership(cx, e)?
                };
                if truth == Some(false) {
                    continue 'sol;
                }
                // a membership not decided stays with the solution (over the reals, values with parameters get
                // the conditions on their radicands below instead)
                if truth.is_none() && (strict || !with_params(v)) {
                    pending.push(e);
                }
            }
        }
        // the values without the conditions they carry (a member of a family under element(c(1), integers)): the
        // conditions are tested at the values, and a condition kept joins the carried one
        let plain: Vec<T<'h>> = cx
            .as_list(s)
            .unwrap_or(&[])
            .iter()
            .map(|&r| match h.view(r) {
                View::App { head, args: &[x, v] } => match h.view(v) {
                    View::App { args: &[w, _], .. } if head_name(h, v).as_deref() == Some(mc_decide::CONDITIONAL) => h.app(head, &[x, w]),
                    _ => r,
                },
                _ => r,
            })
            .collect();
        let plain = cx.list(&plain);
        for (ci, &c) in conds.iter().enumerate() {
            let v = cx.eval(h.call(h.sym("rewrite"), &[c, plain]))?;
            // a condition undefined at the solution (abs(1/0) < 7 at x = 1) does not hold there
            if ["complex_infinity", "indeterminate", names::FAILURE].iter().any(|n| mentions(h, v, &[h.sym_term(h.sym(n))])) {
                continue 'sol;
            }
            let mut truth = if cx.is_true(v) {
                Some(true)
            } else if cx.is_false(v) {
                Some(false)
            } else {
                None
            };
            if truth.is_none() {
                // the membership of a root object, decided exactly
                truth = membership(cx, v)?;
            }
            if truth.is_none() {
                // a condition on numbers: decided by ball arithmetic at 30 digits, which answers only when the
                // enclosures settle it (a difference whose ball holds 0 stays undecided)
                let nv = cx.eval(h.call(h.sym("n"), &[v, h.int(30)]))?;
                truth = if cx.is_true(nv) {
                    Some(true)
                } else if cx.is_false(nv) {
                    Some(false)
                } else {
                    None
                };
            }
            if truth.is_none() && nonreal_order(cx, v)? {
                // an order relation between numbers that are not real (im > 0 at x = im) does not hold: the
                // relation makes the unknown real
                truth = Some(false);
            }
            if truth.is_none() && !no_facts {
                // decided by the facts of the context through the decision service (-sqrt(positive) > 0 is
                // false; item F3)
                if decider.is_none() {
                    decider = Some(mc_decide::Decider::of_context(cx, &flag)?);
                }
                if let Some(d) = decider.as_mut() {
                    truth = d.truth(cx, v)?;
                }
                if truth.is_none() {
                    // refine's rewritings (a radical of a square under a sign fact) may still decide it
                    let r = cx.eval(h.call(h.sym("refine"), &[v]))?;
                    truth = if cx.is_true(r) { Some(true) } else if cx.is_false(r) { Some(false) } else { None };
                }
            }
            if truth == Some(false) {
                continue 'sol;
            }
            if truth.is_none() {
                if ci < given || strict && with_params(v) {
                    // a condition given with the equations that is not decided at the solution (a condition on
                    // the parameters, or one on numbers no method decides) is kept with it, never dropped
                    pending.push(v);
                } else if strict {
                    // a fact of the context about numbers, not decided: not an integer or rational solution
                    continue 'sol;
                }
            }
        }
        if radical && spurious(cx, &equations, &vars, s)? {
            continue;
        }
        // a value with the imaginary unit and parameters (Cardano's form of a cubic): where it is real is not the
        // condition on its radicands; the answer of `reduce` is taken instead (below)
        if dom == "reals" && !no_facts && vars.len() == 1 && equations.len() == 1 && complex_parametric(h, s, &vars) {
            complex_values = true;
        }
        // over the reals, values with square roots of the parameters: real (generically) where the radicands are
        // positive, the condition from reduce in the parameters (decision 11C.12)
        let s = if dom == "reals" && !no_facts {
            match real_conditions(cx, s, &vars)? {
                Some(t) => t,
                None => continue,
            }
        } else {
            s
        };
        let s = if pending.is_empty() {
            s
        } else {
            let c = if pending.len() == 1 { pending[0] } else { h.call(h.sym("and"), &pending) };
            let rules: Vec<T<'h>> = cx
                .as_list(s)
                .unwrap_or(&[])
                .iter()
                .map(|&r| match h.view(r) {
                    View::App { head, args: &[x, v] } => match h.view(v) {
                        // a carried condition joined with the kept ones
                        View::App { args: &[w, e], .. } if head_name(h, v).as_deref() == Some(mc_decide::CONDITIONAL) => {
                            h.app(head, &[x, h.call(h.sym(mc_decide::CONDITIONAL), &[w, h.call(h.sym("and"), &[c, e])])])
                        }
                        _ => h.app(head, &[x, h.call(h.sym(mc_decide::CONDITIONAL), &[v, c])]),
                    },
                    _ => r,
                })
                .collect();
            cx.eval(cx.list(&rules))?
        };
        kept.push(s);
    }
    // the real solutions of a polynomial equation with parameters whose radical forms are not real-friendly: the
    // cylindrical answer of `reduce` (root objects under conditions on the parameters), when it has that form
    if complex_values && !REAL_BY_REDUCE.with(|f| f.get()) {
        let mut parts = equations.clone();
        parts.extend(conds.iter().copied());
        let c = if parts.len() == 1 { parts[0] } else { h.call(h.sym("and"), &parts) };
        REAL_BY_REDUCE.with(|f| f.set(true));
        let r = cx.eval(h.call(h.sym("reduce"), &[c, vars[0], h.sym_term(h.sym("reals"))]));
        REAL_BY_REDUCE.with(|f| f.set(false));
        let r = distribute_or(cx, r?);
        if let Some(rules) = condition_as_conditional_rules(cx, r, &vars)? {
            return Ok(Some(join_cases(cx, rules, &vars)?));
        }
        // values that are not real where their conditions say: no answer rather than those
        return Ok(Some(failure_unsolved(h, "the real solutions for these parameters are not found")));
    }
    if sort_real {
        // inexact numbers in the equation or the bounds: inexact roots
        if equations.iter().chain(conds.iter()).any(|&t| has_real(h, t)) {
            for s in kept.iter_mut() {
                *s = cx.eval(h.call(h.sym("n"), &[*s]))?;
            }
        }
        sort_by_value(cx, &mut kept)?;
    }
    let l = cx.list(&kept);
    Ok(Some(drop_proven(cx, l)?))
}

/// The solutions `[x -> conditional_expression(v(c(1)), element(c(1), integers))]` replaced by their members
/// `[x -> v(k)]` with machine values in [a, b] (at most 1000 of them; a family whose values are not real, or with
/// more parameters, stays as it is). With `part` (`re`, `abs`) the real parts or the moduli of the members are
/// bounded instead (the members may be complex).
fn expand_families<'h>(cx: &mut NativeCx<'_, '_, 'h>, sols: Vec<T<'h>>, a: f64, b: f64, part: Option<&str>, conds: &[T<'h>]) -> Res<Vec<T<'h>>> {
    let h = cx.heap();
    let of = |e: T<'h>| match part {
        Some(p) => h.call(h.sym(p), &[e]),
        None => e,
    };
    let gen = h.sym_term(h.sym(crate::front::current().gen.as_deref().unwrap_or("c")));
    let mut out = vec![];
    for s in sols {
        let member = (|| -> Option<(T<'h>, T<'h>)> {
            let &[rule] = cx.as_list(s)? else { return None };
            let View::App { args: &[x, v], .. } = h.view(rule) else { return None };
            let View::App { head, args: &[w, _] } = h.view(v) else { return None };
            (head_name(h, v).as_deref() == Some("conditional_expression") && !matches!(h.view(head), View::Int(_))).then_some((x, w))
        })();
        let Some((x, w)) = member else {
            out.push(s);
            continue;
        };
        let c1 = h.app(gen, &[h.int(1)]);
        let c2 = h.app(gen, &[h.int(2)]);
        // members that are not numbers (a parameter in the value: asin(a) + 2 pi c(1)) cannot be placed in [a, b]:
        // the family stays (with its conditions), never "no member is real"
        let mut ps = vec![];
        symbols(h, w, &[x], &mut ps);
        if ps.iter().any(|&p| p != gen) {
            out.push(s);
            continue;
        }
        if mentions(h, w, &[c2]) {
            // two parameters (a family nested in a family): the members with |c(k)| <= 6 in [a, b]
            let mut seen: Vec<f64> = vec![];
            for k1 in -6..=6i64 {
                for k2 in -6..=6i64 {
                    cx.tick(1)?;
                    let rs = cx.list(&[h.call(h.sym(names::RULE), &[c1, h.int(k1)]), h.call(h.sym(names::RULE), &[c2, h.int(k2)])]);
                    let e = cx.eval(h.call(h.sym("rewrite"), &[w, rs]))?;
                    let n = cx.eval(h.call(h.sym("n"), &[of(e)]))?;
                    let f = match h.view(n) {
                        View::Real(f) => f,
                        View::Int(i) => i as f64,
                        _ => continue,
                    };
                    if f >= a - 1e-12 && f <= b + 1e-12 && !seen.iter().any(|g| (g - f).abs() <= 1e-10 * (1.0 + f.abs())) {
                        seen.push(f);
                        out.push(cx.list(&[h.call(h.sym(names::RULE), &[x, e])]));
                    }
                }
            }
            continue;
        }
        let at = |cx: &mut NativeCx<'_, '_, 'h>, k: i64| -> Res<(T<'h>, Option<f64>)> {
            let r = h.call(h.sym(names::RULE), &[c1, h.int(k)]);
            let e = cx.eval(h.call(h.sym("rewrite"), &[w, r]))?;
            let n = cx.eval(h.call(h.sym("n"), &[of(e)]))?;
            Ok((e, match h.view(n) {
                View::Real(f) => Some(f),
                View::Int(i) => Some(i as f64),
                _ => None,
            }))
        };
        // the members from c(1) = 0 outwards in both directions; a direction ends when three real values in a row
        // lie outside [a, b] moving away from it (the families of solve are monotone in c(1) far out: linear, or
        // a root of a linear function), or after 50 non-real values in a row (sqrt(-pi/2 + 2 pi c) for c <= 0);
        // more than 1000 steps keeps the family as it is
        let dist = |f: f64| if f < a - 1e-12 { a - f } else if f > b + 1e-12 { f - b } else { 0.0 };
        let mut members = vec![];
        let mut complete = true;
        for dir in [1i64, -1] {
            let (mut away, mut nonreal, mut last, mut failing) = (0, 0, None::<f64>, 0);
            let start = if dir == 1 { 0 } else { 1 };
            let mut ended = false;
            for j in start..=1000i64 {
                cx.tick(1)?;
                let (e, f) = at(cx, dir * j)?;
                match f.filter(|f| f.is_finite()) {
                    Some(f) => {
                        nonreal = 0;
                        let d = dist(f);
                        if d == 0.0 {
                            let m = cx.list(&[h.call(h.sym(names::RULE), &[x, e])]);
                            // members that converge inside [a, b] (sqrt(1 + 1/c) -> 1): the other conditions
                            // end the direction once 20 in a row are false there (they are filtered later)
                            if !conds.is_empty() {
                                let all = if conds.len() == 1 { conds[0] } else { h.call(h.sym("and"), conds) };
                                let v = cx.eval(h.call(h.sym("n"), &[h.call(h.sym("rewrite"), &[all, m])]))?;
                                failing = if cx.is_false(v) { failing + 1 } else { 0 };
                            }
                            members.push(m);
                            away = 0;
                            if failing >= 20 {
                                ended = true;
                                break;
                            }
                        } else if last.is_some_and(|l| d > dist(l)) {
                            away += 1;
                        } else {
                            away = 0;
                        }
                        last = Some(f);
                        if away >= 3 {
                            ended = true;
                            break;
                        }
                    }
                    None => {
                        nonreal += 1;
                        if nonreal > 50 {
                            ended = true;
                            break;
                        }
                    }
                }
            }
            complete &= ended;
        }
        if complete {
            out.extend(members);
        } else {
            out.push(s);
        }
    }
    Ok(out)
}

/// Is `v` an order relation `a < b` (or `<=`, `>`, `>=`) between numeric values whose difference is not real?
/// (Its imaginary part is a nonzero number at machine precision, well above rounding.)
fn nonreal_order<'h>(cx: &mut NativeCx<'_, '_, 'h>, v: T<'h>) -> Res<bool> {
    let h = cx.heap();
    if !matches!(head_name(h, v).as_deref(), Some("less" | "greater" | "less_equal" | "greater_equal")) {
        return Ok(false);
    }
    let View::App { args: &[a, b], .. } = h.view(v) else { return Ok(false) };
    let d = h.call(h.sym(names::ADD), &[a, h.call(h.sym(names::MUL), &[h.int(-1), b])]);
    let nd = cx.eval(h.call(h.sym("n"), &[d]))?;
    let im = cx.eval(h.call(h.sym("im_part"), &[nd]))?;
    let re = cx.eval(h.call(h.sym("re"), &[nd]))?;
    Ok(match (h.view(im), h.view(re)) {
        (View::Real(i), View::Real(r)) => i.is_finite() && i.abs() > 1e-10 * (1.0 + r.abs()),
        (View::Real(i), View::Int(r)) => i.is_finite() && i.abs() > 1e-10 * (1.0 + (r as f64).abs()),
        (View::Int(i), _) => i != 0,
        _ => false,
    })
}

/// The machine value of the single rule's value of a solution `[x -> v]`.
fn numeric_value<'h>(cx: &mut NativeCx<'_, '_, 'h>, s: T<'h>) -> Res<Option<f64>> {
    let h = cx.heap();
    let Some(&[rule]) = cx.as_list(s) else { return Ok(None) };
    let View::App { args: &[_, v], .. } = h.view(rule) else { return Ok(None) };
    let nv = cx.eval(h.call(h.sym("n"), &[v]))?;
    Ok(match h.view(nv) {
        View::Real(f) => Some(f),
        View::Int(k) => Some(k as f64),
        _ => None,
    })
}

/// Solutions `[x -> v]` with real values in increasing order (others keep their place at the end).
fn sort_by_value<'h>(cx: &mut NativeCx<'_, '_, 'h>, sols: &mut Vec<T<'h>>) -> Res<()> {
    let mut keyed = Vec::with_capacity(sols.len());
    for &s in sols.iter() {
        keyed.push((numeric_value(cx, s)?.unwrap_or(f64::INFINITY), s));
    }
    keyed.sort_by(|a, b| a.0.total_cmp(&b.0));
    *sols = keyed.into_iter().map(|k| k.1).collect();
    Ok(())
}

/// Does `t` have a machine or ball real?
fn has_real<'h>(h: &'h impl Store, t: T<'h>) -> bool {
    let mut stack = mc_api::walk::Walk::new(t);
    while let Some(u) = stack.pop() {
        match h.view(u) {
            View::Real(_) | View::Ball { .. } => return true,
            View::App { args, .. } => stack.extend(args.iter().copied()),
            _ => {}
        }
    }
    false
}

/// Does `t` have a function of `x` other than sums, products and powers with constant exponents?
fn transcendental<'h>(h: &'h impl Store, t: T<'h>, x: T<'h>) -> bool {
    let mut stack = mc_api::walk::Walk::new(t);
    while let Some(u) = stack.pop() {
        let View::App { head, args } = h.view(u) else { continue };
        if !mentions(h, u, &[x]) {
            continue;
        }
        let name = match h.view(head) {
            View::Sym(s) => h.sym_name(s).to_string(),
            _ => return true,
        };
        match name.as_str() {
            n if n == names::ADD || n == names::MUL => stack.extend(args.iter().copied()),
            n if n == names::POW => {
                if args.len() != 2 || mentions(h, args[1], &[x]) {
                    return true;
                }
                stack.push(args[0]);
            }
            _ => return true,
        }
    }
    false
}

/// A relation `l op r` linear in `x` with numeric coefficients (`a x + b op 0`, a != 0, or its negation `not(...)`)
/// as `x op' v`: (upper bound, v).
fn linear_bound<'h>(cx: &mut NativeCx<'_, '_, 'h>, x: T<'h>, c: T<'h>) -> Res<Option<(bool, T<'h>)>> {
    let h = cx.heap();
    let (c, negated) = match (head_name(h, c).as_deref(), h.view(c)) {
        (Some("not"), View::App { args: &[inner], .. }) => (inner, true),
        _ => (c, false),
    };
    let Some(name) = head_name(h, c) else { return Ok(None) };
    let View::App { args: &[l, r], .. } = h.view(c) else { return Ok(None) };
    // a < b: upper bound on (a - b)/coef when coef > 0
    let less = match name.as_str() {
        "less" | "less_equal" => true,
        "greater" | "greater_equal" => false,
        _ => return Ok(None),
    };
    let d = cx.eval(h.call(h.sym(names::ADD), &[l, h.call(h.sym(names::MUL), &[h.int(-1), r])]))?;
    let cl = cx.eval(h.call(h.sym("coefficient_list"), &[d, x]))?;
    let Some(&[b, a]) = cx.as_list(cl) else { return Ok(None) };
    if mentions(h, a, &[x]) || mentions(h, b, &[x]) {
        return Ok(None);
    }
    let na = cx.eval(h.call(h.sym("n"), &[a]))?;
    let sa = match h.view(na) {
        View::Real(f) if f != 0.0 && f.is_finite() => f > 0.0,
        View::Int(k) if k != 0 => k > 0,
        _ => return Ok(None),
    };
    let v = cx.eval(h.call(h.sym(names::MUL), &[h.int(-1), b, h.call(h.sym("pow"), &[a, h.int(-1)])]))?;
    // a x + b < 0 with a > 0: x < -b/a (an upper bound); a negation or a < 0 turns it
    Ok(Some((less == sa && !negated || less != sa && negated, v)))
}

/// The real bounds `(lo, hi)` of `x` the conditions `x < v`, `v <= x`, `2 x - pi <= 0`, `not(x < 1)`, ... give
/// (numeric values).
fn real_bounds<'h>(cx: &mut NativeCx<'_, '_, 'h>, x: T<'h>, conds: &[T<'h>], real: bool) -> Res<(Option<f64>, Option<f64>)> {
    let h = cx.heap();
    let (mut lo, mut hi) = (None::<f64>, None::<f64>);
    for &c in conds {
        let Some(name) = head_name(h, c) else { continue };
        let simple = match h.view(c) {
            View::App { args: &[l, r], .. } => match (name.as_str(), l == x, r == x) {
                ("less" | "less_equal", true, false) => Some((true, r)),
                ("greater" | "greater_equal", true, false) => Some((false, r)),
                ("less" | "less_equal", false, true) => Some((false, l)),
                ("greater" | "greater_equal", false, true) => Some((true, l)),
                _ => None,
            },
            _ => None,
        };
        // abs(x) < v (v > abs(x)) for a real x: -v < x < v, the lower bound here and the upper one below (for a
        // complex x it bounds the modulus, not the real part)
        let abs_x = h.call(h.sym("abs"), &[x]);
        let abs_bound = if !real { None } else { match h.view(c) {
            View::App { args: &[l, r], .. } => match (name.as_str(), l == abs_x, r == abs_x) {
                ("less" | "less_equal", true, false) => Some(r),
                ("greater" | "greater_equal", false, true) => Some(l),
                _ => None,
            },
            _ => None,
        } };
        if let Some(v) = abs_bound {
            let nv = cx.eval(h.call(h.sym("n"), &[v]))?;
            if let Some(f) = match h.view(nv) {
                View::Real(f) if f.is_finite() => Some(f),
                View::Int(k) => Some(k as f64),
                _ => None,
            } {
                lo = Some(lo.map_or(-f, |b: f64| b.max(-f)));
            }
        }
        let found = match (simple, abs_bound) {
            (Some(s), _) => Some(s),
            (None, Some(v)) => Some((true, v)),
            (None, None) => linear_bound(cx, x, c)?,
        };
        let Some((upper, v)) = found else { continue };
        let nv = cx.eval(h.call(h.sym("n"), &[v]))?;
        let f = match h.view(nv) {
            View::Real(f) if f.is_finite() => f,
            View::Int(k) => k as f64,
            _ => continue,
        };
        if upper {
            hi = Some(hi.map_or(f, |b: f64| b.min(f)));
        } else {
            lo = Some(lo.map_or(f, |b: f64| b.max(f)));
        }
    }
    Ok((lo, hi))
}

/// A bound on |x| from `euler_phi(x) == n` among the equations or `euler_phi(x) <= n` (`< n`) among the conditions
/// (n a nonnegative integer): phi(m) >= sqrt(m/2) for m >= 1 (Hardy and Wright, *An Introduction to the Theory of
/// Numbers*, section 18.4; phi(-m) = phi(m)), so |x| <= 2 n^2.
fn totient_bound<'h>(h: &'h mc_core::Heap, x: T<'h>, equations: &[T<'h>], conds: &[T<'h>]) -> Option<i64> {
    let phi_of_x = |t: T<'h>| matches!(h.view(t), View::App { args: &[a], .. } if a == x && head_name(h, t).as_deref() == Some("euler_phi"));
    let mut best: Option<i64> = None;
    for &c in equations.iter().chain(conds) {
        let Some(name) = head_name(h, c) else { continue };
        let View::App { args: &[l, r], .. } = h.view(c) else { continue };
        let n = match name.as_str() {
            "equal" if phi_of_x(l) => r,
            "equal" if phi_of_x(r) => l,
            "less_equal" | "less" if phi_of_x(l) => r,
            "greater_equal" | "greater" if phi_of_x(r) => l,
            _ => continue,
        };
        let View::Int(n) = h.view(n) else { continue };
        if !(0..=1_000_000).contains(&n) {
            continue;
        }
        let b = 2 * n * n;
        best = Some(best.map_or(b, |a| a.min(b)));
    }
    best
}

/// The integer bounds of `x` the conditions give: `(lo, hi)` (inclusive).
fn bounds<'h>(cx: &mut NativeCx<'_, '_, 'h>, x: T<'h>, conds: &[T<'h>]) -> Res<(Option<i64>, Option<i64>)> {
    let h = cx.heap();
    let (mut lo, mut hi) = (None::<i64>, None::<i64>);
    for &c in conds {
        let Some(name) = head_name(h, c) else { continue };
        let View::App { args: &[l, r], .. } = h.view(c) else { continue };
        // x op v or v op x, with v a real number
        let (op, v) = if l == x {
            (name.clone(), r)
        } else if r == x {
            let flipped = match name.as_str() {
                "less" => "greater",
                "less_equal" => "greater_equal",
                "greater" => "less",
                "greater_equal" => "less_equal",
                _ => continue,
            };
            (flipped.to_string(), l)
        } else {
            continue;
        };
        let nv = cx.eval(h.call(h.sym("n"), &[v]))?;
        let View::Real(f) = h.view(nv) else {
            if let View::Int(k) = h.view(nv) {
                let f = k as f64;
                apply_bound(&op, f, &mut lo, &mut hi);
            }
            continue;
        };
        apply_bound(&op, f, &mut lo, &mut hi);
    }
    Ok((lo, hi))
}

fn apply_bound(op: &str, f: f64, lo: &mut Option<i64>, hi: &mut Option<i64>) {
    if !f.is_finite() || f.abs() > 1e12 {
        return;
    }
    let (new_lo, new_hi) = match op {
        "greater" => (Some(f.floor() as i64 + 1), None),
        "greater_equal" => (Some(f.ceil() as i64), None),
        "less" => (None, Some(f.ceil() as i64 - 1)),
        "less_equal" => (None, Some(f.floor() as i64)),
        _ => (None, None),
    };
    if let Some(a) = new_lo {
        *lo = Some(lo.map_or(a, |b| b.max(a)));
    }
    if let Some(a) = new_hi {
        *hi = Some(hi.map_or(a, |b| b.min(a)));
    }
}

/// The integer bounds carried along the order relations between two of the variables (`a < b` with `b <= 14` gives
/// `a <= 13`, and `10 < a` gives `11 < b`), repeated until nothing changes (at most once per variable and once more).
fn chain_bounds<'h>(h: &'h impl Store, vars: &[T<'h>], conds: &[T<'h>], bs: &mut [(Option<i64>, Option<i64>)]) {
    // (i, j, strict): x_i < x_j or x_i <= x_j
    let mut rels = vec![];
    for &c in conds {
        let View::App { args: &[l, r], .. } = h.view(c) else { continue };
        let (Some(i), Some(j)) = (vars.iter().position(|&v| v == l), vars.iter().position(|&v| v == r)) else { continue };
        match head_name(h, c).as_deref() {
            Some("less") => rels.push((i, j, 1)),
            Some("less_equal") => rels.push((i, j, 0)),
            Some("greater") => rels.push((j, i, 1)),
            Some("greater_equal") => rels.push((j, i, 0)),
            _ => {}
        }
    }
    for _ in 0..=vars.len() {
        let mut changed = false;
        for &(i, j, s) in &rels {
            if let Some(hj) = bs[j].1 {
                let v = hj - s;
                if bs[i].1.is_none_or(|hi| v < hi) {
                    bs[i].1 = Some(v);
                    changed = true;
                }
            }
            if let Some(li) = bs[i].0 {
                let v = li + s;
                if bs[j].0.is_none_or(|lo| v > lo) {
                    bs[j].0 = Some(v);
                    changed = true;
                }
            }
        }
        if !changed {
            break;
        }
    }
}

/// The integer points of the box the conditions give at which every equation and condition is `true`.
fn search_box<'h>(cx: &mut NativeCx<'_, '_, 'h>, vars: &[T<'h>], equations: &[T<'h>], conds: &[T<'h>]) -> Res<Option<T<'h>>> {
    let h = cx.heap();
    let mut ranges = vec![];
    let mut size: i64 = 1;
    let mut bs = vec![];
    for &x in vars {
        bs.push(bounds(cx, x, conds)?);
    }
    chain_bounds(h, vars, conds, &mut bs);
    let los: Vec<Option<i64>> = bs.iter().map(|b| b.0).collect();
    // bounds the equations give (a sum of nonnegative terms equal to a constant)
    let eq_bounds = crate::bounds::equation_bounds(h, vars, &los, equations);
    for ((&(lo, hi), eb), &x) in bs.iter().zip(&eq_bounds).zip(vars) {
        let eb = match (*eb, totient_bound(h, x, equations, conds)) {
            (Some(a), Some(b)) => Some(a.min(b)),
            (a, b) => a.or(b),
        };
        let (lo, hi) = match eb {
            Some(b) => (Some(lo.map_or(-b, |l| l.max(-b))), Some(hi.map_or(b, |u| u.min(b)))),
            None => (lo, hi),
        };
        let (Some(lo), Some(hi)) = (lo, hi) else { return Ok(None) };
        if hi < lo {
            return Ok(Some(cx.list(&[])));
        }
        size = size.saturating_mul(hi - lo + 1);
        if size > MAX_BOX {
            return Ok(None);
        }
        ranges.push((lo, hi));
    }
    let all: Vec<T<'h>> = equations.iter().chain(conds).copied().collect();
    let test = h.call(h.sym("and"), &all);
    let mut point: Vec<i64> = ranges.iter().map(|r| r.0).collect();
    let mut out = vec![];
    loop {
        cx.tick(1)?;
        let rules: Vec<T<'h>> = vars.iter().zip(&point).map(|(&x, &v)| h.call(h.sym(names::RULE), &[x, h.int(v)])).collect();
        let rl = cx.list(&rules);
        let v = cx.eval(h.call(h.sym("rewrite"), &[test, rl]))?;
        if cx.is_true(v) {
            out.push(rl);
        }
        // the next point (the last unknown fastest)
        let mut k = point.len();
        loop {
            if k == 0 {
                return Ok(Some(cx.list(&out)));
            }
            k -= 1;
            if point[k] < ranges[k].1 {
                point[k] += 1;
                break;
            }
            point[k] = ranges[k].0;
        }
    }
}

/// `reduce` for what the one-variable algorithm does not take: several unknowns (equations only, or over the
/// integers), or one unknown over the integers; the solutions of [`solve`] as `x == a and y == b or ...`. A list of
/// one unknown is that unknown. `None` leaves the call to the one-variable algorithm.
pub fn reduce<'h>(cx: &mut NativeCx<'_, '_, 'h>, args: &[T<'h>]) -> Res<Option<T<'h>>> {
    let h = cx.heap();
    let (cond, xs, dom) = match args {
        [c, x] => (*c, *x, None),
        [c, x, d] => (*c, *x, Some(*d)),
        _ => return Ok(None),
    };
    let dom_name = dom.and_then(|d| match h.view(d) {
        View::Sym(s) => Some(h.sym_name(s).to_string()),
        _ => None,
    });
    // conditions on the real and imaginary parts of one complex variable z (re(z), im_part(z)): the region in the
    // real plane (x, y) = (re z, im z), the answer written back in re(z) and im_part(z)
    if matches!(h.view(xs), View::Sym(_)) && matches!(dom_name.as_deref(), None | Some("complexes")) {
        let re_z = h.call(h.sym("re"), &[xs]);
        let im_z = h.call(h.sym("im_part"), &[xs]);
        if mentions(h, cond, &[re_z]) || mentions(h, cond, &[im_z]) {
            let (px, py) = (h.sym_term(h.sym("reduce`re")), h.sym_term(h.sym("reduce`im")));
            let fwd = cx.list(&[h.call(h.sym(names::RULE), &[re_z, px]), h.call(h.sym(names::RULE), &[im_z, py])]);
            let cond = split_points(cx, cond, xs)?;
            let c = cx.eval(h.call(h.sym("rewrite"), &[cond, fwd]))?;
            if !mentions(h, c, &[xs]) {
                let r = cx.eval(h.call(h.sym("reduce"), &[c, cx.list(&[px, py]), h.sym_term(h.sym("reals"))]))?;
                if !matches!(head_name(h, r).as_deref(), Some("failure" | "reduce")) {
                    let back = cx.list(&[h.call(h.sym(names::RULE), &[px, re_z]), h.call(h.sym(names::RULE), &[py, im_z])]);
                    return Ok(Some(cx.eval(h.call(h.sym("rewrite"), &[r, back]))?));
                }
            }
        }
    }
    if let Some([x]) = cx.as_list(xs) {
        let mut a = vec![cond, *x];
        a.extend(dom);
        return Ok(Some(cx.eval(h.call(h.sym("reduce"), &a))?));
    }
    // a signed domain (item F3): the unsigned domain and the sign condition on each variable
    if let Some((base, rel)) = dom_name.as_deref().and_then(signed_domain) {
        let vars: Vec<T<'h>> = match cx.as_list(xs) {
            Some(v) => v.to_vec(),
            None => vec![xs],
        };
        let mut conj = vec![cond];
        conj.extend(vars.iter().map(|&v| h.call(h.sym(rel), &[v, h.int(0)])));
        let c = h.call(h.sym("and"), &conj);
        return Ok(Some(cx.eval(h.call(h.sym("reduce"), &[c, xs, h.sym_term(h.sym(base))]))?));
    }
    // a signed rational domain: over the rationals, then the sign condition over the reals
    if let Some(rel) = dom_name.as_deref().and_then(signed_rationals) {
        if matches!(h.view(xs), View::Sym(_)) {
            let r = cx.eval(h.call(h.sym("reduce"), &[cond, xs, h.sym_term(h.sym("rationals"))]))?;
            if matches!(head_name(h, r).as_deref(), Some("failure" | "reduce")) {
                return rational_points(cx, cond, xs, rel);
            }
            let c = h.call(h.sym("and"), &[r, h.call(h.sym(rel), &[xs, h.int(0)])]);
            return Ok(Some(cx.eval(h.call(h.sym("reduce"), &[c, xs, h.sym_term(h.sym("reals"))]))?));
        }
    }
    let several = cx.as_list(xs).is_some();
    let integers = dom_name.as_deref() == Some("integers");
    if dom_name.as_deref() == Some("rationals") && !several {
        if let Some(t) = rational_roots(cx, cond, xs)? {
            return Ok(Some(t));
        }
    }
    if integers && !several {
        if let Some(t) = sparse_integer_roots(cx, cond, xs)? {
            return Ok(Some(t));
        }
    }
    // one variable over the rationals or the complexes: equations (with `!=`, which is no order relation) only,
    // through solve with the domain; without a domain, equations alone are over the complexes too (the default:
    // x^2 + 1 == 0 has the roots -i and i, not none, and x^4 == 1 and x != 1 keeps -i and i)
    let equations_only = || {
        let mut parts = vec![];
        conjuncts(h, cond, &mut parts);
        parts.iter().any(|&p| head_name(h, p).as_deref() == Some("equal"))
            && parts.iter().all(|&p| matches!(head_name(h, p).as_deref(), Some("equal" | "unequal")))
    };
    // one equation in exponentials of the unknown in a strip of its real part: its families (exact: every member
    // lies in the strip)
    if !several && matches!(dom_name.as_deref(), None | Some("complexes")) && matches!(h.view(xs), View::Sym(_)) {
        let mut parts = vec![];
        conjuncts(h, cond, &mut parts);
        let (eqs, conds): (Vec<T<'h>>, Vec<T<'h>>) = parts.into_iter().partition(|&p| head_name(h, p).as_deref() == Some("equal"));
        if let [eq] = eqs.as_slice() {
            if let (View::App { args: &[l, r], .. }, false) = (h.view(*eq), conds.is_empty()) {
                let f = cx.eval(h.call(h.sym(names::ADD), &[l, h.call(h.sym(names::MUL), &[h.int(-1), r])]))?;
                let complex = crate::front::Settings { reals: Some(false), ..Default::default() };
                let _complex = crate::front::Scope::enter(&complex);
                if let Some(sols) = crate::strip::solve(cx, f, xs, &conds)? {
                    return Ok(Some(rules_as_condition(cx, sols).unwrap_or(sols)));
                }
            }
        }
    }
    if !several && (matches!(dom_name.as_deref(), Some("rationals" | "complexes")) || dom.is_none() && equations_only()) {
        if !equations_only() {
            return Ok(None);
        }
        let d = dom.unwrap_or_else(|| h.sym_term(h.sym("complexes")));
        let Some(sols) = solve(cx, &[cond, xs, d, no_facts_option(h)])? else { return Ok(None) };
        return Ok(Some(rules_as_condition(cx, sols).unwrap_or(sols)));
    }
    if !several && !integers {
        return Ok(None);
    }
    let mut parts = vec![];
    conjuncts(h, cond, &mut parts);
    let only_equations = parts.iter().all(|&p| head_name(h, p).as_deref() == Some("equal"));
    if !only_equations && !integers {
        return Ok(None);
    }
    let d = dom.unwrap_or_else(|| h.sym_term(h.sym("complexes")));
    let sols = match solve(cx, &[cond, xs, d, no_facts_option(h)])? {
        Some(s) => s,
        None if only_equations => cx.eval(h.call(h.sym("solve"), &[cond, xs]))?,
        None => return Ok(None),
    };
    Ok(rules_as_condition(cx, sols))
}

/// The most bits an exact value p(d) at a candidate root may take.
const MAX_EXACT_BITS: f64 = 200_000.0;
/// The most candidate roots (divisors of the trailing coefficients) tried.
const MAX_CANDIDATES: usize = 20_000;

/// The integer roots of one polynomial equation in `x` (integer coefficients), with conditions that are decided at
/// each root, for polynomials of any degree with few terms (`x^999997 - 25 x^12345 + 24 x`). Each factor of the
/// equation as written is taken alone: after x^k is divided out, an integer root d != 0 divides the constant term
/// a_0 (the rational root theorem). A candidate is no root when one term outweighs the sum of the others (compared
/// through log2 |a_i| + e_i log2 |d| with a margin of a bit), or when the value is not 0 modulo a prime (power_mod);
/// otherwise p(d) is computed exactly when it has at most [`MAX_EXACT_BITS`] bits, else there is no answer here.
/// `x == r1 or x == r2 ...` in increasing order, `false` for none; `None` when the equation is not of this shape.
fn sparse_integer_roots<'h>(cx: &mut NativeCx<'_, '_, 'h>, cond: T<'h>, x: T<'h>) -> Res<Option<T<'h>>> {
    let h = cx.heap();
    if !matches!(h.view(x), View::Sym(_)) {
        return Ok(None);
    }
    let mut parts = vec![];
    conjuncts(h, cond, &mut parts);
    let (eqs, others): (Vec<T<'h>>, Vec<T<'h>>) = parts.into_iter().partition(|&p| head_name(h, p).as_deref() == Some("equal"));
    let [eq] = eqs[..] else { return Ok(None) };
    let View::App { args: &[l, r], .. } = h.view(eq) else { return Ok(None) };
    let ar = mc_arith::Arith::new(h);
    let p = cx.eval(ar.sub(l, r))?;
    // the factors as written
    let factors: Vec<T<'h>> = match h.view(p) {
        View::App { head, args } if head == h.sym_term(h.sym(names::MUL)) => args.to_vec(),
        _ => vec![p],
    };
    let mut roots: Vec<mc_arith::num::Int> = vec![];
    let mut sparse = false;
    for f in factors {
        let f = match h.view(f) {
            View::App { head, args: &[b, e] } if head == h.sym_term(h.sym(names::POW)) && matches!(h.view(e), View::Int(k) if k > 0) => b,
            _ => f,
        };
        let Some(terms) = sparse_terms(cx, f, x)? else { return Ok(None) };
        if terms.is_empty() {
            return Ok(None); // the zero polynomial: every integer
        }
        let top = terms.iter().map(|t| t.0).max().unwrap_or(0);
        sparse |= top > 60;
        let Some(rs) = factor_integer_roots(cx, &terms)? else { return Ok(None) };
        for d in rs {
            if !roots.contains(&d) {
                roots.push(d);
            }
        }
    }
    // only the high-degree sparse case: the general path does the rest
    if !sparse {
        return Ok(None);
    }
    roots.sort_by(|a, b| a.cmp_int(b));
    let mut kept = vec![];
    for d in roots {
        let v = ar.integer(&d);
        let rule = h.call(h.sym(names::RULE), &[x, v]);
        let mut ok = true;
        for &c in &others {
            let t = cx.eval(h.call(h.sym("rewrite"), &[c, rule]))?;
            if t == h.sym_term(h.sym(names::FALSE)) {
                ok = false;
                break;
            }
            if t != h.sym_term(h.sym(names::TRUE)) {
                return Ok(None);
            }
        }
        if ok {
            kept.push(h.call(h.sym("equal"), &[x, v]));
        }
    }
    Ok(Some(match kept.len() {
        0 => h.sym_term(h.sym(names::FALSE)),
        1 => kept[0],
        _ => h.call(h.sym("or"), &kept),
    }))
}

/// The rational roots of one polynomial equation in `x` with rational coefficients, with conditions decided at
/// each root (`reduce(p == 0 and ..., x, rationals)`), without factoring p: each factor as written, cleared of
/// denominators, goes to [`factor_rational_roots`]. `x == r1 or x == r2 ...` in increasing order, `false` for none;
/// `None` when the equation is not of this shape or a candidate cannot be decided.
fn rational_roots<'h>(cx: &mut NativeCx<'_, '_, 'h>, cond: T<'h>, x: T<'h>) -> Res<Option<T<'h>>> {
    let h = cx.heap();
    if !matches!(h.view(x), View::Sym(_)) {
        return Ok(None);
    }
    let mut parts = vec![];
    conjuncts(h, cond, &mut parts);
    let (eqs, others): (Vec<T<'h>>, Vec<T<'h>>) = parts.into_iter().partition(|&p| head_name(h, p).as_deref() == Some("equal"));
    let [eq] = eqs[..] else { return Ok(None) };
    let View::App { args: &[l, r], .. } = h.view(eq) else { return Ok(None) };
    let ar = mc_arith::Arith::new(h);
    // the numerator over a common denominator: integer coefficients
    let p = cx.eval(h.call(h.sym("numerator"), &[h.call(h.sym("together"), &[ar.sub(l, r)])]))?;
    let factors: Vec<T<'h>> = match h.view(p) {
        View::App { head, args } if head == h.sym_term(h.sym(names::MUL)) => args.to_vec(),
        _ => vec![p],
    };
    let mut roots: Vec<T<'h>> = vec![];
    for f in factors {
        let f = match h.view(f) {
            View::App { head, args: &[b, e] } if head == h.sym_term(h.sym(names::POW)) && matches!(h.view(e), View::Int(k) if k > 0) => b,
            _ => f,
        };
        let Some(terms) = sparse_terms(cx, f, x)? else { return Ok(None) };
        if terms.is_empty() {
            return Ok(None); // the zero polynomial: every rational
        }
        let n = terms.iter().map(|t| t.0).max().unwrap_or(0);
        if n == 0 {
            continue; // a nonzero constant factor
        }
        let Some(rs) = factor_rational_roots(cx, &terms)? else { return Ok(None) };
        roots.extend(rs);
    }
    // increasing order (exact rationals)
    let mut keyed = vec![];
    for v in roots {
        let Some(q) = ar.num(v).and_then(|n| n.as_rat().cloned()) else { return Ok(None) };
        keyed.push((q, v));
    }
    keyed.sort_by(|a, b| a.0.cmp_value(&b.0));
    keyed.dedup_by(|a, b| a.0.cmp_value(&b.0) == std::cmp::Ordering::Equal);
    let mut kept = vec![];
    for (_, v) in keyed {
        let rule = h.call(h.sym(names::RULE), &[x, v]);
        let mut ok = true;
        for &c in &others {
            let t = cx.eval(h.call(h.sym("rewrite"), &[c, rule]))?;
            if t == h.sym_term(h.sym(names::FALSE)) {
                ok = false;
                break;
            }
            if t != h.sym_term(h.sym(names::TRUE)) {
                return Ok(None);
            }
        }
        if ok {
            kept.push(h.call(h.sym("equal"), &[x, v]));
        }
    }
    Ok(Some(match kept.len() {
        0 => h.sym_term(h.sym(names::FALSE)),
        1 => kept[0],
        _ => h.call(h.sym("or"), &kept),
    }))
}

/// The rational roots of sum a_i x^(e_i) with integer a_i (the rational root theorem): a root u/v in lowest terms
/// other than 0 has u dividing the lowest coefficient a_l and v dividing the leading one a_n (after x^l is divided
/// out). Each candidate is tested by the value of v^n p(u/v) = sum a_i u^i v^(n-i): first modulo two primes (a
/// nonzero residue rules it out), then exactly when it has at most [`MAX_EXACT_BITS`] bits; `None` when there are
/// more than [`MAX_CANDIDATES`] candidates or a value would be larger.
fn factor_rational_roots<'h>(cx: &mut NativeCx<'_, '_, 'h>, terms: &[(u64, mc_arith::num::Int)]) -> Res<Option<Vec<T<'h>>>> {
    use mc_arith::num::Int;
    let h = cx.heap();
    let ar = mc_arith::Arith::new(h);
    let low = terms.iter().map(|t| t.0).min().unwrap_or(0);
    let mut out = vec![];
    if low > 0 {
        out.push(h.int(0));
    }
    let ts: Vec<(u64, Int)> = terms.iter().map(|(e, c)| (e - low, c.clone())).collect();
    let n = ts.iter().map(|t| t.0).max().unwrap_or(0);
    if n == 0 {
        return Ok(Some(out));
    }
    let (Some(a0), Some(an)) = (ts.iter().find(|t| t.0 == 0).map(|t| t.1.clone()), ts.iter().find(|t| t.0 == n).map(|t| t.1.clone())) else {
        return Ok(None);
    };
    let divisors = |cx: &mut NativeCx<'_, '_, 'h>, a: &Int| -> Res<Option<Vec<T<'h>>>> {
        let t = ar.integer(&Int::from_nat(a.mag.clone()));
        let ds = cx.eval(h.call(h.sym("divisors"), &[t]))?;
        Ok(cx.as_list(ds).map(|d| d.to_vec()))
    };
    let (Some(us), Some(vs)) = (divisors(cx, &a0)?, divisors(cx, &an)?) else { return Ok(None) };
    if us.len().saturating_mul(vs.len()) > MAX_CANDIDATES {
        return Ok(None);
    }
    let ubits = |t: T<'h>| ar.num(t).and_then(|q| q.as_rat().cloned()).map(|q| log2_bounds(&q.num).1).unwrap_or(f64::INFINITY);
    let cbits = ts.iter().map(|(_, c)| log2_bounds(c).1).fold(0.0, f64::max);
    for &v in &vs {
        for &u0 in &us {
            let g = cx.eval(h.call(h.sym("gcd"), &[u0, v]))?;
            if g != h.int(1) && !matches!(h.view(g), View::Int(1)) {
                continue;
            }
            for u in [u0, cx.eval(ar.neg(u0))?] {
                cx.tick(ts.len() as u64)?;
                // v^n p(u/v) modulo two primes
                let mut zero_mod = true;
                for p in [2_147_483_647i64, 2_305_843_009_213_693_951] {
                    let pt = h.int(p);
                    let mut sum = vec![];
                    for (e, c) in &ts {
                        let pu = h.call(h.sym("power_mod"), &[u, h.int(*e as i64), pt]);
                        let pv = h.call(h.sym("power_mod"), &[v, h.int((n - e) as i64), pt]);
                        sum.push(h.call(h.sym(names::MUL), &[ar.integer(c), pu, pv]));
                    }
                    let r = cx.eval(h.call(h.sym("mod"), &[h.call(h.sym(names::ADD), &sum), pt]))?;
                    if r != h.int(0) && !matches!(h.view(r), View::Int(0)) {
                        zero_mod = false;
                        break;
                    }
                }
                if !zero_mod {
                    continue;
                }
                if cbits + n as f64 * ubits(u).max(ubits(v)) > MAX_EXACT_BITS {
                    return Ok(None);
                }
                let mut sum = vec![];
                for (e, c) in &ts {
                    let pu = h.call(h.sym(names::POW), &[u, h.int(*e as i64)]);
                    let pv = h.call(h.sym(names::POW), &[v, h.int((n - e) as i64)]);
                    sum.push(h.call(h.sym(names::MUL), &[ar.integer(c), pu, pv]));
                }
                let r = cx.eval(h.call(h.sym(names::ADD), &sum))?;
                if r == h.int(0) || matches!(h.view(r), View::Int(0)) {
                    out.push(cx.eval(h.call(h.sym(names::MUL), &[u, h.call(h.sym(names::POW), &[v, h.int(-1)])]))?);
                }
            }
        }
    }
    Ok(Some(out))
}

/// `reduce(cond, x, d)` over the integers or a signed integer domain for an equation of very high degree: the
/// sign condition of the domain added, then [`sparse_integer_roots`].
pub(crate) fn huge_integer_roots<'h>(cx: &mut NativeCx<'_, '_, 'h>, args: &[T<'h>]) -> Res<Option<T<'h>>> {
    let h = cx.heap();
    let [cond, x, d] = args else { return Ok(None) };
    let View::Sym(s) = h.view(*d) else { return Ok(None) };
    let rel = match h.sym_name(s).as_str() {
        "integers" => None,
        "positive_integers" => Some("greater"),
        "nonnegative_integers" => Some("greater_equal"),
        "negative_integers" => Some("less"),
        "nonpositive_integers" => Some("less_equal"),
        _ => return Ok(None),
    };
    let c = match rel {
        Some(r) => h.call(h.sym("and"), &[*cond, h.call(h.sym(r), &[*x, h.int(0)])]),
        None => *cond,
    };
    sparse_integer_roots(cx, c, *x)
}

/// The terms (exponent, coefficient) of a polynomial in `x` with integer coefficients; `None` otherwise.
pub(crate) fn sparse_terms<'h>(cx: &mut NativeCx<'_, '_, 'h>, f: T<'h>, x: T<'h>) -> Res<Option<Vec<(u64, mc_arith::num::Int)>>> {
    let h = cx.heap();
    let e = cx.eval(h.call(h.sym("expand"), &[f]))?;
    let ar = mc_arith::Arith::new(h);
    let add = h.sym_term(h.sym(names::ADD));
    let mul = h.sym_term(h.sym(names::MUL));
    let pow = h.sym_term(h.sym(names::POW));
    let terms: Vec<T<'h>> = match h.view(e) {
        View::App { head, args } if head == add => args.to_vec(),
        _ => vec![e],
    };
    // the exponent of x in a factor: 1 for x, k for x^k, 0 for a number; None otherwise
    let power = |t: T<'h>| -> Option<u64> {
        if t == x {
            return Some(1);
        }
        match h.view(t) {
            View::App { head, args: &[b, k] } if head == pow && b == x => match h.view(k) {
                View::Int(k) if k > 0 => Some(k as u64),
                _ => None,
            },
            _ => None,
        }
    };
    let int = |t: T<'h>| ar.num(t).and_then(|n| n.as_rat().cloned()).filter(|q| q.is_int()).map(|q| q.num);
    let mut out: Vec<(u64, mc_arith::num::Int)> = vec![];
    for t in terms {
        let (k, c) = if let Some(c) = int(t) {
            (0, c)
        } else if let Some(k) = power(t) {
            (k, mc_arith::num::Int::from_i64(1))
        } else {
            let View::App { head, args } = h.view(t) else { return Ok(None) };
            if head != mul {
                return Ok(None);
            }
            let mut k = 0;
            let mut c = mc_arith::num::Int::from_i64(1);
            for &a in args {
                if let Some(v) = int(a) {
                    c = c.mul(&v);
                } else if let Some(p) = power(a) {
                    k += p;
                } else {
                    return Ok(None);
                }
            }
            (k, c)
        };
        match out.iter_mut().find(|(e, _)| *e == k) {
            Some(slot) => slot.1 = slot.1.add(&c),
            None => out.push((k, c)),
        }
    }
    out.retain(|(_, c)| !c.is_zero());
    Ok(Some(out))
}

/// The integer roots of sum a_i x^(e_i) (see [`sparse_integer_roots`]); `None` when one cannot be decided.
/// Is `sum c_i d^(e_i) == 0` for the integer `d`? Computed exactly when the value has at most
/// [`MAX_EXACT_BITS`] bits; a larger one is cut at a gap of the exponents first: for |d| >= 2 and
/// p = A + x^k B with deg A = j and ||A||_1 < 2^(k - j), |A(d)| <= ||A||_1 |d|^j < |d|^k <= |d^k B(d)| unless
/// B(d) = 0, so p(d) = 0 exactly when A(d) = 0 and B(d) = 0 (the gap lemma for lacunary polynomials: Cucker,
/// Koiran and Smale, "A polynomial time algorithm for Diophantine equations in one variable", J. Symbolic
/// Computation 27, 1999; Lenstra, "Finding small degree factors of lacunary polynomials", 1999). `None` when a
/// piece is too large and has no such gap.
fn gap_zero<'h>(cx: &mut NativeCx<'_, '_, 'h>, ts: &[(u64, mc_arith::num::Int)], d: &mc_arith::num::Int) -> Res<Option<bool>> {
    use mc_arith::num::Int;
    let h = cx.heap();
    let ar = mc_arith::Arith::new(h);
    let mut ts: Vec<(u64, Int)> = ts.to_vec();
    ts.sort_by_key(|t| t.0);
    let (_, dhi) = log2_bounds(d);
    let bits = ts.iter().map(|(e, c)| log2_bounds(c).1 + *e as f64 * dhi).fold(f64::NEG_INFINITY, f64::max);
    if bits <= MAX_EXACT_BITS || ts.len() < 2 {
        if bits > MAX_EXACT_BITS {
            // one term: zero only for a zero coefficient (d != 0 here)
            return Ok(Some(ts.iter().all(|t| t.1.is_zero())));
        }
        let dt = ar.integer(d);
        let mut sum = vec![];
        for (e, c) in &ts {
            sum.push(h.call(h.sym(names::MUL), &[ar.integer(c), h.call(h.sym(names::POW), &[dt, h.int(*e as i64)])]));
        }
        let v = cx.eval(h.call(h.sym(names::ADD), &sum))?;
        return Ok(Some(v == h.int(0)));
    }
    if d.mag.bits() < 2 {
        // |d| <= 1 has a small value: not reached; |d| >= 2 is needed for the gap lemma
        return Ok(None);
    }
    // the first gap wider than the 1-norm of the part below it
    let mut norm_bits = 0.0f64;
    let mut norm = Int::from_i64(0);
    for j in 0..ts.len() - 1 {
        norm = norm.add(&Int::from_nat(ts[j].1.mag.clone()));
        norm_bits = norm_bits.max(log2_bounds(&norm).1);
        let gap = ts[j + 1].0 - ts[j].0;
        if (gap as f64) > norm_bits + 1.0 {
            let k = ts[j + 1].0;
            let low: Vec<(u64, Int)> = ts[..=j].to_vec();
            let high: Vec<(u64, Int)> = ts[j + 1..].iter().map(|(e, c)| (e - k, c.clone())).collect();
            let Some(a) = gap_zero(cx, &low, d)? else { return Ok(None) };
            if !a {
                return Ok(Some(false));
            }
            return gap_zero(cx, &high, d);
        }
    }
    Ok(None)
}

fn factor_integer_roots<'h>(cx: &mut NativeCx<'_, '_, 'h>, terms: &[(u64, mc_arith::num::Int)]) -> Res<Option<Vec<mc_arith::num::Int>>> {
    use mc_arith::num::Int;
    let h = cx.heap();
    let ar = mc_arith::Arith::new(h);
    let low = terms.iter().map(|t| t.0).min().unwrap_or(0);
    let mut out = vec![];
    if low > 0 {
        out.push(Int::from_i64(0));
    }
    let ts: Vec<(u64, Int)> = terms.iter().map(|(e, c)| (e - low, c.clone())).collect();
    let Some(a0) = ts.iter().find(|t| t.0 == 0).map(|t| t.1.clone()) else { return Ok(Some(out)) };
    if ts.len() == 1 {
        return Ok(Some(out));
    }
    // the divisors of |a0|
    let a0t = ar.integer(&Int::from_nat(a0.mag.clone()));
    let ds = cx.eval(h.call(h.sym("divisors"), &[a0t]))?;
    let Some(ds) = cx.as_list(ds) else { return Ok(None) };
    if ds.len() > MAX_CANDIDATES {
        return Ok(None);
    }
    for &dv in ds {
        let Some(d) = ar.num(dv).and_then(|n| n.as_rat().cloned()).filter(|q| q.is_int()).map(|q| q.num) else { return Ok(None) };
        for d in [d.clone(), d.neg()] {
            cx.tick(ts.len() as u64)?;
            let (dlo, dhi) = log2_bounds(&d);
            // one term outweighing the others: no root (|t_i| >= 2^lo_i > 2 (m - 1) max |t_j| >= 2 sum |t_j|)
            let logs: Vec<(f64, f64)> = ts
                .iter()
                .map(|(e, c)| {
                    let (clo, chi) = log2_bounds(c);
                    let (a, b) = (clo + *e as f64 * dlo, chi + *e as f64 * dhi);
                    (a - 1e-9 * a.abs() - 1e-9, b + 1e-9 * b.abs() + 1e-9)
                })
                .collect();
            let m = logs.len() as f64;
            let dominated = (0..logs.len()).any(|i| {
                let rest = logs.iter().enumerate().filter(|&(j, _)| j != i).map(|(_, v)| v.1).fold(f64::NEG_INFINITY, f64::max);
                logs[i].0 > rest + (m - 1.0).log2() + 1.0
            });
            if dominated {
                continue;
            }
            // not 0 modulo a prime: no root
            let dt = ar.integer(&d);
            let mut zero_mod = true;
            for p in [2_147_483_647i64, 2_305_843_009_213_693_951] {
                let pt = h.int(p);
                let mut sum = vec![];
                for (e, c) in &ts {
                    let pm = h.call(h.sym("power_mod"), &[dt, h.int(*e as i64), pt]);
                    sum.push(h.call(h.sym(names::MUL), &[ar.integer(c), pm]));
                }
                let v = cx.eval(h.call(h.sym("mod"), &[h.call(h.sym(names::ADD), &sum), pt]))?;
                if v != h.int(0) {
                    zero_mod = false;
                    break;
                }
            }
            if !zero_mod {
                continue;
            }
            // the value exactly, the lacunary polynomial cut at its large gaps first
            let Some(zero) = gap_zero(cx, &ts, &d)? else { return Ok(None) };
            if zero && !out.contains(&d) {
                out.push(d);
            }
        }
    }
    Ok(Some(out))
}

/// Bounds on log2 |i| (i != 0): from the value for up to 128 bits, else from the bit length.
fn log2_bounds(i: &mc_arith::num::Int) -> (f64, f64) {
    match i.mag.to_u128() {
        Some(v) => {
            let l = (v as f64).log2();
            (l - 1e-12, l + 1e-12)
        }
        None => {
            let b = i.mag.bits() as f64;
            (b - 1.0, b)
        }
    }
}

/// The sign relation of a signed rational domain (`nonnegative_rationals` is `greater_equal`).
fn signed_rationals(name: &str) -> Option<&'static str> {
    Some(match name {
        "positive_rationals" => "greater",
        "negative_rationals" => "less",
        "nonnegative_rationals" => "greater_equal",
        "nonpositive_rationals" => "less_equal",
        _ => return None,
    })
}

/// `reduce(cond, x, d)` over a signed rational domain (sign relation `rel`) when the conditions are not equations
/// alone: `element(x, r)` with r a rational domain written as its sign condition (`true` for `rationals`), the
/// condition with the domain's sign reduced over the reals; the answer when that is `false` or a finite set of
/// rational points (each of them then lies in the domain), `None` otherwise (a real interval is not the set of its
/// rational points).
fn rational_points<'h>(cx: &mut NativeCx<'_, '_, 'h>, cond: T<'h>, x: T<'h>, rel: &str) -> Res<Option<T<'h>>> {
    let h = cx.heap();
    fn membership<'h>(h: &'h impl Store, t: T<'h>, x: T<'h>) -> T<'h> {
        let View::App { head, args } = h.view(t) else { return t };
        match (head_name(h, t).as_deref(), args) {
            (Some("element"), &[v, d]) if v == x => {
                let d = match h.view(d) {
                    View::Sym(s) => h.sym_name(s).to_string(),
                    _ => return t,
                };
                match (d.as_str(), signed_rationals(&d)) {
                    ("rationals", _) => h.sym_term(h.sym(names::TRUE)),
                    (_, Some(r)) => h.call(h.sym(r), &[x, h.int(0)]),
                    _ => t,
                }
            }
            (Some("and" | "or" | "not" | "list"), _) => {
                let new: Vec<T<'h>> = args.iter().map(|&a| membership(h, a, x)).collect();
                h.app(head, &new)
            }
            _ => t,
        }
    }
    let c = membership(h, cond, x);
    let full = h.call(h.sym("and"), &[c, h.call(h.sym(rel), &[x, h.int(0)])]);
    let r = cx.eval(h.call(h.sym("reduce"), &[full, x, h.sym_term(h.sym("reals"))]))?;
    if r == h.sym_term(h.sym(names::FALSE)) {
        return Ok(Some(r));
    }
    let points = match head_name(h, r).as_deref() {
        Some("or") => match h.view(r) {
            View::App { args, .. } => args.to_vec(),
            _ => return Ok(None),
        },
        _ => vec![r],
    };
    for p in points {
        let View::App { args: &[a, v], .. } = h.view(p) else { return Ok(None) };
        if head_name(h, p).as_deref() != Some("equal") || a != x || !matches!(h.view(v), View::Int(_) | View::BigInt { .. } | View::Rational { .. }) {
            return Ok(None);
        }
    }
    Ok(Some(r))
}

/// The unsigned domain and the sign relation of a signed domain name (`positive_reals` is `reals` and `greater`).
fn signed_domain(name: &str) -> Option<(&'static str, &'static str)> {
    let (sign, base) = name.split_once('_')?;
    // the signed integer and rational domains stay with the unsigned path's limits: its integer search does not yet
    // stop on an interrupt for very high degrees (`x^999997`)
    let base = match base {
        "reals" => "reals",
        _ => return None,
    };
    let rel = match sign {
        "positive" => "greater",
        "negative" => "less",
        "nonnegative" => "greater_equal",
        "nonpositive" => "less_equal",
        _ => return None,
    };
    Some((base, rel))
}

/// `solve((a or b or ...) and rest, xs, ...)` where a disjunct is not an equation (an order relation, as in the
/// singular set of a function: `x == 0 or abs(x) <= -1 or f(x) == 0`): each disjunct with the rest solved alone and
/// the solutions joined (each once). A disjunct without an equation counts only when `reduce` shows it empty with
/// the rest; otherwise, or when a part has no list of solutions, `None` (the other methods go on).
pub fn solve_disjuncts<'h>(cx: &mut NativeCx<'_, '_, 'h>, args: &[T<'h>]) -> Res<Option<T<'h>>> {
    let h = cx.heap();
    let Some((&cond, rest_args)) = args.split_first() else { return Ok(None) };
    let Some(&xs) = rest_args.first() else { return Ok(None) };
    let mut parts = vec![];
    conjuncts(h, cond, &mut parts);
    let is_or = |t: T<'h>| head_name(h, t).as_deref() == Some("or");
    let ors: Vec<usize> = (0..parts.len()).filter(|&i| is_or(parts[i])).collect();
    let [i] = ors[..] else { return Ok(None) };
    let View::App { args: ds, .. } = h.view(parts[i]) else { return Ok(None) };
    let ds = ds.to_vec();
    if ds.iter().all(|&d| head_name(h, d).as_deref() == Some("equal")) {
        return Ok(None);
    }
    let others: Vec<T<'h>> = parts.iter().enumerate().filter(|&(j, _)| j != i).map(|(_, &p)| p).collect();
    let mut all: Vec<T<'h>> = vec![];
    for d in ds {
        let mut c = vec![d];
        c.extend(others.iter().copied());
        let ct = if c.len() == 1 { c[0] } else { h.call(h.sym("and"), &c) };
        let mut eqs = vec![];
        conjuncts(h, d, &mut eqs);
        let has_eq = eqs.iter().any(|&e| head_name(h, e).as_deref() == Some("equal"));
        if !has_eq {
            let mut ra = vec![ct, xs];
            ra.extend(rest_args.iter().skip(1).copied().filter(|&a| matches!(h.view(a), View::Sym(_))));
            let r = cx.eval(h.call(h.sym("reduce"), &ra))?;
            if r == h.sym_term(h.sym(names::FALSE)) {
                continue;
            }
            return Ok(None);
        }
        let mut sa = vec![ct];
        sa.extend(rest_args.iter().copied());
        let r = cx.eval(h.call(h.sym("solve"), &sa))?;
        let Some(items) = cx.as_list(r).map(|v| v.to_vec()) else { return Ok(None) };
        if items.iter().any(|&s| cx.as_list(s).is_none()) {
            return Ok(None);
        }
        for s in items {
            if !all.contains(&s) {
                all.push(s);
            }
        }
    }
    // the disjuncts' solutions in the disjuncts' order (each solve's own order inside)
    Ok(Some(cx.list(&all)))
}

/// `reduce(cond, x)` of one complex unknown that the order relations hold only through `abs(x ...)`: the solutions
/// of `solve` over the complex numbers (families of every branch with their conditions) as a condition, with the
/// conditions proved for every member of a family dropped ([`disk_holds`]). `None` when solve gives no list.
pub fn complex_by_solve<'h>(cx: &mut NativeCx<'_, '_, 'h>, cond: T<'h>, x: T<'h>) -> Res<Option<T<'h>>> {
    let h = cx.heap();
    let complexes = h.sym_term(h.sym("complexes"));
    let Some(sols) = solve(cx, &[cond, x, complexes, no_facts_option(h)])? else { return Ok(None) };
    if cx.as_list(sols).is_none_or(|v| v.iter().any(|&s| cx.as_list(s).is_none())) {
        return Ok(None);
    }
    Ok(rules_as_condition(cx, sols))
}

/// The solutions `sols` with the conjuncts of their conditional values that hold for every member of the family
/// removed ([`disk_holds`]); other terms unchanged.
fn drop_proven<'h>(cx: &mut NativeCx<'_, '_, 'h>, sols: T<'h>) -> Res<T<'h>> {
    let h = cx.heap();
    let Some(items) = cx.as_list(sols).map(|v| v.to_vec()) else { return Ok(sols) };
    let mut out = vec![];
    let mut changed = false;
    for s in items {
        let Some(rules) = cx.as_list(s).map(|v| v.to_vec()) else {
            out.push(s);
            continue;
        };
        let mut new = vec![];
        for r in rules {
            let View::App { head, args: &[a, b] } = h.view(r) else {
                new.push(r);
                continue;
            };
            let b2 = match h.view(b) {
                View::App { head: ch, args: &[v, c] } if head_name(h, b).as_deref() == Some(mc_decide::CONDITIONAL) => {
                    let mut parts = vec![];
                    conjuncts(h, c, &mut parts);
                    let mut kept = vec![];
                    for p in parts {
                        if !disk_holds(cx, p, v)? {
                            kept.push(p);
                        }
                    }
                    match kept.len() {
                        0 => v,
                        1 => h.app(ch, &[v, kept[0]]),
                        _ => h.app(ch, &[v, h.call(h.sym("and"), &kept)]),
                    }
                }
                _ => b,
            };
            changed |= b2 != b;
            new.push(h.app(head, &[a, b2]));
        }
        out.push(cx.list(&new));
    }
    if !changed {
        return Ok(sols);
    }
    Ok(cx.list(&out))
}

/// Is the condition `abs(w) < b` (or `<=`) true for every member `w = 1/product_log(k, z)` of a family (k an
/// integer, z a nonzero number, b > 0)? With W = W_k(z), W e^W = z gives |W| = |z| e^(-Re W); |w| >= b means
/// |W| <= 1/b, so Re W >= log(b |z|), and |W| >= |Re W| >= log(b |z|). Both hold only if log(b |z|) <= 1/b:
/// when log(b |z|) > 1/b the condition holds for every k (decided with a margin at machine precision).
fn disk_holds<'h>(cx: &mut NativeCx<'_, '_, 'h>, p: T<'h>, w: T<'h>) -> Res<bool> {
    let h = cx.heap();
    if !matches!(head_name(h, p).as_deref(), Some("less" | "less_equal")) {
        return Ok(false);
    }
    let View::App { args: &[l, bt], .. } = h.view(p) else { return Ok(false) };
    if head_name(h, l).as_deref() != Some("abs") {
        return Ok(false);
    }
    let View::App { args: &[inner], .. } = h.view(l) else { return Ok(false) };
    if inner != w {
        return Ok(false);
    }
    let View::App { args: &[base, e], .. } = h.view(w) else { return Ok(false) };
    if head_name(h, w).as_deref() != Some(names::POW) || e != h.int(-1) || head_name(h, base).as_deref() != Some("product_log") {
        return Ok(false);
    }
    let View::App { args: &[_, z], .. } = h.view(base) else { return Ok(false) };
    let num = |cx: &mut NativeCx<'_, '_, 'h>, t: T<'h>| -> Res<Option<f64>> {
        let v = cx.eval(h.call(h.sym("n"), &[t]))?;
        Ok(match h.view(v) {
            View::Real(f) => Some(f),
            View::Int(i) => Some(i as f64),
            _ => None,
        })
    };
    let Some(b) = num(cx, bt)? else { return Ok(false) };
    let Some(az) = num(cx, h.call(h.sym("abs"), &[z]))? else { return Ok(false) };
    if !(b > 0.0 && az > 0.0 && b.is_finite() && az.is_finite()) {
        return Ok(false);
    }
    Ok((b * az).ln() > 1.0 / b + 1e-9 * (1.0 + 1.0 / b))
}

/// A list of solutions `[[x -> a, ...], ...]` as a disjunction of conjunctions of equations; `None` when it is not
/// one.
fn rules_as_condition<'h>(cx: &mut NativeCx<'_, '_, 'h>, sols: T<'h>) -> Option<T<'h>> {
    let h = cx.heap();
    let items = cx.as_list(sols)?;
    let conj = |v: &[T<'h>]| if v.len() == 1 { v[0] } else { h.call(h.sym("and"), v) };
    let mut ors = vec![];
    let mut conds_of = vec![];
    for &s in items {
        let rules = cx.as_list(s)?;
        // a conditional value `x -> conditional_expression(v, c)` is `c and x == v`
        let mut conds: Vec<T<'h>> = vec![];
        let mut eqs: Vec<T<'h>> = vec![];
        for &r in rules {
            let View::App { args: &[a, b], .. } = h.view(r) else { continue };
            match h.view(b) {
                View::App { head, args: &[v, c] } if head == h.sym_term(h.sym(mc_decide::CONDITIONAL)) => {
                    if !conds.contains(&c) {
                        conds.push(c);
                    }
                    eqs.push(h.call(h.sym("equal"), &[a, v]));
                }
                _ => eqs.push(h.call(h.sym("equal"), &[a, b])),
            }
        }
        ors.push(conj(&eqs));
        conds_of.push(conds);
    }
    // the same conditions on every solution (`element(c(1), integers)` of a family): once, before the disjunction
    let common = conds_of.first().is_some_and(|c| !c.is_empty()) && conds_of.iter().all(|c| *c == conds_of[0]);
    if common && ors.len() > 1 {
        let mut all = conds_of[0].clone();
        all.push(h.call(h.sym("or"), &ors));
        return Some(h.call(h.sym("and"), &all));
    }
    for (o, c) in ors.iter_mut().zip(&conds_of) {
        if !c.is_empty() {
            let mut all = c.clone();
            all.push(*o);
            *o = conj(&all);
        }
    }
    Some(match ors.len() {
        0 => cx.bool(false),
        1 => ors[0],
        _ => h.call(h.sym("or"), &ors),
    })
}

thread_local! {
    /// Set while `reduce` answers for a solve over the reals (its own solve calls must not come back to it).
    static REAL_BY_REDUCE: std::cell::Cell<bool> = const { std::cell::Cell::new(false) };
}

/// Does a solution have a value with the imaginary unit and a parameter (a symbol other than the unknowns)?
fn complex_parametric<'h>(h: &'h impl Store, s: T<'h>, vars: &[T<'h>]) -> bool {
    let i = h.sym_term(h.sym("im"));
    let mut stack = mc_api::walk::Walk::new(s);
    let mut has_i = false;
    while let Some(u) = stack.pop() {
        if u == i || head_name(h, u).as_deref() == Some("complex") {
            has_i = true;
        }
        // a root of a negative number ((-1)^(1/3)): not real in the principal reading
        if let View::App { args: &[b, e], .. } = h.view(u) {
            let negative = match h.view(b) {
                View::Int(k) => k < 0,
                View::Rational { num, .. } => matches!(h.view(num), View::Int(k) if k < 0),
                _ => false,
            };
            if head_name(h, u).as_deref() == Some(names::POW) && negative && matches!(h.view(e), View::Rational { .. }) {
                has_i = true;
            }
        }
        if let View::App { args, .. } = h.view(u) {
            stack.extend(args.iter().copied());
        }
    }
    let mut ps = vec![];
    symbols(h, s, vars, &mut ps);
    has_i && !ps.is_empty()
}

/// `c` (`and`, `or` nested, as reduce's cylindrical answers are) in disjunctive normal form, every disjunct a
/// conjunction; `c` itself beyond 256 disjuncts.
fn distribute_or<'h>(cx: &mut NativeCx<'_, '_, 'h>, c: T<'h>) -> T<'h> {
    const MAX: usize = 256;
    fn dnf<'h>(h: &'h impl Store, t: T<'h>) -> Option<Vec<Vec<T<'h>>>> {
        match (head_name(h, t).as_deref(), h.view(t)) {
            (Some("or"), View::App { args, .. }) => {
                let mut out = vec![];
                for &a in args {
                    out.extend(dnf(h, a)?);
                    if out.len() > MAX {
                        return None;
                    }
                }
                Some(out)
            }
            (Some("and"), View::App { args, .. }) => {
                let mut out: Vec<Vec<T<'h>>> = vec![vec![]];
                for &a in args {
                    let alts = dnf(h, a)?;
                    let mut next = Vec::with_capacity(out.len() * alts.len());
                    for o in &out {
                        for alt in &alts {
                            let mut c = o.clone();
                            c.extend_from_slice(alt);
                            next.push(c);
                        }
                    }
                    if next.len() > MAX {
                        return None;
                    }
                    out = next;
                }
                Some(out)
            }
            _ => Some(vec![vec![t]]),
        }
    }
    let h = cx.heap();
    let Some(ds) = dnf(h, c) else { return c };
    let mut out: Vec<T<'h>> = ds.into_iter().map(|d| if d.len() == 1 { d[0] } else { h.call(h.sym("and"), &d) }).collect();
    if out.len() == 1 {
        out.pop().expect("one disjunct")
    } else {
        h.call(h.sym("or"), &out)
    }
}

/// A solution `[x -> v, ...]` over the reals with each value v that has square roots of parameter expressions
/// written `conditional_expression(expand(v), c)`, c the condition (from `reduce` in the parameters) that the
/// radicands are positive; `None` when that condition is `false` (no real solution for any parameters).
fn real_conditions<'h>(cx: &mut NativeCx<'_, '_, 'h>, s: T<'h>, vars: &[T<'h>]) -> Res<Option<T<'h>>> {
    let h = cx.heap();
    let Some(rules) = cx.as_list(s).map(|r| r.to_vec()) else { return Ok(Some(s)) };
    let mut out = vec![];
    for r in rules {
        let View::App { args: &[x, v], .. } = h.view(r) else { return Ok(Some(s)) };
        let mut radicands = vec![];
        even_radicands(h, v, &mut radicands);
        let mut params = vec![];
        for &(u, _) in &radicands {
            symbols(h, u, vars, &mut params);
        }
        if radicands.is_empty() || params.is_empty() || head_name(h, v).as_deref() == Some("conditional_expression") {
            out.push(r);
            continue;
        }
        // a square root of 0 is real (the double roots at the boundary, x == 2 in y^4 - x y^2 + 1 == 0); only a
        // radicand under a negative power must be nonzero
        let conds: Vec<T<'h>> = radicands
            .iter()
            .map(|&(u, strict)| h.call(h.sym(if strict { "greater" } else { "greater_equal" }), &[u, h.int(0)]))
            .collect();
        let conj = if conds.len() == 1 { conds[0] } else { h.call(h.sym("and"), &conds) };
        let ps = if params.len() == 1 { params[0] } else { cx.list(&params) };
        let c = cx.eval(h.call(h.sym("reduce"), &[conj, ps, h.sym_term(h.sym("reals"))]))?;
        if cx.is_false(c) {
            return Ok(None);
        }
        let relational = matches!(head_name(h, c).as_deref(), Some("less" | "less_equal" | "greater" | "greater_equal" | "unequal" | "and" | "or"));
        if cx.is_true(c) || !relational {
            out.push(r);
            continue;
        }
        let e = cx.eval(h.call(h.sym("expand"), &[v]))?;
        let cv = h.call(h.sym("conditional_expression"), &[e, c]);
        out.push(h.call(h.sym(names::RULE), &[x, cv]));
    }
    Ok(Some(cx.list(&out)))
}

/// The radicands u of the powers `u^(p/q)` with q even in `t`, each with whether it must be nonzero (p < 0, or u
/// also under a negative power elsewhere).
fn even_radicands<'h>(h: &'h impl Store, t: T<'h>, out: &mut Vec<(T<'h>, bool)>) {
    let mut stack = mc_api::walk::Walk::new(t);
    while let Some(u) = stack.pop() {
        if let View::App { head, args } = h.view(u) {
            if let (View::Sym(sy), [b, e]) = (h.view(head), args) {
                if h.sym_name(sy) == names::POW {
                    if let View::Rational { num, den } = h.view(*e) {
                        if matches!(h.view(den), View::Int(d) if d % 2 == 0) {
                            let strict = matches!(h.view(num), View::Int(p) if p < 0);
                            match out.iter_mut().find(|(r, _)| r == b) {
                                Some(entry) => entry.1 |= strict,
                                None => out.push((*b, strict)),
                            }
                        }
                    }
                }
            }
            stack.extend(args.iter().copied());
        }
    }
}

/// The symbols of `t` other than `vars` and the constants.
fn symbols<'h>(h: &'h impl Store, t: T<'h>, vars: &[T<'h>], out: &mut Vec<T<'h>>) {
    let mut stack = mc_api::walk::Walk::new(t);
    while let Some(u) = stack.pop() {
        match h.view(u) {
            View::Sym(sy) => {
                let n = h.sym_name(sy);
                if !vars.contains(&u) && !out.contains(&u) && !matches!(n.as_str(), "pi" | "e" | "im" | "euler_gamma" | "catalan") {
                    out.push(u);
                }
            }
            View::App { args, .. } => stack.extend(args.iter().copied()),
            _ => {}
        }
    }
}

/// `failure(unsolved, solve, message)`.
fn failure_unsolved<'h>(h: &'h impl Store, message: &str) -> T<'h> {
    h.call(h.sym(names::FAILURE), &[h.sym_term(h.sym("unsolved")), h.sym_term(h.sym("solve")), h.string(message)])
}

/// A condition `reduce` gives (`false`, `x == a and y == b`, a disjunction of those, values possibly conditional) as
/// a list of solutions, the unknowns in the order given; `None` when it has another form (inequalities left).
pub fn condition_as_rules<'h>(cx: &mut NativeCx<'_, '_, 'h>, c: T<'h>, vars: &[T<'h>]) -> Option<T<'h>> {
    let h = cx.heap();
    if cx.is_false(c) {
        return Some(cx.list(&[]));
    }
    let mut disj = vec![];
    match h.view(c) {
        View::App { head, args } if head == h.sym_term(h.sym("or")) => disj.extend_from_slice(args),
        _ => disj.push(c),
    }
    let mut out = vec![];
    for d in disj {
        let mut eqs = vec![];
        conjuncts(h, d, &mut eqs);
        let mut rules = vec![];
        for &x in vars {
            let v = eqs.iter().find_map(|&e| match h.view(e) {
                View::App { head, args: &[a, b] } if head == h.sym_term(h.sym("equal")) && a == x => Some(b),
                _ => None,
            })?;
            rules.push(h.call(h.sym(names::RULE), &[x, v]));
        }
        if eqs.len() != vars.len() {
            return None;
        }
        out.push(cx.list(&rules));
    }
    Some(cx.list(&out))
}

/// `c` as solution rules when it is `common and (d1 or d2 or ...)` (or one conjunction) with each `d_i` the equations
/// `x == v` of every unknown and conditions free of the unknowns: those conditions (with `common`, also free of the
/// unknowns) become `conditional_expression(v, conditions)` on each value. `None` for another form.
pub fn condition_as_conditional_rules<'h>(cx: &mut NativeCx<'_, '_, 'h>, c: T<'h>, vars: &[T<'h>]) -> Res<Option<T<'h>>> {
    let h = cx.heap();
    let or = h.sym_term(h.sym("or"));
    let mut top = vec![];
    conjuncts(h, c, &mut top);
    let (common, rest): (Vec<T<'h>>, Vec<T<'h>>) = top.into_iter().partition(|&t| !mentions(h, t, vars));
    let disj: Vec<Vec<T<'h>>> = match rest.as_slice() {
        [d] if matches!(h.view(*d), View::App { head, .. } if head == or) => {
            let View::App { args, .. } = h.view(*d) else { unreachable!() };
            args.iter()
                .map(|&a| {
                    let mut v = vec![];
                    conjuncts(h, a, &mut v);
                    v
                })
                .collect()
        }
        _ => vec![rest.clone()],
    };
    let mut out = vec![];
    for d in disj {
        cx.tick(1)?;
        let (conds, eqs): (Vec<T<'h>>, Vec<T<'h>>) = d.into_iter().partition(|&t| !mentions(h, t, vars));
        if eqs.len() != vars.len() {
            return Ok(None);
        }
        let all: Vec<T<'h>> = common.iter().chain(conds.iter()).copied().collect();
        let cond = match all.as_slice() {
            [] => None,
            [one] => Some(*one),
            _ => Some(h.call(h.sym("and"), &all)),
        };
        let mut rules = vec![];
        for &x in vars {
            let Some(v) = eqs.iter().find_map(|&e| match h.view(e) {
                View::App { head, args: &[a, b] } if head == h.sym_term(h.sym("equal")) && a == x && !mentions(h, b, vars) => Some(b),
                _ => None,
            }) else {
                return Ok(None);
            };
            let v = match cond {
                Some(cd) => cx.eval(h.call(h.sym("conditional_expression"), &[v, cd]))?,
                None => v,
            };
            rules.push(h.call(h.sym(names::RULE), &[x, v]));
        }
        out.push(cx.list(&rules));
    }
    Ok(Some(cx.list(&out)))
}

/// The cases `[[x -> conditional_expression(v, c)], ...]` of one unknown with fewer pieces and the same solutions:
/// a case at a point of the parameters (`p == 3`, a value `v`) goes into a case whose value is `v` at that point
/// (`root(f(p), 1)` is -1 at p = 3, the double root counted once more by the next root), and cases with the same
/// value are one case under the disjunction of their conditions (reduced in the parameters: `x < 3 or x >= 3` is
/// no condition). The order is that of each joined case's first piece.
fn join_cases<'h>(cx: &mut NativeCx<'_, '_, 'h>, rules: T<'h>, vars: &[T<'h>]) -> Res<T<'h>> {
    let h = cx.heap();
    if vars.len() != 1 {
        return Ok(rules);
    }
    let Some(list) = cx.as_list(rules).map(|l| l.to_vec()) else { return Ok(rules) };
    // (value, condition) of each case; `None` when a case has another form
    let mut cases: Vec<(T<'h>, Option<T<'h>>)> = vec![];
    for s in &list {
        let Some(&[r]) = cx.as_list(*s) else { return Ok(rules) };
        let View::App { args: &[_, v], .. } = h.view(r) else { return Ok(rules) };
        match (head_name(h, v).as_deref(), h.view(v)) {
            (Some("conditional_expression"), View::App { args: &[w, c], .. }) => cases.push((w, Some(c))),
            _ => cases.push((v, None)),
        }
    }
    let equal = h.sym_term(h.sym("equal"));
    // the point of each condition that is a conjunction of `p == a`, a an exact number (a root object too)
    let mut points: Vec<Option<Vec<(T<'h>, T<'h>)>>> = vec![];
    for &(_, c) in &cases {
        let mut pt = c.map(|_| vec![]);
        if let Some(c) = c {
            let mut cs = vec![];
            conjuncts(h, c, &mut cs);
            for e in cs {
                let View::App { head, args: &[p, a] } = h.view(e) else {
                    pt = None;
                    break;
                };
                let numeric = head == equal && matches!(h.view(p), View::Sym(_)) && !vars.contains(&p) && !has_inexact(h, a) && {
                    let t = cx.eval(h.call(h.sym("is_numeric"), &[a]))?;
                    cx.is_true(t)
                };
                match (numeric, pt.as_mut()) {
                    (true, Some(v)) => v.push((p, a)),
                    _ => {
                        pt = None;
                        break;
                    }
                }
            }
        }
        points.push(pt);
    }
    let mut target: Vec<Option<usize>> = vec![None; cases.len()];
    for i in 0..cases.len() {
        cx.tick(1)?;
        let (vi, Some(ci)) = cases[i] else { continue };
        let Some(pt) = points[i].clone() else { continue };
        let subs: Vec<T<'h>> = pt.iter().map(|&(p, a)| h.call(h.sym(names::RULE), &[p, a])).collect();
        let subs = cx.list(&subs);
        for j in 0..cases.len() {
            let (vj, cj) = cases[j];
            if j == i || vj == vi || cj.is_some() && points[j].is_some() {
                continue;
            }
            let mut ps = vec![];
            symbols(h, vj, vars, &mut ps);
            if !pt.iter().all(|(p, _)| ps.contains(p)) {
                continue;
            }
            // two values of one point are never joined into the same case
            if target.iter().enumerate().any(|(k, &t)| t == Some(j) && cases[k].1 == Some(ci)) {
                continue;
            }
            let at = cx.eval(h.call(h.sym("rewrite"), &[vj, subs]))?;
            let same = at == vi || {
                let e = cx.eval(h.call(h.sym("equal"), &[at, vi]))?;
                cx.is_true(e)
            };
            if same {
                target[i] = Some(j);
                break;
            }
        }
    }
    // the groups: each case joins its target, then cases of the same value join the first of that value
    // (value, conditions, place: the first case of that value that is not a moved point)
    let mut groups: Vec<(T<'h>, Vec<Option<T<'h>>>, usize)> = vec![];
    for k in 0..cases.len() {
        let at = target[k].unwrap_or(k);
        let v = cases[at].0;
        match groups.iter_mut().find(|(w, ..)| *w == v) {
            Some(g) => {
                g.1.push(cases[k].1);
                g.2 = g.2.min(at);
            }
            None => groups.push((v, vec![cases[k].1], at)),
        }
    }
    groups.sort_by_key(|g| g.2);
    if groups.len() == cases.len() {
        return Ok(rules);
    }
    let mut out = vec![];
    for (v, cs, _) in groups {
        let cond = if cs.iter().any(|c| c.is_none()) {
            None
        } else if cs.len() == 1 {
            cs[0]
        } else {
            let cs: Vec<T<'h>> = cs.into_iter().flatten().collect();
            let c = if cs.len() == 1 { cs[0] } else { h.call(h.sym("or"), &cs) };
            // the root objects of the conditions as symbols while reduce joins the intervals (it takes rational
            // coefficients only), then put back
            let mut roots = vec![];
            let mut stack = mc_api::walk::Walk::new(c);
            while let Some(u) = stack.pop() {
                if is_root_object(h, u) {
                    if !roots.contains(&u) {
                        roots.push(u);
                    }
                } else if let View::App { args, .. } = h.view(u) {
                    stack.extend(args.iter().copied());
                }
            }
            let marks: Vec<T<'h>> = (0..roots.len()).map(|k| h.sym_term(h.sym(&format!("solve_join_point_{k}")))).collect();
            let fwd: Vec<T<'h>> = roots.iter().zip(&marks).map(|(&r, &s)| h.call(h.sym(names::RULE), &[r, s])).collect();
            let back: Vec<T<'h>> = roots.iter().zip(&marks).map(|(&r, &s)| h.call(h.sym(names::RULE), &[s, r])).collect();
            let hidden = if roots.is_empty() { c } else { cx.eval(h.call(h.sym("rewrite"), &[c, cx.list(&fwd)]))? };
            let mut ps = vec![];
            symbols(h, hidden, vars, &mut ps);
            ps.retain(|p| !marks.contains(p));
            let params = if ps.len() == 1 { ps[0] } else { cx.list(&ps) };
            let r = cx.eval(h.call(h.sym("reduce"), &[hidden, params, h.sym_term(h.sym("reals"))]))?;
            let r = if roots.is_empty() { r } else { cx.eval(h.call(h.sym("rewrite"), &[r, cx.list(&back)]))? };
            // a bound written with the parameter on the left (`x >= 3`, as the other conditions)
            let r = match (head_name(h, r).as_deref(), h.view(r)) {
                (Some(op @ ("less" | "less_equal" | "greater" | "greater_equal")), View::App { args: &[a, b], .. })
                    if !mentions(h, a, &ps) && mentions(h, b, &ps) =>
                {
                    let flip = match op {
                        "less" => "greater",
                        "less_equal" => "greater_equal",
                        "greater" => "less",
                        _ => "less_equal",
                    };
                    h.call(h.sym(flip), &[b, a])
                }
                _ => r,
            };
            let relational = cx.is_true(r)
                || matches!(head_name(h, r).as_deref(), Some("less" | "less_equal" | "greater" | "greater_equal" | "unequal" | "equal" | "and" | "or"));
            if cx.is_true(r) {
                None
            } else {
                Some(if relational { r } else { c })
            }
        };
        let value = match cond {
            Some(c) => cx.eval(h.call(h.sym("conditional_expression"), &[v, c]))?,
            None => v,
        };
        out.push(cx.list(&[h.call(h.sym(names::RULE), &[vars[0], value])]));
    }
    Ok(cx.list(&out))
}

/// Does `t` hold an inexact number?
fn has_inexact<'h>(h: &'h impl Store, t: T<'h>) -> bool {
    let mut stack = mc_api::walk::Walk::new(t);
    while let Some(u) = stack.pop() {
        match h.view(u) {
            View::Real(_) | View::Ball { .. } => return true,
            View::App { args, .. } => stack.extend(args.iter().copied()),
            _ => {}
        }
    }
    false
}

/// Is `t` a root object `root(f, k)`?
fn is_root_object<'h>(h: &'h impl Store, t: T<'h>) -> bool {
    head_name(h, t).as_deref() == Some("root")
}

/// Is `c` the membership `element(x, d)` of an unknown in a domain of real numbers (`reals`, `integers`,
/// `rationals`, `primes`, the signed ones)? It makes the unknown real, as an order relation does.
fn real_membership<'h>(h: &'h impl Store, c: T<'h>, vars: &[T<'h>]) -> bool {
    let View::App { args: &[x, d], .. } = h.view(c) else { return false };
    if head_name(h, c).as_deref() != Some("element") || !mentions(h, x, vars) {
        return false;
    }
    matches!(h.view(d), View::Sym(s) if { let n = h.sym_name(s); n != "complexes" && n != "algebraics" && n != "booleans" })
}

/// Whether an exact root object `v = root(f, k)` is real: with rational coefficients the root object stays only for
/// an irreducible f of degree at least 2 (decision 3B.4), whose real roots come first; `n` tells the real ones by
/// exact real root isolation (decision 3B.8), and a non-real root of an irreducible polynomial has a nonzero
/// imaginary part. `None` when v is not such a root object.
fn root_is_real<'h>(cx: &mut NativeCx<'_, '_, 'h>, v: T<'h>) -> Res<Option<bool>> {
    let h = cx.heap();
    if !is_root_object(h, v) {
        return Ok(None);
    }
    let nv = cx.eval(h.call(h.sym("n"), &[v]))?;
    Ok(match h.view(nv) {
        View::Real(_) | View::Int(_) | View::Rational { .. } | View::Ball { .. } => Some(true),
        View::App { .. } if head_name(h, nv).as_deref() != Some("root") => {
            let im = cx.eval(h.call(h.sym("im_part"), &[nv]))?;
            match h.view(im) {
                View::Real(x) if x != 0.0 => Some(false),
                View::Ball { .. } => Some(false),
                _ => None,
            }
        }
        _ => None,
    })
}

/// Conditions on exact root objects decided exactly (see [`root_is_real`]): `element(v, d)` (real by its index;
/// irrational, so no integer, rational or prime; algebraic and complex; in a signed domain of reals by its sign,
/// compared exactly by the engine); `v == q` and `v != q` against a rational q (never equal: v is irrational) or
/// another root object (equal exactly when the canonical forms are the same); an order relation of a non-real root
/// object (false, as for other non-real numbers). `None` for anything else.
fn membership<'h>(cx: &mut NativeCx<'_, '_, 'h>, c: T<'h>) -> Res<Option<bool>> {
    let h = cx.heap();
    let View::App { args: &[a, b], .. } = h.view(c) else { return Ok(None) };
    let rational = |t: T<'h>| matches!(h.view(t), View::Int(_) | View::BigInt { .. } | View::Rational { .. });
    match head_name(h, c).as_deref() {
        Some("element") => {
            let View::Sym(ds) = h.view(b) else { return Ok(None) };
            let dom = h.sym_name(ds).to_string();
            let Some(real) = root_is_real(cx, a)? else {
                // a closed numeric value whose value at 30 digits is a real number (not a complex one with a small
                // imaginary part): real; the numeric evaluation keeps a real result only for real arguments of
                // real branches (exp(product_log(-1, -1/10)))
                if dom != "reals" && dom != "complexes" {
                    return Ok(None);
                }
                let numeric = cx.eval(h.call(h.sym("is_numeric"), &[a]))?;
                if !cx.is_true(numeric) {
                    return Ok(None);
                }
                let nv = cx.eval(h.call(h.sym("n"), &[a, h.int(30)]))?;
                return Ok(match h.view(nv) {
                    View::Real(x) if x.is_finite() => Some(true),
                    View::Int(_) | View::Rational { .. } | View::Ball { .. } => Some(true),
                    _ => None,
                });
            };
            let sign = |cx: &mut NativeCx<'_, '_, 'h>, rel: &str| -> Res<Option<bool>> {
                let t = cx.eval(h.call(h.sym(rel), &[a, h.int(0)]))?;
                Ok(if cx.is_true(t) { Some(true) } else if cx.is_false(t) { Some(false) } else { None })
            };
            Ok(match dom.as_str() {
                "complexes" | "algebraics" => Some(true),
                "reals" => Some(real),
                "primes" => Some(false),
                d if d.ends_with("integers") || d.ends_with("rationals") => Some(false),
                _ if !real => Some(false),
                "positive_reals" => sign(cx, "greater")?,
                "negative_reals" => sign(cx, "less")?,
                "non_negative_reals" | "nonnegative_reals" => sign(cx, "greater_equal")?,
                "non_positive_reals" | "nonpositive_reals" => sign(cx, "less_equal")?,
                _ => None,
            })
        }
        Some(rel @ ("equal" | "unequal")) => {
            let same = if is_root_object(h, a) && is_root_object(h, b) {
                Some(a == b)
            } else if is_root_object(h, a) && rational(b) || is_root_object(h, b) && rational(a) {
                Some(false)
            } else {
                None
            };
            Ok(same.map(|e| e == (rel == "equal")))
        }
        Some("less" | "greater" | "less_equal" | "greater_equal") => {
            for t in [a, b] {
                if root_is_real(cx, t)? == Some(false) {
                    return Ok(Some(false));
                }
            }
            Ok(None)
        }
        _ => Ok(None),
    }
}

/// Does `t` mention one of `vars` other than inside `abs`, `re`, `im_part` or `arg` (real functions of a complex
/// number)?
pub(crate) fn mentions_outside_parts<'h>(h: &'h impl Store, t: T<'h>, vars: &[T<'h>]) -> bool {
    let mut stack = vec![t];
    while let Some(u) = stack.pop() {
        if vars.contains(&u) {
            return true;
        }
        if matches!(head_name(h, u).as_deref(), Some("abs" | "re" | "im_part" | "arg")) {
            continue;
        }
        if let View::App { args, .. } = h.view(u) {
            stack.extend(args.iter().copied());
        }
    }
    false
}

/// Does `t` mention one of `vars`?
fn mentions<'h>(h: &'h impl Store, t: T<'h>, vars: &[T<'h>]) -> bool {
    let mut stack = mc_api::walk::Walk::new(t);
    while let Some(u) = stack.pop() {
        if vars.contains(&u) {
            return true;
        }
        if let View::App { head, args } = h.view(u) {
            stack.push(head);
            stack.extend(args.iter().copied());
        }
    }
    false
}

/// The condition with each `z == c` and `z != c` (c a number) inside `and`, `or`, `not` written through the parts of
/// z: `re(z) == re(c) and im_part(z) == im_part(c)` and its negation, so that a condition on the parts of z that also
/// names points of the plane is a condition on the parts alone.
fn split_points<'h>(cx: &mut NativeCx<'_, '_, 'h>, t: T<'h>, z: T<'h>) -> Res<T<'h>> {
    let h = cx.heap();
    let View::App { head, args } = h.view(t) else { return Ok(t) };
    match head_name(h, t).as_deref() {
        Some("and" | "or" | "not") => {
            let mut new = Vec::with_capacity(args.len());
            for &a in args {
                new.push(split_points(cx, a, z)?);
            }
            Ok(h.app(head, &new))
        }
        Some(rel @ ("equal" | "unequal")) => {
            let &[a, b] = args else { return Ok(t) };
            let neg = rel == "unequal";
            let c = if a == z && !mentions(h, b, &[z]) {
                b
            } else if b == z && !mentions(h, a, &[z]) {
                a
            } else {
                return Ok(t);
            };
            let num = cx.eval(h.call(h.sym("is_numeric"), &[c]))?;
            if !cx.is_true(num) {
                return Ok(t);
            }
            let part = |f: &str, u: T<'h>| h.call(h.sym(f), &[u]);
            let (rc, ic) = (cx.eval(part("re", c))?, cx.eval(part("im_part", c))?);
            let both = h.call(
                h.sym("and"),
                &[h.call(h.sym("equal"), &[part("re", z), rc]), h.call(h.sym("equal"), &[part("im_part", z), ic])],
            );
            Ok(if neg { h.call(h.sym("not"), &[both]) } else { both })
        }
        _ => Ok(t),
    }
}

/// The first `abs(u)` of `t` with `u` mentioning the unknowns.
fn first_abs<'h>(h: &'h impl Store, t: T<'h>, vars: &[T<'h>]) -> Option<(T<'h>, T<'h>)> {
    let mut stack = mc_api::walk::Walk::new(t);
    while let Some(u) = stack.pop() {
        if let View::App { head, args } = h.view(u) {
            if let (View::Sym(s), [a]) = (h.view(head), args) {
                if h.sym_name(s) == "abs" && mentions(h, *a, vars) {
                    return Some((u, *a));
                }
            }
            stack.extend(args.iter().copied());
        }
    }
    None
}

/// Over the reals: `abs(u)` replaced by `u` under `u >= 0` and by `-u` under `u < 0`, each case solved with the
/// domain; the solutions of both.
fn split_abs<'h>(cx: &mut NativeCx<'_, '_, 'h>, eqs: T<'h>, xs: T<'h>) -> Res<Option<T<'h>>> {
    let h = cx.heap();
    let vars: Vec<T<'h>> = match cx.as_list(xs) {
        Some(v) => v.to_vec(),
        None => vec![xs],
    };
    let Some((a, u)) = first_abs(h, eqs, &vars) else { return Ok(None) };
    let mut out = vec![];
    for (sign, rel) in [(1, "greater_equal"), (-1, "less")] {
        let val = cx.eval(h.call(h.sym(names::MUL), &[h.int(sign), u]))?;
        let rule = h.call(h.sym(names::RULE), &[a, val]);
        let replaced = cx.eval(h.call(h.sym("rewrite"), &[eqs, rule]))?;
        let cond = h.call(h.sym(rel), &[u, h.int(0)]);
        let both = h.call(h.sym("and"), &[replaced, cond]);
        let r = solve(cx, &[both, xs, h.sym_term(h.sym("reals")), no_facts_option(h)])?;
        let Some(r) = r else { return Ok(None) };
        let Some(items) = cx.as_list(r) else { return Ok(None) };
        out.extend_from_slice(items);
    }
    if vars.len() == 1 {
        sort_by_value(cx, &mut out)?;
    }
    Ok(Some(cx.list(&out)))
}

/// `options(assumptions -> false)`: the trailing option of the inner calls of this module, which must not read the
/// context again.
pub fn no_facts_option<'h>(h: &'h impl Store) -> T<'h> {
    let rule = |k: &str, v: bool| h.call(h.sym(names::RULE), &[h.sym_term(h.sym(k)), h.sym_term(h.sym(if v { names::TRUE } else { names::FALSE }))]);
    let mut rs = vec![rule("assumptions", false)];
    // the formula settings in force go into the inner call's term: an earlier evaluation of the same call without
    // them is memoised and would answer for it (root objects where `quartics: true` asks for radicals)
    let s = crate::front::current();
    if let Some(c) = s.cubics {
        rs.push(rule("cubics", c));
    }
    if let Some(q) = s.quartics {
        rs.push(rule("quartics", q));
    }
    h.call(h.sym("options"), &rs)
}

/// The arguments without a trailing [`no_facts_option`], and whether it was there.
pub fn strip_no_facts<'a, 'h>(h: &'h impl Store, args: &'a [T<'h>]) -> (&'a [T<'h>], bool) {
    match args.split_last() {
        Some((&last, rest)) if last == no_facts_option(h) => (rest, true),
        _ => (args, false),
    }
}

/// Does `t` have a power with a non-integer exponent whose base mentions the unknowns?
fn has_radical<'h>(h: &'h impl Store, t: T<'h>, vars: &[T<'h>]) -> bool {
    let mut stack = mc_api::walk::Walk::new(t);
    while let Some(u) = stack.pop() {
        if let View::App { head, args } = h.view(u) {
            if let (View::Sym(s), [b, e]) = (h.view(head), args) {
                if h.sym_name(s) == names::POW && matches!(h.view(*e), View::Rational { .. }) && mentions(h, *b, vars) {
                    return true;
                }
            }
            stack.extend(args.iter().copied());
        }
    }
    false
}

/// Sample values of the parameters for [`spurious`].
const SAMPLES: [[f64; 6]; 2] = [[0.7, 1.3, 2.1, 0.37, 3.3, 1.9], [1.7, 0.45, 2.9, 1.15, 0.8, 2.6]];

/// Is the solution `s` (rules) spurious: an equation's residual clearly nonzero, numerically, at every sample of
/// the other symbols and generated constants `c(k)`? (A solution that is right at one sample, or whose residual has
/// no numeric value at a sample, is kept.)
fn spurious<'h>(cx: &mut NativeCx<'_, '_, 'h>, equations: &[T<'h>], vars: &[T<'h>], s: T<'h>) -> Res<bool> {
    let h = cx.heap();
    let mut params = vec![];
    let mut stack: Vec<T<'h>> = equations.to_vec();
    stack.push(s);
    while let Some(u) = stack.pop() {
        match h.view(u) {
            View::Sym(sy) => {
                let n = h.sym_name(sy);
                if !vars.contains(&u) && !params.contains(&u) && !matches!(n.as_str(), "pi" | "e" | "im" | "euler_gamma") {
                    params.push(u);
                }
            }
            // a generated constant c(k) (a head applied to integers only) is a parameter
            View::App { args, .. } if !args.is_empty() && args.iter().all(|&a| matches!(h.view(a), View::Int(_))) && matches!(head_name(h, u).as_deref(), Some("c")) => {
                if !params.contains(&u) {
                    params.push(u);
                }
            }
            // the bound variable of a root object's function is not a parameter
            View::App { args, .. } if !is_root_object(h, u) && head_name(h, u).as_deref() != Some("fn") => stack.extend(args.iter().copied()),
            _ => {}
        }
    }
    let mut decided = 0;
    'sample: for sample in SAMPLES {
        let mut rules: Vec<T<'h>> = params.iter().enumerate().map(|(i, &p)| h.call(h.sym(names::RULE), &[p, h.real(sample[i % 6] * (1.0 + (i / 6) as f64))])).collect();
        let at = cx.eval(h.call(h.sym("rewrite"), &[s, cx.list(&rules)]))?;
        rules.extend(cx.as_list(at).unwrap_or(&[]).iter().copied());
        let rl = cx.list(&rules);
        for &e in equations {
            let View::App { args: &[l, r], .. } = h.view(e) else { continue 'sample };
            let lv = cx.eval(h.call(h.sym("n"), &[h.call(h.sym("rewrite"), &[l, rl])]))?;
            let rv = cx.eval(h.call(h.sym("n"), &[h.call(h.sym("rewrite"), &[r, rl])]))?;
            let mag = |v: T<'h>, cx: &mut NativeCx<'_, '_, 'h>| -> Res<Option<f64>> {
                let a = cx.eval(h.call(h.sym("abs"), &[v]))?;
                Ok(match h.view(a) {
                    View::Real(x) if x.is_finite() => Some(x),
                    View::Int(k) => Some(k as f64),
                    _ => None,
                })
            };
            let d = cx.eval(h.call(h.sym(names::ADD), &[lv, h.call(h.sym(names::MUL), &[h.int(-1), rv])]))?;
            // a residual without a numeric value decides nothing at this sample
            let (Some(dm), Some(lm), Some(rm)) = (mag(d, cx)?, mag(lv, cx)?, mag(rv, cx)?) else { continue 'sample };
            if dm > 1e-6 * (1.0 + lm + rm) {
                decided += 1;
                continue 'sample;
            }
        }
        // every equation holds at this sample
        return Ok(false);
    }
    // spurious only when some sample showed a clearly nonzero residual
    Ok(decided > 0)
}
