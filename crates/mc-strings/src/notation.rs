//! Reading formulas written in TeX and in MathML: `to_expression(s, tex_form)` and `to_expression(s,
//! mathml_form)`.
//!
//! Each notation is translated to MathCAS source text, which the ordinary reader then reads, so the meaning of the
//! result is the meaning of that text. The subset read is the one of formulas in documents:
//!
//! - TeX (math mode, as in Knuth, *The TeXbook*, chapters 16 to 18, and the amsmath `\frac`/`\dfrac` forms):
//!   numbers, letters (each letter one variable, adjacent factors multiplied, as TeX typesets them), `+ - * / = < >`,
//!   `^` and `_` with a group or one token, braces and parentheses, `\frac{a}{b}`, `\sqrt{a}`, `\sqrt[n]{a}`,
//!   `\cdot`, `\times`, `\div`, `\left`/`\right`, spacing commands, the Greek letters, `\pi`, `\infty`, the
//!   elementary functions `\sin`, `\cos`, `\tan`, `\cot`, `\sec`, `\csc`, `\sinh`, `\cosh`, `\tanh`, `\arcsin`,
//!   `\arccos`, `\arctan`, `\exp`, `\log`, `\ln` applied to the factor after them, and `\mathrm{...}` /
//!   `\operatorname{...}` names.
//! - MathML presentation markup (W3C MathML 3.0, chapter 3): `math`, `mrow`, `mi`, `mn`, `mo`, `msup`, `msub`,
//!   `msubsup`, `mfrac`, `msqrt`, `mroot`, `mfenced`, `mstyle`, `semantics` (its first child); adjacent operands of a
//!   row are multiplied.
//!
//! Anything outside the subset is an error with its reason, which `to_expression` reports as `failure(syntax, ...)`.

/// The MathCAS source of the TeX formula `s`.
pub(crate) fn tex_to_source(s: &str) -> Result<String, String> {
    let mut p = Tex { c: s.chars().collect(), i: 0 };
    let out = p.expr(None)?;
    p.skip_space();
    if p.i < p.c.len() {
        return Err(format!("unexpected {:?} in TeX", p.c[p.i]));
    }
    Ok(out)
}

const GREEK: &[&str] = &[
    "alpha", "beta", "gamma", "delta", "epsilon", "varepsilon", "zeta", "eta", "theta", "vartheta", "iota", "kappa",
    "lambda", "mu", "nu", "xi", "rho", "varrho", "sigma", "varsigma", "tau", "upsilon", "phi", "varphi", "chi", "psi",
    "omega",
];
const FUNCTIONS: &[(&str, &str)] = &[
    ("sin", "sin"), ("cos", "cos"), ("tan", "tan"), ("cot", "cot"), ("sec", "sec"), ("csc", "csc"),
    ("sinh", "sinh"), ("cosh", "cosh"), ("tanh", "tanh"), ("arcsin", "asin"), ("arccos", "acos"),
    ("arctan", "atan"), ("exp", "exp"), ("log", "log"), ("ln", "log"),
];

struct Tex {
    c: Vec<char>,
    i: usize,
}

impl Tex {
    fn skip_space(&mut self) {
        while self.i < self.c.len() && self.c[self.i].is_whitespace() {
            self.i += 1;
        }
    }

    fn peek(&mut self) -> Option<char> {
        self.skip_space();
        self.c.get(self.i).copied()
    }

    /// A command name after a backslash (letters, or one other character).
    fn command(&mut self) -> String {
        self.i += 1;
        let start = self.i;
        while self.i < self.c.len() && self.c[self.i].is_ascii_alphabetic() {
            self.i += 1;
        }
        if self.i == start && self.i < self.c.len() {
            self.i += 1;
        }
        self.c[start..self.i].iter().collect()
    }

    /// Is the next token a command that ends the current expression (`\right`) or spacing to drop?
    fn at_command(&self, names: &[&str]) -> bool {
        if self.c.get(self.i) != Some(&'\\') {
            return false;
        }
        let mut j = self.i + 1;
        while j < self.c.len() && self.c[j].is_ascii_alphabetic() {
            j += 1;
        }
        let name: String = self.c[self.i + 1..j].iter().collect();
        names.contains(&name.as_str())
    }

    /// Terms joined by + - and relations, up to `close` (or the end).
    fn expr(&mut self, close: Option<char>) -> Result<String, String> {
        let mut out = String::new();
        loop {
            match self.peek() {
                None => break,
                Some(ch) if Some(ch) == close => break,
                Some('}' | ')' | ']') => break,
                _ if self.at_command(&["right"]) => break,
                Some(ch @ ('+' | '-')) => {
                    self.i += 1;
                    out.push_str(&format!(" {ch} "));
                }
                Some(ch @ ('=' | '<' | '>')) => {
                    self.i += 1;
                    out.push_str(if ch == '=' { " == " } else if ch == '<' { " < " } else { " > " });
                }
                _ => {
                    let t = self.term()?;
                    if t.is_empty() {
                        return Err("an empty term in TeX".into());
                    }
                    out.push_str(&t);
                }
            }
        }
        Ok(out)
    }

    /// Factors multiplied (explicitly or by juxtaposition) or divided.
    fn term(&mut self) -> Result<String, String> {
        let mut out = String::new();
        loop {
            match self.peek() {
                None | Some('+' | '-' | '=' | '<' | '>' | '}' | ')' | ']') => break,
                _ if self.at_command(&["right"]) => break,
                Some('*') => {
                    self.i += 1;
                    out.push_str(" * ");
                }
                Some('/') => {
                    self.i += 1;
                    out.push_str(" / ");
                }
                _ if self.at_command(&["cdot", "times"]) => {
                    self.command();
                    out.push_str(" * ");
                }
                _ if self.at_command(&["div"]) => {
                    self.command();
                    out.push_str(" / ");
                }
                // spacing: \, \; \: \! \quad \qquad
                _ if self.at_command(&["quad", "qquad"]) || self.c[self.i] == '\\' && matches!(self.c.get(self.i + 1), Some(',' | ';' | ':' | '!' | ' ')) => {
                    self.command();
                }
                _ => {
                    let f = self.factor()?;
                    if !out.is_empty() && !out.ends_with(" * ") && !out.ends_with(" / ") {
                        out.push_str(" * ");
                    }
                    out.push_str(&f);
                }
            }
        }
        Ok(out)
    }

    /// A braced group or one token, as an argument of `^`, `_`, `\frac`, `\sqrt`.
    fn argument(&mut self) -> Result<String, String> {
        match self.peek() {
            Some('{') => {
                self.i += 1;
                let e = self.expr(Some('}'))?;
                self.expect('}')?;
                Ok(format!("({e})"))
            }
            Some(c) if c.is_ascii_digit() => {
                self.i += 1;
                Ok(c.to_string())
            }
            Some(_) => self.base(),
            None => Err("a missing argument in TeX".into()),
        }
    }

    fn expect(&mut self, c: char) -> Result<(), String> {
        if self.peek() == Some(c) {
            self.i += 1;
            Ok(())
        } else {
            Err(format!("expected {c:?} in TeX"))
        }
    }

    /// A base with its scripts.
    fn factor(&mut self) -> Result<String, String> {
        let mut b = self.base()?;
        loop {
            match self.peek() {
                Some('^') => {
                    self.i += 1;
                    let e = self.argument()?;
                    b = format!("({b})^{e}");
                }
                Some('_') => {
                    self.i += 1;
                    let e = self.argument()?;
                    b = format!("subscript({b}, {e})");
                }
                _ => break,
            }
        }
        Ok(b)
    }

    fn base(&mut self) -> Result<String, String> {
        let Some(c) = self.peek() else { return Err("a missing operand in TeX".into()) };
        if c.is_ascii_digit() || c == '.' {
            let start = self.i;
            while self.i < self.c.len() && (self.c[self.i].is_ascii_digit() || self.c[self.i] == '.') {
                self.i += 1;
            }
            return Ok(self.c[start..self.i].iter().collect());
        }
        if c.is_ascii_alphabetic() {
            self.i += 1;
            return Ok(c.to_string());
        }
        match c {
            '{' => {
                self.i += 1;
                let e = self.expr(Some('}'))?;
                self.expect('}')?;
                Ok(format!("({e})"))
            }
            '(' | '[' => {
                self.i += 1;
                let close = if c == '(' { ')' } else { ']' };
                let e = self.expr(Some(close))?;
                self.expect(close)?;
                Ok(format!("({e})"))
            }
            '\\' => {
                let name = self.command();
                match name.as_str() {
                    "frac" | "dfrac" | "tfrac" => {
                        let a = self.argument()?;
                        let b = self.argument()?;
                        Ok(format!("({a} / {b})"))
                    }
                    "sqrt" => {
                        if self.peek() == Some('[') {
                            self.i += 1;
                            let n = self.expr(Some(']'))?;
                            self.expect(']')?;
                            let a = self.argument()?;
                            Ok(format!("({a})^(1/({n}))"))
                        } else {
                            let a = self.argument()?;
                            Ok(format!("sqrt({a})"))
                        }
                    }
                    "left" => {
                        let open = self.peek();
                        self.i += 1;
                        let close = match open {
                            Some('(') => ')',
                            Some('[') => ']',
                            Some('.') => '.',
                            _ => return Err("an unsupported \\left delimiter in TeX".into()),
                        };
                        let e = self.expr(None)?;
                        if !self.at_command(&["right"]) {
                            return Err("\\left without \\right in TeX".into());
                        }
                        self.command();
                        let got = self.peek();
                        self.i += 1;
                        if got != Some(close) && got != Some('.') {
                            return Err("unmatched \\left and \\right in TeX".into());
                        }
                        Ok(format!("({e})"))
                    }
                    "pi" => Ok("pi".into()),
                    "infty" => Ok("inf".into()),
                    "mathrm" | "operatorname" | "text" => {
                        self.expect('{')?;
                        let start = self.i;
                        while self.i < self.c.len() && self.c[self.i] != '}' {
                            self.i += 1;
                        }
                        let word: String = self.c[start..self.i].iter().filter(|c| !c.is_whitespace()).collect();
                        self.expect('}')?;
                        if word.is_empty() || !word.chars().all(|c| c.is_ascii_alphanumeric()) {
                            return Err("an unsupported name in TeX".into());
                        }
                        self.after_name(&word)
                    }
                    n if GREEK.contains(&n) => Ok(n.trim_start_matches("var").to_string()),
                    n => match FUNCTIONS.iter().find(|(t, _)| *t == n) {
                        Some((_, f)) => self.apply(f),
                        None => Err(format!("the TeX command \\{n} is not read")),
                    },
                }
            }
            other => Err(format!("unexpected {other:?} in TeX")),
        }
    }

    /// A function name applied to the factor after it (or to a parenthesised argument).
    fn apply(&mut self, f: &str) -> Result<String, String> {
        // \sin^2 x is (sin x)^2
        let mut power = None;
        if self.peek() == Some('^') {
            self.i += 1;
            power = Some(self.argument()?);
        }
        let a = self.factor()?;
        let call = format!("{f}({a})");
        Ok(match power {
            Some(p) => format!("({call})^{p}"),
            None => call,
        })
    }

    /// A multi-letter name: a known function is applied, any other name is a symbol.
    fn after_name(&mut self, word: &str) -> Result<String, String> {
        match FUNCTIONS.iter().find(|(t, _)| *t == word) {
            Some((_, f)) => self.apply(f),
            None => Ok(word.to_string()),
        }
    }
}

/// An element of MathML markup: its tag and children, or a text node.
enum Node {
    Elem(String, Vec<Node>),
    Text(String),
}

/// The MathCAS source of the MathML formula `s`.
pub(crate) fn mathml_to_source(s: &str) -> Result<String, String> {
    let mut x = Xml { c: s.chars().collect(), i: 0 };
    let nodes = x.nodes(None)?;
    let roots: Vec<&Node> = nodes.iter().filter(|n| !matches!(n, Node::Text(t) if t.trim().is_empty())).collect();
    match roots.as_slice() {
        [one] => node(one),
        _ => Err("MathML with more than one root element".into()),
    }
}

struct Xml {
    c: Vec<char>,
    i: usize,
}

impl Xml {
    fn nodes(&mut self, close: Option<&str>) -> Result<Vec<Node>, String> {
        let mut out = vec![];
        loop {
            if self.i >= self.c.len() {
                return match close {
                    None => Ok(out),
                    Some(t) => Err(format!("MathML element {t} not closed")),
                };
            }
            if self.c[self.i] == '<' {
                let end = (self.i..self.c.len()).find(|&j| self.c[j] == '>').ok_or("an unclosed MathML tag")?;
                let tag: String = self.c[self.i + 1..end].iter().collect();
                self.i = end + 1;
                if tag.starts_with('?') || tag.starts_with('!') {
                    continue;
                }
                if let Some(name) = tag.strip_prefix('/') {
                    let name = local(name.trim());
                    return match close {
                        Some(t) if t == name => Ok(out),
                        _ => Err(format!("unexpected closing tag {name} in MathML")),
                    };
                }
                let selfclosing = tag.ends_with('/');
                let name = local(tag.trim_end_matches('/').split_whitespace().next().unwrap_or(""));
                if name.is_empty() {
                    return Err("an empty MathML tag".into());
                }
                let kids = if selfclosing { vec![] } else { self.nodes(Some(&name))? };
                out.push(Node::Elem(name, kids));
            } else {
                let start = self.i;
                while self.i < self.c.len() && self.c[self.i] != '<' {
                    self.i += 1;
                }
                out.push(Node::Text(entities(&self.c[start..self.i].iter().collect::<String>())));
            }
        }
    }
}

/// The tag name without a namespace prefix (`m:mi` is `mi`).
fn local(name: &str) -> String {
    name.rsplit(':').next().unwrap_or(name).to_string()
}

fn entities(s: &str) -> String {
    s.replace("&lt;", "<").replace("&gt;", ">").replace("&amp;", "&").replace("&InvisibleTimes;", "\u{2062}").replace("&#x2062;", "\u{2062}").replace("&times;", "\u{d7}").replace("&#x2212;", "-").replace("&minus;", "-")
}

fn text(kids: &[Node]) -> String {
    kids.iter()
        .map(|k| match k {
            Node::Text(t) => t.trim().to_string(),
            Node::Elem(_, ks) => text(ks),
        })
        .collect()
}

fn elems(kids: &[Node]) -> Vec<&Node> {
    kids.iter().filter(|k| matches!(k, Node::Elem(..))).collect()
}

fn node(n: &Node) -> Result<String, String> {
    let Node::Elem(tag, kids) = n else { return Err("text outside a MathML token element".into()) };
    let args = elems(kids);
    let two = || -> Result<(String, String), String> {
        match args.as_slice() {
            [a, b] => Ok((node(a)?, node(b)?)),
            _ => Err(format!("MathML {tag} needs two children")),
        }
    };
    Ok(match tag.as_str() {
        "math" | "mrow" | "mstyle" | "mpadded" | "mfenced" | "msqrt" => {
            let r = row(&args)?;
            match tag.as_str() {
                "msqrt" => format!("sqrt({r})"),
                _ => format!("({r})"),
            }
        }
        "semantics" => node(args.first().ok_or("an empty MathML semantics element")?)?,
        "mi" => {
            let t = text(kids);
            match t.as_str() {
                "\u{3c0}" | "pi" => "pi".to_string(),
                "\u{2147}" => "e".to_string(),
                "\u{2148}" => "im".to_string(),
                "\u{221e}" => "inf".to_string(),
                _ if !t.is_empty() && t.chars().all(|c| c.is_alphanumeric()) && t.chars().next().is_some_and(|c| c.is_alphabetic()) => t,
                _ => return Err(format!("the MathML identifier {t:?} is not read")),
            }
        }
        "mn" => {
            let t = text(kids);
            if t.is_empty() || !t.chars().all(|c| c.is_ascii_digit() || c == '.') {
                return Err(format!("the MathML number {t:?} is not read"));
            }
            t
        }
        "msup" => {
            let (a, b) = two()?;
            format!("({a})^({b})")
        }
        "msub" => {
            let (a, b) = two()?;
            format!("subscript({a}, {b})")
        }
        "msubsup" => match args.as_slice() {
            [a, b, c] => format!("(subscript({}, {}))^({})", node(a)?, node(b)?, node(c)?),
            _ => return Err("MathML msubsup needs three children".into()),
        },
        "mfrac" => {
            let (a, b) = two()?;
            format!("(({a}) / ({b}))")
        }
        "mroot" => {
            let (a, b) = two()?;
            format!("({a})^(1/({b}))")
        }
        other => return Err(format!("the MathML element {other} is not read")),
    })
}

/// The children of a row: operators between operands, juxtaposed operands multiplied; a function name followed
/// by an operand (after an optional invisible application) is applied to it.
fn row(kids: &[&Node]) -> Result<String, String> {
    let mut out = String::new();
    let mut operand_last = false;
    let mut k = 0;
    while k < kids.len() {
        let n = kids[k];
        if let Node::Elem(tag, ks) = n {
            if tag == "mo" {
                let op = text(ks);
                let src = match op.as_str() {
                    "+" | "-" | "\u{2212}" => format!(" {} ", if op == "+" { "+" } else { "-" }),
                    "*" | "\u{d7}" | "\u{22c5}" | "\u{b7}" | "\u{2062}" => " * ".to_string(),
                    "/" | "\u{f7}" => " / ".to_string(),
                    "=" => " == ".to_string(),
                    "<" => " < ".to_string(),
                    ">" => " > ".to_string(),
                    "(" | "[" => {
                        // a parenthesised operand: up to the matching closing operator
                        let mut depth = 1;
                        let mut j = k + 1;
                        while j < kids.len() {
                            if let Node::Elem(t2, k2) = kids[j] {
                                if t2 == "mo" {
                                    let o = text(k2);
                                    if o == "(" || o == "[" {
                                        depth += 1;
                                    } else if o == ")" || o == "]" {
                                        depth -= 1;
                                        if depth == 0 {
                                            break;
                                        }
                                    }
                                }
                            }
                            j += 1;
                        }
                        if j >= kids.len() {
                            return Err("an unmatched parenthesis in MathML".into());
                        }
                        let inner = row(&kids[k + 1..j])?;
                        if operand_last {
                            out.push_str(" * ");
                        }
                        out.push_str(&format!("({inner})"));
                        operand_last = true;
                        k = j + 1;
                        continue;
                    }
                    "\u{2061}" => {
                        k += 1;
                        continue;
                    }
                    _ => return Err(format!("the MathML operator {op:?} is not read")),
                };
                out.push_str(&src);
                operand_last = false;
                k += 1;
                continue;
            }
            // a function name such as sin applied to the next operand
            if tag == "mi" {
                let name = text(ks);
                if let Some((_, f)) = FUNCTIONS.iter().find(|(t, _)| *t == name) {
                    let mut j = k + 1;
                    if let Some(Node::Elem(t2, k2)) = kids.get(j) {
                        if t2 == "mo" && text(k2) == "\u{2061}" {
                            j += 1;
                        }
                    }
                    let arg = kids.get(j).ok_or("a MathML function without an argument")?;
                    if operand_last {
                        out.push_str(" * ");
                    }
                    out.push_str(&format!("{f}({})", node(arg)?));
                    operand_last = true;
                    k = j + 1;
                    continue;
                }
            }
        }
        if operand_last {
            out.push_str(" * ");
        }
        out.push_str(&node(n)?);
        operand_last = true;
        k += 1;
    }
    if out.trim().is_empty() {
        return Err("an empty MathML row".into());
    }
    Ok(out)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn tex_forms_become_source() {
        assert_eq!(tex_to_source("x^2").unwrap(), "(x)^2");
        assert_eq!(tex_to_source("\\frac{x}{\\sqrt{5}}").unwrap(), "((x) / (sqrt((5))))");
        assert_eq!(tex_to_source("2xy").unwrap(), "2 * x * y");
        assert_eq!(tex_to_source("\\sin x + \\cos{y}").unwrap(), "sin(x) + cos((y))");
        assert!(tex_to_source("\\unknown{x}").is_err());
        assert!(tex_to_source("{x").is_err());
    }

    #[test]
    fn mathml_forms_become_source() {
        assert_eq!(mathml_to_source("<math><msup><mi>x</mi><mn>2</mn></msup></math>").unwrap(), "((x)^(2))");
        assert_eq!(
            mathml_to_source("<math><mfrac><mi>a</mi><mrow><mn>1</mn><mo>+</mo><mi>b</mi></mrow></mfrac></math>").unwrap(),
            "(((a) / ((1 + b))))"
        );
        assert!(mathml_to_source("<math><mtable/></math>").is_err());
    }
}
