// Flat-backed letter tiles with captive swivel pins; dimensions in millimeters.
$fn = 64;
names = ["KEVIN", "BRITTANY", "BRYNLEE", "JULIET", "HANNAH"];
test_pair = false;
collision_check = false;
joint_angle = 0;
tile_width = 18;
tile_height = 24;
tile_depth = 2.8;
pitch = 29;
row_pitch = 35;
pin_x = 23.5;
pin_y = 12;
radial_clearance = 0.55;
pin_radius = 1.4;
flange_radius = 2.9;
socket_radius = 4.8;
neck_radius = pin_radius + radial_clearance;
lower_bore_radius = flange_radius + radial_clearance;
socket_top = 3.6;
head_start = 4.15;
head_top = 5.85;
arm_top = 7.45;

module tile_outline() {
    hull()
        for (x = [1.5, tile_width - 1.5], y = [1.5, tile_height - 1.5])
            translate([x, y]) circle(r = 1.5);
}

module pin() {
    cylinder(h = 1.2, r = flange_radius);
    cylinder(h = head_start + 0.02, r = pin_radius);
    translate([0, 0, head_start])
        cylinder(h = 1.5, r1 = pin_radius, r2 = flange_radius);
    translate([0, 0, head_start + 1.5 - 0.01])
        cylinder(h = head_top - head_start - 1.5 + 0.01, r = flange_radius);
}

module socket() {
    difference() {
        cylinder(h = socket_top, r = socket_radius);
        translate([0, 0, -0.01])
            cylinder(h = 1.76, r = lower_bore_radius);
        translate([0, 0, 1.75])
            cylinder(h = 1.5, r1 = lower_bore_radius, r2 = neck_radius);
        translate([0, 0, 3.24])
            cylinder(h = socket_top - 3.24 + 0.02, r = neck_radius);
    }
}

module letter_tile(character, left_joint, right_joint) {
    union() {
        linear_extrude(height = tile_depth) tile_outline();
        translate([tile_width / 2, tile_height / 2, tile_depth - 0.01])
            color("#A8BAD0")
            linear_extrude(height = 1.21)
                resize([character == "I" ? 4 : 12, 14])
                    text(character, size = 16, font = "Arial:style=Bold",
                         halign = "center", valign = "center");
        if (left_joint) {
            translate([-5.5, pin_y, 0]) socket();
            translate([-1.2, pin_y - 1.8, 0])
                cube([2.2, 3.6, socket_top]);
        }
        if (right_joint) {
            translate([pin_x, pin_y, 0]) pin();
            translate([tile_width - 2.8, pin_y - 1.6, 0])
                cube([2.8, 3.2, arm_top]);
            // This short bridge joins the pin head to its own tile above the socket.
            translate([tile_width - 1, pin_y - 1.6, head_top - 0.01])
                cube([pin_x - tile_width + 1, 3.2, arm_top - head_top + 0.01]);
        }
    }
}

module name_chain(label) {
    for (i = [0:len(label) - 1])
        translate([i * pitch, 0, 0])
            letter_tile(label[i], i > 0, i < len(label) - 1);
}

if (collision_check) {
    intersection() {
        letter_tile("K", false, true);
        translate([pin_x, pin_y, 0])
            rotate([0, 0, joint_angle])
                translate([pitch - pin_x, -pin_y, 0])
                    letter_tile("E", true, false);
    }
} else if (test_pair) {
    name_chain("KE");
} else {
    for (row = [0:len(names) - 1]) {
        width = tile_width + (len(names[row]) - 1) * pitch;
        translate([(221 - width) / 2, (len(names) - 1 - row) * row_pitch, 0])
            name_chain(names[row]);
    }
}
