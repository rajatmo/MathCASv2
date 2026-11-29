//! The projection method (`method: [projection, "Invariants" -> [i1, ...]]`): after every accepted step the state
//! ỹ is moved back onto the manifold where the invariants keep their initial values, g(t, y) = g(t0, y0), along the
//! normal directions: y = ỹ + G(ỹ)^T λ with G = ∂g/∂y, λ found by the simplified Newton iteration
//! λ ← λ - (G G^T)^-1 (g(ỹ + G^T λ) - g0) with G taken at ỹ (Hairer, Lubich and Wanner, Geometric Numerical
//! Integration, 2nd ed., Springer 2006, section IV.4, algorithm 4.2). The error estimate and the step size control
//! of the underlying method are those of the step before the projection.
use crate::lu::Lu;
use mc_eval::{NativeCx, Res};
use mc_numfn::NumFn;

/// A function of `(t, y1, ..., yn)`.
type Fun<'h> = Box<dyn NumFn<'h, f64> + 'h>;

/// The iterations of the simplified Newton method (each gains about the digits of the step's own error).
const ITERATIONS: usize = 4;

/// The invariants, their Jacobian and their initial values.
pub(crate) struct Projection<'h> {
    /// g(t, y): m values
    g: Fun<'h>,
    /// ∂g/∂y: m rows of n entries
    jac: Fun<'h>,
    m: usize,
    n: usize,
    target: Vec<f64>,
    args: Vec<f64>,
}

impl<'h> Projection<'h> {
    /// `m` invariants of the state of size `n`, with their Jacobian with respect to the state.
    pub fn new(g: Fun<'h>, jac: Fun<'h>, m: usize, n: usize) -> Projection<'h> {
        Projection { g, jac, m, n, target: vec![0.0; m], args: vec![0.0; n + 1] }
    }

    fn values(&mut self, cx: &mut NativeCx<'_, '_, 'h>, t: f64, y: &[f64], out: &mut [f64]) -> Res<bool> {
        self.args[0] = t;
        self.args[1..].copy_from_slice(y);
        Ok(self.g.eval(cx, &self.args, out)? && out.iter().all(|v| v.is_finite()))
    }

    /// The invariants' values at the initial point; `false` when not numeric.
    pub fn start(&mut self, cx: &mut NativeCx<'_, '_, 'h>, t: f64, y: &[f64]) -> Res<bool> {
        let mut target = vec![0.0; self.m];
        let ok = self.values(cx, t, y, &mut target)?;
        self.target = target;
        Ok(ok)
    }

    /// Project the state `y` at time `t` onto the invariants' manifold; `false` when a value is not numeric or the
    /// normal system is singular (the state is left as it was).
    pub fn project(&mut self, cx: &mut NativeCx<'_, '_, 'h>, t: f64, y: &mut [f64]) -> Res<bool> {
        let (m, n) = (self.m, self.n);
        let mut gm = vec![0.0; m * n];
        self.args[0] = t;
        self.args[1..].copy_from_slice(y);
        if !self.jac.eval(cx, &self.args, &mut gm)? || gm.iter().any(|v| !v.is_finite()) {
            return Ok(false);
        }
        // G G^T, m by m
        let mut a = vec![0.0; m * m];
        for i in 0..m {
            for j in 0..m {
                a[i * m + j] = (0..n).map(|k| gm[i * n + k] * gm[j * n + k]).sum();
            }
        }
        let mut lu = Lu::new(m);
        if !lu.factor(&a) {
            return Ok(false);
        }
        let base = y.to_vec();
        let mut lambda = vec![0.0; m];
        let mut r = vec![0.0; m];
        let mut z = base.clone();
        for _ in 0..ITERATIONS {
            if !self.values(cx, t, &z, &mut r)? {
                return Ok(false);
            }
            for (ri, ti) in r.iter_mut().zip(&self.target) {
                *ri -= ti;
            }
            let scale = self.target.iter().fold(1.0f64, |s, v| s.max(v.abs()));
            if r.iter().all(|v| v.abs() <= 4.0 * f64::EPSILON * scale) {
                break;
            }
            lu.solve(&mut r);
            for (l, d) in lambda.iter_mut().zip(&r) {
                *l -= d;
            }
            for k in 0..n {
                z[k] = base[k] + (0..m).map(|i| gm[i * n + k] * lambda[i]).sum::<f64>();
            }
        }
        if z.iter().any(|v| !v.is_finite()) {
            return Ok(false);
        }
        y.copy_from_slice(&z);
        Ok(true)
    }
}
