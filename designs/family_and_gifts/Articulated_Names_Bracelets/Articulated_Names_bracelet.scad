// Thread the separate beads onto supplied adjustable breakaway bands.
$fn = 48;
names = ["KEVIN", "BRITTANY", "BRYNLEE", "JULIET", "HANNAH"];
bead_width = 7.5;
bead_height = 10.5;
bead_depth = 5.2;
channel_width = 6.8;
channel_height = 2.2;
pitch = 10;
row_pitch = 16;

module letter_bead(character) {
    difference() {
        linear_extrude(height = bead_depth)
            hull()
                for (x = [1, bead_width - 1], y = [1, bead_height - 1])
                    translate([x, y]) circle(r = 1);
        // Horizontal bridge roof prints above the open threading channel.
        translate([-0.1, (bead_height - channel_width) / 2, 1.4])
            cube([bead_width + 0.2, channel_width, channel_height]);
    }
    translate([bead_width / 2, bead_height / 2, bead_depth - 0.01])
        linear_extrude(height = 0.81)
            resize([character == "I" ? 1.6 : 4.8, 6.5])
                text(character, size = 10, font = "Arial:style=Bold",
                     halign = "center", valign = "center");
}

for (row = [0:len(names) - 1])
    for (i = [0:len(names[row]) - 1])
        translate([(77.5 - (len(names[row]) - 1) * pitch - bead_width) / 2
                   + i * pitch, (len(names) - 1 - row) * row_pitch, 0])
            letter_bead(names[row][i]);
