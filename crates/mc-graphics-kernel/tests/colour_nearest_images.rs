//! Colours compared by perceived difference: `nearest` among colours (CIEDE2000 unless another formula is named),
//! `color_distance` of an image and a colour, `chromaticity_plot` of an image.
//!
//! The orders are checked against an independent CIEDE2000 (Sharma, Wu and Dalal 2005, written out in Python with
//! the sRGB matrix, D65 or Bradford-adapted D50 white; it reproduces their test pair 1, 2.0425): for the colours below and red, the
//! three nearest are the 4th (D65: 5.636, D50: 5.276), the 5th (6.370, 6.419) and the 9th (11.055, 11.349).
use mc_api::{Engine, StopFlag};
use mc_engine::CoreEngine;

fn eval(e: &mut CoreEngine, src: &str) -> String {
    match e.eval(src, &StopFlag::new()) {
        Ok(v) => v.printed,
        Err(err) => format!("error: {err}"),
    }
}

const COLOURS: &str = "l = [rgb_color(1., 0.7573220867762727, 0.8225376261211264), rgb_color(1., 0.9053403248427643, 0.21717287340883917), \
rgb_color(1., 0.5544801460824762, 0.12056345655596812), rgb_color(1., 0.2818404077149421, 0.1073945311994069), \
rgb_color(1., 0.12423838985259317, 0.19023691956664956), rgb_color(0.8, 0.4542154246540884, 0.31688034954543), \
rgb_color(0.8, 0.5483770742736782, 0.16977938137471082), rgb_color(0.8, 0.03163746197875539, 0.5781619271042624), \
rgb_color(0.8, 0.1612089376881538, 0.15737556414394493), rgb_color(0.8, 0.947661405438111, 0.8404962405438101), \
rgb_color(0.5, 0.8592283961197744, 0.04768022523989446), rgb_color(0.5, 0.04821552495323611, 0.9686564512239644), \
rgb_color(0.5, 0.5966778129134023, 0.8001648440588174), rgb_color(0.5, 0.5307402622478448, 0.7029200788120107), \
rgb_color(0.5, 0.6654316628707297, 0.9850955091132039)];";

#[test]
fn nearest_colours_by_perceived_difference() {
    let mut e = CoreEngine::new();
    eval(&mut e, COLOURS);
    let want = "[rgb_color(1.0, 0.2818404077149421, 0.1073945311994069), rgb_color(1.0, 0.12423838985259317, 0.19023691956664956), rgb_color(0.8, 0.1612089376881538, 0.15737556414394493)]";
    assert_eq!(eval(&mut e, "nearest(l, red, 3)"), want);
    assert_eq!(eval(&mut e, "nearest(l, red, 3, distance_function: \"CIE2000\")"), want);
    assert_eq!(eval(&mut e, "nearest(l, red)"), "[rgb_color(1.0, 0.2818404077149421, 0.1073945311994069)]");
    // CIE76 agrees here (14.65, 17.25, 32.30); the distance in the RGB cube would put the 5th first
    assert_eq!(eval(&mut e, "nearest(l, red, distance_function: \"CIE76\")"), "[rgb_color(1.0, 0.2818404077149421, 0.1073945311994069)]");
    // numbers and vectors are not colours: nearest's own distance
    assert_eq!(eval(&mut e, "nearest([1, 2, 4, 8], 5)"), "[4]");
}

#[test]
fn colour_distance_of_an_image() {
    let mut e = CoreEngine::new();
    eval(&mut e, "img = image([[[1, 0, 0], [0, 1, 0]], [[0, 0, 1], [1, 1, 1]]]);");
    // red is at distance 0 from itself; every other pixel's CIE76 difference from red is above 1 (clipped to 1)
    assert_eq!(eval(&mut e, "image_data(color_distance(img, red))"), "[[[0.0], [1.0]], [[1.0], [1.0]]]");
    assert_eq!(eval(&mut e, "image_data(color_distance(red, img))"), "[[[0.0], [1.0]], [[1.0], [1.0]]]");
    // the lightness difference: L* (D50 white, Bradford-adapted sRGB) of red is 54.29 of 100, of white 100 (8-bit
    // samples: within 5e-3)
    let s = eval(&mut e, "image_data(color_distance(img, red, distance_function: \"DeltaL\"))[2, 2, 1]");
    let v: f64 = s.parse().unwrap_or_else(|_| panic!("{s}"));
    assert!((v - (1.0 - 0.542_917)).abs() < 5e-3, "{v}");
    assert!(eval(&mut e, "chromaticity_plot(img)").starts_with("image(\""));
}
