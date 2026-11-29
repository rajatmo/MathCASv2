//! Plots: `plot` and `list_plot` (and their logarithmic forms) built as `graphics` terms and rendered by
//! `mc-graphics`.
//!
//! A plot evaluates to `image("path")`, where `path` is a PNG file in the system's temporary folder
//! (`mathcas-plots/`), with the same plot as SVG and as vector PDF next to it (same name, `.svg` and `.pdf`); front
//! ends show the PNG (the Jupyter kernel displays it inline) and `export_data` copies the PDF. Functions are sampled
//! adaptively (64 even points, refined where the curve bends or stops) through `mc_numfn::compile_expr` (compiled
//! when it pays); a value that is not a finite real breaks the curve, and so does a jump larger than the visible
//! range (a pole). The y range is robust: the 1% and 99% quantiles of the sampled values, widened to the full range
//! when no value lies far outside them. Labels and legend entries take the graphics labels' formatting (`$...$`
//! math with scripts and Greek letters).
#![warn(missing_docs)]

mod anim;
pub use anim::export;
mod charts;
mod charts2;
mod charts3;
mod chartdata;
mod panels;
mod slices;
mod dates;
mod curves;
mod fields;
mod held;
mod figure;
mod more;
mod plots3d;
mod graphs;
mod reaxis;
mod regions;
mod vectors;
mod roundtrip;
mod sidecar;
mod space;
mod values;

pub use roundtrip::{embedded_text, import_graphics};

use figure::{Axis, Corner, Dash, Extra, Filling, Look, Rgb, Scale, Series};
use mc_api::names;
use mc_core::{Heap, Store, Sym, View, T};
use mc_eval::{Attributes, Kernel, Native, NativeCx, Reply, Res};
use mc_graphics::Format;
use mc_numfn::{NumFn, Options, Var};
use std::sync::atomic::{AtomicU64, Ordering};

/// Every function of this crate with a one-line description.
pub const FUNCTIONS: &[(&str, &str)] = &[
    (
        "plot",
        "plot(f, [x, a, b]): a PNG image of f for x from a to b (plot([f1, f2, ...], [x, a, b]) for several curves), with SVG and PDF copies next to it; evaluates to image(path)",
    ),
    (
        "list_plot",
        "list_plot(data): a PNG image of the points [y1, y2, ...] (at x = 1, 2, ...) or [[x1, y1], ...]; joined: true draws a line; SVG and PDF copies next to it; evaluates to image(path)",
    ),
    ("log_plot", "log_plot(f, [x, a, b]): plot with a logarithmic y axis (values that are not positive are left out)"),
    ("log_log_plot", "log_log_plot(f, [x, a, b]): plot with logarithmic x and y axes (0 < a < b)"),
    ("list_log_plot", "list_log_plot(data): list_plot with a logarithmic y axis"),
    ("list_log_log_plot", "list_log_log_plot(data): list_plot with logarithmic x and y axes"),
    ("log_linear_plot", "log_linear_plot(f, [x, a, b]): plot with a logarithmic x axis (0 < a < b)"),
    ("list_log_linear_plot", "list_log_linear_plot(data): list_plot with a logarithmic x axis"),
    (
        "x_scale",
        "option of every plot: x_scale: linear | log | signed_log | signed_log(c) (sign(v) log10(1 + |v|/c), default c = 1; linear near 0, logarithmic far from it, both signs)",
    ),
    ("y_scale", "option of every plot: y_scale: linear | log | signed_log | signed_log(c), as x_scale"),
    (
        "list_line_plot",
        "list_line_plot(data): list_plot with the points joined by lines; list_line_plot([data1, data2, ...]) several lines",
    ),
    (
        "parametric_plot",
        "parametric_plot([fx, fy], [t, a, b]): the curve (fx, fy) for t from a to b, equal units on both axes; parametric_plot([[fx, fy], [gx, gy], ...], [t, a, b]) several",
    ),
    (
        "polar_plot",
        "polar_plot(r, [theta, a, b]): the curve at distance r from the origin at angle theta, for theta from a to b; polar_plot([r1, r2, ...], ...) several",
    ),
    (
        "density_plot",
        "density_plot(f, [x, a, b], [y, c, d]): f as colours over the rectangle, with a colour bar (options color_function, color_bar, plot_points)",
    ),
    (
        "contour_plot",
        "contour_plot(f, [x, a, b], [y, c, d]): the regions between levels of f in colours with the level lines (options contours, color_function, color_bar, plot_points)",
    ),
    (
        "list_density_plot",
        "list_density_plot(matrix): the values of a matrix (rows from the bottom up) as colours, interpolated between the points (options data_range, color_function, color_bar)",
    ),
    (
        "histogram",
        "histogram(data): bars counting the values in bins of equal width, chosen automatically (options bins, normalized); histogram([data1, data2, ...]) several, overlaid",
    ),
    (
        "bar_chart",
        "bar_chart([v1, v2, ...]): a bar of height vk at k; bar_chart([[...], [...], ...]) groups of bars side by side (option labels)",
    ),
    (
        "filling",
        "option of plot, list_line_plot and joined list plots: filling: axis | bottom | top | c (to the line y = c) | [i, j] (between curves i and j), filled in each curve's colour, faint",
    ),
    (
        "color_function",
        "option of density_plot, contour_plot, list_density_plot: color_function: a gradient name (viridis, thermal, cool_warm, ocean, earth, rainbow, gray) or a list of colours",
    ),
    ("plot_points", "option of density_plot and contour_plot: plot_points: n, the function sampled on an n x n grid (default 100 and 80)"),
    ("contours", "option of contour_plot: contours: n (n levels evenly between the least and the greatest value, default 10) or a list of levels"),
    ("data_range", "option of list_density_plot: data_range: [[x0, x1], [y0, y1]], the coordinates of the matrix's first and last columns and rows"),
    (
        "bins",
        "option of histogram: bins: n (about n bins of a round width), [w] (width w), [lo, hi, w] (the bins [lo + k w, lo + (k + 1) w) within [lo, hi]), automatic",
    ),
    ("normalized", "option of histogram: normalized: true scales the bars so that their area is 1 (a probability density)"),
    ("labels", "option of bar_chart: labels: [\"a\", \"b\", ...], the labels under the bars or groups"),
    (
        "plot3d",
        "plot3d(f, [x, a, b], [y, c, d]): the surface z = f(x, y) in perspective, lit, with mesh lines and axes; plot3d([f1, f2, ...], ...) several (options mesh, plot_points, color_function, plot_style, plot_range, view_point, box_ratios)",
    ),
    (
        "parametric_plot3d",
        "parametric_plot3d([fx, fy, fz], [u, a, b], [v, c, d]): a parametric surface; parametric_plot3d([fx, fy, fz], [u, a, b]): a space curve",
    ),
    ("spherical_plot3d", "spherical_plot3d(r, [theta, a, b], [phi, c, d]): the surface at distance r from the origin at polar angle theta and azimuth phi"),
    ("revolution_plot3d", "revolution_plot3d(f, [t, a, b]): the surface swept by the curve z = f(t), at distance t from the z axis, turned once about it"),
    ("list_plot3d", "list_plot3d(matrix): the surface of a matrix of heights (rows along y); list_plot3d([[x, y, z], ...]): a surface through scattered points"),
    ("list_point_plot3d", "list_point_plot3d([[x, y, z], ...]): points in space, with axes"),
    ("list_line_plot3d", "list_line_plot3d([[x, y, z], ...]): a line through points in space, with axes"),
    (
        "list_contour_plot",
        "list_contour_plot(matrix): contours of a matrix of values (rows from the bottom up); list_contour_plot([[x, y, f], ...]): of scattered values, interpolated (options contours, color_function, color_bar, data_range)",
    ),
    (
        "export_animation",
        "export_animation(\"file.gif\", [g1, g2, ...]): the graphics (or plots) as the frames of an animated GIF, looping (option frame_rate: frames per second, default 10); gives the path",
    ),
    ("re_im_plot", "re_im_plot(f, [x, a, b]): the real and the imaginary part of f plotted together"),
    ("abs_arg_plot", "abs_arg_plot(f, [x, a, b]): the modulus and the argument of f plotted together"),
    (
        "discrete_plot",
        "discrete_plot(f, [n, a, b]): the values of f at n = a, a + 1, ..., b as points with stems to the axis; [n, a, b, step] or [n, [values]] for other points; discrete_plot([f1, f2], ...) several",
    ),
    ("list_polar_plot", "list_polar_plot([r1, r2, ...]): the radii at equally spaced angles from 0; list_polar_plot([[theta, r], ...]): at the given angles"),
    (
        "complex_plot",
        "complex_plot(f, [z, z0, z1]): f over the rectangle with corners z0 and z1 by domain colouring: the hue is the argument (red for positive reals), dark near zeros, light near poles; [z, inf]: the whole plane on the unit disk",
    ),
    ("complex_plot3d", "complex_plot3d(f, [z, z0, z1]): the modulus of f over the rectangle as a surface, coloured by the argument"),
    (
        "array_plot",
        "array_plot(m): a matrix as cells, row 1 at the top: numbers from 0 (white) to 1 (black), colours as they are, true black (options color_function, mesh)",
    ),
    ("matrix_plot", "matrix_plot(m): a matrix as cells coloured from blue (negative) through white to red (positive), with row and column numbers"),
    ("pie_chart", "pie_chart([v1, v2, ...]): a disk cut into sectors in proportion to the values, in the plot colours (options labels / chart_labels, legend)"),
    (
        "color_data",
        "color_data(name): a colour scheme as a function of t in [0, 1]; color_data(name, t) its colour at t; color_data(k, i): the i-th plot colour; color_data(name, \"ColorList\"): the scheme's colours",
    ),
    ("callout", "callout(f, label) in plot: the curve with the label at its end; callout(v, label) in a list plot: the point with the label beside it"),
    ("line_thickness", "option of plot and list plots: line_thickness: [w1, w2, ...], the width of each curve in points (cycled; default 2)"),
    ("mesh", "option of 3D plots: mesh: none | n (n mesh lines each way; default 15)"),
    ("plot_style", "option of every plot: plot_style: directives, or a list of them (one per curve or surface, cycled): colours, thick, dashed, ..."),
    ("plot_legends", "option of every plot: plot_legends: [\"a\", \"b\", ...] (labels or expressions), automatic for the plotted expressions; also line_legend([...]) and placed([...], pos)"),
    ("plot_labels", "option of plot: plot_labels: [l1, l2, ...], a label at the right end of each curve, in its colour"),
    ("x_label", "option of every plot: x_label: \"text\", the label under the x axis ($...$ for math: \"$E_\\\\gamma$ (GeV)\")"),
    ("y_label", "option of every plot: y_label: \"text\", the label beside the y axis (read upwards)"),
    (
        "colors",
        "option of every plot: colors: [\"#rrggbb\", ...], the colour of each curve or data set in order (the default cycle after the list)",
    ),
    (
        "line_style",
        "option of plot and joined list plots: line_style: [solid | dashed | dotted | dot_dashed, ...], one per curve in order (solid after the list)",
    ),
    ("region_plot", "region_plot(cond, [x, a, b], [y, c, d]): the region where the condition holds, filled, with its boundary; region_plot([c1, c2, ...], ...) several; region_plot(reg) a region (implicit regions over their bounds)"),
    ("complex_region_plot", "complex_region_plot(cond, [z, z0, z1]): the region of the complex plane where a condition on z holds, over the rectangle with corners z0 and z1"),
    ("complex_contour_plot", "complex_contour_plot(f, [z, z0, z1]): contours of a real function of z (filled), or the level lines of the real and imaginary parts of a complex one; f == g gives the curves where Re(f - g) and Im(f - g) vanish"),
    ("vector_plot", "vector_plot([vx, vy], [x, a, b], [y, c, d]): arrows of the vector field on a grid, scaled and coloured by its magnitude (options plot_points, color_function)"),
    ("stream_plot", "stream_plot([vx, vy], [x, a, b], [y, c, d]): streamlines of the vector field spread over the rectangle, with arrowheads, coloured by magnitude"),
    ("list_vector_plot", "list_vector_plot(m): arrows of a matrix of vectors (rows along y, at 1, 2, ...; option data_range), or of pairs [[x, y], [vx, vy]]"),
    ("list_stream_plot", "list_stream_plot(m): streamlines of a field given as a matrix of vectors or as pairs [[x, y], [vx, vy]] (interpolated)"),
    ("complex_vector_plot", "complex_vector_plot(f, [z, z0, z1]): arrows of the field (Re f, Im f) over the rectangle with corners z0 and z1"),
    ("complex_stream_plot", "complex_stream_plot(f, [z, z0, z1]): streamlines of the field (Re f, Im f)"),
    ("vector_plot3d", "vector_plot3d([vx, vy, vz], [x, a, b], [y, c, d], [z, e, f]): arrows of a field in space, coloured by magnitude"),
    ("stream_plot3d", "stream_plot3d([vx, vy, vz], [x, a, b], [y, c, d], [z, e, f]): streamlines of a field in space"),
    ("list_vector_plot3d", "list_vector_plot3d(a): arrows of a 3D array of vectors or of pairs [[x, y, z], [vx, vy, vz]]"),
    ("list_stream_plot3d", "list_stream_plot3d(a): streamlines of a field in space given as data"),
    ("graph", "graph(edges) or graph(vertices, edges): a graph (network); edges a -> b (directed), undirected_edge(a, b), two_way_rule(a, b); shown as its picture (options graph_layout, vertex_labels)"),
    ("graph_plot", "graph_plot(g): a picture of a graph (a graph term, a list of edges, or an adjacency matrix), laid out by springs (option graph_layout: spring, circular, layered)"),
    ("layered_graph_plot", "layered_graph_plot(g): a graph drawn in layers following its edges' direction (sources at the top); layered_graph_plot(g, side) the first layer at top, bottom, left or right"),
    ("tree_plot", "tree_plot(edges): a tree drawn in layers from its root; tree_plot(edges, side) the root at top, bottom, left or right"),
    ("complete_graph", "complete_graph(n): the graph of n vertices with every pair joined"),
    ("cycle_graph", "cycle_graph(n): the cycle of n vertices"),
    ("path_graph", "path_graph([v1, v2, ...]): the path through the vertices in order"),
    ("star_graph", "star_graph(n): vertex 1 joined to vertices 2, ..., n"),
    ("petersen_graph", "petersen_graph(): the Petersen graph (10 vertices, 15 edges: a 5-cycle, a pentagram and the spokes between them); petersen_graph(n, k) the generalized Petersen graph (outer n-cycle, spokes, inner edges n + i ~ n + (i + k mod n))"),
    ("kary_tree", "kary_tree(n) or kary_tree(n, k): the complete k-ary tree of n vertices (k = 2 by default)"),
    ("grid_graph", "grid_graph([m, n]): the m x n grid of vertices joined to their neighbours"),
    ("vertex_list", "vertex_list(g): the vertices of a graph"),
    ("edge_list", "edge_list(g): the edges of a graph, as directed_edge(a, b) or undirected_edge(a, b)"),
    ("vertex_count", "vertex_count(g): the number of vertices of a graph"),
    ("edge_count", "edge_count(g): the number of edges of a graph"),
    ("vertex_degree", "vertex_degree(g): the degree of each vertex (vertex_degree(g, v) of one)"),
    ("adjacency_matrix", "adjacency_matrix(g): the matrix whose (i, j) entry counts the edges from vertex i to vertex j"),
    ("directed_edge", "directed_edge(a, b): the directed edge from a to b of a graph"),
    ("undirected_edge", "undirected_edge(a, b): the undirected edge between a and b of a graph"),
    ("bubble_chart", "bubble_chart([[x, y, z], ...]): a disk at each (x, y) with area in proportion to z; bubble_chart([set1, set2, ...]) several, in the plot colours"),
    ("box_whisker_chart", "box_whisker_chart(data) or box_whisker_chart([d1, d2, ...]): boxes from the first to the third quartile with the median, whiskers to the furthest values within 1.5 interquartile ranges, the values beyond as points"),
    ("sector_chart", "sector_chart([[a1, r1], ...]): sectors with angles in proportion to the a's and radii in proportion to the r's"),
    ("rectangle_chart", "rectangle_chart([[w1, h1], ...]): rectangles of width w and height h side by side"),
    ("paired_bar_chart", "paired_bar_chart(d1, d2): bars of d1 to the left and d2 to the right of a common axis, row by row"),
    ("density_histogram", "density_histogram([[x, y], ...]): counts of points in the cells of a grid as colours"),
    ("smooth_histogram", "smooth_histogram(data): a smooth estimate of the data's density (Gaussian kernels, Silverman's bandwidth); several sets as several curves"),
    ("number_line_plot", "number_line_plot(items, [x, a, b]): numbers as points, interval(...) and conditions on x as segments on a number line; a list of lists gives a row each"),
    ("mandelbrot_set_plot", "mandelbrot_set_plot() or mandelbrot_set_plot([z0, z1]): the Mandelbrot set (black) with points outside coloured by how fast they escape"),
    ("julia_set_plot", "julia_set_plot(c): the filled Julia set of z^2 + c, the outside coloured by escape time"),
    ("relief_plot", "relief_plot(matrix): heights as colours shaded as if lit from the upper left (the first row at the top)"),
    ("complex_array_plot", "complex_array_plot(matrix): complex values as cells coloured by argument (hue) and modulus (lightness)"),
    ("complex_list_plot", "complex_list_plot([z1, z2, ...]): the complex numbers as points of the plane (several lists in several colours)"),
    ("list_step_plot", "list_step_plot(data): a step function holding each value until the next point (list_step_plot(data, right | center) other alignments)"),
    ("angular_gauge", "angular_gauge(v, [a, b]): a dial with a needle at v on a scale from a to b"),
    ("horizontal_gauge", "horizontal_gauge(v, [a, b]): a horizontal scale filled up to v"),
    ("vertical_gauge", "vertical_gauge(v, [a, b]): a vertical scale filled up to v"),
    ("rasterize", "rasterize(x): x as a picture (graphics rendered; other values as their text); rasterize(x, p): its property p (\"RasterSize\", \"BoundingBox\", \"Data\", \"Regions\", ...)"),
    ("contour_plot3d", "contour_plot3d(f, [x, a, b], [y, c, d], [z, e, f]): level surfaces of f in the box (three by default; option contours: n or a list); f == g the surface where they are equal"),
    ("region_plot3d", "region_plot3d(cond, [x, a, b], [y, c, d], [z, e, f]): the boundary surface of the region of the box where the condition holds"),
    ("density_plot3d", "density_plot3d(f, [x, a, b], [y, c, d], [z, e, f]): the values of f in the box as coloured, translucent points (more opaque for larger values)"),
    ("list_contour_plot3d", "list_contour_plot3d(array): level surfaces of a 3D array of values (layers along z, rows along y)"),
    ("discrete_plot3d", "discrete_plot3d(f, [i, a, b], [j, c, d]): the values of f at integer points as points in space with stems to the plane z = 0"),
    ("bar_chart3d", "bar_chart3d(values) or bar_chart3d(matrix): bars as boxes in space, one row of bars per row of the matrix"),
    ("pie_chart3d", "pie_chart3d(values): a pie chart (drawn flat, as pie_chart)"),
    ("date_list_plot", "date_list_plot([[date, v], ...]) or date_list_plot(values, start): values against dates ([y, m, d] lists or strings such as \"August 15, 2006\"), the axis labelled with years, months or days; start [date1, date2] spreads the values, [date, automatic, \"Month\"] steps them; several data sets in several colours"),
    ("date_list_log_plot", "date_list_log_plot(data): date_list_plot with a logarithmic y axis"),
    ("date_list_step_plot", "date_list_step_plot(data): date_list_plot drawn as steps holding each value until the next date"),
    ("stacked_date_list_plot", "stacked_date_list_plot([data1, data2, ...]): data sets against dates stacked on one another, the bands filled"),
    ("pairwise_list_plot", "pairwise_list_plot(data): a grid of scatter plots of each pair of the data's columns (rows of numbers, a dataset, data -> names, or several matrices as groups), each column's histogram on the diagonal"),
    ("pairwise_density_histogram", "pairwise_density_histogram(data): a grid of panels with the counts of each pair of columns binned in squares as colours"),
    ("pairwise_smooth_density_histogram", "pairwise_smooth_density_histogram(data): a grid of panels with a kernel density estimate of each pair of columns as colours"),
    ("pairwise_probability_plot", "pairwise_probability_plot(data): a grid of P-P plots: the distribution functions of each pair of columns against each other"),
    ("pairwise_quantile_plot", "pairwise_quantile_plot(data): a grid of Q-Q plots: the quantiles of each pair of columns against each other"),
    ("parallel_axis_plot", "parallel_axis_plot([row1, row2, ...]): each row a line across parallel axes, one axis per column scaled to its range; several matrices in several colours"),
    ("radial_axis_plot", "radial_axis_plot(v) or radial_axis_plot([v1, v2, ...]): each vector a closed polygon over axes radiating from a centre (a radar chart)"),
    ("ternary_list_plot", "ternary_list_plot([[a, b, c], ...]): compositions of three parts as points of an equilateral triangle (each part from its corner)"),
    ("stacked_list_plot", "stacked_list_plot([data1, data2, ...]): the data sets stacked on one another, the bands between them filled"),
    ("list_fit_plot", "list_fit_plot(data) or list_fit_plot(data, n): the points with their least-squares line (or polynomial of degree n); data -> [xname, yname] labels the axes"),
    ("point_value_plot", "point_value_plot([p1 -> v1, ...]) (also [p1, ...] -> [v1, ...] or an association): points coloured by their values, with a colour bar"),
    ("paired_histogram", "paired_histogram(d1, d2) or paired_histogram(d1, d2, bins, form): histograms of two data sets back to back (form pdf, cdf, sf, hf, chf, probability)"),
    ("paired_smooth_histogram", "paired_smooth_histogram(d1, d2): kernel density estimates of two data sets back to back"),
    ("smooth_density_histogram", "smooth_density_histogram([[x, y], ...]): a kernel density estimate of points of the plane as colours (smooth_density_histogram(data, automatic, cdf) the distribution function)"),
    ("distribution_chart", "distribution_chart(data) or distribution_chart([d1, d2, ...]): violins: each data set's density estimate mirrored, with the quartile range and median"),
    ("candlestick_chart", "candlestick_chart([[date, [open, high, low, close]], ...]): a candle per day (dates as [y, m, d] lists or numbers), rising days green and falling days red"),
    ("renko_chart", "renko_chart([[date, price], ...]) or renko_chart(prices, size): bricks of a fixed size drawn each time the price moves that far"),
    ("dendrogram", "dendrogram(data): the tree of an agglomerative clustering of numbers, vectors (Euclidean distance) or strings (edit distance), with average linkage; data -> labels names the leaves"),
    ("clustering_tree", "clustering_tree(data): the clustering tree of dendrogram with its nodes drawn"),
    ("feature_space_plot", "feature_space_plot(data): numeric vectors projected on their first two principal components; several data sets in several colours"),
    ("list_curve_path_plot", "list_curve_path_plot([[x, y], ...]): a curve through the points in nearest-neighbour order"),
    ("chromaticity_plot", "chromaticity_plot(space) or chromaticity_plot([s1, s2, ...]): the CIE 1931 chromaticity diagram with the gamut triangles of RGB colour spaces (\"sRGB\", \"AdobeRGB\", \"WideGamutRGB\", \"ProPhotoRGB\", \"DisplayP3\", \"Rec2020\", ...) or colours as points"),
    ("chromaticity_plot3d", "chromaticity_plot3d(space) or chromaticity_plot3d(space, \"XYZ\" | \"xyY\" | \"LAB\" | \"LUV\"): the gamut of an RGB colour space as a solid in a colour space"),
    ("slice_density_plot3d", "slice_density_plot3d(f, surface, [x, a, b], [y, c, d], [z, e, f]): the values of f as colours on surfaces in the box: center_planes (default), back_planes, x_stacked_planes, ..., an equation, or a region (sphere, cylinder, infinite_plane, implicit_region, ...)"),
    ("slice_contour_plot3d", "slice_contour_plot3d(f, surface, [x, ...], [y, ...], [z, ...]): the values of f in ten bands of colour on surfaces in the box"),
    ("slice_vector_plot3d", "slice_vector_plot3d([vx, vy, vz], surface, [x, ...], [y, ...], [z, ...]): arrows of a vector field on surfaces in the box"),
    ("list_slice_density_plot3d", "list_slice_density_plot3d(array, surface): a 3D array of values (layers along z, rows along y; option data_range) as colours on surfaces"),
    ("list_slice_contour_plot3d", "list_slice_contour_plot3d(array, surface): a 3D array of values in bands of colour on surfaces"),
    ("list_slice_vector_plot3d", "list_slice_vector_plot3d(array, surface): a 3D array of vectors as arrows on surfaces"),
    ("list_density_plot3d", "list_density_plot3d(array): a 3D array of values as coloured, translucent points (more opaque for larger values; option data_range)"),
    ("histogram3d", "histogram3d([[x, y], ...]): counts of points in the cells of a grid as boxes (histogram3d(data, n, pdf | probability) other heights)"),
    ("smooth_histogram3d", "smooth_histogram3d([[x, y], ...]): a kernel density estimate of points of the plane as a surface"),
    ("rectangle_chart3d", "rectangle_chart3d([[w, d, h], ...]): boxes of width w, depth d and height h side by side"),
    ("sector_chart3d", "sector_chart3d([[a, r, h], ...]): sectors with angles in proportion to a, radii to r and heights to h"),
    ("bubble_chart3d", "bubble_chart3d([[x, y, z, s], ...]): spheres at the points with volumes in proportion to s"),
    ("array_plot3d", "array_plot3d(array): a 3D array as cubes (0 empty, 1 black, values between gray)"),
    ("list_surface_plot3d", "list_surface_plot3d(grid): the surface through a grid of points [[[x, y, z], ...], ...]"),
    ("list_fit_plot3d", "list_fit_plot3d([[x, y, z], ...]): the points with their least-squares plane"),
    ("feature_space_plot3d", "feature_space_plot3d(data): numeric vectors projected on their first three principal components"),
];

/// Register the natives with `k`.
pub fn install(k: &mut Kernel, h: &Heap) {
    let _ = mc_graphics_kernel::REAXIS.set(reaxis::reaxis);
    let lin = Scale::default();
    let ylog = Scale {
        x: Axis::Linear,
        y: Axis::Log,
    };
    let xlog = Scale {
        x: Axis::Log,
        y: Axis::Linear,
    };
    let both = Scale {
        x: Axis::Log,
        y: Axis::Log,
    };
    crate::held::register(
        k,
        h,
        "plot",
        Box::new(Plot {
            name: "plot",
            scale: lin,
        }),
    );
    crate::held::register(
        k,
        h,
        "log_plot",
        Box::new(Plot {
            name: "log_plot",
            scale: ylog,
        }),
    );
    crate::held::register(
        k,
        h,
        "log_log_plot",
        Box::new(Plot {
            name: "log_log_plot",
            scale: both,
        }),
    );
    k.register(
        h.sym("list_plot"),
        Attributes::default(),
        Box::new(ListPlot {
            name: "list_plot",
            scale: lin,
        }),
    );
    k.register(
        h.sym("list_log_plot"),
        Attributes::default(),
        Box::new(ListPlot {
            name: "list_log_plot",
            scale: ylog,
        }),
    );
    k.register(
        h.sym("list_log_log_plot"),
        Attributes::default(),
        Box::new(ListPlot {
            name: "list_log_log_plot",
            scale: both,
        }),
    );
    crate::held::register(
        k,
        h,
        "log_linear_plot",
        Box::new(Plot {
            name: "log_linear_plot",
            scale: xlog,
        }),
    );
    k.register(
        h.sym("list_log_linear_plot"),
        Attributes::default(),
        Box::new(ListPlot {
            name: "list_log_linear_plot",
            scale: xlog,
        }),
    );
    k.register(h.sym("list_line_plot"), Attributes::default(), Box::new(ListPlot { name: "list_line_plot", scale: lin }));
    curves::install(k, h);
    fields::install(k, h);
    panels::install(k, h);
    slices::install(k, h);
    dates::install(k, h);
    charts::install(k, h);
    plots3d::install(k, h);
    anim::install(k, h);
    more::install(k, h);
    regions::install(k, h);
    vectors::install(k, h);
    graphs::install(k, h);
    charts2::install(k, h);
    space::install(k, h);
}

pub(crate) fn failure<'h>(h: &'h Heap, tag: &str, details: &[T<'h>]) -> T<'h> {
    let mut a = vec![h.sym_term(h.sym(tag))];
    a.extend_from_slice(details);
    h.call(h.sym(names::FAILURE), &a)
}

/// Several data sets given to a list plot as one list: the plot of each data set (with the same options), shown
/// together. A data set is recognised by its nesting: following first elements from a data set, `depth` steps reach
/// a list (one data set of the plot has a number there). `None` when the argument is one data set.
pub(crate) fn several_data<'h>(cx: &mut NativeCx<'_, '_, 'h>, name: &str, args: &[T<'h>], depth: usize) -> Res<Option<Reply<'h>>> {
    let h = cx.heap();
    let Some((&first, rest)) = args.split_first() else { return Ok(None) };
    let first = cx.eval(first)?;
    let Some(mut sets) = cx.as_list(first).map(|l| l.to_vec()) else { return Ok(None) };
    if sets.len() < 2 {
        return Ok(None);
    }
    // data sets that are undefined symbols are left out (with a message), as nothing is known to draw of them
    let Some(kept) = without_symbols(cx, name, &sets)? else { return Ok(None) };
    if kept.len() < sets.len() {
        if kept.len() == 1 {
            let mut a = vec![kept[0]];
            a.extend_from_slice(rest);
            return Ok(Some(Reply::Again(h.call(h.sym(name), &a))));
        }
        sets = kept;
    }
    let nested = |t: T<'h>| -> bool {
        let mut x = t;
        for _ in 0..depth {
            match cx.as_list(x).and_then(|l| l.first().copied()) {
                Some(y) => x = y,
                None => return false,
            }
        }
        cx.as_list(x).is_some()
    };
    if !sets.iter().all(|&s| nested(s)) {
        return Ok(None);
    }
    let plots: Vec<T<'h>> = sets
        .iter()
        .map(|&s| {
            let mut a = vec![s];
            a.extend_from_slice(rest);
            h.call(h.sym(name), &a)
        })
        .collect();
    Ok(Some(Reply::Again(h.call(h.sym("show"), &[h.call(h.sym(names::LIST), &plots)]))))
}

/// The data sets of a list of them without those that are symbols, the left out ones named in a message; `None`
/// when every set is a symbol (nothing to draw) or none is a list.
pub(crate) fn without_symbols<'h>(cx: &mut NativeCx<'_, '_, 'h>, who: &str, sets: &[T<'h>]) -> Res<Option<Vec<T<'h>>>> {
    let h = cx.heap();
    let is_sym = |t: T<'h>| matches!(h.view(t), View::Sym(_));
    let kept: Vec<T<'h>> = sets.iter().copied().filter(|&s| !is_sym(s)).collect();
    if kept.is_empty() || !kept.iter().any(|&s| cx.as_list(s).is_some()) {
        return Ok(None);
    }
    if kept.len() < sets.len() {
        let printed: Vec<String> = sets.iter().filter(|&&s| is_sym(s)).map(|&s| mc_syntax::Printer::brief(h).expr(s)).collect();
        let text = format!("data sets that are not data left out: {}", printed.join(", "));
        cx.emit(h.call(h.sym("message"), &[h.sym_term(h.sym(who)), h.string(&text)]))?;
    }
    Ok(Some(kept))
}

pub(crate) fn bad<'h>(h: &'h Heap, f: &str, k: i64) -> Reply<'h> {
    Reply::Done(failure(h, "argument", &[h.sym_term(h.sym(f)), h.int(k)]))
}

/// A complex range `[z, r]` as `[z, -r', r']`, where r' is r itself when complex and r + r i when real (the square
/// of half-width r about 0); other ranges as they are.
pub(crate) fn complex_spec<'h>(cx: &mut NativeCx<'_, '_, 'h>, s: T<'h>) -> Res<T<'h>> {
    let h = cx.heap();
    let Some(&[z, r]) = cx.as_list(s) else { return Ok(s) };
    if !matches!(h.view(z), View::Sym(_)) {
        return Ok(s);
    }
    let v = cx.eval(h.call(h.sym("n"), &[r]))?;
    let (a, b) = match h.view(v) {
        View::Int(a) => (a as f64, a as f64),
        View::Real(a) => (a, a),
        View::App { head, args: &[a, b] } if matches!(h.view(head), View::Sym(s) if h.sym_name(s) == names::COMPLEX) => match (mc_graphics::num::number(h, a), mc_graphics::num::number(h, b)) {
            (Some(a), Some(b)) => (a, b),
            _ => return Ok(s),
        },
        _ => return Ok(s),
    };
    let c = |x: f64, y: f64| h.call(h.sym(names::COMPLEX), &[h.real(x), h.real(y)]);
    Ok(cx.list(&[z, c(-a.abs(), -b.abs()), c(a.abs(), b.abs())]))
}

/// A machine real for a number or a closed numeric expression (through `n`).
pub(crate) fn real<'h>(cx: &mut NativeCx<'_, '_, 'h>, t: T<'h>) -> Res<Option<f64>> {
    let h = cx.heap();
    let direct = |t: T<'h>| match h.view(t) {
        View::Int(i) => Some(i as f64),
        View::Real(x) => Some(x),
        _ => None,
    };
    if let Some(x) = direct(t) {
        return Ok(Some(x).filter(|x| x.is_finite()));
    }
    let v = cx.eval(h.call(h.sym("n"), &[t]))?;
    if let Some(x) = direct(v) {
        return Ok(Some(x).filter(|x| x.is_finite()));
    }
    // a real value computed through complex numbers (roots of unity in a closed form) keeps an imaginary part
    // of rounding size: drawn at its real part when that part is below 1e-10 of the value's size
    if let View::App { head, args: &[re, im] } = h.view(v) {
        if matches!(h.view(head), View::Sym(s) if h.sym_name(s) == "complex") {
            if let (Some(x), Some(y)) = (direct(re), direct(im)) {
                if x.is_finite() && y.abs() <= 1e-10 * x.abs().max(1.0) {
                    return Ok(Some(x));
                }
            }
        }
    }
    Ok(None)
}

/// The display hint for front ends: the PNG file an image term `image("path")` names and its size in pixels
/// (width, height), read from the file's header. `None` when `t` is not an image term or the file is not a
/// readable PNG; the value is then shown as text.
pub fn image_of<'h>(h: &'h Heap, t: T<'h>) -> Option<(String, u32, u32)> {
    let View::App { head, args } = h.view(t) else { return None };
    let (View::Sym(s), [path]) = (h.view(head), args) else { return None };
    let View::Str(path) = h.view(*path) else { return None };
    if h.sym_name(s) != "image" {
        return None;
    }
    let (w, ht) = png_size(std::path::Path::new(path))?;
    Some((path.to_string(), w, ht))
}

/// The sizes of the PNG files this process wrote last, by path: showing a plot needs its size, and opening a file
/// just written waits on the system's scan of new files (milliseconds on Windows), so the size is taken from the
/// bytes when they are written.
static WRITTEN_SIZES: std::sync::Mutex<std::collections::VecDeque<(std::path::PathBuf, (u32, u32))>> =
    std::sync::Mutex::new(std::collections::VecDeque::new());

/// Remember the size of the PNG `bytes` written to `path`.
fn remember_size(path: &std::path::Path, bytes: &[u8]) {
    let Some(head) = bytes.get(..24).and_then(|b| <&[u8; 24]>::try_from(b).ok()) else { return };
    let Some(size) = png_header_size(head) else { return };
    remember_pixels(path, size);
}

/// Remember that the PNG at `path` (written now or when a reader asks) is `size` pixels.
fn remember_pixels(path: &std::path::Path, size: (u32, u32)) {
    let mut m = WRITTEN_SIZES.lock().unwrap_or_else(|e| e.into_inner());
    m.retain(|(p, _)| p != path);
    m.push_back((path.to_path_buf(), size));
    if m.len() > 256 {
        m.pop_front();
    }
}

/// The width and height of the PNG file at `path`, from its signature and `IHDR` chunk (of a file this process
/// wrote: as remembered when it was written; of one whose PNG waits to be written, the size it will have).
pub fn png_size(path: &std::path::Path) -> Option<(u32, u32)> {
    let known = WRITTEN_SIZES.lock().unwrap_or_else(|e| e.into_inner()).iter().rev().find(|(p, _)| p == path).map(|e| e.1);
    if known.is_some() && (mc_graphics::deferred::png_is_pending(path) || path.is_file()) {
        return known;
    }
    png_size_read(path)
}

/// The bytes of a picture's file at `path` (written first when it waits, [`set_files_on_demand`]).
pub(crate) fn read_picture(path: &str) -> Option<Vec<u8>> {
    mc_graphics::deferred::ensure(std::path::Path::new(path));
    std::fs::read(path).ok()
}

/// [`png_size`] read from the file.
fn png_size_read(path: &std::path::Path) -> Option<(u32, u32)> {
    use std::io::Read;
    let mut head = [0u8; 24];
    std::fs::File::open(path).ok()?.read_exact(&mut head).ok()?;
    png_header_size(&head)
}

/// The size in the first 24 bytes of a PNG file: the signature, then the `IHDR` chunk's length, type, width and
/// height (big-endian).
fn png_header_size(head: &[u8; 24]) -> Option<(u32, u32)> {
    const SIGNATURE: [u8; 8] = [0x89, b'P', b'N', b'G', 0x0D, 0x0A, 0x1A, 0x0A];
    if head[..8] != SIGNATURE || &head[12..16] != b"IHDR" {
        return None;
    }
    let be = |i: usize| u32::from_be_bytes([head[i], head[i + 1], head[i + 2], head[i + 3]]);
    Some((be(16), be(20))).filter(|&(w, h)| w > 0 && h > 0)
}

/// The image term for a written PNG file.
fn image<'h>(h: &'h Heap, path: &str) -> T<'h> {
    h.call(h.sym("image"), &[h.string(path)])
}

/// The formats written for every plot when it is made, in the order of [`EXTENSIONS`]: what front ends show.
const FORMATS: [Format; 2] = [Format::Png { scale: 1.0 }, Format::Svg];
/// The file extensions of [`FORMATS`].
const EXTENSIONS: [&str; 2] = ["png", "svg"];
/// [`FORMATS`] drawn when a reader asks (files on demand, [`set_files_on_demand`]).
const FORMATS_LATER: [mc_graphics::deferred::Later; 2] = [
    mc_graphics::deferred::Later { ext: EXTENSIONS[0], size: None, format: FORMATS[0] },
    mc_graphics::deferred::Later { ext: EXTENSIONS[1], size: None, format: FORMATS[1] },
];
/// The PDF sibling, drawn when an export first reads it ([`mc_graphics::deferred`]).
const PDF_LATER: mc_graphics::deferred::Later = mc_graphics::deferred::Later { ext: "pdf", size: None, format: Format::Pdf };

/// Whether a picture's files are all left to be written when a reader asks.
static ON_DEMAND: std::sync::atomic::AtomicBool = std::sync::atomic::AtomicBool::new(false);

/// Make plots and shown graphics leave all their files (PNG, SVG, the data and scene texts, the column twin) to be
/// drawn and written when a reader asks ([`mc_graphics::deferred::ensure_only`], [`mc_graphics::deferred::ensure`];
/// `mc-io` and the readers of this crate ask first), or (`false`, the default) write the PNG, the SVG and the texts
/// when the picture is made. The kernel turns it on for a front end that says which files it reads. The image term,
/// the picture's size and every file's bytes are the same either way.
pub fn set_files_on_demand(on: bool) {
    ON_DEMAND.store(on, Ordering::SeqCst);
}

/// Whether pictures' files are written on demand ([`set_files_on_demand`]).
pub fn files_on_demand() -> bool {
    ON_DEMAND.load(Ordering::SeqCst)
}
/// The page of a plot's print twins, in points: 5 by 3.125 inches, the default page's shape. The text keeps its
/// size, so it is 1.8 times larger against the figure than on screen, and still readable at column width.
const PRINT_SIZE: (f64, f64) = (360.0, 225.0);
/// The extensions of the print twins (after the plot's file name); `export_data` alone reads them, so they are
/// drawn when it first does ([`mc_graphics::deferred`]).
const PRINT_EXTENSIONS: [&str; 2] = ["print.svg", "print.pdf"];
/// The print twins, drawn later.
const PRINT_LATER: [mc_graphics::deferred::Later; 2] = [
    mc_graphics::deferred::Later { ext: PRINT_EXTENSIONS[0], size: Some((Some(PRINT_SIZE.0), Some(PRINT_SIZE.1))), format: Format::Svg },
    mc_graphics::deferred::Later { ext: PRINT_EXTENSIONS[1], size: Some((Some(PRINT_SIZE.0), Some(PRINT_SIZE.1))), format: Format::Pdf },
];
/// The column twin of a 2D plot, drawn when a reader asks (files on demand).
const COLUMN_LATER_2D: mc_graphics::deferred::Later = mc_graphics::deferred::Later {
    ext: COLUMN_EXTENSION,
    size: Some((Some(COLUMN_SIZE.0), Some(COLUMN_SIZE.1))),
    format: Format::Svg,
};
/// The column twin of a 3D picture (as wide as a 2D plot's, its own height), drawn when a reader asks.
const COLUMN_LATER_3D: mc_graphics::deferred::Later =
    mc_graphics::deferred::Later { ext: COLUMN_EXTENSION, size: Some((Some(COLUMN_SIZE.0), None)), format: Format::Svg };
/// The page of a plot's column twin, in points: the plot laid out for the picture column of a notebook's
/// PDF export (`mc-nbexport`: A4 with 2 cm margins, pictures 459.9 pt wide, code at 10.5 pt), where it is drawn
/// scaled to the column's width. The window shows a plot's 13-point text at the size of the code (13 px); this
/// page keeps that proportion in the PDF: 459.9 x 13 / 10.5 = 569.4 points wide, the default page's shape, so the
/// tick labels print at the code's 10.5 pt.
pub const COLUMN_SIZE: (f64, f64) = (569.4, 355.9);
/// The extension of the column twin (after the plot's file name): an SVG drawing, embedded in a saved notebook
/// beside the plot's own SVG (`mc-nbfile`).
pub const COLUMN_EXTENSION: &str = "column.svg";
/// Every file written next to a plot's PNG, by extension (removed with it).
const SIBLINGS: [&str; 8] = ["png", "svg", "pdf", "json", "scene3d", "print.svg", "print.pdf", COLUMN_EXTENSION];

/// Epilog or prolog content without the primitives that cannot be drawn because a coordinate is not a number (an
/// undefined symbol in `point([x0, f(x0)])`): lists and `style(...)` wrappers are taken apart and each such
/// primitive is left out (collected in `dropped`), so the plot is still drawn; `None` when nothing is left of `t`.
/// Content that is not graphics at all is kept, so that it fails as before.
fn drawable<'h>(h: &'h Heap, t: T<'h>, stop: &dyn Fn() -> bool, dropped: &mut Vec<T<'h>>) -> Option<T<'h>> {
    let g = h.call(h.sym("graphics"), &[t]);
    match mc_graphics::model::read(h, g, stop) {
        Err(f) if f.tag == "not_numeric" => {}
        _ => return Some(t),
    }
    if let View::App { head, args } = h.view(t) {
        let name = match h.view(head) {
            View::Sym(s) => h.sym_name(s),
            _ => String::new(),
        };
        if name == names::LIST {
            let kept: Vec<T<'h>> = args.iter().filter_map(|&a| drawable(h, a, stop, dropped)).collect();
            return Some(h.call(h.sym(names::LIST), &kept));
        }
        if name == "style" && !args.is_empty() {
            let inner = drawable(h, args[0], stop, dropped)?;
            let mut xs = args.to_vec();
            xs[0] = inner;
            return Some(h.app(head, &xs));
        }
    }
    dropped.push(t);
    None
}

/// Build the plot's graphics term, render it to a fresh PNG file with the SVG and the vector PDF next to it (same
/// name: `export_data("f.pdf", plot)` copies the PDF), and give the PNG's image term (or a failure).
pub(crate) fn finish<'h>(cx: &mut NativeCx<'_, '_, 'h>, series: &[Series], look: &Look<'h>, extra: Extra<'h>) -> Res<Reply<'h>> {
    let h = cx.heap();
    // writing a file is an effect: in program order, never speculatively
    cx.effect()?;
    if !look.ignored.is_empty() {
        let who = if look.who.is_empty() { "plot" } else { look.who };
        let text = format!("options not used: {}", look.ignored.join(", "));
        cx.emit(h.call(h.sym("message"), &[h.sym_term(h.sym(who)), h.string(&text)]))?;
    }
    // `plot_legends: automatic`: the series' names
    let auto;
    let look = if look.legend.first().is_some_and(|l| l == AUTO_LEGEND) {
        let mut l = look.clone();
        l.legend = series.iter().map(|s| s.name.clone()).collect();
        auto = l;
        &auto
    } else {
        look
    };
    // closed numeric expressions in epilog and prolog coordinates as numbers (`point([sqrt(2), f(sqrt(2))])`)
    let numeric;
    let look = if look.graphics.iter().any(|(k, _)| k == "epilog" || k == "prolog") {
        let mut l = look.clone();
        let mut dropped = vec![];
        for (k, v) in l.graphics.iter_mut() {
            if k == "epilog" || k == "prolog" {
                let n = mc_graphics_kernel::numeric_content(cx, *v)?;
                let stop = cx.stop_flag().clone();
                *v = drawable(h, n, &|| stop.load(Ordering::Relaxed), &mut dropped).unwrap_or_else(|| cx.list(&[]));
            }
        }
        if !dropped.is_empty() {
            let who = if look.who.is_empty() { "plot" } else { look.who };
            let printed: Vec<String> = dropped.iter().map(|&d| mc_syntax::Printer::brief(h).expr(d)).collect();
            let text = format!("left out of the drawing (coordinates that are not numbers): {}", printed.join(", "));
            cx.emit(h.call(h.sym("message"), &[h.sym_term(h.sym(who)), h.string(&text)]))?;
        }
        numeric = l;
        &numeric
    } else {
        look
    };
    let g = figure::figure(h, series, look, &extra);
    // every stage of the drawing polls the stop flag; an interrupt seen there ends the evaluation with the
    // interrupt (`NativeCx::poll`), not with a picture or a failure value
    cx.poll()?;
    let stop = cx.stop_flag().clone();
    let lazy = files_on_demand();
    let rendered = mc_graphics::render_read(h, g, if lazy { &[] } else { &FORMATS }, &|| stop.load(Ordering::Relaxed));
    let (files, layout, mut model) = match rendered.and_then(|r| r.1.png_pixels(1.0).map(|_| r)) {
        Ok(r) => r,
        Err(f) => {
            cx.poll()?;
            return Ok(Reply::Done(f.term(h)));
        }
    };
    // a plot of the default size also gets print twins: the same figure laid out on a page of publication size
    // with the same text size; `export_data` to SVG and PDF copies those, a notebook's PDF export draws the column
    // twin
    let sized = look.size.is_some() || look.graphics.iter().any(|(k, _)| k == "image_size" || k == "aspect_ratio");
    let mut twins: Vec<(&str, Vec<u8>)> = vec![];
    let mut later = vec![PDF_LATER];
    if !sized && lazy {
        later.push(COLUMN_LATER_2D);
        later.extend(PRINT_LATER);
    } else if !sized {
        // the column twin now (a notebook's PDF export, in another process, reads it); the print twins later
        let screen = model.opts.image_size;
        model.opts.image_size = (Some(COLUMN_SIZE.0), Some(COLUMN_SIZE.1));
        if let Ok(mut made) = mc_graphics::render_model(&model, &[Format::Svg], &|| stop.load(Ordering::Relaxed)) {
            twins.push((COLUMN_EXTENSION, made.remove(0)));
        }
        model.opts.image_size = screen;
        later.extend(PRINT_LATER);
    }
    // an interrupt while the twins were drawn ends the evaluation
    cx.poll()?;
    let mut entries = entries(series, look, &layout);
    entries.extend(extra.entries);
    let json = sidecar::json(&layout, look.scale, &entries);
    cx.poll()?;
    // for the memo only, which keeps no text past its limit: a term surely longer is not printed (a density plot's
    // raster took longer to print than the whole plot to draw), and none is printed past the limit
    let text = memo_text(h, g, &stop);
    cx.poll()?;
    Ok(Reply::Done(match store_files(&files, &layout, json, None, &twins) {
        Ok((path, ready)) => {
            // remembered, so that show(...) and layouts can use the plot as a graphic
            if let Some(text) = text {
                mc_graphics::memo::remember(&path, text);
            }
            let model = std::sync::Arc::new(model);
            mc_graphics::memo::remember_shared(&path, model.clone());
            sidecar::remember(&path, look.scale, reaxis::marks(h, look), &entries);
            defer_files(&path, model, later, ready);
            image(h, &path)
        }
        Err(e) => failure(h, "io", &[h.string(&e)]),
    }))
}

/// Files of a picture made already (its texts), by extension, waiting to be written.
type Ready = Vec<(&'static str, Vec<u8>)>;

/// The picture's files: written now (`files` drawn, in [`FORMATS`] order), or, when they are written on demand
/// (`files` empty), only named; gives the PNG's path and the texts that wait with the picture ([`defer_files`]).
fn store_files(
    files: &[Vec<u8>],
    layout: &mc_graphics::Layout,
    json: String,
    scene: Option<&str>,
    twins: &[(&str, Vec<u8>)],
) -> Result<(String, Ready), String> {
    if !files.is_empty() {
        return write_files(files, &json, scene, twins).map(|p| (p, vec![]));
    }
    let path = reserve_path()?;
    let size = layout.png_pixels(1.0).map_err(|f| f.tag.to_string())?;
    remember_pixels(std::path::Path::new(&path), size);
    let mut ready = vec![("json", json.into_bytes())];
    if let Some(scene) = scene {
        ready.push(("scene3d", mc_graphics::view3d::sidecar_text(scene).into_bytes()));
    }
    Ok((path, ready))
}

/// Leave the picture's files that are not written yet to [`mc_graphics::deferred`]: `later` (drawn from `model`),
/// and, when the files are written on demand (`ready` holds the texts), the PNG and the SVG too.
fn defer_files(path: &str, model: std::sync::Arc<mc_graphics::model::Graphic>, mut later: Vec<mc_graphics::deferred::Later>, ready: Ready) {
    let png = std::path::Path::new(path);
    if ready.is_empty() {
        mc_graphics::deferred::defer(png, model, later);
    } else {
        later.splice(0..0, FORMATS_LATER);
        mc_graphics::deferred::defer_all(png, model, later, ready);
    }
}

/// A plot built as a graphics term `g` (2D or 3D) of its own: a message naming the options not used, then the
/// term rendered to a fresh PNG with SVG and PDF siblings and a data sidecar without series; the PNG's image
/// term (or a failure).
/// The most bytes of a graphic's text kept next to its picture.
const GRAPHIC_TEXT_LIMIT: usize = 1 << 28;

pub(crate) fn finish_graphic<'h>(cx: &mut NativeCx<'_, '_, 'h>, g: T<'h>, who: &str, ignored: &[String]) -> Res<Reply<'h>> {
    let h = cx.heap();
    cx.effect()?;
    if !ignored.is_empty() {
        let text = format!("options not used: {}", ignored.join(", "));
        cx.emit(h.call(h.sym("message"), &[h.sym_term(h.sym(who)), h.string(&text)]))?;
    }
    let stop = cx.stop_flag().clone();
    let lazy = files_on_demand();
    let rendered = mc_graphics::render_read(h, g, if lazy { &[] } else { &FORMATS }, &|| stop.load(Ordering::Relaxed));
    let (files, layout, mut model) = match rendered.and_then(|r| r.1.png_pixels(1.0).map(|_| r)) {
        Ok(r) => r,
        Err(f) => {
            cx.poll()?;
            return Ok(Reply::Done(f.term(h)));
        }
    };
    cx.poll()?;
    let json = shown_json(h, g, &layout);
    // a 3D graphic's term next to its picture: a front end turns it from there (mc_graphics::view3d); else the text
    // is for the memo only, which keeps none past its limit
    let three = mc_graphics::three::is_graphics3d(h, g);
    // (the text of a term with shared subterms grows with its tree: past the limit or a stop it is not kept)
    let text = if three {
        let printer = mc_syntax::Printer::new(h).with_limit(GRAPHIC_TEXT_LIMIT).with_stop(|| stop.load(Ordering::Relaxed));
        let text = printer.expr(g);
        (!printer.was_cut()).then_some(text)
    } else {
        memo_text(h, g, &stop)
    };
    cx.poll()?;
    let scene = if three { text.as_deref() } else { None };
    // a 3D picture of the default size also gets a column twin: the projection drawn on a page as wide as
    // a 2D plot's twin, its text and lines at their own sizes, so the PDF export draws it at the column's width with
    // its text in the proportion the window shows
    let mut twins: Vec<(&str, Vec<u8>)> = vec![];
    let mut later = vec![PDF_LATER];
    if three && !sized_3d(h, g) && lazy {
        later.push(COLUMN_LATER_3D);
    } else if three && !sized_3d(h, g) {
        let screen = model.opts.image_size;
        model.opts.image_size = (Some(COLUMN_SIZE.0), None);
        if let Ok(mut made) = mc_graphics::render_model(&model, &[Format::Svg], &|| stop.load(Ordering::Relaxed)) {
            twins.push((COLUMN_EXTENSION, made.remove(0)));
        }
        model.opts.image_size = screen;
        cx.poll()?;
    }
    Ok(Reply::Done(match store_files(&files, &layout, json, scene, &twins) {
        Ok((path, ready)) => {
            if let Some(text) = text {
                mc_graphics::memo::remember(&path, text);
            }
            let model = std::sync::Arc::new(model);
            mc_graphics::memo::remember_shared(&path, model.clone());
            defer_files(&path, model, later, ready);
            image(h, &path)
        }
        Err(e) => failure(h, "io", &[h.string(&e)]),
    }))
}

/// The printed graphics term `g` for the memo (`mc_graphics::memo::remember`), or `None` when it is longer than the
/// memo keeps: then it is not printed at all when that is sure beforehand ([`prints_longer_than`]), and never
/// printed past the limit.
fn memo_text<'h>(h: &'h Heap, g: T<'h>, stop: &std::sync::atomic::AtomicBool) -> Option<String> {
    let limit = mc_graphics::memo::TEXT_LIMIT;
    if prints_longer_than(h, g, limit) {
        return None;
    }
    let p = mc_syntax::Printer::new(h).with_limit(limit + 1).with_stop(|| stop.load(Ordering::Relaxed));
    let text = p.expr(g);
    (!p.was_cut() && text.len() <= limit).then_some(text)
}

/// Whether the printed text of `t` is surely longer than `limit` bytes: a leaf of a packed array prints at least
/// one character and a separator `, ` (a list of n leaves, with its brackets, at least 3n), any other node at least
/// one character. It stops as soon as that is known, so it visits at most `limit` nodes.
fn prints_longer_than<'h>(h: &'h Heap, t: T<'h>, limit: usize) -> bool {
    let mut at_least = 0usize;
    let mut stack = vec![t];
    while let Some(t) = stack.pop() {
        if let Some(p) = h.packed(t) {
            at_least += 3 * p.count();
        } else {
            at_least += 1;
            if let View::App { head, args } = h.view(t) {
                stack.push(head);
                stack.extend_from_slice(args);
            }
        }
        if at_least > limit {
            return true;
        }
    }
    false
}

/// Whether a `graphics3d` term gives its own size (`image_size`, `aspect_ratio`): its pictures keep that size, and no
/// column twin is made.
fn sized_3d<'h>(h: &'h Heap, g: T<'h>) -> bool {
    let View::App { args, .. } = h.view(g) else { return false };
    let Some(&o) = args.get(1) else { return false };
    mc_graphics::model::rules(h, o).is_ok_and(|r| r.iter().any(|(k, _)| k == "image_size" || k == "aspect_ratio"))
}

/// [`render_to_files`] for a value that is shown as a picture by a front end without its own layout of labels:
/// graphics, and `labeled(x, l)` / `legended(x, l)` around values that are not pictures (the value with its label
/// typeset beside it; the value itself stays as it is, for the plots that read it).
pub fn render_shown_to_files<'h>(h: &'h Heap, t: T<'h>, stop: &dyn Fn() -> bool) -> Option<(String, u32, u32)> {
    let t = if mc_graphics::is_graphics(h, t) { t } else { mc_graphics_kernel::compose::shown_layout(h, t)? };
    render_to_files(h, t, stop)
}

/// The data sidecar's entries of a plot: each series in data coordinates, a line split where it breaks.
fn entries(series: &[Series], look: &Look, layout: &mc_graphics::Layout) -> Vec<sidecar::Entry> {
    let sc = look.scale;
    let data = |(x, y): (f64, f64)| (sc.x.from(x), sc.y.from(y));
    let window = if look.data { (f64::NEG_INFINITY, f64::INFINITY) } else { layout.range[1] };
    let mut out = vec![];
    for (k, s) in series.iter().enumerate() {
        // the legend's text as a tooltip shows it (`$...$` math as plain characters)
        let name = look.legend.get(k).map(|l| mc_graphics::label::plain_text(l)).unwrap_or_else(|| s.name.clone());
        let color = look.color(k);
        let pieces = if look.is_joined(k) {
            // as drawn: a lone point between breaks is not part of the line
            figure::runs(&s.points, window).into_iter().filter(|r| r.len() > 1).collect()
        } else {
            vec![s.points.iter().filter_map(|&(x, y)| y.map(|y| (x, y))).collect()]
        };
        let kind = if look.is_joined(k) { sidecar::Kind::Line } else { sidecar::Kind::Points };
        for p in pieces {
            let points: Vec<(f64, f64)> = p.into_iter().map(data).filter(|p| p.0.is_finite() && p.1.is_finite()).collect();
            if !points.is_empty() {
                out.push(sidecar::Entry { name: name.clone(), color, kind, points });
            }
        }
    }
    out
}

/// A short name for an expression: its printed form, cut to 40 characters; a solution of a differential equation
/// (`interpolating_function("y", ...)`) by its name, so `y(t) /. sol` is called `y(t)`.
pub(crate) fn short_name<'h>(h: &'h Heap, t: T<'h>) -> String {
    let s = mc_syntax::Printer::new(h).expr(named_solutions(h, t, 0));
    if s.chars().count() <= 40 {
        s
    } else {
        s.chars().take(39).chain(std::iter::once('…')).collect()
    }
}

/// `t` with every `interpolating_function("name", ...)` replaced by the symbol `name`, and `interpolated(...)` by
/// `interpolation` (nesting at most 32 levels).
fn named_solutions<'h>(h: &'h Heap, t: T<'h>, depth: usize) -> T<'h> {
    let View::App { head, args } = h.view(t) else { return t };
    if depth > 32 || h.packed(t).is_some() {
        return t;
    }
    if let View::Sym(s) = h.view(head) {
        match (h.sym_name(s).as_str(), args.first().map(|&a| h.view(a))) {
            ("interpolating_function", Some(View::Str(name))) => return h.sym_term(h.sym(name)),
            ("interpolated", _) => return h.sym_term(h.sym("interpolation")),
            _ => {}
        }
    }
    let new_head = named_solutions(h, head, depth + 1);
    let new: Vec<T<'h>> = args.iter().map(|&a| named_solutions(h, a, depth + 1)).collect();
    if new_head == head && new.as_slice() == args {
        t
    } else {
        h.app(new_head, &new)
    }
}

/// Write rendered PNG and SVG bytes (in `FORMATS` order) and the data sidecar `json` as a fresh
/// `plot-<pid>-<n>.png` with its siblings (`.svg`, `.json`) in the temporary folder (the `.pdf` is drawn later,
/// [`mc_graphics::deferred`]); gives the PNG's path
/// with forward slashes (it prints without escapes on every system). For a 3D graphic also the scene sidecar (the
/// printed `graphics3d` term, `.scene3d`); `twins` are the print and column twins by extension (`print.svg`, ...).
fn write_files(files: &[Vec<u8>], json: &str, scene: Option<&str>, twins: &[(&str, Vec<u8>)]) -> Result<String, String> {
    let path = new_path()?;
    // the siblings first: once the PNG exists, so do they
    std::fs::write(path.with_extension("json"), json).map_err(|e| e.to_string())?;
    let sidecar = mc_graphics::view3d::Scene3d::sidecar_of(&path);
    if let Some(scene) = scene {
        let text = mc_graphics::view3d::sidecar_text(scene);
        std::fs::write(&sidecar, text).map_err(|e| e.to_string())?;
    } else {
        // a 3D scene left under this name by an earlier process with the same id and count must not make this
        // 2D plot look like a 3D one
        let _ = std::fs::remove_file(&sidecar);
    }
    // the twins, and no twin an earlier process left under this name (a plot of its own size has none; the PDF
    // and the print twins are drawn later)
    for ext in ["pdf", PRINT_EXTENSIONS[0], PRINT_EXTENSIONS[1], COLUMN_EXTENSION] {
        match twins.iter().find(|(e, _)| *e == ext) {
            Some((_, bytes)) => std::fs::write(path.with_extension(ext), bytes).map_err(|e| e.to_string())?,
            None => {
                let _ = std::fs::remove_file(path.with_extension(ext));
            }
        }
    }
    for (bytes, ext) in files.iter().zip(EXTENSIONS).rev() {
        std::fs::write(path.with_extension(ext), bytes).map_err(|e| e.to_string())?;
    }
    if let Some(png) = files.first() {
        remember_size(&path, png);
    }
    Ok(path.to_string_lossy().replace('\\', "/"))
}

/// A fresh `plot-<pid>-<n>.png` path in the temporary folder (the folder made, the path kept for the session's
/// cleanup).
fn new_path() -> Result<std::path::PathBuf, String> {
    static COUNT: AtomicU64 = AtomicU64::new(0);
    let dir = std::env::temp_dir().join("mathcas-plots");
    let path = dir.join(format!("plot-{}-{}.png", std::process::id(), COUNT.fetch_add(1, Ordering::Relaxed)));
    std::fs::create_dir_all(&dir).map_err(|e| e.to_string())?;
    prune_stale();
    if LIVE_SESSIONS.load(Ordering::SeqCst) > 0 {
        SESSION_FILES.lock().unwrap_or_else(|e| e.into_inner()).push(path.clone());
    }
    Ok(path)
}

/// [`new_path`] for a picture whose files are written on demand: every file an earlier process left under the
/// name is removed (a reader must never see an old file), and nothing is written; gives the PNG's path with forward
/// slashes.
fn reserve_path() -> Result<String, String> {
    let path = new_path()?;
    for ext in SIBLINGS {
        let _ = std::fs::remove_file(path.with_extension(ext));
    }
    Ok(path.to_string_lossy().replace('\\', "/"))
}

/// The PNG paths this process wrote (their siblings share the name): removed when the last [`SessionGuard`] drops.
static SESSION_FILES: std::sync::Mutex<Vec<std::path::PathBuf>> = std::sync::Mutex::new(Vec::new());
/// The number of live [`SessionGuard`]s.
static LIVE_SESSIONS: std::sync::atomic::AtomicUsize = std::sync::atomic::AtomicUsize::new(0);

/// Once per process: plot files left by sessions long gone (crashed or killed ones; a normal end removes its own
/// files) are removed, so the folder does not grow forever (R23-P1). At most once an hour for all processes: a
/// marker file's age says when the folder was last swept.
fn prune_stale() {
    static SWEEP: std::sync::Once = std::sync::Once::new();
    SWEEP.call_once(|| {
        let dir = std::env::temp_dir().join("mathcas-plots");
        let marker = dir.join(".swept");
        let recent = std::fs::metadata(&marker)
            .and_then(|m| m.modified())
            .ok()
            .and_then(|t| std::time::SystemTime::now().duration_since(t).ok())
            .is_some_and(|d| d < std::time::Duration::from_secs(3600));
        if !recent && std::fs::create_dir_all(&dir).is_ok() && std::fs::write(&marker, b"").is_ok() {
            std::thread::spawn(move || sweep(&dir, std::time::Duration::from_secs(STALE_HOURS * 3600)));
        }
    });
}

/// A session of the engine: while any exists, plot files are kept; when the last one drops, every plot file this
/// process wrote is removed (R23-P1). Creating the first one also prunes stale files of dead processes.
pub struct SessionGuard(());

/// Begin a session (hold the guard as long as the session lives).
pub fn session_guard() -> SessionGuard {
    if LIVE_SESSIONS.fetch_add(1, Ordering::SeqCst) == 0 {
        prune_stale();
    }
    SessionGuard(())
}

impl Drop for SessionGuard {
    fn drop(&mut self) {
        if LIVE_SESSIONS.fetch_sub(1, Ordering::SeqCst) == 1 {
            remove_session_files();
        }
    }
}

/// Remove the plot files (all formats and sidecars) this process wrote.
fn remove_session_files() {
    let paths = std::mem::take(&mut *SESSION_FILES.lock().unwrap_or_else(|e| e.into_inner()));
    for p in paths {
        mc_graphics::deferred::forget(&p);
        for ext in SIBLINGS {
            let _ = std::fs::remove_file(p.with_extension(ext));
        }
    }
}

/// Plot files older than this are removed by [`sweep`].
const STALE_HOURS: u64 = 24;

/// Remove the plot files (`plot-*.png` and their `.svg`, `.pdf`, `.json`, `.scene3d` siblings) in `dir` last written longer
/// than `age` ago.
pub(crate) fn sweep(dir: &std::path::Path, age: std::time::Duration) {
    let Ok(entries) = std::fs::read_dir(dir) else { return };
    let now = std::time::SystemTime::now();
    for e in entries.flatten() {
        let name = e.file_name();
        let name = name.to_string_lossy();
        let ours = name.starts_with("plot-") && [".png", ".svg", ".pdf", ".json", ".scene3d"].iter().any(|x| name.ends_with(x));
        if !ours {
            continue;
        }
        let old = e.metadata().and_then(|m| m.modified()).ok().and_then(|t| now.duration_since(t).ok()).is_some_and(|d| d > age);
        if old {
            let _ = std::fs::remove_file(e.path());
        }
    }
}

/// A `graphics(...)` value as files to show: rendered like a plot (PNG with SVG and, drawn when first read, PDF
/// siblings); gives the PNG's
/// path and pixel size. `None` when `t` is not a graphics term or cannot be rendered (symbolic coordinates: it is
/// shown as a term).
pub fn render_to_files<'h>(h: &'h Heap, t: T<'h>, stop: &dyn Fn() -> bool) -> Option<(String, u32, u32)> {
    // a graph is shown as its picture
    let t = if graphs::is_graph(h, t) { graphs::graph_picture(h, t, stop)? } else { t };
    if !mc_graphics::is_graphics(h, t) {
        return None;
    }
    let lazy = files_on_demand();
    let (files, layout, model) = mc_graphics::render_read(h, t, if lazy { &[] } else { &FORMATS }, stop).ok()?;
    layout.png_pixels(1.0).ok()?;
    let scene = mc_graphics::three::is_graphics3d(h, t).then(|| mc_syntax::Printer::new(h).expr(t));
    let (path, ready) = store_files(&files, &layout, shown_json(h, t, &layout), scene.as_deref(), &[]).ok()?;
    defer_files(&path, std::sync::Arc::new(model), vec![PDF_LATER], ready);
    let (w, ht) = png_size(std::path::Path::new(&path))?;
    Some((path, w, ht))
}

/// The data sidecar of a graphic `g` drawn as `layout`: the series of the plots it combines ([`sidecar::combined`]),
/// on the first one's axes; none for other graphics.
fn shown_json<'h>(h: &'h Heap, g: T<'h>, layout: &mc_graphics::Layout) -> String {
    match sidecar::combined(h, g) {
        Some((scale, entries)) => sidecar::json(layout, scale, &entries),
        None => sidecar::json(layout, Scale::default(), &[]),
    }
}

/// `plot(f, [x, a, b])` and its log-scale forms.
struct Plot {
    name: &'static str,
    scale: Scale,
}

impl Native for Plot {
    fn call<'h>(&self, cx: &mut NativeCx<'_, '_, 'h>, _t: T<'h>, args: &[T<'h>]) -> Res<Reply<'h>> {
        let h = cx.heap();
        let name = self.name;
        let base = Look {
            scale: self.scale,
            joined: true,
            ..Look::default()
        };
        let (f, spec, look) = match args {
            [f, spec] => (f, spec, base),
            [f, spec, o] => match plot_options(cx, *o, base, CURVE_OPTIONS, name) {
                Some(look) => (f, spec, look),
                None => return Ok(bad(h, name, 3)),
            },
            _ => return Ok(Reply::Decline),
        };
        let scale = look.scale;
        let Some(&[xv, a, b]) = cx.as_list(*spec) else {
            return Ok(bad(h, name, 2));
        };
        let View::Sym(x) = h.view(xv) else {
            return Ok(bad(h, name, 2));
        };
        // the ends may be quantities: their unit labels the x axis
        let ra = values::read(cx, a)?;
        let rb = values::read_in(cx, b, ra.unit_term)?;
        let (Some(a), Some(b)) = (ra.v, rb.v) else {
            return Ok(bad(h, name, 2));
        };
        let mut look = look;
        unit_labels(&mut look, [ra.unit, None]);
        // the sampled interval, on the x axis (logarithms on a log axis)
        let (Some(ua), Some(ub)) = (scale.x.to(a), scale.x.to(b)) else {
            return Ok(bad(h, name, 2));
        };
        if ua >= ub {
            return Ok(bad(h, name, 2));
        }
        let fs: Vec<T<'h>> = match cx.as_list(*f) {
            Some(fs) if !fs.is_empty() => fs.to_vec(),
            Some(_) => return Ok(bad(h, name, 1)),
            None => vec![*f],
        };
        // legended(f, l), labeled(f, l), callout(f, l), style(f, ...): legend entries, labels and styles
        let (fs, wraps) = unwrap_all(h, &fs);
        wraps.apply(cx, &mut look);
        // quantities: their magnitudes, the unit (of the first) on the y axis
        let mut unit = None;
        let mut fs = fs;
        for f in fs.iter_mut() {
            if let Some((n, &[m, u])) = values::call_of(h, *f) {
                if n == "quantity" {
                    *f = m;
                    unit.get_or_insert_with(|| values::unit_text(cx, u));
                }
            }
        }
        unit_labels(&mut look, [None, unit]);
        let look = look;
        let mut series = Vec::with_capacity(fs.len());
        for f in fs {
            let mut s = sample(cx, f, x, ua, ub, scale)?;
            s.name = short_name(h, f);
            series.push(s);
        }
        if let Some(Filling::Between(i, j)) = look.filling {
            if i.max(j) >= series.len() || i == j {
                return Ok(bad(h, name, 3));
            }
        }
        finish(cx, &series, &look, Extra::default())
    }
}

/// The curve of `f` in `x` on [a, b], sampled adaptively: `INITIAL` even points, then each interval is halved
/// while its midpoint lies more than `TOLERANCE` (as a fraction of the visible y range, about half a pixel) off the
/// chord, or while the value is a number at one end and not at the other (to find where it stops), up to `DEPTH`
/// halvings and `BUDGET` evaluations in all. `None` where the value is not a finite real.
/// The interval [a, b] and the points are on the axes (logarithms on log axes), so refinement adapts to the curve as
/// it is drawn.
fn sample<'h>(
    cx: &mut NativeCx<'_, '_, 'h>,
    f: T<'h>,
    x: Sym,
    a: f64,
    b: f64,
    scale: Scale,
) -> Res<Series> {
    let fun = crate::held::compile(cx, f, &[Var::scalar(x)], &Options::default())?;
    let mut s = Sampler {
        fun,
        evals: 0,
        scale,
        window: (f64::NEG_INFINITY, f64::INFINITY),
    };
    let mut grid = Vec::with_capacity(INITIAL + 2);
    for k in 0..INITIAL {
        let xk = a + (b - a) * k as f64 / (INITIAL - 1) as f64;
        grid.push((xk, s.at(cx, xk)?));
    }
    // an end without a value (log(0) at a curve that starts at 0): the curve is tried just inside it, a millionth of
    // a step in, so a steep rise or fall at the end is drawn as far as it goes
    let nudge = (b - a) / (INITIAL - 1) as f64 * 1e-6;
    if grid[0].1.is_none() {
        let p = (a + nudge, s.at(cx, a + nudge)?);
        if p.1.is_some() && p.0 > a {
            grid.insert(1, p);
        }
    }
    if grid[grid.len() - 1].1.is_none() {
        let p = (b - nudge, s.at(cx, b - nudge)?);
        if p.1.is_some() && p.0 < b {
            grid.insert(grid.len() - 1, p);
        }
    }
    // the visible y range of the coarse curve sets the tolerance
    let (lo, hi) = figure::robust(grid.iter().filter_map(|p| p.1).collect());
    let span = if hi > lo { hi - lo } else { 1.0 };
    // steep stretches are resolved only where they can be seen: within the coarse range widened by its size
    if hi >= lo {
        s.window = (lo - span, hi + span);
    }
    let mut pts = vec![grid[0]];
    for w in grid.windows(2) {
        // the point just inside an end without a value is as close as the curve gets to that end
        let nudged = (w[0].1.is_none() && w[0].0 == a && w[1].0 - w[0].0 <= nudge * 1.5)
            || (w[1].1.is_none() && w[1].0 == b && w[1].0 - w[0].0 <= nudge * 1.5);
        if nudged {
            pts.push(w[1]);
            continue;
        }
        s.refine(cx, w[0], w[1], span, DEPTH, &mut pts)?;
    }
    Ok(Series { points: pts, name: String::new(), bars: vec![] })
}

/// Even points before refinement.
const INITIAL: usize = 64;
/// Halvings of an initial interval at most.
const DEPTH: u32 = 10;
/// Evaluations per curve at most.
const BUDGET: u64 = 20_000;
/// Further halvings of a step that is still large after `DEPTH` (a continuous curve crossing a signed-log axis's
/// linear band is that steep; a jump stays a step down to the last bit of x).
const BRIDGE: u32 = 60;
/// Deviation from the chord, as a fraction of the visible y range, that asks for a halving.
const TOLERANCE: f64 = 0.0015;
/// A step between neighbouring samples, as a fraction of the visible y range, that asks for a halving (up to
/// `DEPTH` halvings).
const STEP: f64 = 0.05;
/// A step between neighbouring samples after every halving, as a fraction of the visible y range, that is taken for
/// a jump (the curve is not drawn across it).
const JUMP: f64 = 0.05;

struct Sampler<'h> {
    fun: Box<dyn NumFn<'h, f64> + 'h>,
    evals: u64,
    scale: Scale,
    /// the y values (on the axis) where steps are resolved; a step wholly above or below is drawn as it is
    window: (f64, f64),
}

impl<'h> Sampler<'h> {
    /// The curve at `u` on the x axis: the value on the y axis, `None` where there is none.
    fn at(&mut self, cx: &mut NativeCx<'_, '_, 'h>, u: f64) -> Res<Option<f64>> {
        self.evals += 1;
        if self.evals.is_multiple_of(64) {
            cx.tick(1)?;
        }
        let x = self.scale.x.from(u);
        let mut out = [0.0];
        let ok = self.fun.eval(cx, &[x], &mut out)?;
        Ok(if ok && out[0].is_finite() {
            self.scale.y.to(out[0])
        } else {
            None
        })
    }

    /// Push the points of (p, q], refined; `p` is already pushed. Recursion depth is at most `DEPTH`.
    fn refine(
        &mut self,
        cx: &mut NativeCx<'_, '_, 'h>,
        p: (f64, Option<f64>),
        q: (f64, Option<f64>),
        span: f64,
        depth: u32,
        out: &mut Vec<(f64, Option<f64>)>,
    ) -> Res<()> {
        if depth > 0 && self.evals < BUDGET {
            let xm = 0.5 * (p.0 + q.0);
            let m = (xm, self.at(cx, xm)?);
            let split = match (p.1, m.1, q.1) {
                // off the chord, or a step still large on the axis as drawn (steep ends and spikes on log axes)
                (Some(a), Some(c), Some(b)) => {
                    (c - 0.5 * (a + b)).abs() > TOLERANCE * span
                        || ((c - a).abs().max((b - c).abs()) > STEP * span && !(self.out_of_sight(a, c) && self.out_of_sight(c, b)))
                }
                (None, None, None) => false,
                _ => true,
            };
            if split {
                self.refine(cx, p, m, span, depth - 1, out)?;
                return self.refine(cx, m, q, span, depth - 1, out);
            }
            out.push(m);
        } else if let (0, Some(a), Some(b)) = (depth, p.1, q.1) {
            // halved as far as allowed and still a step: a steep but continuous stretch (a zero crossing on a
            // signed-log axis) is bisected on until its steps are small; what stays a step is a jump, where the line
            // breaks
            if (b - a).abs() > JUMP * span && !self.out_of_sight(a, b) {
                let mut inner = vec![];
                if self.bridge(cx, p, q, span, BRIDGE, &mut inner)? {
                    out.extend(inner);
                } else {
                    out.push((0.5 * (p.0 + q.0), None));
                }
            }
        }
        out.push(q);
        Ok(())
    }

    /// Whether a step from `a` to `b` lies wholly above or wholly below the window.
    fn out_of_sight(&self, a: f64, b: f64) -> bool {
        (a > self.window.1 && b > self.window.1) || (a < self.window.0 && b < self.window.0)
    }

    /// Bisect the step from `p` to `q` (both with values) until every step is at most `JUMP` of `span`, pushing the
    /// points between them; `false` (and the points pushed are to be dropped) when a step stays large after `depth`
    /// more halvings, at a point without a value, or past the evaluation budget: a real discontinuity.
    fn bridge(
        &mut self,
        cx: &mut NativeCx<'_, '_, 'h>,
        p: (f64, Option<f64>),
        q: (f64, Option<f64>),
        span: f64,
        depth: u32,
        out: &mut Vec<(f64, Option<f64>)>,
    ) -> Res<bool> {
        let (Some(a), Some(b)) = (p.1, q.1) else { return Ok(false) };
        if (b - a).abs() <= JUMP * span || self.out_of_sight(a, b) {
            return Ok(true);
        }
        // a sign change on a signed-log axis: once both ends are within the threshold's level, the step across 0
        // is the axis's own gap (values far below the threshold stay near it), not a jump of the curve
        if let figure::Axis::SignedLog(c) = self.scale.y {
            let level = self.scale.y.to(c).unwrap_or(1.0) * (1.0 + 1e-9);
            if a * b <= 0.0 && a.abs().max(b.abs()) <= level {
                return Ok(true);
            }
        }
        let xm = 0.5 * (p.0 + q.0);
        if depth == 0 || self.evals >= 2 * BUDGET || xm <= p.0 || xm >= q.0 {
            return Ok(false);
        }
        let m = (xm, self.at(cx, xm)?);
        if m.1.is_none() || !self.bridge(cx, p, m, span, depth - 1, out)? {
            return Ok(false);
        }
        out.push(m);
        self.bridge(cx, m, q, span, depth - 1, out)
    }
}

/// `list_plot(data)`, `list_plot(data, joined: true)`, `list_line_plot(data)` and the log-scale forms; `data` may be
/// several data sets.
struct ListPlot {
    name: &'static str,
    scale: Scale,
}

/// The options of curves: scales, dash patterns, filling.
const CURVE_OPTIONS: &[&str] = &["x_scale", "y_scale", "line_style", "filling"];
/// The options of list plots: those of curves and `joined`.
const LIST_OPTIONS: &[&str] = &["x_scale", "y_scale", "line_style", "filling", "joined"];

/// The data sets of list plot data: several when it is a list of lists none of which is a pair of numbers'
/// shape (`[[1, 2, 3], [4, 5, 6]]`, `[[[0, 1], [1, 2]], [[0, 2], [1, 3]]]`), else one.
pub(crate) fn data_sets<'h>(cx: &NativeCx<'_, '_, 'h>, data: T<'h>) -> Option<Vec<T<'h>>> {
    let h = cx.heap();
    let items = cx.as_list(data)?;
    let several = !items.is_empty()
        && items.iter().all(|&it| cx.as_list(it).is_some())
        && items.iter().any(|&it| {
            let inner = cx.as_list(it).unwrap_or(&[]);
            inner.len() != 2 || inner.iter().any(|&e| cx.as_list(e).is_some())
        });
    let _ = h;
    Some(if several { items.to_vec() } else { vec![data] })
}

/// The option `data_range: [a, b]` of a list plot applied: each set of numbers (the data, or each of a list of
/// data sets) becomes the points `[a + (i - 1) (b - a)/(n - 1), y_i]`, and the option is removed. `None` when the
/// options hold no such range.
fn with_data_range<'h>(cx: &mut NativeCx<'_, '_, 'h>, d: T<'h>, o: T<'h>) -> Res<Option<(T<'h>, Option<T<'h>>)>> {
    let h = cx.heap();
    let num = |t: T<'h>| mc_graphics::num::number(h, t);
    let View::App { head, args: rs } = h.view(o) else { return Ok(None) };
    if head != h.sym_term(h.sym("options")) {
        return Ok(None);
    }
    let is_range = |r: T<'h>| match h.view(r) {
        View::App { args: &[k, v], .. } => matches!(h.view(k), View::Sym(s) if h.sym_name(s) == "data_range") && cx.as_list(v).is_some_and(|l| l.len() == 2),
        _ => false,
    };
    let Some(&r) = rs.iter().find(|&&r| is_range(r)) else { return Ok(None) };
    let View::App { args: &[_, v], .. } = h.view(r) else { return Ok(None) };
    // the ends as numbers (`2 pi`)
    let v = mc_graphics_kernel::numeric_content(cx, v)?;
    let (a, b) = match cx.as_list(v) {
        Some(&[a, b]) if num(a).is_some() && num(b).is_some() => (num(a).unwrap_or(0.0), num(b).unwrap_or(1.0)),
        _ => return Ok(None),
    };
    let numbers = |t: T<'h>| -> Option<Vec<f64>> { cx.as_list(t).filter(|l| !l.is_empty())?.iter().map(|&e| num(e)).collect() };
    let spread = |ys: &[f64]| -> T<'h> {
        let n = ys.len();
        let flat: Vec<f64> = ys.iter().enumerate().flat_map(|(i, &y)| [if n > 1 { a + (b - a) * i as f64 / (n - 1) as f64 } else { a }, y]).collect();
        h.real_array(&[n, 2], &flat)
    };
    let data = match numbers(d) {
        Some(ys) => spread(&ys),
        None => match cx.as_list(d).map(|l| l.to_vec()) {
            Some(sets) if sets.iter().any(|&s| numbers(s).is_some()) => {
                let out: Vec<T<'h>> = sets.iter().map(|&s| numbers(s).map_or(s, |ys| spread(&ys))).collect();
                cx.list(&out)
            }
            _ => return Ok(None),
        },
    };
    let rest: Vec<T<'h>> = rs.iter().copied().filter(|&x| x != r).collect();
    Ok(Some((data, (!rest.is_empty()).then(|| h.call(h.sym("options"), &rest)))))
}

/// A list of data sets some of which are symbols (undefined names): the others, the symbols named in a message.
/// Only when every other item is a list of data (not a pair of numbers, which would be a point); otherwise the data
/// as it is.
pub(crate) fn symbol_sets_left_out<'h>(cx: &mut NativeCx<'_, '_, 'h>, who: &str, data: T<'h>) -> Res<T<'h>> {
    let h = cx.heap();
    let Some(items) = cx.as_list(data).map(|l| l.to_vec()) else { return Ok(data) };
    let is_sym = |t: T<'h>| matches!(h.view(t), View::Sym(_));
    let set_like = |t: T<'h>| cx.as_list(t).is_some_and(|l| l.len() != 2 || l.iter().any(|&e| cx.as_list(e).is_some()));
    if items.len() < 2 || !items.iter().any(|&e| is_sym(e)) || !items.iter().all(|&e| is_sym(e) || set_like(e)) {
        return Ok(data);
    }
    Ok(match without_symbols(cx, who, &items)? {
        Some(kept) if kept.len() == 1 => kept[0],
        Some(kept) => cx.list(&kept),
        None => data,
    })
}

/// Data without labels: `data -> labels` is the data, an association its values, an item `v -> label` the value
/// v (in lists and in lists of data sets).
pub(crate) fn unlabelled<'h>(cx: &mut NativeCx<'_, '_, 'h>, data: T<'h>) -> Res<T<'h>> {
    let h = cx.heap();
    let head_is = |t: T<'h>, n: &str| matches!(h.view(t), View::App { head, .. } if matches!(h.view(head), View::Sym(s) if h.sym_name(s) == n));
    let mut d = data;
    if head_is(d, names::RULE) {
        if let View::App { args: &[l, _], .. } = h.view(d) {
            d = l;
        }
    }
    if head_is(d, "assoc") {
        d = cx.eval(h.call(h.sym("values"), &[d]))?;
    }
    let Some(items) = cx.as_list(d) else { return Ok(d) };
    if !items.iter().any(|&e| head_is(e, names::RULE) || head_is(e, "assoc") || cx.as_list(e).is_some_and(|l| l.iter().any(|&x| head_is(x, names::RULE)))) {
        return Ok(d);
    }
    let items = items.to_vec();
    let mut out = Vec::with_capacity(items.len());
    for e in items {
        out.push(if head_is(e, names::RULE) {
            match h.view(e) {
                View::App { args: &[l, _], .. } => l,
                _ => e,
            }
        } else if cx.as_list(e).is_some() || head_is(e, "assoc") {
            unlabelled(cx, e)?
        } else {
            e
        });
    }
    Ok(cx.list(&out))
}

/// Points on the axes; `None` where there is no value.
type Points = Vec<(f64, Option<f64>)>;

/// One data set read: its points, error bars (from `around` values and intervals) and the units of its
/// quantities.
pub(crate) struct DataSet {
    pub(crate) points: Points,
    pub(crate) bars: Vec<figure::Bar>,
    /// the unit of the x and of the y values, when they are quantities
    pub(crate) units: [Option<String>; 2],
}

/// The points of one data set: `[y1, y2, ...]` (at x = 1, 2, ...) or `[[x1, y1], ...]`, on the axes of `sc` (a point
/// whose x has no place on a log axis is left out; `None` for data of another shape). Values may also be quantities (their magnitudes),
/// `around(v, e)` (v, with an error bar) or `interval([a, b])` (the middle, with a bar over the interval).
pub(crate) fn data_set<'h>(cx: &mut NativeCx<'_, '_, 'h>, data: T<'h>, sc: Scale) -> Res<Option<DataSet>> {
    let h = cx.heap();
    let mut units: [Option<String>; 2] = [None, None];
    let mut unit_terms: [Option<T<'h>>; 2] = [None, None];
    let Some(items) = cx.as_list(data) else { return Ok(None) };
    let mut pts = Vec::with_capacity(items.len());
    let mut bars = vec![];
    let to_axis = |ax: Axis, b: Option<(f64, f64)>| b.and_then(|(lo, hi)| Some((ax.to(lo)?, ax.to(hi)?)));
    for (i, &it) in items.iter().enumerate() {
        if i % 4096 == 0 {
            cx.tick(1)?;
        }
        let (px, py) = match cx.as_list(it) {
            Some(&[px, py]) => {
                if mc_graphics::num::number(h, px).is_some() && mc_graphics::num::number(h, py).is_some() {
                    (values::Reading { v: real(cx, px)?, ..Default::default() }, values::Reading { v: real(cx, py)?, ..Default::default() })
                } else {
                    (values::read_in(cx, px, unit_terms[0])?, values::read_in(cx, py, unit_terms[1])?)
                }
            }
            Some(_) => return Ok(None),
            None => (values::Reading { v: Some(i as f64 + 1.0), ..Default::default() }, values::read_in(cx, it, unit_terms[1])?),
        };
        // the first quantity's unit is the axis's: later ones are converted to it
        for (k, r) in [&px, &py].into_iter().enumerate() {
            if units[k].is_none() {
                units[k].clone_from(&r.unit);
                unit_terms[k] = r.unit_term;
            }
        }
        match px.v {
            Some(x) => {
                if let Some(u) = sc.x.to(x) {
                    let y = py.v.and_then(|y| sc.y.to(y));
                    if let Some(yu) = y {
                        let (bx, by) = (to_axis(sc.x, px.bar), to_axis(sc.y, py.bar));
                        if bx.is_some() || by.is_some() {
                            bars.push(figure::Bar { at: (u, yu), x: bx, y: by });
                        }
                    }
                    pts.push((u, y));
                }
            }
            None => return Ok(None),
        }
    }
    Ok(Some(DataSet { points: pts, bars, units }))
}

impl Native for ListPlot {
    fn call<'h>(&self, cx: &mut NativeCx<'_, '_, 'h>, _t: T<'h>, args: &[T<'h>]) -> Res<Reply<'h>> {
        let h = cx.heap();
        let name = self.name;
        let base = Look {
            scale: self.scale,
            joined: name == "list_line_plot",
            data: true,
            ..Look::default()
        };
        let allowed = if name == "list_line_plot" { CURVE_OPTIONS } else { LIST_OPTIONS };
        // data_range: [a, b]: the values of each set of numbers spread evenly from a to b
        let ranged;
        let args = match args {
            [d, o] => match with_data_range(cx, *d, *o)? {
                Some((d, Some(o))) => {
                    ranged = [d, o];
                    &ranged[..]
                }
                Some((d, None)) => {
                    ranged = [d, d];
                    &ranged[..1]
                }
                None => args,
            },
            _ => args,
        };
        let (data, look) = match args {
            [d] => (*d, base),
            [d, o] => match plot_options(cx, *o, base, allowed, name) {
                Some(look) => (*d, look),
                None => return Ok(bad(h, name, 2)),
            },
            _ => return Ok(Reply::Decline),
        };
        // legended(set, l), labeled(set, l), callout(set, l), style(set, ...) around whole data sets
        let mut look = look;
        let set_wrapper = |e: T<'h>| matches!(values::call_of(h, e), Some((n, a)) if matches!(n.as_str(), "legended" | "labeled" | "callout" | "style" | "highlighted") && a.first().is_some_and(|&d| cx.as_list(d).is_some() || values::call_of(h, d).is_some_and(|(n, _)| n == "assoc" || n == "dataset")));
        let data = if set_wrapper(data) {
            let (v, w) = unwrap_all(h, &[data]);
            w.apply(cx, &mut look);
            v[0]
        } else {
            match cx.as_list(data) {
                Some(items) if items.iter().any(|&e| set_wrapper(e)) => {
                    let (v, w) = unwrap_all(h, items);
                    w.apply(cx, &mut look);
                    cx.list(&v)
                }
                _ => data,
            }
        };
        // callout(v, label) in one data set: the point with its label beside it
        let mut point_labels: Vec<(usize, T<'h>)> = vec![];
        let data = match cx.as_list(data) {
            Some(items) if items.iter().any(|&e| callout(h, e).is_some()) => {
                let items = items.to_vec();
                let mut out = Vec::with_capacity(items.len());
                for (i, e) in items.into_iter().enumerate() {
                    match callout(h, e) {
                        Some((v, l)) => {
                            point_labels.push((i, l));
                            out.push(v);
                        }
                        None => out.push(e),
                    }
                }
                cx.list(&out)
            }
            _ => data,
        };
        // weighted data: its values, in order (the weights are not drawn)
        let data = match mc_graphics::model::head_name(h, data) {
            Some((n, &[x, _])) if n == "weighted_data" && cx.as_list(x).is_some() => x,
            _ => data,
        };
        // a dataset's columns, an association's values (their keys name the data sets)
        let data = match values::tabular(cx, data)? {
            Some(tb) => {
                tabular_labels(&mut look, &tb);
                tb.data
            }
            None => data,
        };
        let data = unlabelled(cx, data)?;
        // points with uncertainty `vector_around(centre, ...)`: their centres
        let data = match cx.as_list(data) {
            Some(items) if items.iter().any(|&e| matches!(values::call_of(h, e), Some((n, a)) if n == "vector_around" && !a.is_empty())) => {
                let out: Vec<T<'h>> = items
                    .iter()
                    .map(|&e| match values::call_of(h, e) {
                        Some((n, a)) if n == "vector_around" && !a.is_empty() => a[0],
                        _ => e,
                    })
                    .collect();
                cx.list(&out)
            }
            _ => data,
        };
        let data = values::spread_quantities(cx, data, 0);
        let data = symbol_sets_left_out(cx, name, data)?;
        let Some(sets) = data_sets(cx, data) else {
            return Ok(bad(h, name, 1));
        };
        let many = sets.len() > 1;
        let mut units: [Option<String>; 2] = [None, None];
        let mut series = Vec::with_capacity(sets.len());
        for (k, set) in sets.into_iter().enumerate() {
            let Some(ds) = data_set(cx, set, look.scale)? else {
                return Ok(bad(h, name, 1));
            };
            for (slot, u) in units.iter_mut().zip(ds.units) {
                if slot.is_none() {
                    *slot = u;
                }
            }
            let name = if many { format!("data {}", k + 1) } else { "data".into() };
            series.push(Series { points: ds.points, name, bars: ds.bars });
        }
        if series.iter().all(|s| s.points.iter().all(|p| p.1.is_none())) {
            return Ok(bad(h, name, 1));
        }
        if let Some(Filling::Between(i, j)) = look.filling {
            if i.max(j) >= series.len() || i == j {
                return Ok(bad(h, name, 2));
            }
        }
        unit_labels(&mut look, units);
        let mut extra = Extra::default();
        if let (Some(s), false) = (series.first(), point_labels.is_empty()) {
            for (i, l) in point_labels {
                if let Some(&(x, Some(y))) = s.points.get(i) {
                    // above right of the point
                    let t = h.call(h.sym("text"), &[l, h.reals(&[x, y]), h.reals(&[-1.3, -1.6])]);
                    extra.under.push(t);
                }
            }
        }
        finish(cx, &series, &look, extra)
    }
}

/// The names a dataset or an association gives: legend entries for its data sets and axis labels from its columns
/// (unless the plot's options give them).
pub(crate) fn tabular_labels(look: &mut Look<'_>, tb: &values::Tabular<'_>) {
    if look.legend.is_empty() && tb.names.len() > 1 {
        look.legend = tb.names.clone();
    }
    if look.x_label.is_none() {
        look.x_label.clone_from(&tb.x_name);
    }
    if look.y_label.is_none() {
        look.y_label.clone_from(&tb.y_name);
    }
}

/// The units of quantities as axis labels, where the options give none.
pub(crate) fn unit_labels(look: &mut Look<'_>, [ux, uy]: [Option<String>; 2]) {
    if look.x_label.is_none() {
        look.x_label = ux;
    }
    if look.y_label.is_none() {
        look.y_label = uy;
    }
}

/// What wrappers around the curves or data sets of a plot give, one entry per curve: a legend entry
/// (`legended(f, l)`), a label at its end (`labeled(f, l)`, `callout(f, l)`, `callout(f)`: the expression itself) and
/// styles (`style(f, s1, ...)`).
#[derive(Default)]
pub(crate) struct Wraps<'h> {
    legends: Vec<Option<T<'h>>>,
    labels: Vec<Option<T<'h>>>,
    styles: Vec<Option<T<'h>>>,
}

/// The curves without their wrappers, and what the wrappers give.
pub(crate) fn unwrap_all<'h>(h: &'h Heap, items: &[T<'h>]) -> (Vec<T<'h>>, Wraps<'h>) {
    let mut w = Wraps::default();
    let mut out = Vec::with_capacity(items.len());
    for &t in items {
        let (mut t, mut legend, mut label, mut styles) = (t, None, None, vec![]);
        // nested wrappers, outermost first (a few levels)
        for _ in 0..8 {
            let Some((n, args)) = values::call_of(h, t) else { break };
            match (n.as_str(), args) {
                ("legended", &[f, l, ..]) => {
                    legend.get_or_insert(l);
                    t = f;
                }
                ("labeled" | "callout", &[f, l, ..]) => {
                    label.get_or_insert(l);
                    t = f;
                }
                ("callout", &[f]) => {
                    label.get_or_insert(f);
                    t = f;
                }
                ("style", &[f, ref s @ ..]) if !s.is_empty() => {
                    for &d in s {
                        match values::call_of(h, d) {
                            // `highlighted(f)` is `style(f, background -> c)`: a highlighted curve, drawn thicker
                            Some((n, &[k, _])) if n == names::RULE => {
                                if matches!(h.view(k), View::Sym(b) if h.sym_name(b) == "background") {
                                    styles.push(h.sym_term(h.sym("thick")));
                                }
                            }
                            _ => styles.push(d),
                        }
                    }
                    t = f;
                }
                // a highlighted curve: drawn thicker (the highlighting effects are not drawn)
                ("highlighted", &[f, ..]) => {
                    styles.push(h.sym_term(h.sym("thick")));
                    t = f;
                }
                _ => break,
            }
        }
        out.push(t);
        w.legends.push(legend);
        w.labels.push(label);
        w.styles.push((!styles.is_empty()).then(|| h.call(h.sym(names::LIST), &styles)));
    }
    (out, w)
}

impl<'h> Wraps<'h> {
    /// The wrappers' legend entries, labels and styles in `look`, where its options give none.
    pub(crate) fn apply(&self, cx: &NativeCx<'_, '_, 'h>, look: &mut Look<'h>) {
        let h = cx.heap();
        let none = h.sym_term(h.sym("none"));
        if self.legends.iter().any(Option::is_some) && look.legend.is_empty() {
            let entries: Vec<T<'h>> = self.legends.iter().map(|l| l.unwrap_or_else(|| h.string(""))).collect();
            one_option(cx, "plot_legends", cx.list(&entries), look, &[]);
        }
        if self.labels.iter().any(Option::is_some) && look.curve_labels.is_empty() {
            look.curve_labels = self.labels.iter().map(|l| l.unwrap_or(none)).collect();
        }
        if self.styles.iter().any(Option::is_some) && look.styles.is_empty() {
            let auto = h.sym_term(h.sym("automatic"));
            let entries: Vec<T<'h>> = self.styles.iter().map(|s| s.unwrap_or(auto)).collect();
            let joined = look.joined;
            one_option(cx, "plot_style", cx.list(&entries), look, &[]);
            look.joined = joined;
        }
    }
}

/// `t` without the wrappers [`unwrap_all`] reads (around it, or around each item of a list).
pub(crate) fn strip_wrappers<'h>(cx: &NativeCx<'_, '_, 'h>, t: T<'h>) -> T<'h> {
    let h = cx.heap();
    let wrapped = |t: T<'h>| matches!(values::call_of(h, t), Some((n, _)) if matches!(n.as_str(), "legended" | "labeled" | "callout" | "style" | "highlighted"));
    let t = if wrapped(t) { unwrap_all(h, &[t]).0[0] } else { t };
    match cx.as_list(t) {
        Some(items) if items.iter().any(|&e| wrapped(e)) => cx.list(&unwrap_all(h, items).0),
        _ => t,
    }
}

/// `callout(x, label)` as its parts.
pub(crate) fn callout<'h>(h: &'h Heap, t: T<'h>) -> Option<(T<'h>, T<'h>)> {
    match h.view(t) {
        View::App { head, args } if args.len() >= 2 && matches!(h.view(head), View::Sym(s) if matches!(h.sym_name(s).as_str(), "callout" | "labeled")) => Some((args[0], args[1])),
        _ => None,
    }
}

/// The plot options `options(k -> v, ...)` applied to `base`; `None` when `o` is not an options term. Every plot
/// takes `x_label`, `y_label`, `legend` / `plot_legends`, `legend_position`, `colors`, `plot_style`, `plot_range`,
/// `plot_labels`, `frame`, `axes` and the options of the graphic (`plot_label`, `ticks`, `frame_ticks`, `grid_lines`,
/// `axes_label`, `frame_label`, `image_size`, `aspect_ratio`, `background`, `epilog`, `prolog`, ...); `extra`
/// names the others it takes: `x_scale`, `y_scale`, `line_style`, `joined`, `filling`, `color_function`,
/// `color_bar`, `plot_points`, `contours`, `data_range`, `bins`, `normalized`, `labels`. An option the plot does not
/// use, or a value an option does not take, is left out and named in a message when the plot is drawn.
pub(crate) fn plot_options<'h>(cx: &NativeCx<'_, '_, 'h>, o: T<'h>, base: Look<'h>, extra: &[&str], who: &'static str) -> Option<Look<'h>> {
    let h = cx.heap();
    let View::App { head, args } = h.view(o) else {
        return None;
    };
    if head != h.sym_term(h.sym("options")) {
        return None;
    }
    let mut look = base;
    look.who = who;
    for &r in args {
        let View::App { args: &[k, v], .. } = h.view(r) else {
            look.ignored.push(mc_syntax::Printer::brief(h).expr(r));
            continue;
        };
        let View::Sym(k) = h.view(k) else {
            look.ignored.push(mc_syntax::Printer::brief(h).expr(r));
            continue;
        };
        let key = h.sym_name(k);
        match one_option(cx, &key, v, &mut look, extra) {
            Some(true) => {}
            Some(false) if SILENT.contains(&key.as_str()) => {}
            Some(false) => look.ignored.push(key),
            None => look.ignored.push(format!("{key}: {}", mc_syntax::Printer::brief(h).expr(v))),
        }
    }
    Some(look)
}

/// Options of how a plot is computed, or of styling the renderer takes no notice of: accepted without remark.
const SILENT: &[&str] = &[
    "max_recursion",
    "working_precision",
    "performance_goal",
    "evaluated",
    "method",
    "plot_points",
    "max_plot_points",
    "plot_theme",
    "plot_highlighting",
    "image_padding",
    "label_style",
    "base_style",
    "ticks_style",
    "axes_style",
    "frame_style",
    "content_selectable",
    "rotate_label",
    "target_units",
];

/// Whether `t` is the symbol `name`.
fn is_sym(h: &Heap, t: T<'_>, name: &str) -> bool {
    matches!(h.view(t), View::Sym(s) if h.sym_name(s) == name)
}

/// The entries of a legend specification: a list, or the list inside `placed(...)`, `line_legend(...)`,
/// `swatch_legend(...)`, `point_legend(...)` (its last list argument).
fn legend_items<'h>(cx: &NativeCx<'_, '_, 'h>, v: T<'h>) -> Option<&'h [T<'h>]> {
    let h = cx.heap();
    if let Some(items) = cx.as_list(v) {
        return Some(items);
    }
    let View::App { head, args } = h.view(v) else { return None };
    let View::Sym(s) = h.view(head) else { return None };
    match h.sym_name(s).as_str() {
        "placed" => legend_items(cx, *args.first()?),
        "line_legend" | "swatch_legend" | "point_legend" | "bar_legend" => args.iter().rev().find_map(|&a| cx.as_list(a)),
        _ => None,
    }
}

/// The colour scheme of `bar_legend(scheme)` (also inside `placed(...)`): its first argument when that is not a list
/// of labels.
fn bar_scheme<'h>(cx: &NativeCx<'_, '_, 'h>, v: T<'h>) -> Option<T<'h>> {
    let h = cx.heap();
    let View::App { head, args } = h.view(v) else { return None };
    let View::Sym(s) = h.view(head) else { return None };
    match h.sym_name(s).as_str() {
        "placed" => bar_scheme(cx, *args.first()?),
        "bar_legend" => args.first().copied().filter(|&a| cx.as_list(a).is_none() || mc_graphics::gradient::read(h, a).is_some()),
        _ => None,
    }
}

/// The colours of `line_legend([colours], [labels])`, `swatch_legend(...)` or `point_legend(...)` (also inside
/// `placed(...)`): the colours, and whether they are swatches. `None` without a list of colours.
fn legend_colors<'h>(cx: &NativeCx<'_, '_, 'h>, v: T<'h>) -> Option<(Vec<figure::Rgb>, bool)> {
    let h = cx.heap();
    let View::App { head, args } = h.view(v) else { return None };
    let View::Sym(s) = h.view(head) else { return None };
    let name = h.sym_name(s);
    match name.as_str() {
        "placed" => legend_colors(cx, *args.first()?),
        "line_legend" | "swatch_legend" | "point_legend" => {
            let lists: Vec<&[T<'h>]> = args.iter().filter_map(|&a| cx.as_list(a)).collect();
            let [cs, _] = lists.as_slice() else { return None };
            let byte = |x: f64| (x.clamp(0.0, 1.0) * 255.0).round() as u8;
            let colors = cs
                .iter()
                .map(|&e| {
                    let mut st = mc_graphics::model::Style::default();
                    let specs = cx.as_list(e).map(|l| l.to_vec()).unwrap_or_else(|| vec![e]);
                    match mc_graphics::color::colour(h, e) {
                        mc_graphics::color::Colour::Value(c) => Some((byte(c.r), byte(c.g), byte(c.b))),
                        _ => {
                            mc_graphics::model::styled(h, &specs, &mut st).ok()?;
                            Some((byte(st.color.r), byte(st.color.g), byte(st.color.b)))
                        }
                    }
                })
                .collect::<Option<Vec<_>>>()?;
            Some((colors, name == "swatch_legend"))
        }
        _ => None,
    }
}

/// The `legend_label` option inside `line_legend(..., legend_label: t)` (also inside `placed(...)`).
fn legend_label<'h>(cx: &NativeCx<'_, '_, 'h>, v: T<'h>) -> Option<T<'h>> {
    legend_option(cx, v, "legend_label")
}

/// Option `key` inside `line_legend(..., key: t)` (also inside `placed(...)`).
fn legend_option<'h>(cx: &NativeCx<'_, '_, 'h>, v: T<'h>, key: &str) -> Option<T<'h>> {
    let h = cx.heap();
    let View::App { head, args } = h.view(v) else { return None };
    let View::Sym(s) = h.view(head) else { return None };
    match h.sym_name(s).as_str() {
        "placed" => legend_option(cx, *args.first()?, key),
        "line_legend" | "swatch_legend" | "point_legend" | "bar_legend" => args.iter().find_map(|&a| {
            let View::App { head, args: rs } = h.view(a) else { return None };
            if !is_sym(h, head, "options") {
                return None;
            }
            rs.iter().find_map(|&r| match h.view(r) {
                View::App { args: &[k, t], .. } if is_sym(h, k, key) => Some(t),
                _ => None,
            })
        }),
        _ => None,
    }
}

/// The corner of `placed(legend, pos)`: pos `[horizontal, vertical]` (`left`, `right`, `center` or a number 0..1;
/// `top`, `bottom`, `center` or a number 0..1), a corner (`top_left`, ...), or one side (`left`, `right`, `top`,
/// `bottom`, `before`, `after`, `above`, `below`).
fn placed_corner(h: &Heap, v: T<'_>) -> Option<Corner> {
    let View::App { head, args } = h.view(v) else { return None };
    if !is_sym(h, head, "placed") || args.len() < 2 {
        return None;
    }
    let pos = args[1];
    if let Some(c) = corner_option(h, pos) {
        return Some(c);
    }
    let name = |t: T<'_>| match h.view(t) {
        View::Sym(s) => Some(h.sym_name(s)),
        _ => None,
    };
    let num = |t: T<'_>| mc_graphics::num::number(h, t);
    // (left?, top?)
    let (left, top) = match h.view(pos) {
        View::App { head, args: &[x, y] } if is_sym(h, head, mc_api::names::LIST) => {
            let left = match name(x).as_deref() {
                Some("left" | "before") => true,
                Some("right" | "after" | "center") => false,
                _ => num(x)? < 0.5,
            };
            let top = match name(y).as_deref() {
                Some("top" | "above" | "center") => true,
                Some("bottom" | "below") => false,
                _ => num(y)? >= 0.5,
            };
            (left, top)
        }
        View::Sym(_) => match name(pos)?.as_str() {
            "left" | "before" => (true, true),
            "right" | "after" | "top" | "above" => (false, true),
            "bottom" | "below" => (false, false),
            _ => return None,
        },
        _ => return None,
    };
    Some(match (left, top) {
        (true, true) => Corner::TopLeft,
        (false, true) => Corner::TopRight,
        (true, false) => Corner::BottomLeft,
        (false, false) => Corner::BottomRight,
    })
}

/// The marker of legend entries the plot fills in with its series' names.
pub(crate) const AUTO_LEGEND: &str = "\u{0}automatic";

/// One option: `Some(true)` used, `Some(false)` not taken by this plot, `None` a value it does not take.
fn one_option<'h>(cx: &NativeCx<'_, '_, 'h>, key: &str, v: T<'h>, look: &mut Look<'h>, extra: &[&str]) -> Option<bool> {
    let h = cx.heap();
    let text = |t: T<'h>| match h.view(t) {
        View::Str(s) => Some(s.to_string()),
        _ => None,
    };
    let num = |t: T<'h>| mc_graphics::num::number(h, t);
    let is = |t: T<'h>, name: &str| is_sym(h, t, name);
    let takes = |k: &str| extra.contains(&k);
    match key {
        "x_label" => look.x_label = Some(text(v)?),
        "y_label" => look.y_label = Some(text(v)?),
        "legend" | "plot_legends" | "chart_legends" => {
            if is(v, "none") {
                look.legend.clear();
                return Some(true);
            }
            if is(v, "automatic") || is(v, "expressions") {
                look.legend = vec![AUTO_LEGEND.to_string()];
                look.legend_terms = vec![];
                return Some(true);
            }
            // `bar_legend(scheme)` on a plot with a colour bar (density, contour): the scheme colours the plot and
            // the bar is shown
            if takes("color_bar") {
                if let Some(scheme) = bar_scheme(cx, v) {
                    look.gradient = Some(match mc_graphics::gradient::read(h, scheme) {
                        Some(g) => g,
                        None => mc_graphics::gradient::scheme(&text(scheme)?),
                    });
                    look.hide_color_bar = false;
                    return Some(true);
                }
            }
            // a title over the entries: legend_label inside line_legend(...) or placed(...)
            if let Some(t) = legend_label(cx, v) {
                look.graphics.push(("legend_title".to_string(), t));
            }
            if let Some(c) = placed_corner(h, v) {
                look.legend_at = c;
            }
            if let Some(t) = legend_option(cx, v, "legend_layout") {
                look.graphics.push(("legend_layout".to_string(), t));
            }
            // legend_function: frame (a frame with rounded corners), or a function framing its argument with a
            // rounding_radius; none: no frame
            if let Some(f) = legend_option(cx, v, "legend_function") {
                let frame = if is(f, "none") {
                    Some(h.sym_term(h.sym("none")))
                } else if is(f, "frame") || is(f, "framed") {
                    Some(h.real(5.0))
                } else {
                    let printed = mc_syntax::Printer::new(h).expr(f);
                    printed.find("rounding_radius").map(|k| {
                        let r: String = printed[k..].chars().skip_while(|c| !c.is_ascii_digit()).take_while(|c| c.is_ascii_digit() || *c == '.').collect();
                        h.real(r.parse().unwrap_or(0.0))
                    })
                    .or_else(|| printed.contains("framed").then(|| h.real(0.0)))
                };
                if let Some(fr) = frame {
                    look.graphics.push(("legend_frame".to_string(), fr));
                }
            }
            // the legend's own colours: line_legend([colours], [labels]) (swatch_legend: filled squares)
            if let Some((colors, swatches)) = legend_colors(cx, v) {
                if swatches {
                    look.legend_swatches = colors;
                } else {
                    look.legend_colors = colors;
                }
            }
            let items = legend_items(cx, v)?;
            look.legend = items.iter().map(|&e| text(e).unwrap_or_else(|| mc_syntax::Printer::brief(h).expr(e))).collect();
            look.legend_terms = if items.iter().all(|&e| text(e).is_some()) { vec![] } else { items.to_vec() };
        }
        "legend_position" => look.legend_at = corner_option(h, v)?,
        "colors" => {
            // "#rrggbb" strings or colour values
            let byte = |x: f64| (x.clamp(0.0, 1.0) * 255.0).round() as u8;
            let one = |e: T<'h>| match text(e) {
                Some(s) => hex_color(&s),
                None => match mc_graphics::color::colour(h, e) {
                    mc_graphics::color::Colour::Value(c) => Some((byte(c.r), byte(c.g), byte(c.b))),
                    _ => None,
                },
            };
            look.colors = match cx.as_list(v) {
                Some(items) => items.iter().map(|&e| one(e)).collect::<Option<_>>()?,
                None => vec![one(v)?],
            }
        }
        "line_thickness" => {
            // points, one per curve (cycled)
            let ws: Vec<f64> = match cx.as_list(v) {
                Some(items) => items.iter().map(|&e| num(e).filter(|w| *w > 0.0)).collect::<Option<_>>()?,
                None => vec![num(v).filter(|w| *w > 0.0)?],
            };
            look.thickness = ws;
        }
        "plot_style" | "chart_style" => {
            if is(v, "automatic") || is(v, "none") {
                return Some(true);
            }
            let entries: Vec<T<'h>> = match cx.as_list(v) {
                Some(items) if !items.is_empty() => items.to_vec(),
                Some(_) => return Some(true),
                None => vec![v],
            };
            // `automatic` (or `none`) in the list: that series keeps its own style
            let entries: Vec<T<'h>> = entries.into_iter().map(|e| if is(e, "automatic") || is(e, "none") { cx.list(&[]) } else { e }).collect();
            let mut colors = Vec::with_capacity(entries.len());
            for (k, &e) in entries.iter().enumerate() {
                let mut st = mc_graphics::model::Style::default();
                let specs = cx.as_list(e).map(|l| l.to_vec()).unwrap_or_else(|| vec![e]);
                if mc_graphics::model::styled(h, &specs, &mut st).is_err() {
                    return None;
                }
                let c = st.color;
                let byte = |x: f64| (x.clamp(0.0, 1.0) * 255.0).round() as u8;
                let own = st.color != mc_graphics::model::Style::default().color || specs.iter().any(|&s| is(s, "black"));
                colors.push(if own { (byte(c.r), byte(c.g), byte(c.b)) } else { look.color(k) });
            }
            look.colors = colors;
            look.styles = entries;
        }
        "plot_range" => {
            look.full = is(v, "all") || is(v, "full");
            look.range = match num(v) {
                Some(r) if r > 0.0 => [[None; 2], [Some(-r), Some(r)]],
                _ if is(v, "full") => [[None; 2]; 2],
                _ => range_option(cx, v)?,
            }
        }
        "plot_labels" => {
            if is(v, "none") {
                return Some(true);
            }
            look.curve_labels = match cx.as_list(v) {
                Some(items) => items.to_vec(),
                None if is(v, "automatic") || is(v, "expressions") => vec![],
                None => vec![v],
            };
        }
        "frame" => {
            look.origin_axes = !cx.is_true(v);
            look.bare = false;
        }
        "axes" => {
            if cx.is_false(v) && look.origin_axes {
                look.bare = true;
            }
        }
        "joined" if takes("joined") => match cx.as_list(v) {
            // per data set
            Some(items) => {
                look.joined_each = items.iter().map(|&e| cx.is_true(e)).collect();
                look.joined = false;
            }
            None => look.joined = cx.is_true(v),
        },
        "x_scale" if takes("x_scale") => look.scale.x = axis_option(h, v)?,
        "y_scale" if takes("y_scale") => look.scale.y = axis_option(h, v)?,
        "scaling_functions" if takes("y_scale") => {
            // `log` / `log10` / `log2` for y, or [x, y]
            let one = |t: T<'h>| {
                if is(t, "log") || is(t, "log10") || is(t, "log2") {
                    Some(Axis::Log)
                } else if is(t, "none") || is(t, "automatic") {
                    Some(Axis::Linear)
                } else {
                    None
                }
            };
            match cx.as_list(v) {
                Some(&[x, y]) => {
                    look.scale.x = one(x)?;
                    look.scale.y = one(y)?;
                }
                _ => look.scale.y = one(v)?,
            }
        }
        "line_style" if takes("line_style") => look.dashes = cx.as_list(v)?.iter().map(|&e| dash_option(h, e)).collect::<Option<_>>()?,
        "filling" if takes("filling") => {
            if is(v, "none") || cx.is_false(v) {
                look.filling = None;
                return Some(true);
            }
            if let Some(f) = filling_value(cx, v) {
                look.filling = Some(f);
                return Some(true);
            }
            // rules: i -> axis | bottom | top | c | [j] | j, one or a list of them
            let rules: Vec<T<'h>> = match cx.as_list(v) {
                Some(items) => items.to_vec(),
                None => vec![v],
            };
            for r in rules {
                let View::App { head, args: &[i, w] } = h.view(r) else { return None };
                if head != h.sym_term(h.sym(names::RULE)) {
                    return None;
                }
                let View::Int(i) = h.view(i) else { return None };
                if i < 1 {
                    return None;
                }
                let i = i as usize - 1;
                // [target, style]: the style is not used
                let w = match cx.as_list(w) {
                    Some(&[t, s]) if cx.as_list(s).is_some() || !matches!(h.view(s), View::Int(_)) => t,
                    _ => w,
                };
                let target = match cx.as_list(w) {
                    Some(&[j]) => Some(j),
                    _ => None,
                };
                let f = match target.map(|j| h.view(j)) {
                    Some(View::Int(j)) if j >= 1 => Filling::Between(i, j as usize - 1),
                    Some(_) => return None,
                    None => filling_value(cx, w)?,
                };
                look.fill_each.push((i, f));
            }
        }
        "filling_style" if takes("filling") => {}
        "color_function" if takes("color_function") => {
            look.gradient = Some(match mc_graphics::gradient::read(h, v) {
                Some(g) => g,
                None => match text(v) {
                    Some(s) => mc_graphics::gradient::scheme(&s),
                    None => return Some(false),
                },
            })
        }
        "color_bar" if takes("color_bar") => {
            look.hide_color_bar = if is(v, "true") || is(v, "automatic") {
                false
            } else if is(v, "false") || is(v, "none") {
                true
            } else {
                return None;
            }
        }
        "plot_points" if takes("plot_points") => match h.view(v) {
            View::Int(n) if (2..=400).contains(&n) => look.plot_points = Some(n as usize),
            View::Int(n) if n > 400 => look.plot_points = Some(400),
            _ => return None,
        },
        "contours" if takes("contours") => {
            look.contours = Some(match h.view(v) {
                View::Int(n) if (1..=100).contains(&n) => figure::Contours::Count(n as usize),
                _ => {
                    let vs = cx.as_list(v)?.iter().map(|&e| num(e)).collect::<Option<Vec<f64>>>()?;
                    if vs.is_empty() || vs.len() > 100 {
                        return None;
                    }
                    figure::Contours::Values(vs)
                }
            })
        }
        "data_range" if takes("data_range") => {
            if is(v, "automatic") || is(v, "all") {
                return Some(true);
            }
            let &[x, y] = cx.as_list(v)? else { return None };
            let pair = |t: T<'h>| -> Option<[f64; 2]> {
                let &[a, b] = cx.as_list(t)? else { return None };
                let (a, b) = (num(a)?, num(b)?);
                (a < b).then_some([a, b])
            };
            look.data_range = Some([pair(x)?, pair(y)?]);
        }
        "bins" if takes("bins") => look.bins = bins_option(cx, v)?,
        "normalized" if takes("normalized") => {
            look.normalized = if is(v, "true") {
                true
            } else if is(v, "false") {
                false
            } else {
                return None;
            }
        }
        "labels" | "chart_labels" if takes("labels") => {
            let items = match legend_items(cx, v) {
                Some(items) => items,
                None if is(v, "automatic") || is(v, "none") => return Some(true),
                None => return None,
            };
            look.labels = items.iter().map(|&e| text(e).unwrap_or_else(|| mc_syntax::Printer::brief(h).expr(e))).collect()
        }
        k if mc_graphics::model::known_option(k) => {
            if !mc_graphics::model::HARMLESS.contains(&k) {
                look.graphics.push((k.to_string(), v));
            }
        }
        _ => return Some(false),
    }
    Some(true)
}

/// A filling written as a value: `axis`, `bottom`, `top`, a number, or `[i, j]` (between curves i and j).
fn filling_value<'h>(cx: &NativeCx<'_, '_, 'h>, v: T<'h>) -> Option<Filling> {
    let h = cx.heap();
    let is = |name: &str| is_sym(h, v, name);
    if is("axis") || is("true") || is("automatic") {
        return Some(Filling::Axis);
    }
    if is("bottom") {
        return Some(Filling::Bottom);
    }
    if is("top") {
        return Some(Filling::Top);
    }
    if let Some(c) = mc_graphics::num::number(h, v) {
        return Some(Filling::Value(c));
    }
    let &[i, j] = cx.as_list(v)? else { return None };
    let index = |t: T<'h>| match h.view(t) {
        View::Int(k) if k >= 1 => Some(k as usize - 1),
        _ => None,
    };
    Some(Filling::Between(index(i)?, index(j)?))
}

/// `plot_range:` `automatic` / `all`, `[y0, y1]`, or `[[x0, x1], [y0, y1]]`; an end may be `automatic`.
fn range_option<'h>(cx: &NativeCx<'_, '_, 'h>, v: T<'h>) -> Option<[[Option<f64>; 2]; 2]> {
    let h = cx.heap();
    let auto = |t: T<'h>| matches!(h.view(t), View::Sym(s) if matches!(h.sym_name(s).as_str(), "automatic" | "all"));
    if auto(v) {
        return Some([[None; 2]; 2]);
    }
    let pair = |t: T<'h>| -> Option<[Option<f64>; 2]> {
        if auto(t) {
            return Some([None; 2]);
        }
        let &[a, b] = cx.as_list(t)? else { return None };
        let end = |e: T<'h>| if auto(e) { Some(None) } else { mc_graphics::num::number(h, e).map(Some) };
        let r = [end(a)?, end(b)?];
        match r {
            [Some(a), Some(b)] if a >= b => None,
            r => Some(r),
        }
    };
    let &[a, b] = cx.as_list(v)? else { return None };
    if cx.as_list(a).is_some() || cx.as_list(b).is_some() {
        Some([pair(a)?, pair(b)?])
    } else {
        Some([[None; 2], pair(v)?])
    }
}

/// `bins:` `automatic`, `n` (a count), `[w]` (a width) or `[lo, hi, w]`.
pub(crate) fn bins_option<'h>(cx: &NativeCx<'_, '_, 'h>, v: T<'h>) -> Option<figure::Bins> {
    let h = cx.heap();
    let num = |t: T<'h>| mc_graphics::num::number(h, t);
    if matches!(h.view(v), View::Sym(s) if h.sym_name(s) == "automatic") {
        return Some(figure::Bins::Auto);
    }
    if let View::Int(n) = h.view(v) {
        return (1..=10_000).contains(&n).then_some(figure::Bins::Count(n as usize));
    }
    match *cx.as_list(v)? {
        [w] => num(w).filter(|w| *w > 0.0).map(figure::Bins::Width),
        [lo, hi, w] => {
            let (lo, hi, w) = (num(lo)?, num(hi)?, num(w)?);
            (lo < hi && w > 0.0).then_some(figure::Bins::Range(lo, hi, w))
        }
        _ => None,
    }
}

/// A colour written `#rrggbb` (hexadecimal red, green, blue).
pub(crate) fn hex_color(s: &str) -> Option<Rgb> {
    let d = s.strip_prefix('#').filter(|d| d.len() == 6 && d.is_ascii())?;
    let c = |i: usize| u8::from_str_radix(&d[i..i + 2], 16).ok();
    Some((c(0)?, c(2)?, c(4)?))
}

/// A dash pattern: `solid`, `dashed`, `dotted` or `dot_dashed`.
fn dash_option(h: &Heap, v: T<'_>) -> Option<Dash> {
    let View::Sym(s) = h.view(v) else { return None };
    match h.sym_name(s).as_str() {
        "solid" => Some(Dash::Solid),
        "dashed" => Some(Dash::Dashed),
        "dotted" => Some(Dash::Dotted),
        "dot_dashed" => Some(Dash::DotDashed),
        _ => None,
    }
}

/// A corner: `top_right`, `top_left`, `bottom_left` or `bottom_right`.
fn corner_option(h: &Heap, v: T<'_>) -> Option<Corner> {
    let View::Sym(s) = h.view(v) else { return None };
    match h.sym_name(s).as_str() {
        "top_right" => Some(Corner::TopRight),
        "top_left" => Some(Corner::TopLeft),
        "bottom_left" => Some(Corner::BottomLeft),
        "bottom_right" => Some(Corner::BottomRight),
        _ => None,
    }
}

/// An axis scale: `linear`, `log`, `signed_log` (c = 1) or `signed_log(c)` with a real number c > 0 (exact or
/// not: `signed_log(10^-8)`).
fn axis_option(h: &Heap, v: T<'_>) -> Option<Axis> {
    match h.view(v) {
        View::Sym(s) => match h.sym_name(s).as_str() {
            "linear" => Some(Axis::Linear),
            "log" => Some(Axis::Log),
            "signed_log" => Some(Axis::SignedLog(1.0)),
            _ => None,
        },
        View::App { head, args: &[c] } if head == h.sym_term(h.sym("signed_log")) => mc_graphics::num::number(h, c)
            .filter(|c| *c > 0.0 && c.is_finite())
            .map(Axis::SignedLog),
        _ => None,
    }
}

#[cfg(test)]
mod tests {
    #[test]
    fn stale_plot_files_are_swept() {
        let dir = std::env::temp_dir().join(format!("mc-plot-sweep-{}", std::process::id()));
        std::fs::create_dir_all(&dir).unwrap();
        let old = dir.join("plot-1-1.png");
        let fresh = dir.join("plot-1-2.svg");
        let other = dir.join("notes.txt");
        for p in [&old, &fresh, &other] {
            std::fs::write(p, b"x").unwrap();
        }
        let two_days = std::time::Duration::from_secs(48 * 3600);
        std::fs::File::options().write(true).open(&old).unwrap().set_modified(std::time::SystemTime::now() - two_days).unwrap();
        std::fs::File::options().write(true).open(&other).unwrap().set_modified(std::time::SystemTime::now() - two_days).unwrap();
        super::sweep(&dir, std::time::Duration::from_secs(24 * 3600));
        assert!(!old.exists(), "an old plot file is removed");
        assert!(fresh.exists(), "a recent plot file stays");
        assert!(other.exists(), "files that are not plot files stay");
        let _ = std::fs::remove_dir_all(&dir);
    }

    use super::*;

    #[test]
    fn hex_colors() {
        assert_eq!(hex_color("#560591"), Some((86, 5, 145)));
        assert_eq!(hex_color("#FFffff"), Some((255, 255, 255)));
        for bad in ["560591", "#56059", "#5605911", "#56059g", "#\u{e9}0591", ""] {
            assert_eq!(hex_color(bad), None, "{bad}");
        }
    }

    #[test]
    fn png_header() {
        let mut head = [0u8; 24];
        head[..8].copy_from_slice(&[0x89, b'P', b'N', b'G', 0x0D, 0x0A, 0x1A, 0x0A]);
        head[8..12].copy_from_slice(&13u32.to_be_bytes());
        head[12..16].copy_from_slice(b"IHDR");
        head[16..20].copy_from_slice(&640u32.to_be_bytes());
        head[20..24].copy_from_slice(&400u32.to_be_bytes());
        assert_eq!(png_header_size(&head), Some((640, 400)));
        head[12] = b'X';
        assert_eq!(png_header_size(&head), None);
        assert_eq!(png_size(std::path::Path::new("no such file.png")), None);
    }
}
