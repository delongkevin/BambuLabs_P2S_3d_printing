$fn = 64;

pin_diameters = [4.0, 4.1, 4.2, 4.3, 4.4, 4.5];
pin_labels = [40, 41, 42, 43, 44, 45];
pin_length = 8;
tip_length = 0.8;
tip_diameter = 1.6;
head_diameter = 7;
head_thickness = 1.2;
label_height = 0.25;
spacing_x = 12;
spacing_y = 12;

module fit_pin(diameter, label) {
    union() {
        cylinder(d1 = tip_diameter, d2 = diameter, h = tip_length);
        translate([0, 0, tip_length])
            cylinder(d = diameter, h = pin_length - tip_length);
        translate([0, 0, pin_length])
            cylinder(d = head_diameter, h = head_thickness);
        translate([0, 0, pin_length + head_thickness])
            linear_extrude(height = label_height)
                text(str(label), size = 1.7, font = "Arial:style=Bold",
                     halign = "center", valign = "center");
    }
}

for (i = [0 : len(pin_diameters) - 1]) {
    column = i % 3;
    row = floor(i / 3);
    translate([column * spacing_x, row * spacing_y, 0])
        fit_pin(pin_diameters[i], pin_labels[i]);
}
