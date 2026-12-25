$fn = 72;

part = "combo_body"; // combo_body, combo_parts, knob_body, knob_parts,
                     // switch_body, switch_parts, button_body, button_parts
clearance = 0.35;

body_height = 7;
lobe_radius = 21;
lobe_offset = 28;
center_bearing_d = 22.2; // 608 bearing press-fit pocket.

module rounded_slot(length, width, height, center = false) {
    z_offset = center ? -height / 2 : 0;
    translate([0, 0, z_offset])
        hull()
            for (x = [-length / 2 + width / 2, length / 2 - width / 2])
                translate([x, 0, 0])
                    cylinder(d = width, h = height);
}

module spinner_outline() {
    cylinder(d = 43, h = body_height);
    for (angle = [90, 210, 330])
        rotate([0, 0, angle])
            translate([lobe_offset, 0, 0]) {
                cylinder(r = lobe_radius, h = body_height);
                hull() {
                    cylinder(r = 12, h = body_height);
                    translate([-lobe_offset + 8, 0, 0])
                        cylinder(r = 12, h = body_height);
                }
            }
}

module base_shell() {
    difference() {
        spinner_outline();
        translate([0, 0, -0.1])
            cylinder(d = center_bearing_d, h = body_height + 0.2);
        for (angle = [90, 210, 330])
            rotate([0, 0, angle])
                translate([lobe_offset, 0, 0])
                    rotate([0, 0, -angle])
                        children();
    }
}

module knob_socket() {
    translate([0, 0, -0.1])
        cylinder(d = 9.9 + 2 * clearance, h = body_height + 0.2);
    translate([0, 0, body_height - 2.2])
        cylinder(d1 = 11.4, d2 = 13.2, h = 2.3);
}

module switch_socket() {
    rounded_slot(28, 14, body_height + 0.2);
    translate([0, 0, 3.5])
        rotate([90, 0, 0])
            cylinder(d = 4.5 + 2 * clearance, h = 24, center = true);
    translate([-15.5, -4.4, -0.1])
        cube([31, 8.8, body_height + 0.2]);
}

module button_socket() {
    cylinder(d = 22.6, h = body_height + 0.2);
    translate([0, 0, body_height - 2.4])
        cylinder(d = 21.8 + 2 * clearance, h = 2.5);
}

module spinner_base(control = "combo") {
    base_shell() {
        if (control == "knob") knob_socket();
        if (control == "switch") switch_socket();
        if (control == "button") button_socket();
        if (control == "combo") {
            knob_socket();
        }
    }
}

module combo_body() {
    difference() {
        spinner_outline();
        translate([0, 0, -0.1])
            cylinder(d = center_bearing_d, h = body_height + 0.2);

        translate([0, lobe_offset, 0]) knob_socket();
        rotate([0, 0, 120]) translate([0, lobe_offset, 0]) switch_socket();
        rotate([0, 0, 240]) translate([0, lobe_offset, 0]) button_socket();
    }
}

module knob_control() {
    union() {
        translate([0, 0, body_height + 0.1])
            cylinder(d = 29, h = 5);
        translate([0, 0, -2.2])
            cylinder(d = 9.9, h = body_height + 4.0);
        for (angle = [0:60:300])
            rotate([0, 0, angle])
                translate([11.6, -2.15, body_height + 5.05])
                    cube([3.2, 4.3, 2.2]);
    }
}

module knob_retainers(count = 1) {
    for (i = [0:count - 1])
        translate([i * 18, 0, 0])
            difference() {
                cylinder(d = 14, h = 1.8);
                cylinder(d = 9.45, h = 2.0);
                translate([-7.5, -1.4, -0.1])
                    cube([15, 2.8, 2.1]);
            }
}

module knob_control_print() {
            union() {
                cylinder(d = 29, h = 5);
                translate([0, 0, 5])
                    cylinder(d = 9.9, h = 10.8);
                for (angle = [0:60:300])
                    rotate([0, 0, angle])
                        translate([11.6, -2.15, 0])
                            cube([3.2, 4.3, 5]);
            }
}

module rocker_control() {
    union() {
        translate([0, 0, 7])
            hull() {
                translate([-7.5, 0, 0]) cylinder(d = 13, h = 6, center = true);
                translate([7.5, 0, 0]) cylinder(d = 11, h = 6, center = true);
            }
        translate([0, 0, 3.5])
            rotate([90, 0, 0])
                cylinder(d = 4.5, h = 23.3, center = true);
    }
    translate([-10, 0, 9.9])
        rounded_slot(15, 5.5, 1.4);
}

module rocker_control_print() {
    translate([0, 0, 11.3])
        mirror([0, 0, 1])
            rocker_control();
}

module button_control() {
    union() {
        translate([0, 0, 4.5])
            cylinder(d = 21.8, h = 5.0);
        translate([0, 0, -1.8])
            cylinder(d = 8.6, h = body_height + 0.8);
        for (angle = [0:90:270])
            rotate([0, 0, angle])
                hull() {
                    translate([4.0, -1.2, -0.6])
                        cube([1.2, 2.4, 1.2]);
                    translate([11.2, -1.2, 3.0])
                        cube([1.2, 2.4, 1.2]);
                }
    }
}

module button_retainer() {
    difference() {
        cylinder(d = 14.0, h = 1.6);
        cylinder(d = 8.15, h = 2.0);
    }
}

module button_control_print() {
    translate([0, 0, 9.5])
        mirror([0, 0, 1])
            button_control();
}

module controls_for_layout(control = "combo") {
    if (control == "knob") {
        for (x = [-32, 0, 32])
            translate([x, 3, 0]) knob_control_print();
        translate([-18, -22, 0]) knob_retainers(3);
    }
    if (control == "switch") {
        for (x = [-32, 0, 32])
            translate([x, 0, 0]) rocker_control_print();
    }
    if (control == "button") {
        for (x = [-32, 0, 32])
            translate([x, 3, 0]) button_control_print();
        for (i = [-1:1])
            translate([i * 31, -24, 0]) button_retainer();
    }
    if (control == "combo") {
        translate([-32, 3, 0]) knob_control_print();
        translate([0, 0, 0]) rocker_control_print();
        translate([32, 3, 0]) button_control_print();
        translate([0, -28, 0]) {
            knob_retainers();
            translate([27, 0, 0]) button_retainer();
        }
    }
}

module hub_grip() {
    difference() {
        union() {
            cylinder(d = 26, h = 3.2);
            cylinder(d = 18, h = 5.2);
        }
        cylinder(d = 8.2, h = 5.3);
    }
    for (angle = [0:45:315])
        rotate([0, 0, angle])
            translate([10.5, -1.1, 3])
                cube([4, 2.2, 1.2]);
}

if (part == "combo_body") combo_body();
if (part == "combo_parts") controls_for_layout("combo");
if (part == "knob_body") spinner_base("knob");
if (part == "knob_parts") controls_for_layout("knob");
if (part == "switch_body") spinner_base("switch");
if (part == "switch_parts") controls_for_layout("switch");
if (part == "button_body") spinner_base("button");
if (part == "button_parts") controls_for_layout("button");
if (part == "hub_grip") hub_grip();
if (part == "preview") {
    color([0.12, 0.35, 0.55]) combo_body();
    color([0.95, 0.58, 0.12]) {
        translate([0, lobe_offset, 0]) knob_control();
        rotate([0, 0, 120])
            translate([0, lobe_offset, 0]) rocker_control();
        rotate([0, 0, 240])
            translate([0, lobe_offset, 0]) button_control();
    }
}
