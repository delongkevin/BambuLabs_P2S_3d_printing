$fn = 48;
part = 0; // 0 full plate, 1 joint test, 2 collision sample, 3 individual
person_index = 0;
joint_angle = 0;
names = ["KEVIN", "BRITTANY", "BRYNLEE", "JULIET", "HANNAH"];
link_counts = [18, 17, 15, 15, 16];
pitch = 15;
hinge_x = 11.25;
hinge_z = 3.2;

module axle(radius, length) {
    rotate([90, 0, 0]) cylinder(r = radius, h = length, center = true);
}

module end_hook() {
    linear_extrude(height = 2.8)
        union() {
            difference() {
                translate([-7.5, 0]) circle(r = 6);
                translate([-7.5, 0]) circle(r = 3.5);
                translate([-9.2, -7]) square([3.4, 5]);
            }
            translate([-2.5, -2]) square([3.5, 4]);
        }
}

module end_loop() {
    linear_extrude(height = 2.8)
        union() {
            difference() {
                translate([15, 0]) circle(r = 6);
                translate([15, 0]) circle(r = 3.5);
            }
            translate([6.5, -2]) square([3.5, 4]);
        }
}

module link_body(incoming = true, outgoing = true, end_slot = false) {
    union() {
        difference() {
            linear_extrude(height = 2.8)
                hull()
                    for (x = [1, 6.5], y = [-6, 6])
                        translate([x, y]) circle(r = 1);
            if (end_slot)
                translate([2.25, -3.4, -0.1]) cube([3, 6.8, 3]);
        }
        if (outgoing) {
            for (side = [-1, 1]) {
                translate([hinge_x, side * 4.9, hinge_z]) axle(3.2, 2.4);
                translate([6, side < 0 ? -6.1 : 3.7, 0])
                    cube([hinge_x - 6, 2.4, 3.2]);
            }
            // Axle bridges the socket cavity between its own two outer ears.
            translate([hinge_x, 0, hinge_z]) axle(1.2, 10);
        }
        if (incoming)
            difference() {
                union() {
                    translate([hinge_x - pitch, 0, hinge_z]) axle(3.2, 6.2);
                    translate([hinge_x - pitch, -3.1, 0])
                        cube([pitch - hinge_x + 1, 6.2, 2.8]);
                }
                translate([hinge_x - pitch, 0, hinge_z]) axle(1.8, 6.4);
            }
    }
}

module link(character = "", incoming = true, outgoing = true, end_slot = false) {
    translate([0, 0, 6.4])
        mirror([0, 0, 1]) link_body(incoming, outgoing, end_slot);
    if (character != "")
        translate([3.75, 0, 6.39])
            linear_extrude(height = 1.61)
                resize([character == "I" ? 1.6 : 4.8, 7])
                    text(character, size = 10, font = "Arial:style=Bold",
                         halign = "center", valign = "center");
}

module bracelet(label, count) {
    first_letter = floor((count - len(label)) / 2);
    for (i = [0:count - 1])
        translate([i * pitch, 0, 0]) {
            link(i >= first_letter && i < first_letter + len(label)
                 ? label[i - first_letter] : "",
                 i > 0, i < count - 1, i == 0 || i == count - 1);
            translate([0, 0, 6.4])
                mirror([0, 0, 1]) {
                    if (i == 0) end_hook();
                    if (i == count - 1) end_loop();
                }
        }
}

if (part == 0)
    for (row = [0:4])
        translate([(262.5 - (link_counts[row] * pitch - 7.5)) / 2,
                   (4 - row) * 22 + 7, 0])
            bracelet(names[row], link_counts[row]);
else if (part == 1)
    bracelet("KE", 4);
else if (part == 3)
    bracelet(names[person_index], link_counts[person_index]);
else if (part == 2)
    intersection() {
        link("W", false, true);
        translate([hinge_x, 0, hinge_z])
            rotate([0, joint_angle, 0])
                translate([pitch - hinge_x, 0, -hinge_z])
                    link("W", true, false);
    }
