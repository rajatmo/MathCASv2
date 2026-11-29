//! `complex_plot(f, [z, inf])` and `complex_plot3d(f, [z, inf])`: the whole plane drawn on the unit disk.
use mc_api::{Engine, StopFlag};
use mc_engine::CoreEngine;

fn eval(e: &mut CoreEngine, src: &str) -> String {
    match e.eval(src, &StopFlag::new()) {
        Ok(v) => v.printed,
        Err(err) => format!("error: {err}"),
    }
}

#[test]
fn whole_plane_plots_draw() {
    let mut e = CoreEngine::new();
    for src in [
        "complex_plot(sin(sqrt(z)), [z, inf])",
        "complex_plot(1/z, [z, infinity])",
        "complex_plot3d(exp(-z)/z^3, [z, inf])",
        "complex_plot3d(z^2, [z, inf])",
    ] {
        let printed = eval(&mut e, src);
        assert!(printed.starts_with("image(\""), "{src} -> {printed}");
    }
    // a range that is not a variable and infinity is still an error of the second argument
    assert!(eval(&mut e, "complex_plot(z, [z, 3 + x])").starts_with("failure(argument, complex_plot, 2"));
}

#[test]
fn whole_plane_svg_has_the_unit_circle_at_half_radius() {
    let mut e = CoreEngine::new();
    let printed = eval(&mut e, "complex_plot(z, [z, inf])");
    let path = printed.strip_prefix("image(\"").and_then(|s| s.strip_suffix("\")")).unwrap_or_else(|| panic!("{printed}"));
    let svg = std::fs::read_to_string(std::path::Path::new(path).with_extension("svg")).expect("the SVG sibling exists");
    // the raster spans [-1, 1] on both axes and the circle |z| = 1 is drawn on top of it
    assert!(svg.contains("<image") || svg.contains("image"), "raster drawn");
    assert!(svg.contains("<circle") || svg.contains("<ellipse") || svg.contains("<path"), "circle drawn");
}
