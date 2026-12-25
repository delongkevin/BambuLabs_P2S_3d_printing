// Print flat-back-down. Stand on the original 32 mm-deep bottom base.
$fn = 96;

module flat_backed_round_shape() {
    intersection() {
        children();
        translate([-30, -10, 0]) cube([60, 70, 30]);
    }
}

union() {
    import("Kevin_Brittany_Heart_300mm.stl", convexity = 10);

    // A flat rear face makes the upright tapered peg support-free when laid down.
    translate([150, 40, 0])
        color("#B5C5D8")
            flat_backed_round_shape() {
                union() {
                    rotate([-90, 0, 0]) cylinder(h = 4, r = 13);
                    translate([0, 3, 0])
                        rotate([-90, 0, 0]) cylinder(h = 37, r1 = 10, r2 = 2.5);
                }
            }
}
