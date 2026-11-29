//! Structured arrays (the structured_array objects of the lists library) and the linear algebra natives that hand
//! them to it: constructors, properties, norms and products by structure against the dense matrices, and the
//! constructors that keep the dense form.
mod common;
use common::Sys;

#[test]
fn constructors_give_structured_arrays() {
    let mut s = Sys::new();
    assert_eq!(s.run("identity_matrix(3, target_structure: structured)"), "structured_array(identity, [3, 3], assoc(\"WorkingPrecision\" -> inf))");
    assert_eq!(s.run("identity_matrix(10000, target_structure: automatic)[1]"), "identity");
    assert_eq!(s.run("hankel_matrix(10000, target_structure: automatic)[1]"), "hankel");
    assert_eq!(s.run("toeplitz_matrix(10000, target_structure: automatic)[1]"), "toeplitz");
    assert_eq!(s.run("diagonal_matrix(range(10000), target_structure: automatic)[1]"), "diagonal");
    // the dense form where it passes now: no option, dense, automatic within the limit, diagonal with structured
    assert_eq!(s.run("identity_matrix(10^5)"), "failure(argument, identity_matrix, 1)");
    assert_eq!(s.run("identity_matrix(2, target_structure: automatic)"), "[[1, 0], [0, 1]]");
    assert_eq!(s.run("diagonal_matrix([1, 2], target_structure: structured)"), "[[1, 0], [0, 2]]");
    assert_eq!(s.run("hankel_matrix(3, target_structure: dense)"), "[[1, 2, 3], [2, 3, 0], [3, 0, 0]]");
    assert_eq!(s.run("lower_triangularize([[1, 2], [3, 4]], target_structure: structured)"), "[[1, 0], [3, 4]]");
    // named structures
    assert_eq!(s.run("hankel_matrix(3, target_structure: symmetric)[1]"), "symmetric");
    assert_eq!(s.run("hilbert_matrix(4, target_structure: cauchy)"), "structured_array(cauchy, [4, 4], assoc(\"X\" -> [1, 2, 3, 4], \"Y\" -> [0, -1, -2, -3]))");
    assert_eq!(s.run("rotation_matrix(pi/2, target_structure: unitary)[1]"), "unitary");
    // a complex angle is not unitary: the call stays
    assert_eq!(s.run("head(rotation_matrix(im, target_structure: unitary))"), "rotation_matrix");
}

#[test]
fn properties() {
    let mut s = Sys::new();
    s.run("tm = toeplitz_matrix(3^(-range(0, 4)), 3^(-range(0, 8, 2)), target_structure: structured)");
    assert_eq!(
        s.run("tm(\"Properties\")"),
        "[\"ColumnVector\", \"RowVector\", \"Properties\", \"Structure\", \"StructuredData\", \"StructuredAlgorithms\", \"Summary\"]"
    );
    assert_eq!(s.run("tm(\"ColumnVector\")"), "[1, 1/3, 1/9, 1/27, 1/81]");
    assert_eq!(s.run("tm(\"RowVector\")"), "[1, 1/9, 1/81, 1/729, 1/6561]");
    s.run("hm = hankel_matrix(1/factorial(range(2, 5)), 1/factorial(range(5, 8)), target_structure: structured)");
    assert_eq!(s.run("hm(\"RowVector\")"), "[1/120, 1/720, 1/5040, 1/40320]");
    s.run("im9 = identity_matrix(9, target_structure: structured)");
    assert_eq!(s.run("im9(\"WorkingPrecision\")"), "inf");
}

#[test]
fn methods_agree_with_the_dense_matrices() {
    let mut s = Sys::new();
    for m in [
        "toeplitz_matrix(1/range(1, 9, 2), 1/range(3), target_structure: structured)",
        "toeplitz_matrix([1, -2, 3], [1, 5, -1, 2, 7], target_structure: structured)",
        "hankel_matrix(1/(10 - 2*range(5) + 1), 1/(3 - 2*range(3)), target_structure: structured)",
        "hankel_matrix([2, -1, 4], [4, 0, 3, -5], target_structure: structured)",
        "hilbert_matrix([3, 5], target_structure: hankel)",
    ] {
        s.run(&format!("t = {m}; d = normal(t)"));
        for p in ["1", "inf", "frobenius"] {
            s.holds(&format!("norm(t, {p}) == norm(d, {p})"));
        }
        s.holds("normal(transpose(t)) === transpose(d)");
        s.holds("normal(conjugate_transpose(t)) === conjugate_transpose(d)");
        s.holds("dot(transpose(t), t) === dot(transpose(d), d)");
    }
    // square ones: traces, determinants (through the dense form or a closed form)
    for m in ["toeplitz_matrix([1, 2, 5], target_structure: structured)", "hankel_matrix([3, 1, 4, 1], target_structure: structured)", "hilbert_matrix(6, target_structure: cauchy)"] {
        s.run(&format!("t = {m}; d = normal(t)"));
        s.holds("trace(t) == trace(d) and det(t) == det(d)");
        s.holds("inverse(t) === inverse(d)");
    }
    // diagonal of order 10^4: closed forms
    s.run("dm = diagonal_matrix(range(10000), target_structure: automatic)");
    s.holds("norm(dm) == 10000 and trace(dm) == 50005000 and det(dm) == factorial(10000)");
    s.holds("norm(dm, frobenius)^2 == 10000*10001*20001/6");
    s.holds("dot(dm, constant_array(1, 10000)) === range(10000)");
    s.holds("linear_solve(dm, range(10000)) === constant_array(1, 10000)");
    // identity of order 10^5
    s.run("id = identity_matrix(10^5, target_structure: structured)");
    assert_eq!(s.run("[norm(id), norm(id, 1), norm(id, inf), norm(id, frobenius)]"), "[1, 1, 1, 100*10^(1/2)]");
    assert_eq!(s.run("[det(id), trace(id), rank(id)]"), "[1, 100000, 100000]");
    s.holds("inverse(id) === id and transpose(id) === id");
    // small diagonal: the functions of the matrix by its diagonal
    s.run("dd = diagonal_matrix([1, 2, 3, 4, 5, 6, 7, 8, 9], 0, [9, 9]); sd = structured_array(diagonal, [9, 9], assoc(\"Diagonal\" -> range(9), \"Offset\" -> 0))");
    s.holds("normal(sd) === dd");
    s.holds("normal(matrix_exp(sd)) === matrix_exp(dd) and normal(matrix_power(sd, 3)) === matrix_power(dd, 3)");
    s.holds("normal(inverse(sd)) === inverse(dd)");
    // orthogonal: the inverse is the transpose
    s.holds("normal(inverse(rotation_matrix(pi/3, target_structure: orthogonal))) === inverse(rotation_matrix(pi/3))");
}

#[test]
fn linear_solve_of_one_matrix_is_an_operator() {
    let mut s = Sys::new();
    assert_eq!(s.run("linear_solve([[1, 2, 3], [4, 5, 6]])([6, 15])"), "[0, 3, 0]");
    s.run("id = identity_matrix(10^4, target_structure: structured)");
    assert_eq!(s.run("linear_solve(id)(range(10^4))[10^4]"), "10000");
    s.run("f = linear_solve([[1, 2], [3, 4]])");
    assert_eq!(s.run("f([5, 6])"), "[-4, 9/2]");
    assert_eq!(s.run("f([[5, 6], [7, 8]])"), "[[-3, -4], [4, 5]]");
}

/// `s["key"]` (part with a string) of a structured array is the property call `s("key")`.
#[test]
fn property_by_part() {
    let mut s = Sys::new();
    s.run("im9 = identity_matrix(9, target_structure: structured)");
    assert_eq!(s.run("im9[\"WorkingPrecision\"]"), "inf");
}
