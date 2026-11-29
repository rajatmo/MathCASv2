//! Roots of square systems of analytic equations as exact objects: `root([[f1, ..., fn], [z1, ..., zn]], k)` stands
//! for the k-th coordinate of the root of the map F = (f1, ..., fn) of C^n that Newton's iteration from
//! (z1, ..., zn) reaches, when that root is simple and isolated with proof (the functions are `&(...)` of the slots
//! `&1, ..., &n`).
//!
//! - **Isolation** (Krawczyk's operator in several variables: Krawczyk, Computing 4 (1969); Moore, Kearfott and
//!   Cloud, *Introduction to Interval Analysis*, SIAM 2009, section 8.2; Rump, Acta Numerica 19 (2010), section 13):
//!   for a box Z (a complex rectangle in every coordinate) with centre c, a point matrix Y near the inverse of the
//!   Jacobian at c and an enclosure J of the Jacobian on Z, `K(Z) = c - Y F(c) + (I - Y J)(Z - c)`. When K(Z) lies
//!   in the interior of Z, F has exactly one zero in Z, and it lies in K(Z); when K(Z) does not meet Z, F has none.
//!   C^n is R^(2n): the product of complex rectangles is the real interval product with the 2 x 2 blocks
//!   `[[a, -b], [b, a]]` of a holomorphic map's real Jacobian, so the real theorem applies to the complex boxes. F
//!   must have an enclosure on all of Z (the enclosures refuse boxes that meet a pole or a branch cut), so F is
//!   holomorphic on Z. The enclosures are those of `mc_numeric` (ball arithmetic over the whole box).
//! - **The object**: the functions as given (lhs - rhs, evaluated) and the machine point nearest the proved root,
//!   both parts of every coordinate. Creating it proves the isolation; `n` refines the box to the digits asked
//!   (Newton's iteration at a higher precision with the linear systems solved at that precision, then Krawczyk's
//!   test again inside the old box).
//! - **All roots in a box** (generalised bisection, Kearfott, *Rigorous Global Search*, Kluwer 1996, ch. 5; Moore,
//!   Kearfott and Cloud, section 8.4): a box on which an enclosure of some f_i excludes 0, or whose Krawczyk image
//!   misses it, has no root; one whose image lies in its interior has exactly one; any other is cut in two across
//!   its widest side at a point slightly off the middle. A root on a face of the search region, or a multiple root,
//!   is never proved: the search gives up.
//! - **A seeded search** (no region): Newton's iteration with a halved step while the residual grows, from a fixed
//!   sequence of starting points; each point reached is proved as above, and roots are distinct when their proved
//!   boxes are disjoint.
use crate::transroot::{f64_float, float_f64, metered, num_point, MADE};
use mc_api::{names, Store, View, T};
use mc_arith::num::{Ball, Float, Mag};
use mc_arith::{Arith, Num, Real};
use mc_core::Heap;
use mc_eval::{NativeCx, Reply, Res};
use mc_numeric::cball::CBall;
use mc_numeric::numeval::{Graph, Island, Names};
use mc_poly::work::{Meter, WorkResult};
use std::cmp::Ordering;
use std::sync::atomic::{AtomicBool, Ordering as AO};
use std::sync::Arc;

/// The working precisions tried in turn (bits).
const PRECISIONS: [u64; 3] = [64, 128, 256];
/// The bits of the box a root object is made from.
const OBJECT_BITS: u64 = 80;
/// The most unknowns of a system.
const MAX_VARS: usize = 6;
/// The most boxes one search of a region may examine.
const MAX_BOXES: u64 = 5_000;
/// The most starting points of a seeded search.
const MAX_SEEDS: usize = 4_000;

// ---------------------------------------------------------------------------------------------------------------
// boxes

fn mid(z: &CBall) -> CBall {
    CBall::new(Ball::exact(z.re.mid.clone()), Ball::exact(z.im.mid.clone()))
}

fn top(z: &CBall) -> i64 {
    let t = |x: &Float| if x.is_zero() { -100_000 } else { x.top() };
    t(&z.re.mid).max(t(&z.im.mid))
}

fn interior(a: &Ball, b: &Ball) -> bool {
    let (al, ah) = a.ends();
    let (bl, bh) = b.ends();
    al.cmp_exact(&bl) == Ordering::Greater && ah.cmp_exact(&bh) == Ordering::Less
}

fn within(a: &Ball, b: &Ball) -> bool {
    let (al, ah) = a.ends();
    let (bl, bh) = b.ends();
    al.cmp_exact(&bl) != Ordering::Less && ah.cmp_exact(&bh) != Ordering::Greater
}

fn meets(a: &Ball, b: &Ball) -> bool {
    let (al, ah) = a.ends();
    let (bl, bh) = b.ends();
    al.cmp_exact(&bh) != Ordering::Greater && bl.cmp_exact(&ah) != Ordering::Greater
}

/// Every coordinate of `k` in the interior of that of `z`.
fn inside(k: &[CBall], z: &[CBall]) -> bool {
    k.iter().zip(z).all(|(a, b)| interior(&a.re, &b.re) && interior(&a.im, &b.im))
}

fn subset(k: &[CBall], z: &[CBall]) -> bool {
    k.iter().zip(z).all(|(a, b)| within(&a.re, &b.re) && within(&a.im, &b.im))
}

fn overlap(k: &[CBall], z: &[CBall]) -> bool {
    k.iter().zip(z).all(|(a, b)| meets(&a.re, &b.re) && meets(&a.im, &b.im))
}

fn accurate(z: &[CBall], bits: u64) -> bool {
    z.iter().all(|c| {
        let size = top(c).max(-(bits as i64) * 4);
        [&c.re, &c.im].iter().all(|b| b.rad.is_zero() || b.rad.log2() < (size - bits as i64) as f64)
    })
}

/// A machine approximation of a ball's midpoint.
fn approx(z: &CBall) -> (f64, f64) {
    (float_f64(&z.re.mid), float_f64(&z.im.mid))
}

fn norm(v: &[CBall]) -> f64 {
    v.iter().map(|z| {
        let (a, b) = approx(z);
        a.hypot(b)
    })
    .fold(0.0, f64::max)
}

// ---------------------------------------------------------------------------------------------------------------
// the system

/// F and its Jacobian as numeric graphs in the unknowns.
pub(crate) struct System<'h> {
    g: Graph<'h>,
    f: Vec<Island>,
    j: Vec<Island>,
    /// no complex number in the functions (F(conj w) = conj F(w))
    real: bool,
}

impl System<'_> {
    fn n(&self) -> usize {
        self.f.len()
    }
    /// Enclosures of F on the box z.
    fn values(&self, z: &[CBall], p: u64) -> Option<Vec<CBall>> {
        self.f.iter().map(|is| self.g.eval_complex_at(is, p, z)).collect()
    }
    /// Enclosures of the Jacobian on the box z (row-major).
    fn jacobian(&self, z: &[CBall], p: u64) -> Option<Vec<CBall>> {
        self.j.iter().map(|is| self.g.eval_complex_at(is, p, z)).collect()
    }
}

/// The graphs of `fs` and their partial derivatives in `vars` (evaluated by `d`); `None` when one is not numeric.
fn system<'h>(cx: &mut NativeCx<'_, '_, 'h>, fs: &[T<'h>], vars: &[T<'h>]) -> Res<Option<System<'h>>> {
    let h: &'h Heap = cx.heap();
    let mut syms = vec![];
    for &v in vars {
        let View::Sym(s) = h.view(v) else { return Ok(None) };
        syms.push(s);
    }
    let mut all = fs.to_vec();
    for &f in fs {
        for &v in vars {
            all.push(cx.eval(h.call(h.sym("d"), &[f, v]))?);
        }
    }
    let ar = Arith::new(h);
    let nm = Names::new(h);
    let list = h.call(h.sym(names::LIST), &all);
    let g = Graph::build_with_vars(h, &ar, &nm, list, &syms);
    let mut is = vec![];
    for &t in &all {
        let Some(node) = g.node(t) else { return Ok(None) };
        let island = g.island(node);
        if g.has_abs(&island) {
            return Ok(None);
        }
        is.push(island);
    }
    let j = is.split_off(fs.len());
    // real coefficients: no complex number and no `im` anywhere in the functions
    let imu = sym(h, "im");
    let mut real = true;
    let mut stack = fs.to_vec();
    while let Some(u) = stack.pop() {
        if u == imu || matches!(ar.num(u), Some(Num::Complex(..))) {
            real = false;
            break;
        }
        if let View::App { head, args } = h.view(u) {
            stack.push(head);
            stack.extend_from_slice(args);
        }
    }
    Ok(Some(System { g, f: is, j, real }))
}

// ---------------------------------------------------------------------------------------------------------------
// linear algebra on midpoints

/// The solution of A u = b with point arithmetic on the midpoints at precision p (partial pivoting).
fn solve_mid(a: &[CBall], b: &[CBall], n: usize, p: u64) -> Option<Vec<CBall>> {
    let mut a: Vec<CBall> = a.iter().map(mid).collect();
    let mut b: Vec<CBall> = b.iter().map(mid).collect();
    for col in 0..n {
        let piv = (col..n).max_by(|&r, &s| {
            let (x, y) = approx(&a[r * n + col]);
            let (u, v) = approx(&a[s * n + col]);
            x.hypot(y).total_cmp(&u.hypot(v))
        })?;
        let (x, y) = approx(&a[piv * n + col]);
        if x == 0.0 && y == 0.0 {
            return None;
        }
        if piv != col {
            for k in 0..n {
                a.swap(piv * n + k, col * n + k);
            }
            b.swap(piv, col);
        }
        let inv = mid(&a[col * n + col].recip(p)?);
        for r in col + 1..n {
            let factor = mid(&a[r * n + col].mul(&inv, p));
            for k in col..n {
                let v = mid(&a[r * n + k].sub(&factor.mul(&a[col * n + k], p), p));
                a[r * n + k] = v;
            }
            b[r] = mid(&b[r].sub(&factor.mul(&b[col], p), p));
        }
    }
    let mut u = vec![CBall::from_i64(0); n];
    for r in (0..n).rev() {
        let mut s = b[r].clone();
        for k in r + 1..n {
            s = mid(&s.sub(&a[r * n + k].mul(&u[k], p), p));
        }
        u[r] = mid(&s.div(&a[r * n + r], p)?);
    }
    Some(u)
}

/// A point matrix near the inverse of the midpoint matrix of `a`.
fn inverse_mid(a: &[CBall], n: usize, p: u64) -> Option<Vec<CBall>> {
    let mut cols = vec![];
    for c in 0..n {
        let e: Vec<CBall> = (0..n).map(|r| CBall::from_i64(i64::from(r == c))).collect();
        cols.push(solve_mid(a, &e, n, p)?);
    }
    let mut y = vec![CBall::from_i64(0); n * n];
    for (c, col) in cols.into_iter().enumerate() {
        for (r, v) in col.into_iter().enumerate() {
            y[r * n + c] = v;
        }
    }
    Some(y)
}

// ---------------------------------------------------------------------------------------------------------------
// isolation

/// Krawczyk's operator on the box z.
fn krawczyk(s: &System, z: &[CBall], p: u64) -> Option<Vec<CBall>> {
    let c: Vec<CBall> = z.iter().map(mid).collect();
    let fc = s.values(&c, p)?;
    let jz = s.jacobian(z, p)?;
    // F itself has an enclosure on the box: it is holomorphic there
    s.values(z, p)?;
    krawczyk_with(s, z, &c, &fc, &jz, p)
}

/// The mean value form F(c) + J(Z) (Z - c), an enclosure of F on Z (F holomorphic on Z).
fn mean_value(z: &[CBall], c: &[CBall], fc: &[CBall], jz: &[CBall], p: u64) -> Vec<CBall> {
    let n = z.len();
    (0..n)
        .map(|i| {
            let mut v = fc[i].clone();
            for j in 0..n {
                v = v.add(&jz[i * n + j].mul(&z[j].sub(&c[j], p), p), p);
            }
            v
        })
        .collect()
}

/// Krawczyk's operator from F at the centre c and the Jacobian's enclosure on z (F known holomorphic on z).
fn krawczyk_with(s: &System, z: &[CBall], c: &[CBall], fc: &[CBall], jz: &[CBall], p: u64) -> Option<Vec<CBall>> {
    let n = s.n();
    let jc = s.jacobian(c, p)?;
    let y = inverse_mid(&jc, n, p)?;
    let dz: Vec<CBall> = z.iter().zip(c).map(|(a, b)| a.sub(b, p)).collect();
    let mut k = Vec::with_capacity(n);
    for i in 0..n {
        let mut v = c[i].clone();
        for j in 0..n {
            v = v.sub(&y[i * n + j].mul(&fc[j], p), p);
        }
        // row i of I - Y J(Z), times Z - c
        for j in 0..n {
            let mut m = CBall::from_i64(i64::from(i == j));
            for l in 0..n {
                m = m.sub(&y[i * n + l].mul(&jz[l * n + j], p), p);
            }
            v = v.add(&m.mul(&dz[j], p), p);
        }
        k.push(v);
    }
    Some(k)
}

/// Newton's iteration from `start` at precision p: the point reached and the binary exponent of the last step.
fn newton(s: &System, start: &[CBall], p: u64, m: &mut Meter) -> WorkResult<Option<(Vec<CBall>, i64)>> {
    let n = s.n();
    let mut c: Vec<CBall> = start.iter().map(mid).collect();
    for _ in 0..80 {
        m.step(16 * (n * n) as u64)?;
        let (Some(fc), Some(jc)) = (s.values(&c, p), s.jacobian(&c, p)) else { return Ok(None) };
        if fc.iter().all(|v| v.re.mid.is_zero() && v.im.mid.is_zero()) {
            return Ok(Some((c, -100_000)));
        }
        let Some(step) = solve_mid(&jc, &fc, n, p) else { return Ok(None) };
        c = c.iter().zip(&step).map(|(a, b)| mid(&a.sub(b, p))).collect();
        let st = step.iter().map(top).max().unwrap_or(-100_000);
        let size = c.iter().map(top).max().unwrap_or(0).max(0);
        if st < size - p as i64 + 8 {
            return Ok(Some((c, st)));
        }
    }
    Ok(None)
}

/// A box around the root Newton's iteration from `start` reaches, proved by Krawczyk's test to hold one root.
fn isolate(s: &System, start: &[CBall], p: u64, m: &mut Meter) -> WorkResult<Option<Vec<CBall>>> {
    let Some((c, st)) = newton(s, start, p, m)? else { return Ok(None) };
    let size = c.iter().map(top).max().unwrap_or(0).max(0);
    let base = (st + 2).max(size - p as i64 + 24);
    for k in 0..8 {
        m.step(16)?;
        let r = Mag::pow2(base + 3 * k);
        let z: Vec<CBall> = c.iter().map(|w| CBall::new(Ball { mid: w.re.mid.clone(), rad: r }, Ball { mid: w.im.mid.clone(), rad: r })).collect();
        let Some(kz) = krawczyk(s, &z, p) else { continue };
        if inside(&kz, &z) {
            return Ok(Some(kz));
        }
    }
    Ok(None)
}

fn isolate_any(s: &System, start: &[CBall], m: &mut Meter) -> WorkResult<Option<Vec<CBall>>> {
    for &p in &PRECISIONS {
        if let Some(z) = isolate(s, start, p, m)? {
            return Ok(Some(z));
        }
    }
    Ok(None)
}

/// The box z (one root, proved) narrowed to `bits` correct bits in every coordinate.
fn refine(s: &System, z: &[CBall], bits: u64, m: &mut Meter) -> WorkResult<Option<Vec<CBall>>> {
    if accurate(z, bits) {
        return Ok(Some(z.to_vec()));
    }
    let start: Vec<CBall> = z.iter().map(mid).collect();
    let mut p = bits + 40;
    for _ in 0..4 {
        if let Some(k) = isolate(s, &start, p, m)? {
            if subset(&k, z) && accurate(&k, bits) {
                return Ok(Some(k));
            }
        }
        p *= 2;
    }
    Ok(None)
}

// ---------------------------------------------------------------------------------------------------------------
// searches

/// The roots of F in the closed box `region` (every root in its interior), as proved disjoint boxes; `None` when
/// not proved.
fn region_roots(s: &System, region: &[CBall], m: &mut Meter) -> WorkResult<Option<Vec<Vec<CBall>>>> {
    let n = s.n();
    'prec: for &p in &PRECISIONS[..2] {
        let mut budget = MAX_BOXES;
        let mut stack = vec![region.to_vec()];
        let mut out: Vec<Vec<CBall>> = vec![];
        let size = region.iter().map(|z| z.re.rad.log2().max(z.im.rad.log2())).fold(f64::NEG_INFINITY, f64::max);
        while let Some(z) = stack.pop() {
            m.step(32 * (n * n) as u64)?;
            if budget == 0 {
                return Ok(None);
            }
            budget -= 1;
            let Some(fz) = s.values(&z, p) else {
                // no enclosure: a pole or a cut, or a box too wide for the enclosure; cut it while it is wide
                let w = z.iter().map(|c| c.re.rad.log2().max(c.im.rad.log2())).fold(f64::NEG_INFINITY, f64::max);
                if w < size - 30.0 {
                    return Ok(None);
                }
                stack.extend(bisect(&z));
                continue;
            };
            if fz.iter().any(|v| !v.contains_zero()) {
                continue;
            }
            let c: Vec<CBall> = z.iter().map(mid).collect();
            if let (Some(fc), Some(jz)) = (s.values(&c, p), s.jacobian(&z, p)) {
                // the mean value form is much tighter than the plain enclosure on small boxes
                if mean_value(&z, &c, &fc, &jz, p).iter().any(|v| !v.contains_zero()) {
                    continue;
                }
                if let Some(k) = krawczyk_with(s, &z, &c, &fc, &jz, p) {
                    if !overlap(&k, &z) {
                        continue;
                    }
                    if inside(&k, &z) {
                        out.push(k);
                        continue;
                    }
                }
            }
            let w = z.iter().map(|c| c.re.rad.log2().max(c.im.rad.log2())).fold(f64::NEG_INFINITY, f64::max);
            if w < size - (p as f64) / 2.0 {
                continue 'prec;
            }
            stack.extend(bisect(&z));
        }
        return Ok(Some(out));
    }
    Ok(None)
}

/// The two halves of a box across its widest side, cut at 0.4921875 of the side (off the middle, so that a root
/// with simple coordinates does not fall on a face).
fn bisect(z: &[CBall]) -> Vec<Vec<CBall>> {
    let mut best = (0, false, f64::NEG_INFINITY);
    for (i, c) in z.iter().enumerate() {
        for (im, b) in [(false, &c.re), (true, &c.im)] {
            let w = if b.rad.is_zero() { f64::NEG_INFINITY } else { b.rad.log2() };
            if w > best.2 {
                best = (i, im, w);
            }
        }
    }
    let (i, im, _) = best;
    let b = if im { &z[i].im } else { &z[i].re };
    let (lo, hi) = b.ends();
    let w = hi.sub_exact(&lo).mul_exact(&Float::from_i64(63));
    let s = lo.add_exact(&Float::new(w.neg, w.man, w.exp - 7));
    let halves = [crate::transroots::span(&lo, &s), crate::transroots::span(&s, &hi)];
    halves
        .into_iter()
        .map(|half| {
            let mut w = z.to_vec();
            w[i] = if im { CBall::new(w[i].re.clone(), half) } else { CBall::new(half, w[i].im.clone()) };
            w
        })
        .collect()
}

/// The starting points of the seeded search: coordinates from 0, the units, the points of rings of radius 1/2 to
/// 4, in order, every combination of the first k values before those with value k + 1.
fn seeds(n: usize) -> Vec<Vec<(f64, f64)>> {
    let mut vals = vec![(0.0, 0.0)];
    for r in [1.0f64, 0.5, 2.0, 4.0] {
        for k in 0..8 {
            let t = std::f64::consts::PI * (2.0 * k as f64 + 0.25) / 8.0;
            vals.push((r * t.cos(), r * t.sin()));
        }
    }
    let mut out = vec![];
    // shells: tuples whose largest index is s
    for s in 0..vals.len() {
        let mut idx = vec![0usize; n];
        loop {
            if idx.contains(&s) {
                out.push(idx.iter().map(|&i| vals[i]).collect());
                if out.len() >= MAX_SEEDS {
                    return out;
                }
            }
            // next tuple with entries <= s
            let mut k = 0;
            while k < n {
                idx[k] += 1;
                if idx[k] <= s {
                    break;
                }
                idx[k] = 0;
                k += 1;
            }
            if k == n {
                break;
            }
        }
    }
    out
}

/// Damped Newton's iteration in machine precision from a seed: the point reached, if it settles.
fn settle(s: &System, seed: &[(f64, f64)], m: &mut Meter) -> WorkResult<Option<Vec<CBall>>> {
    let n = s.n();
    let p = 64;
    let pt = |v: &[(f64, f64)]| -> Option<Vec<CBall>> {
        v.iter().map(|&(a, b)| Some(CBall::new(Ball::exact(f64_float(a)?), Ball::exact(f64_float(b)?)))).collect()
    };
    let Some(mut c) = pt(seed) else { return Ok(None) };
    let Some(mut fc) = s.values(&c, p) else { return Ok(None) };
    for _ in 0..60 {
        m.step(16 * (n * n) as u64)?;
        let Some(jc) = s.jacobian(&c, p) else { return Ok(None) };
        let Some(step) = solve_mid(&jc, &fc, n, p) else { return Ok(None) };
        let r0 = norm(&fc);
        let mut lam = 1.0f64;
        let mut moved = false;
        for _ in 0..10 {
            let Some(l) = f64_float(lam) else { return Ok(None) };
            let lb = CBall::real(Ball::exact(l));
            let w: Vec<CBall> = c.iter().zip(&step).map(|(a, b)| mid(&a.sub(&b.mul(&lb, p), p))).collect();
            if let Some(fw) = s.values(&w, p) {
                let r = norm(&fw);
                if r.is_finite() && (r < r0 || r == 0.0) {
                    c = w;
                    fc = fw;
                    moved = true;
                    break;
                }
            }
            lam *= 0.5;
        }
        if !moved || norm(&c) > 1e8 {
            return Ok(None);
        }
        if lam == 1.0 && norm(&step) <= 1e-12 * (1.0 + norm(&c)) {
            return Ok(Some(c));
        }
        if norm(&fc) == 0.0 {
            return Ok(Some(c));
        }
    }
    Ok(None)
}

/// Up to `want` roots of F from the seeded search, as proved disjoint boxes in the order found.
fn seeded_roots(s: &System, want: usize, m: &mut Meter) -> WorkResult<Vec<Vec<CBall>>> {
    let mut out: Vec<Vec<CBall>> = vec![];
    for seed in seeds(s.n()) {
        if out.len() >= want {
            break;
        }
        let Some(c) = settle(s, &seed, m)? else { continue };
        let Some(z) = isolate_any(s, &c, m)? else { continue };
        if out.iter().any(|w| overlap(w, &z)) {
            continue;
        }
        out.push(z);
    }
    Ok(out)
}

// ---------------------------------------------------------------------------------------------------------------
// the objects

fn sym<'h>(h: &'h Heap, name: &str) -> T<'h> {
    h.sym_term(h.sym(name))
}

fn slots<'h>(h: &'h Heap, n: usize) -> Vec<T<'h>> {
    (1..=n).map(|k| sym(h, &format!("&{k}"))).collect()
}

fn rewrite<'h>(cx: &mut NativeCx<'_, '_, 'h>, t: T<'h>, from: &[T<'h>], to: &[T<'h>]) -> Res<T<'h>> {
    let h = cx.heap();
    let rs: Vec<T<'h>> = from.iter().zip(to).filter(|(a, b)| a != b).map(|(&a, &b)| h.call(h.sym(names::RULE), &[a, b])).collect();
    if rs.is_empty() {
        return Ok(t);
    }
    let list = h.call(h.sym(names::LIST), &rs);
    cx.eval(h.call(h.sym("rewrite"), &[t, list]))
}

/// The machine number nearest a coordinate's midpoint (a part whose box holds 0 is 0.0).
fn machine<'h>(ar: &Arith<'h, Heap>, z: &CBall) -> T<'h> {
    let part = |b: &Ball| if b.contains_zero() { 0.0 } else { float_f64(&b.mid) };
    ar.number(&Num::Complex(Real::Machine(part(&z.re)), Real::Machine(part(&z.im))))
}

/// The functions (bodies in the slots) and the start point of a system spec `[[f1, ...], [z1, ...]]`.
fn spec_parts<'h>(cx: &mut NativeCx<'_, '_, 'h>, spec: T<'h>) -> Res<Option<(Vec<T<'h>>, Vec<CBall>)>> {
    let h = cx.heap();
    let Some(&[fl, zl]) = cx.as_list(spec) else { return Ok(None) };
    let (Some(fs), Some(zs)) = (cx.as_list(fl).map(<[T<'h>]>::to_vec), cx.as_list(zl).map(<[T<'h>]>::to_vec)) else { return Ok(None) };
    let n = fs.len();
    if !(2..=MAX_VARS).contains(&n) || zs.len() != n {
        return Ok(None);
    }
    let ar = Arith::new(h);
    let mut start = vec![];
    for &z in &zs {
        let Some(v) = ar.num(z) else { return Ok(None) };
        let Some(b) = num_point(&v, 128) else { return Ok(None) };
        start.push(b);
    }
    let sl = slots(h, n);
    let fnh = sym(h, "fn");
    let mut bodies = vec![];
    for &f in &fs {
        let View::App { head, args: &[params, body] } = h.view(f) else { return Ok(None) };
        if head != fnh {
            return Ok(None);
        }
        let Some(ps) = cx.as_list(params).map(<[T<'h>]>::to_vec) else { return Ok(None) };
        // named parameters become the slots
        let body = cx.eval(body)?;
        let body = if ps.len() == n && ps.iter().all(|&q| matches!(h.view(q), View::Sym(_))) { rewrite(cx, body, &ps, &sl)? } else { body };
        bodies.push(body);
    }
    Ok(Some((bodies, start)))
}

/// The object `root([[&(f1), ...], [z1, ...]], k)` for each k, from the functions in the unknowns `vars` and a
/// proved root box.
fn objects_of<'h>(cx: &mut NativeCx<'_, '_, 'h>, s: &System, fs: &[T<'h>], vars: &[T<'h>], z: &[CBall], stop: &Arc<AtomicBool>) -> Res<Option<Vec<T<'h>>>> {
    let h = cx.heap();
    let ar = Arith::new(h);
    let zz = z.to_vec();
    let Some(k) = metered(cx, stop, |m| refine(s, &zz, OBJECT_BITS, m))? else { return Ok(None) };
    let sl = slots(h, vars.len());
    let mut fns = vec![];
    for &f in fs {
        let b = rewrite(cx, f, vars, &sl)?;
        fns.push(h.call(h.sym("fn"), &[h.call(h.sym(names::LIST), &sl), b]));
    }
    let real = is_real_root(s, &k);
    let pts: Vec<T<'h>> = k.iter().map(|c| if real { ar.number(&Num::Real(Real::Machine(float_f64(&c.re.mid)))) } else { machine(&ar, c) }).collect();
    let spec = h.call(h.sym(names::LIST), &[h.call(h.sym(names::LIST), &fns), h.call(h.sym(names::LIST), &pts)]);
    MADE.store(true, AO::Relaxed);
    Ok(Some((1..=vars.len()).map(|i| h.call(h.sym("root"), &[spec, h.int(i as i64)])).collect()))
}

/// Is the root in the proved box `z` real? For functions with real coefficients (no complex number in them; the
/// principal branches have their cuts on the real axis) F(conj w) = conj F(w), so the conjugate of a root is a
/// root; when a box symmetric about the real axis in every coordinate around z is proved to hold one root, that
/// root equals its conjugate and is real.
fn is_real_root(s: &System, z: &[CBall]) -> bool {
    if !s.real || !z.iter().all(|c| c.im.contains_zero()) {
        return false;
    }
    let r0 = z.iter().map(|w| w.re.rad.log2().max(w.im.rad.log2())).fold(-100_000.0f64, f64::max);
    // a precision that resolves boxes of that size
    let p = ((-r0).max(64.0) as u64 + 64).min(1 << 16);
    let c: Vec<CBall> = z.iter().map(|w| CBall::real(Ball::exact(w.re.mid.clone()))).collect();
    let real_at = |v: Option<Vec<CBall>>| v.is_some_and(|v| v.iter().all(CBall::is_real));
    if !real_at(s.values(&c, p)) || !real_at(s.jacobian(&c, p)) {
        return false;
    }
    for k in 0..6 {
        let r = Mag::pow2(r0.ceil() as i64 + 1 + 2 * k);
        let b: Vec<CBall> = z.iter().map(|w| CBall::new(Ball { mid: w.re.mid.clone(), rad: r }, Ball { mid: Float::zero(), rad: r })).collect();
        if !subset(z, &b) {
            continue;
        }
        if let Some(kb) = krawczyk(s, &b, p) {
            if inside(&kb, &b) {
                return true;
            }
        }
    }
    false
}

/// Is `t` a system root object `root([[...], [...]], k)`?
pub(crate) fn is_object<'h>(h: &'h Heap, t: T<'h>) -> bool {
    let View::App { head, args: &[spec, k] } = h.view(t) else { return false };
    if head != sym(h, "root") || !matches!(h.view(k), View::Int(_)) {
        return false;
    }
    let list = sym(h, names::LIST);
    matches!(h.view(spec), View::App { head, args: &[a, b] } if head == list
        && matches!(h.view(a), View::App { head: l, .. } if l == list)
        && matches!(h.view(b), View::App { head: l, .. } if l == list))
}

/// Is `t` a call `root([[f1, ...], [z1, ...]], k)` (a coordinate of the root of a system)?
pub fn is_root_object<'h>(h: &'h Heap, t: T<'h>) -> bool {
    is_object(h, t)
}

/// `root([[f1, ...], [z1, ...]], k)`: the canonical object, or unevaluated when no simple root is isolated near the
/// start point.
pub fn root_native<'h>(cx: &mut NativeCx<'_, '_, 'h>, stop: &Arc<AtomicBool>, t: T<'h>) -> Res<Reply<'h>> {
    let h = cx.heap();
    if !is_object(h, t) {
        return Ok(Reply::Decline);
    }
    let View::App { args: &[spec, k], .. } = h.view(t) else { return Ok(Reply::Decline) };
    let View::Int(k) = h.view(k) else { return Ok(Reply::Decline) };
    let Some((fs, start)) = spec_parts(cx, spec)? else { return Ok(Reply::Decline) };
    if k < 1 || k as usize > fs.len() {
        return Ok(Reply::Decline);
    }
    let sl = slots(h, fs.len());
    let Some(s) = system(cx, &fs, &sl)? else { return Ok(Reply::Decline) };
    let Some(z) = metered(cx, stop, |m| isolate_any(&s, &start, m))? else { return Ok(Reply::Decline) };
    let Some(objs) = objects_of(cx, &s, &fs, &sl, &z, stop)? else { return Ok(Reply::Decline) };
    let obj = objs[k as usize - 1];
    Ok(if obj == t { Reply::Decline } else { Reply::Done(obj) })
}

/// The value of the k-th coordinate of a system object at `bits` bits.
pub(crate) fn object_value<'h>(cx: &mut NativeCx<'_, '_, 'h>, stop: &Arc<AtomicBool>, t: T<'h>, bits: u64) -> Res<Option<(CBall, bool)>> {
    let h = cx.heap();
    let View::App { args: &[spec, k], .. } = h.view(t) else { return Ok(None) };
    let View::Int(k) = h.view(k) else { return Ok(None) };
    let Some((fs, start)) = spec_parts(cx, spec)? else { return Ok(None) };
    if k < 1 || k as usize > fs.len() {
        return Ok(None);
    }
    let sl = slots(h, fs.len());
    let Some(s) = system(cx, &fs, &sl)? else { return Ok(None) };
    let z = metered(cx, stop, |m| {
        let Some(z) = isolate_any(&s, &start, m)? else { return Ok(None) };
        refine(&s, &z, bits, m)
    })?;
    Ok(z.map(|z| {
        let real = is_real_root(&s, &z);
        let c = z[k as usize - 1].clone();
        if real {
            (CBall::real(c.re), true)
        } else {
            (c, false)
        }
    }))
}

/// The machine value of a system object's coordinate (a real number for a proved real root; else both parts, 0.0
/// for a part whose box holds 0).
pub(crate) fn machine_value<'h>(h: &'h Heap, z: &CBall, real: bool) -> T<'h> {
    let ar = Arith::new(h);
    if real {
        ar.number(&Num::Real(Real::Machine(float_f64(&z.re.mid))))
    } else {
        machine(&ar, z)
    }
}

// ---------------------------------------------------------------------------------------------------------------
// the callers

/// The equations `l == r` of a condition (joined by `and`, or a list), as `l - r`, and the other parts.
fn equations<'h>(cx: &mut NativeCx<'_, '_, 'h>, cond: T<'h>) -> Res<(Vec<T<'h>>, Vec<T<'h>>)> {
    let h = cx.heap();
    let parts: Vec<T<'h>> = match h.view(cond) {
        View::App { head, args } if head == sym(h, "and") || head == sym(h, names::LIST) => args.to_vec(),
        _ => vec![cond],
    };
    let mut eqs = vec![];
    let mut rest = vec![];
    let mut stack: Vec<T<'h>> = parts.into_iter().rev().collect();
    while let Some(c) = stack.pop() {
        match h.view(c) {
            View::App { head, args } if head == sym(h, "and") => stack.extend(args.iter().rev().copied()),
            View::App { head, args: &[l, r] } if head == sym(h, "equal") => {
                eqs.push(cx.eval(h.call(h.sym(names::ADD), &[l, h.call(h.sym(names::MUL), &[h.int(-1), r])]))?);
            }
            _ => rest.push(c),
        }
    }
    Ok((eqs, rest))
}

fn contains<'h>(h: &'h Heap, t: T<'h>, x: T<'h>) -> bool {
    let mut stack = vec![t];
    while let Some(u) = stack.pop() {
        if u == x {
            return true;
        }
        if let View::App { head, args } = h.view(u) {
            stack.push(head);
            stack.extend_from_slice(args);
        }
    }
    false
}

/// Is every symbol of `t` an unknown or a numeric constant?
fn only_unknowns<'h>(h: &'h Heap, t: T<'h>, vars: &[T<'h>]) -> bool {
    let mut stack = vec![t];
    while let Some(u) = stack.pop() {
        match h.view(u) {
            View::Sym(s) if !vars.contains(&u) && !matches!(h.sym_name(s).as_str(), "pi" | "e" | "euler_gamma" | "catalan" | "im" | "golden_ratio") => return false,
            View::App { args, .. } => stack.extend_from_slice(args),
            _ => {}
        }
    }
    true
}

/// Has x inside something other than sums, products and integer powers (a function that is not a polynomial)?
fn transcendental<'h>(h: &'h Heap, t: T<'h>, vars: &[T<'h>]) -> bool {
    let ar = Arith::new(h);
    let mut stack = vec![t];
    while let Some(u) = stack.pop() {
        if !vars.iter().any(|&x| contains(h, u, x)) {
            continue;
        }
        let View::App { head, args } = h.view(u) else { continue };
        let name = match h.view(head) {
            View::Sym(s) => h.sym_name(s),
            _ => return true,
        };
        match name.as_str() {
            "add" | "mul" => stack.extend_from_slice(args),
            "pow" if args.len() == 2 && ar.num(args[1]).is_some_and(|n| n.as_int().is_some()) => stack.push(args[0]),
            _ => return true,
        }
    }
    false
}

/// The least exponent of a power of an unknown that makes a polynomial system one for the numeric method (no
/// Groebner basis of such degrees is built).
const HUGE_POWER: i64 = 1000;

/// Does `t` hold a power of an unknown with an integer exponent of at least [`HUGE_POWER`]?
fn huge_power<'h>(h: &'h Heap, t: T<'h>, vars: &[T<'h>]) -> bool {
    let mut stack = vec![t];
    while let Some(u) = stack.pop() {
        let View::App { head, args } = h.view(u) else { continue };
        if head == sym(h, names::POW) && args.len() == 2 && vars.iter().any(|&x| contains(h, args[0], x)) && matches!(h.view(args[1]), View::Int(k) if k.abs() >= HUGE_POWER) {
            return true;
        }
        stack.extend_from_slice(args);
    }
    false
}

/// Is `find_instance(args)` a polynomial system with a power beyond [`HUGE_POWER`], which the seeded search takes
/// before the exact methods (they would build polynomials of that degree)?
pub fn huge_system<'h>(cx: &mut NativeCx<'_, '_, 'h>, args: &[T<'h>]) -> Res<bool> {
    let h = cx.heap();
    let (Some(&cond), Some(&xs)) = (args.first(), args.get(1)) else { return Ok(false) };
    let Some(vars) = unknowns(cx, xs) else { return Ok(false) };
    let (fs, rest) = equations(cx, cond)?;
    Ok(rest.is_empty() && fs.len() == vars.len() && fs.iter().any(|&f| huge_power(h, f, &vars)))
}

/// The unknowns of a call: a list of at least two symbols.
fn unknowns<'h>(cx: &NativeCx<'_, '_, 'h>, xs: T<'h>) -> Option<Vec<T<'h>>> {
    let h = cx.heap();
    let v = cx.as_list(xs)?.to_vec();
    (v.len() >= 2 && v.len() <= MAX_VARS && v.iter().all(|&x| matches!(h.view(x), View::Sym(_)))).then_some(v)
}

/// `find_instance(eqs, [x1, ..., xn])` and `find_instance(eqs, [x1, ..., xn], k)` of n analytic equations (not all
/// polynomial) in n unknowns over the complex numbers: k roots from the seeded search, each as root objects.
/// `None` when the call is not of this kind or fewer than k roots are proved.
pub fn find_instance<'h>(cx: &mut NativeCx<'_, '_, 'h>, stop: &Arc<AtomicBool>, args: &[T<'h>]) -> Res<Option<T<'h>>> {
    let h = cx.heap();
    let (cond, xs, want) = match args {
        [c, x] => (*c, *x, 1),
        [c, x, d] if *d == sym(h, "complexes") => (*c, *x, 1),
        [c, x, k] => match h.view(*k) {
            View::Int(k @ 1..=100) => (*c, *x, k as usize),
            _ => return Ok(None),
        },
        [c, x, d, k] if *d == sym(h, "complexes") => match h.view(*k) {
            View::Int(k @ 1..=100) => (*c, *x, k as usize),
            _ => return Ok(None),
        },
        _ => return Ok(None),
    };
    let Some(vars) = unknowns(cx, xs) else { return Ok(None) };
    let (fs, rest) = equations(cx, cond)?;
    if !rest.is_empty() || fs.len() != vars.len() || !fs.iter().all(|&f| only_unknowns(h, f, &vars)) || !fs.iter().any(|&f| transcendental(h, f, &vars) || huge_power(h, f, &vars)) {
        return Ok(None);
    }
    let Some(s) = system(cx, &fs, &vars)? else { return Ok(None) };
    let found = metered(cx, stop, |m| seeded_roots(&s, want, m).map(Some))?.unwrap_or_default();
    if found.len() < want {
        return Ok(None);
    }
    let mut items = vec![];
    for z in &found {
        let Some(objs) = objects_of(cx, &s, &fs, &vars, z, stop)? else { return Ok(None) };
        let rules: Vec<T<'h>> = vars.iter().zip(&objs).map(|(&x, &o)| h.call(h.sym(names::RULE), &[x, o])).collect();
        items.push(h.call(h.sym(names::LIST), &rules));
    }
    Ok(Some(h.call(h.sym(names::LIST), &items)))
}

/// Reads `lo <= re(x) <= hi` style bounds (`re`, `im_part`, chains, strict or not) on the unknowns into per-unknown
/// [re_lo, re_hi, im_lo, im_hi] numbers; false when a part is not such a bound.
fn read_bounds<'h>(cx: &mut NativeCx<'_, '_, 'h>, c: T<'h>, vars: &[T<'h>], b: &mut [[Option<f64>; 4]]) -> Res<bool> {
    let h = cx.heap();
    let View::App { head, args } = h.view(c) else { return Ok(false) };
    let View::Sym(s) = h.view(head) else { return Ok(false) };
    let less = match h.sym_name(s).as_str() {
        "less" | "less_equal" => true,
        "greater" | "greater_equal" => false,
        _ => return Ok(false),
    };
    let ar = Arith::new(h);
    for w in args.windows(2) {
        let (lo, hi) = if less { (w[0], w[1]) } else { (w[1], w[0]) };
        let part = |u: T<'h>| -> Option<(usize, usize)> {
            for (name, off) in [("re", 0), ("im_part", 2)] {
                if let View::App { head, args: &[a] } = h.view(u) {
                    if head == sym(h, name) {
                        if let Some(i) = vars.iter().position(|&x| x == a) {
                            return Some((i, off));
                        }
                    }
                }
            }
            None
        };
        let num = |cx: &mut NativeCx<'_, '_, 'h>, u: T<'h>| -> Res<Option<f64>> {
            if vars.iter().any(|&x| contains(h, u, x)) {
                return Ok(None);
            }
            let v = cx.eval(h.call(h.sym("n"), &[u]))?;
            Ok(ar.num(v).and_then(|n| n.as_real().map(|r| r.to_f64())).filter(|v| v.is_finite()))
        };
        if let (Some((i, off)), Some(v)) = (part(hi), num(cx, lo)?) {
            b[i][off] = Some(b[i][off].map_or(v, |o: f64| o.max(v)));
        } else if let (Some((i, off)), Some(v)) = (part(lo), num(cx, hi)?) {
            b[i][off + 1] = Some(b[i][off + 1].map_or(v, |o: f64| o.min(v)));
        } else {
            return Ok(false);
        }
    }
    Ok(true)
}

/// What a region solve gives.
#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum SysForm {
    /// `solve`: `[[x -> root(...), ...], ...]`
    Rules,
    /// `reduce`: `x == root(...) and ... or ...`
    Condition,
    /// `n_solve`: rules with machine numbers
    Numbers,
}

/// `solve`, `reduce` and `n_solve` of n analytic equations (not all polynomial) in n unknowns with bounds on the
/// real and imaginary part of every unknown: every root in the box (closed or open bounds alike: a root on a face is
/// not proved and the call declines), isolated and proved. `None` when the call is not of this kind or the search
/// is not completed.
pub fn solve_box<'h>(cx: &mut NativeCx<'_, '_, 'h>, stop: &Arc<AtomicBool>, args: &[T<'h>], form: SysForm) -> Res<Option<T<'h>>> {
    let h = cx.heap();
    let (cond, xs) = match args {
        [c, x] => (*c, *x),
        [c, x, d] if *d == sym(h, "complexes") => (*c, *x),
        _ => return Ok(None),
    };
    let Some(vars) = unknowns(cx, xs) else { return Ok(None) };
    let (fs, rest) = equations(cx, cond)?;
    if fs.len() != vars.len() || rest.is_empty() || !fs.iter().all(|&f| only_unknowns(h, f, &vars)) || !fs.iter().any(|&f| transcendental(h, f, &vars)) {
        return Ok(None);
    }
    let mut b = vec![[None; 4]; vars.len()];
    for &c in &rest {
        if !read_bounds(cx, c, &vars, &mut b)? {
            return Ok(None);
        }
    }
    let mut region = vec![];
    for bi in &b {
        let [Some(a), Some(c), Some(d), Some(e)] = *bi else { return Ok(None) };
        if !(a < c && d < e) || [a, c, d, e].iter().any(|v| v.abs() > 1e6) {
            return Ok(None);
        }
        // the box widened by 2^-30 of its size on every side: a root on a face of the region lies inside the box,
        // and is kept only when its proved box lies inside the region's closed bounds
        let ball = |l: f64, u: f64| -> Option<Ball> {
            let m = f64_float((l + u) / 2.0)?;
            let r = f64_float((u - l) / 2.0 * (1.0 + 1e-9))?;
            Some(Ball { mid: m, rad: Mag::from_float_up(&r) })
        };
        let (Some(re), Some(im)) = (ball(a, c), ball(d, e)) else { return Ok(None) };
        region.push(CBall::new(re, im));
    }
    let Some(s) = system(cx, &fs, &vars)? else { return Ok(None) };
    let reg = region.clone();
    let Some(found) = metered(cx, stop, |m| region_roots(&s, &reg, m))? else { return Ok(None) };
    // every root strictly inside the bounds (a root box that meets a bound is undecided)
    let mut kept = vec![];
    for z in found {
        let zz = z.clone();
        let z = metered(cx, stop, |m| refine(&s, &zz, 64, m))?.unwrap_or(z);
        let mut inner = true;
        for (c, bi) in z.iter().zip(&b) {
            let (rl, rh) = c.re.ends();
            let (il, ih) = c.im.ends();
            let [Some(a), Some(cc), Some(d), Some(e)] = *bi else { return Ok(None) };
            let (fl, fh, gl, gh) = (float_f64(&rl), float_f64(&rh), float_f64(&il), float_f64(&ih));
            let strictly = fl > a && fh < cc && gl > d && gh < e;
            let outside = fh < a || fl > cc || gh < d || gl > e;
            if outside {
                inner = false;
            } else if !strictly {
                return Ok(None);
            }
        }
        if inner {
            kept.push(z);
        }
    }
    kept.sort_by(|a, b| {
        let ka: Vec<(f64, f64)> = a.iter().map(approx).collect();
        let kb: Vec<(f64, f64)> = b.iter().map(approx).collect();
        ka.iter().zip(&kb).map(|(x, y)| x.0.total_cmp(&y.0).then(x.1.total_cmp(&y.1))).find(|o| *o != Ordering::Equal).unwrap_or(Ordering::Equal)
    });
    let mut rows: Vec<Vec<T<'h>>> = vec![];
    for z in &kept {
        let vals = match form {
            SysForm::Numbers => {
                let real = is_real_root(&s, z);
                z.iter().map(|c| machine_value(h, c, real)).collect()
            }
            _ => match objects_of(cx, &s, &fs, &vars, z, stop)? {
                Some(o) => o,
                None => return Ok(None),
            },
        };
        rows.push(vals);
    }
    Ok(Some(match form {
        SysForm::Rules | SysForm::Numbers => {
            let items: Vec<T<'h>> = rows
                .iter()
                .map(|r| h.call(h.sym(names::LIST), &vars.iter().zip(r).map(|(&x, &v)| h.call(h.sym(names::RULE), &[x, v])).collect::<Vec<_>>()))
                .collect();
            h.call(h.sym(names::LIST), &items)
        }
        SysForm::Condition => {
            let ors: Vec<T<'h>> = rows
                .iter()
                .map(|r| h.call(h.sym("and"), &vars.iter().zip(r).map(|(&x, &v)| h.call(h.sym("equal"), &[x, v])).collect::<Vec<_>>()))
                .collect();
            match ors.len() {
                0 => sym(h, "false"),
                1 => ors[0],
                _ => h.call(h.sym("or"), &ors),
            }
        }
    }))
}
