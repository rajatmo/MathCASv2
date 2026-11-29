//! Association parts by position, complex types of parts in patterns, pick of a whole selector, indexed variables of
//! Boolean expressions, truth-table rules with patterns, the indices of parts under numerical evaluation, the
//! Latin/Greek encoding, antialiased resampling, parts of associations held in symbols, and formulas read from TeX
//! and MathML.
use mc_api::{Engine, StopFlag};
use mc_engine::{CoreEngine, EngineConfig};

fn eval(e: &mut CoreEngine, src: &str) -> String {
    match e.eval(src, &StopFlag::new()) {
        Ok(v) => v.printed,
        Err(err) => format!("error: {err}"),
    }
}

fn check(cases: &[(&str, &str)]) {
    let mut e = CoreEngine::with_config(EngineConfig { threads: 2, ..EngineConfig::default() });
    let mut bad = vec![];
    for (src, want) in cases {
        let got = eval(&mut e, src);
        if got != *want {
            bad.push(format!("{src}\n   got  {got}\n   want {want}"));
        }
    }
    assert!(bad.is_empty(), "{}", bad.join("\n"));
}

#[test]
fn association_parts_by_position() {
    check(&[
        (r#"assoc("a" -> 1, "b" -> 2, "c" -> 3, "d" -> 4)[1:2]"#, r#"assoc("a" -> 1, "b" -> 2)"#),
        (r#"assoc("a" -> 1, "b" -> 2, "c" -> 3)[-2:all]"#, r#"assoc("b" -> 2, "c" -> 3)"#),
        (r#"assoc("a" -> 1, "b" -> 2)[all]"#, r#"assoc("a" -> 1, "b" -> 2)"#),
        (r#"assoc("a" -> assoc("c" -> "ac", 1 -> "a1"), "b" -> assoc("c" -> "bc", 1 -> "b1"))[all, 1]"#, r#"assoc("a" -> "a1", "b" -> "b1")"#),
        (r#"assoc("a" -> [1, 2], "b" -> [3, 4])[all, 2]"#, r#"assoc("a" -> 2, "b" -> 4)"#),
        // a key that is all or a span is a key
        ("assoc(all -> 7)[all]", "7"),
        (r#"assoc("a" -> 1)[5:6]"#, "failure(missing_key, span(5, 6))"),
    ]);
}

#[test]
fn complex_types_of_parts() {
    check(&[
        ("is_match(1 + 2*im, _: Complex[Num])", "true"),
        ("is_match(1 + 2*im, _: Complex[Int])", "true"),
        ("is_match(1 + 2.5*im, _: Complex[Int])", "false"),
        ("is_match(1.5 + 2.5*im, _: Complex[Float])", "true"),
        ("is_match(3, _: Complex[Num])", "false"),
        ("rewrite(f(1 + 2*im, 3 + 4*im, 5), (x_: Complex[Num]) -> im_part(x) + im*re(x)) === f(2 + im, 4 + 3*im, 5)", "true"),
    ]);
}

#[test]
fn pick_of_a_whole_selector() {
    check(&[
        ("pick(x, [1, 2, 3], _: Head[list])", "x"),
        ("pick([a, b, c], [1, x, 3], _: Int)", "[a, c]"),
        ("pick([a, b], [[1], 2], _: Head[list])", "[a, b]"),
        ("pick([a, b], [[1], 2], _: Int)", "[b]"),
    ]);
}

#[test]
fn boolean_variables_and_rules_with_patterns() {
    check(&[
        ("is_tautology(equivalent(apply(equivalent, array(a, 5)), apply(boolean_counting_function([[0, 5]], 5), array(a, 5))))", "true"),
        ("is_tautology(equivalent(apply(equivalent, array(a, 5)), apply(boolean_counting_function([[0, 4]], 5), array(a, 5))))", "false"),
        ("is_tautology(a(1) or not a(1))", "true"),
        ("is_satisfiable(a(1) and not a(1))", "false"),
        ("boolean_function([[true, true, false] -> true, [false, __] -> false], [x, y, z])", "x"),
    ]);
}

#[test]
fn indices_of_parts_stay_exact_under_n() {
    check(&[
        ("rewrite(n(x[1] + x[-1] - 1), x -> [2, 4, 8])", "9.0"),
        ("n(x[2, 1])", "x[2, 1]"),
    ]);
}

#[test]
fn latin_greek_codes() {
    check(&[
        (r#"to_character_code("αβγ", "ISO8859-7")"#, "[225, 226, 227]"),
        (r#"to_character_code("ΑΩά€x", "ISO8859-7")"#, "[193, 217, 220, 164, 120]"),
        (r#"to_character_code("ϐ", "ISO8859-7")"#, "[none]"),
    ]);
}

#[test]
fn antialiased_resampling() {
    check(&[
        ("array_resample([2, 1, 2, 1, 2], 3, padding: reflected, antialiasing: false)", "[2, 2, 2]"),
        ("array_resample([2, 1, 2, 1, 2], 3, padding: reflected, antialiasing: true)", "[3/2, 3/2, 3/2]"),
        ("array_resample([1, 2, 3], 5, antialiasing: true)", "[1, 3/2, 2, 5/2, 3]"),
    ]);
}

#[test]
fn associations_held_in_parts() {
    check(&[
        ("x = assoc(a -> assoc(b -> 1)); key_drop_from(x[a], b)", "assoc()"),
        ("x", "assoc(a -> assoc())"),
        ("associate_to(x[a], c -> 2)", "assoc(c -> 2)"),
        ("x", "assoc(a -> assoc(c -> 2))"),
    ]);
}

#[test]
fn formulas_from_tex_and_mathml() {
    check(&[
        (r#"to_expression("\\frac{x}{\\sqrt{5}}", tex_form)"#, "(1/5)*x*5^(1/2)"),
        (r#"to_expression("t", tex_form)"#, "t"),
        (r#"to_expression("x^{2} + 2xy", tex_form)"#, "2*x*y + x^2"),
        (r#"to_expression("\\sin^2 x + \\cos^2 x", tex_form)"#, "cos(x)^2 + sin(x)^2"),
        (r#"to_expression("<math><msup><mi>x</mi><mn>2</mn></msup></math>", mathml_form)"#, "x^2"),
        (r#"to_expression("<math><mfrac><mn>1</mn><mrow><mi>a</mi><mo>+</mo><mn>1</mn></mrow></mfrac></math>", mathml_form)"#, "(1 + a)^-1"),
        (r#"is_failure(to_expression("\\unknown{x}", tex_form))"#, "true"),
    ]);
}
