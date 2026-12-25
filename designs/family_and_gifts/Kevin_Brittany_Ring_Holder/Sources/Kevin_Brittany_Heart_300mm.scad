// Print with the flat back on the bed, then stand on the wide bottom plinth.
$fn = 96;
sign_width = 300;
letter_depth = 14;
heart_depth = 10;
base_depth = 32;

module heart_path() {
    polygon([
        for (t = [0:2:358])
            [16 * pow(sin(t), 3),
             13 * cos(t) - 5 * cos(2*t) - 2 * cos(3*t) - cos(4*t)]
    ]);
}

module heart_ring() {
    translate([150, 82])
        difference() {
            scale([3.5, 3.1]) heart_path();
            offset(r = -6) scale([3.5, 3.1]) heart_path();
        }
}

module block_name(label, width, height, x, y) {
    translate([x, y, 0])
        linear_extrude(height = letter_depth, convexity = 10)
            resize([width, height])
                text(label, size = 40, font = "Arial:style=Bold",
                     spacing = 1.02, halign = "left", valign = "bottom");
}

module rounded_plinth() {
    linear_extrude(height = base_depth)
        hull() {
            translate([3, 3]) circle(r = 3);
            translate([sign_width - 3, 3]) circle(r = 3);
            translate([3, 7]) circle(r = 3);
            translate([sign_width - 3, 7]) circle(r = 3);
        }
}

union() {
    rounded_plinth();
    block_name("BRITTANY", 272, 38, 14, 8);
    block_name("KEVIN", 205, 42, 47.5, 110);

    // Rear joining bars keep individual letters connected without a full plaque.
    translate([14, 8, 0]) cube([272, 3, 5]);
    translate([47.5, 110, 0]) cube([205, 3, 5]);
    linear_extrude(height = heart_depth, convexity = 10) heart_ring();
}
