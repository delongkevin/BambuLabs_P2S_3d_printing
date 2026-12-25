$fn = 48;

hole_d = 3;
shaft_d = hole_d - 0.6;
shaft_length = 8;
tip_length = 1.2;
tip_d = 1.3;
head_thickness = 1.4;
head_width = 4.8;
head_height = 2.4;
spacing_x = 11;
spacing_y = 8;

module flat_round_rod(length, diameter) {
    intersection() {
        translate([0, 0, diameter / 2])
            rotate([0, 90, 0])
                cylinder(d = diameter, h = length);
        translate([-0.1, -diameter, 0])
            cube([length + 0.2, diameter * 2, diameter]);
    }
}

module keeper_pin() {
    union() {
        cube([head_thickness, head_width, head_height]);

        translate([0.8, 0, 0])
            flat_round_rod(shaft_length, shaft_d);

        translate([0.8 + shaft_length - 0.1, 0, 0])
            intersection() {
                translate([0, 0, shaft_d / 2])
                    rotate([0, 90, 0])
                        cylinder(d1 = shaft_d, d2 = tip_d, h = tip_length);
                translate([-0.1, -shaft_d, 0])
                    cube([tip_length + 0.2, shaft_d * 2, shaft_d]);
            }
    }
}

module keeper_plate() {
    for (x = [0, spacing_x], y = [0, spacing_y])
        translate([x, y, 0])
            keeper_pin();
}

keeper_plate();
