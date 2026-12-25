include <Kevin_Brittany_Ring_Holder_EndTable_180mm.scad>

module floating_heart_dot(x, letter_top) {
    // The rear-only web leaves a 7.6 mm recess behind the front gap.
    translate([x - 1.6, letter_top - 1.2, 0])
        cube([3.2, 6.2, 2.4]);
    translate([x, letter_top + 2, 0])
        linear_extrude(height = 10)
            resize([8, 7]) translate([0, 17]) heart_path();
}

floating_heart_dot(121.338, 126);
floating_heart_dot(61.055, 29);
