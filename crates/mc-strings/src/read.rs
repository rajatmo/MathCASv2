//! `to_expression(s)`: a string read as MathCAS source.
//!
//! The text is read and lowered by `mc-syntax` exactly as a statement typed at the top level, then handed back
//! to the evaluator, which evaluates it as the value of the call (decision S.4): `to_expression("1 + 2")` is 3,
//! `to_expression("x^2")` is `x^2`. Several statements become one `block`, so the value is the last one's and
//! `let` names stay local; no statements give `null`. Names are **not** resolved through modules and imports: the
//! reader of a file or session (`mc-load`) does that at read time, and a string read at run time has no such
//! context, so a bare name is the bare symbol and `M.f` the qualified one. A syntax error gives
//! `failure(syntax, "line:col: message")` for the first error.
use crate::ctx::{charge, take, Lib};
use mc_core::{Store, View, T};
use mc_eval::{NativeCx, Reply, Res};

/// A notation's translation of a formula to MathCAS source (an error with its reason).
type Translate = fn(&str) -> Result<String, String>;

/// `to_expression(s)`.
pub(crate) fn to_expression<'h>(lib: &Lib, cx: &mut NativeCx<'_, '_, 'h>, t: T<'h>, args: &[T<'h>]) -> Res<Reply<'h>> {
    let h = cx.heap();
    // to_expression(s, form, f): the term read wrapped in f before it is evaluated (`quote` keeps it unevaluated);
    // the form is input_form (P9B.4), tex_form or mathml_form (formulas in those notations, `notation`)
    let mut notation: Option<Translate> = None;
    if let Some(&form) = args.get(1) {
        match h.view(form) {
            View::Sym(f) if h.sym_name(f) == "input_form" => {}
            View::Sym(f) if h.sym_name(f) == "tex_form" => notation = Some(crate::notation::tex_to_source),
            View::Sym(f) if h.sym_name(f) == "mathml_form" => notation = Some(crate::notation::mathml_to_source),
            _ => return Ok(Reply::Decline),
        }
    }
    let (s, wrap) = match *args {
        [s] | [s, _] => (s, None),
        [s, _, f] => (s, Some(f)),
        _ => return Ok(Reply::Decline),
    };
    let text = take!(lib.string(h, t, s, 1));
    let translated;
    let src = match notation {
        None => text,
        Some(read) => match read(text) {
            Ok(s) => {
                translated = s;
                translated.as_str()
            }
            Err(msg) => return Ok(Reply::Done(lib.fail(h, h.sym("syntax"), &[h.string(&msg)]))),
        },
    };
    // reading is linear in the text (a few times a copy)
    charge(cx, src.len().saturating_mul(4))?;
    match mc_syntax::read(h, src) {
        Ok(terms) => Ok(match (terms.as_slice(), wrap) {
            ([], _) => Reply::Done(cx.null()),
            ([one], None) => Reply::Again(*one),
            ([one], Some(f)) => Reply::Again(h.app(f, &[*one])),
            (_, None) => Reply::Again(h.call(h.sym("block"), &terms)),
            (_, Some(f)) => Reply::Again(h.app(f, &[h.call(h.sym("block"), &terms)])),
        }),
        Err(diags) => {
            let msg = diags.first().map_or_else(|| "unreadable text".to_string(), |d| d.render(src));
            Ok(Reply::Done(lib.fail(h, h.sym("syntax"), &[h.string(&msg)])))
        }
    }
}
