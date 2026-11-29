//! Polynomial maps of the plane with parameters: bijectivity by Hadamard's global inverse theorem and the sign of
//! the Jacobian, surjectivity of homogeneous maps by the directions they reach, the zero set of a form plus a
//! constant (continuity and analyticity of its reciprocal), and the sign sentences of even forms.
//!
//! Each expected value is argued in the comment; the numerical evidence (preimages counted at random targets,
//! directions swept on the circle, the minimum of the form on the circle) is in the private notes of the crate.
mod common;
use common::check;

#[test]
fn bijective_by_the_jacobian() {
    check(&[
        // Jacobian 1 + 15 x^4 y^2 > 0; res_x gives a polynomial of degree 15 in y with a constant leading coefficient
        // (and res_y one in x), so the map is proper
        ("function_bijective([x + y^3, y - x^5], [x, y])", "true"),
        // Jacobian 1 - 9 a b x^2 y^2: positive everywhere for a b <= 0 (then proper); both signs for a b > 0
        (
            "function_bijective([x + a*y^3, y + b*x^3], [x, y])",
            "conditional_expression(true, element(a | b, reals) and (a < 0 and b >= 0 or a == 0 or a > 0 and b <= 0))",
        ),
        ("function_bijective([x + a*y^3, y + 2*x^3], [x, y])", "conditional_expression(true, a <= 0)"),
        ("function_bijective([x + a*y^3, y + 2*x^3], [x, y], assumptions: a > 0)", "false"),
        ("function_injective([x + a*y^3, y + 2*x^3], [x, y], assumptions: a > 0)", "false"),
        // Jacobian 1 - 6 x y takes both signs: (x, y) -> (x + y^3 ... ) folds
        ("function_injective([x + y^3, y + x^3], [x, y])", "false"),
    ]);
}

#[test]
fn surjective_homogeneous_maps() {
    check(&[
        // the image is the cone over F(s, 1), F(-s, -1), F(1, 0), F(-1, 0): every direction exactly for a > 1/2
        ("function_surjective([x^2 + 2*x*y, y^2 + a*x*y], [x, y])", "conditional_expression(true, 1/2 < a)"),
        ("function_surjective([x^2 + 2*x*y, y^2 + a*x*y], [x, y], assumptions: a <= 1/2)", "false"),
        // x^2 - y^2 and 2 x y: z -> z^2 of the complex plane, onto
        ("function_surjective([x^2 - y^2, 2*x*y], [x, y])", "true"),
        // both components nonnegative: not onto
        ("function_surjective([x^2, y^2], [x, y])", "false"),
    ]);
}

#[test]
fn reciprocal_of_a_form_plus_a_constant() {
    // c > 0 and the quartic form >= 0 on the plane, i.e. t^4 + a t^3 + b t + 1 >= 0 for every t
    let want = "conditional_expression(true, c > 0 and -8 + a^2 <= 0 and -256 + 27*a^4 + 27*b^4 + 4*a^3*b^3 + 6*a^2*b^2 + 192*a*b <= 0)";
    check(&[
        ("function_analytic(1/(x^4 + a*x^3*y + b*x*y^3 + y^4 + c), [x, y])", want),
        ("function_continuous(1/(x^4 + a*x^3*y + b*x*y^3 + y^4 + c), [x, y])", want),
        // a form of odd degree takes every value
        ("function_continuous(1/(x^3 + y^3 + c), [x, y])", "false"),
    ]);
}
