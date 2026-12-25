$fn = 96;
use <Kevin_Brittany_Heart_300mm.scad>

module name(label, width, height, x, y) {
    translate([x, y, 0])
        linear_extrude(height = 10)
            resize([width, height])
                text(label, size = 30, font = "Arial:style=Bold",
                     halign = "left", valign = "bottom");
}

module ring_peg() {
    translate([90, 27, 0])
        intersection() {
            union() {
                scale([1.25, 1, 1])
                    rotate([-90, 0, 0]) cylinder(h = 4, r = 8);
                translate([0, 3, 0])
                    hull() {
                        rotate([-90, 0, 0]) cylinder(h = 2, r = 6.5);
                        translate([0, 18, 0])
                            rotate([-90, 0, 0]) cylinder(h = 1, r = 4.2);
                        translate([0, 37, 0])
                            rotate([-90, 0, 0]) sphere(r = 2.4);
                    }
            }
            translate([-11, -1, 0]) cube([22, 43, 12]);
        }
}

union() {
    linear_extrude(height = 30)
        hull()
            for (x = [3, 177], y = [3, 5])
                translate([x, y]) circle(r = 3);

    name("BRITTANY", 163.2, 23, 8.4, 6);
    name("KEVIN", 123, 26, 28.5, 100);
    translate([8.4, 6, 0]) cube([163.2, 2, 4]);
    translate([28.5, 100, 0]) cube([123, 2, 4]);

    linear_extrude(height = 8)
        translate([90, 75])
            difference() {
                scale([2.25, 2.5]) heart_path();
                offset(r = -4) scale([2.25, 2.5]) heart_path();
            }
    color("#B5C5D8") ring_peg();
}
