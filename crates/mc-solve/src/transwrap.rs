//! Root objects of analytic functions (`mc_algebra::transroot`) where other functions meet them: `n` gives their
//! values, and the one-variable extrema on a closed bounded interval, the real line or a closed half-line (through
//! `tails`) give them as critical points when the methods installed before decline.
use mc_algebra::transroot::{self, Goal};
use mc_api::{Store, View, T};
use mc_eval::{Native, NativeCx, Reply, Res};
use std::sync::atomic::AtomicBool;
use std::sync::Arc;

/// `n(e)`, `n(e, d)` with root objects of analytic functions inside `e`: each replaced by its value first.
pub(crate) struct NumericRoots {
    pub inner: Box<dyn Native>,
    pub stop: Arc<AtomicBool>,
}

impl Native for NumericRoots {
    fn reads_term(&self) -> bool {
        self.inner.reads_term()
    }

    fn curried(&self) -> bool {
        self.inner.curried()
    }

    fn trace(&mut self, visit: &mut dyn FnMut(&mut mc_core::Raw)) {
        self.inner.trace(visit);
    }

    fn call<'h>(&self, cx: &mut NativeCx<'_, '_, 'h>, t: T<'h>, args: &[T<'h>]) -> Res<Reply<'h>> {
        if transroot::any_made() {
            let h = cx.heap();
            let digits = match args {
                [_] => Some(None),
                [_, d] => match h.view(*d) {
                    View::Int(d @ 1..=100_000) => Some(Some(d as u64)),
                    _ => None,
                },
                _ => None,
            };
            if let Some(digits) = digits {
                if let Some(v) = transroot::numeric_objects(cx, &self.stop, args[0], digits)? {
                    let mut new = args.to_vec();
                    new[0] = v;
                    return self.inner.call(cx, t, &new);
                }
            }
        }
        self.inner.call(cx, t, args)
    }
}

/// `minimize`, `maximize`, `min_value`, `max_value`, `arg_min`, `arg_max` of a function of one variable on a
/// closed bounded interval, the real line or a closed half-line, after the methods installed before decline.
pub(crate) struct Extremum {
    pub inner: Box<dyn Native>,
    pub stop: Arc<AtomicBool>,
    pub max: bool,
    pub goal: Goal,
}

impl Native for Extremum {
    fn reads_term(&self) -> bool {
        self.inner.reads_term()
    }

    fn curried(&self) -> bool {
        self.inner.curried()
    }

    fn trace(&mut self, visit: &mut dyn FnMut(&mut mc_core::Raw)) {
        self.inner.trace(visit);
    }

    fn call<'h>(&self, cx: &mut NativeCx<'_, '_, 'h>, t: T<'h>, args: &[T<'h>]) -> Res<Reply<'h>> {
        let r = self.inner.call(cx, t, args)?;
        if !matches!(r, Reply::Decline) {
            return Ok(r);
        }
        let &[fc, x] = args else { return Ok(r) };
        let (f, cond) = match cx.as_list(fc) {
            Some(&[f, cond]) => (f, Some(cond)),
            Some(_) => return Ok(r),
            None => (fc, None),
        };
        if let Some(cond) = cond {
            if let Some(v) = transroot::minimize_interval(cx, &self.stop, f, cond, x, self.max, self.goal)? {
                return Ok(Reply::Done(v));
            }
        }
        // the real line or a closed half-line
        Ok(match crate::tails::minimize_line(cx, &self.stop, f, cond, x, self.max, self.goal)? {
            Some(v) => Reply::Done(v),
            None => r,
        })
    }
}

/// `count_roots(f, x)` of an analytic function that is not a polynomial: the number of its real roots when each
/// one is isolated and proved simple (`realline`).
pub(crate) struct CountRoots {
    pub inner: Box<dyn Native>,
    pub stop: Arc<AtomicBool>,
}

impl Native for CountRoots {
    fn reads_term(&self) -> bool {
        self.inner.reads_term()
    }

    fn curried(&self) -> bool {
        self.inner.curried()
    }

    fn trace(&mut self, visit: &mut dyn FnMut(&mut mc_core::Raw)) {
        self.inner.trace(visit);
    }

    fn call<'h>(&self, cx: &mut NativeCx<'_, '_, 'h>, t: T<'h>, args: &[T<'h>]) -> Res<Reply<'h>> {
        let r = self.inner.call(cx, t, args)?;
        if !matches!(r, Reply::Decline) {
            return Ok(r);
        }
        let &[f, x] = args else { return Ok(r) };
        if !matches!(cx.heap().view(x), View::Sym(_)) {
            return Ok(r);
        }
        Ok(match crate::realline::count_line(cx, &self.stop, f, x)? {
            Some(n) => Reply::Done(cx.heap().int(n as i64)),
            None => r,
        })
    }
}

/// `solve`, `reduce` and `n_solve` of a square system of analytic equations with bounds on the real and imaginary
/// parts of every unknown: every root in the box (`mc_algebra::transsys`).
pub(crate) fn system_box<'h>(cx: &mut NativeCx<'_, '_, 'h>, stop: &Arc<AtomicBool>, args: &[T<'h>], form: transroot::Form) -> Res<Option<T<'h>>> {
    use mc_algebra::transsys::{solve_box, SysForm};
    let form = match form {
        transroot::Form::Rules => SysForm::Rules,
        transroot::Form::Condition => SysForm::Condition,
        transroot::Form::Numbers => SysForm::Numbers,
    };
    solve_box(cx, stop, args, form)
}

/// `find_instance` of a square system of analytic equations over the complex numbers, after the methods installed
/// before decline: roots from a seeded search, as root objects of the system.
pub(crate) struct SystemInstance {
    pub inner: Box<dyn Native>,
    pub stop: Arc<AtomicBool>,
}

impl Native for SystemInstance {
    fn reads_term(&self) -> bool {
        self.inner.reads_term()
    }

    fn curried(&self) -> bool {
        self.inner.curried()
    }

    fn trace(&mut self, visit: &mut dyn FnMut(&mut mc_core::Raw)) {
        self.inner.trace(visit);
    }

    fn call<'h>(&self, cx: &mut NativeCx<'_, '_, 'h>, t: T<'h>, args: &[T<'h>]) -> Res<Reply<'h>> {
        // a polynomial system of huge degree: the seeded search first (the exact methods would build its polynomials)
        if mc_algebra::transsys::huge_system(cx, args)? {
            if let Some(v) = mc_algebra::transsys::find_instance(cx, &self.stop, args)? {
                return Ok(Reply::Done(v));
            }
        }
        let r = self.inner.call(cx, t, args)?;
        let h = cx.heap();
        let fi = h.sym_term(h.sym("find_instance"));
        let open = match &r {
            Reply::Decline => true,
            Reply::Done(v) => matches!(h.view(*v), View::App { head, .. } if head == fi),
            _ => false,
        };
        if !open {
            return Ok(r);
        }
        if let Some(v) = mc_algebra::transsys::find_instance(cx, &self.stop, args)? {
            return Ok(Reply::Done(v));
        }
        Ok(match transroot::find_in_plane(cx, &self.stop, args)? {
            Some(v) => Reply::Done(v),
            None => r,
        })
    }
}

/// Wraps `find_instance` after every other method of it is installed.
pub(crate) fn install_late(k: &mut mc_eval::Kernel, h: &mc_core::Heap, stop: &Arc<AtomicBool>) {
    let st = stop.clone();
    k.wrap_native(h.sym("find_instance"), move |inner| Box::new(SystemInstance { inner, stop: st }));
}

/// Wraps `n`, `count_roots` and the extrema (after the natives they wrap are installed).
pub(crate) fn install(k: &mut mc_eval::Kernel, h: &mc_core::Heap, stop: &Arc<AtomicBool>) {
    let st = stop.clone();
    k.wrap_native(h.sym("n"), move |inner| Box::new(NumericRoots { inner, stop: st }));
    let st = stop.clone();
    k.wrap_native(h.sym("count_roots"), move |inner| Box::new(CountRoots { inner, stop: st }));
    for (name, max, goal) in [
        ("minimize", false, Goal::Both),
        ("maximize", true, Goal::Both),
        ("min_value", false, Goal::Value),
        ("max_value", true, Goal::Value),
        ("arg_min", false, Goal::Point),
        ("arg_max", true, Goal::Point),
    ] {
        let st = stop.clone();
        k.wrap_native(h.sym(name), move |inner| Box::new(Extremum { inner, stop: st, max, goal }));
    }
}
