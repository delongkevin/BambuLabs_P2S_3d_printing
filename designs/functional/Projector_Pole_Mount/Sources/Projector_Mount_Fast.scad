// Unrated fit prototype; printed PLA is not a certified overhead mount.
$fn = 96;
part = "assembly";
pole_d = 44.45;
bore_d = 45.45;
collar_od = 63.05;
rail_length = 312;
rail_thickness = 16;
rail_depth = 18;
rail_spacing = 152;
hole_positions = [162, 188, 213, 239, 264, 290];
pin_hole_d = 7;
socket_x = 17.4;
socket_y = 19.4;
socket_height = 38;
pin_height = 28;
floor_thickness = 5;
split_y = 175;
splice_hole_d = 4.6;
splice_hole_positions = [150, 165, 185, 200];

module rounded_rect(size, radius) {
    offset(r = radius)
        translate([radius, radius])
            square([size[0] - 2 * radius, size[1] - 2 * radius]);
}

module rail_outline() {
    union() {
        circle(d = collar_od);
        hull() {
            translate([-13, 25]) square([26, 1]);
            translate([-9, 57]) square([18, 1]);
        }
        polygon([[-9, 50], [9, 50], [9, 310],
                 [7, 312], [-7, 312], [-9, 310]]);
    }
}

module rail_print() {
    difference() {
        linear_extrude(height = rail_thickness) rail_outline();
        translate([0, 0, -1]) cylinder(d = bore_d, h = rail_thickness + 2);
        translate([0, 0, -0.01]) cylinder(d1 = bore_d + 1.2, d2 = bore_d, h = 0.61);
        for (i = [0:len(hole_positions) - 1]) {
            translate([0, hole_positions[i], -1])
                rotate(i * 0.5) cylinder(d = pin_hole_d, h = rail_thickness + 2);
            translate([0, hole_positions[i], -0.01])
                cylinder(d1 = pin_hole_d + 1, d2 = pin_hole_d, h = 0.51);
            translate([0, hole_positions[i], rail_thickness - 0.5])
                cylinder(d1 = pin_hole_d, d2 = pin_hole_d + 1, h = 0.51);
        }
    }
}

module splice_holes() {
    for (y = splice_hole_positions)
        translate([0, y, -1]) cylinder(d = splice_hole_d, h = rail_thickness + 2);
}

module rail_upper_print() {
    difference() {
        intersection() {
            rail_print();
            translate([-40, -40, -1]) cube([80, split_y + 40, rail_thickness + 2]);
        }
        for (y = [150, 165])
            translate([0, y, -1]) cylinder(d = splice_hole_d, h = rail_thickness + 2);
    }
}

module rail_lower_print() {
    translate([0, -split_y, 0])
        difference() {
            intersection() {
                rail_print();
                translate([-40, split_y, -1])
                    cube([80, rail_length - split_y + 40, rail_thickness + 2]);
            }
            for (y = [185, 200])
                translate([0, y, -1]) cylinder(d = splice_hole_d, h = rail_thickness + 2);
        }
}

module splice_plate_print() {
    translate([0, 140, 0])
        difference() {
            translate([-15, 0, 0]) cube([30, 70, 6]);
            for (y = splice_hole_positions)
                translate([0, y - 140, -1])
                    cylinder(d = splice_hole_d, h = 8);
        }
}

module pin_bore(length) {
    // A 45-degree roof avoids a circular horizontal hole's unsupported ceiling.
    rotate([0, 90, 0])
        linear_extrude(height = length, center = true)
            hull() {
                circle(d = pin_hole_d);
                translate([-pin_hole_d / sqrt(2), 0]) square([0.01, 0.01], center = true);
            }
}

module sleeve_void(height) {
    translate([-socket_x / 2, -socket_y / 2, -1])
        cube([socket_x, socket_y, height + 2]);
    for (top = [false, true])
        translate([0, 0, top ? height - 1.2 : 0])
            linear_extrude(height = 1.21, scale = top
                           ? [(socket_x + 2.4) / socket_x, (socket_y + 2.4) / socket_y]
                           : [socket_x / (socket_x + 2.4), socket_y / (socket_y + 2.4)])
                square(top ? [socket_x, socket_y] : [socket_x + 2.4, socket_y + 2.4],
                       center = true);
}

module socket(height = socket_height, hole_z = pin_height) {
    difference() {
        translate([-14, -16, 0]) cube([28, 32, height]);
        sleeve_void(height);
        translate([0, 0, hole_z]) pin_bore(30);
    }
}

module tray_print() {
    union() {
        difference() {
            translate([-61, -61, 0])
                linear_extrude(height = floor_thickness) rounded_rect([122, 122], 3);
            for (x = [-40, -16, 8, 32], y = [-40, -16, 8, 32])
                translate([x, y, -1])
                    linear_extrude(height = 7) rounded_rect([16, 16], 2);
        }
        difference() {
            translate([-61, -61, 4.8])
                linear_extrude(height = 7.2) rounded_rect([122, 122], 3);
            translate([-55, -55, 4]) cube([110, 110, 10]);
            for (y = [-63, 53]) translate([-45, y, 4]) cube([90, 10, 10]);
        }
        for (side = [-1, 1]) {
            translate([side * rail_spacing / 2, 0, 0]) socket();
            translate([side < 0 ? -66 : 50, -16, 0]) cube([16, 32, 5]);
            for (y = [-12, 16])
                translate([0, y, 0]) rotate([90, 0, 0])
                    linear_extrude(height = 4)
                        polygon(side < 0
                            ? [[-63, 4], [-47, 4], [-63, 20]]
                            : [[63, 4], [47, 4], [63, 20]]);
            for (y = [-43, 43])
                translate([side < 0 ? -69 : 57, y - 10, 0])
                    difference() {
                        cube([12, 20, 7]);
                        translate([2.5, 3, -1]) cube([7, 14, 9]);
                    }
        }
    }
}

module pin_print() {
    difference() {
        union() {
            translate([0, -7, 0]) cube([3, 14, 6]);
            intersection() {
                translate([20, 0, 2.4]) rotate([0, 90, 0])
                    cylinder(d = 6, h = 36, center = true);
                translate([0, -5, 0]) cube([40, 10, 6]);
            }
        }
        translate([35, 0, -1]) cylinder(d = 3, h = 8);
    }
}

module fit_test() {
    difference() {
        cylinder(d = collar_od, h = 4);
        translate([0, 0, -1]) cylinder(d = bore_d, h = 6);
        translate([0, 0, -0.01]) cylinder(d1 = bore_d + 1.2, d2 = bore_d, h = 0.61);
    }
    translate([55, 0, 0]) socket(16, 8);
    translate([82, -9, 0])
        difference() {
            cube([16, 18, 16]);
            translate([8, 9, 8]) pin_bore(18);
        }
    translate([42, 31, 0]) pin_print();
}

module assembled_rail() {
    multmatrix([[0, 0, 1, -8], [1, 0, 0, 0],
                [0, -1, 0, 0], [0, 0, 0, 1]]) rail_print();
}

module clearance_check() {
    for (x = [-0.6, 0.6], y = [-0.6, 0.6])
        intersection() {
            socket();
            translate([x - 8, y - 9, -1]) cube([16, 18, 40]);
        }
    for (p = hole_positions, side = [-1, 1]) {
        intersection() {
            translate([side * rail_spacing / 2, 0, 0]) assembled_rail();
            translate([0, 0, -p - pin_height]) tray_print();
        }
        intersection() {
            // Exclude the intended head-to-wall contact from the solid-interference test.
            translate([side * rail_spacing / 2 - 17.05, 0, -p - 2.4]) pin_print();
            union() {
                translate([side * rail_spacing / 2, 0, 0]) assembled_rail();
                translate([0, 0, -p - pin_height]) tray_print();
            }
        }
    }
}

module assembly() {
    color("#606A78") rotate([0, 90, 0]) cylinder(d = pole_d, h = 240, center = true);
    for (side = [-1, 1]) {
        color("#668FC1") translate([side * rail_spacing / 2, 0, 0]) assembled_rail();
        color("#E6BC61")
            translate([side * rail_spacing / 2 - 17, 0, -318 + pin_height - 2.4])
                pin_print();
    }
    color("#A0B7CF") translate([0, 0, -318]) tray_print();
    color([0.8, 0.8, 0.8, 0.25])
        translate([-44.45, -44.45, -313]) cube([88.9, 88.9, 152.4]);
}

if (part == "rail") rail_print();
else if (part == "rail_upper") rail_upper_print();
else if (part == "rail_lower") rail_lower_print();
else if (part == "splice_plate") translate([0, -140, 0]) splice_plate_print();
else if (part == "tray") tray_print();
else if (part == "pin") pin_print();
else if (part == "fit") fit_test();
else if (part == "assembly") assembly();
else if (part == "clearance_check") clearance_check();
else assert(false, "Unknown part");
