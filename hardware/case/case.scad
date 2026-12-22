// KúuSense: preliminary EmotiBit case, a one-piece soft sleeve for flexible
// filament (TPU 95A). The device is pushed in through the top opening by
// stretching the rim, like a phone case. All sizes in mm.
//
// Export:  make case    (writes the STL file and preview images to out/)
// View:    view = "top" | "bottom" | "print"   (only changes the preview colour/pose)

include <logo_symbol.scad>

/* [Device] */
inner = [62, 25, 23];      // measured device size (length, width, height)
clearance = 0.2;           // snug: TPU holds the device by stretching

/* [Shell] */
wall = 2.0;
floor_t = 1.6;             // skin-side thickness
top_t = 1.6;               // rim thickness over the device
rim_w = 3.0;               // how far the top rim covers the device edge
plan_r = 5.5;              // corner radius seen from above
top_fillet = 3.0;          // rounded top edge
bottom_fillet = 1.5;       // rounded skin-side edge
cav_r = 2.0;               // cavity corner radius (device corners)

/* [Skin window] */
window = [44, 16];
window_r = 4;
window_dx = 0;
window_flare = 0.8;        // rounded-off edge against the skin

/* [USB opening, on the left short end] */
usb_on = true;
usb = [12, 7];             // width, height
usb_dy = 0;
usb_z = 5;                 // centre height above the inner floor

/* [Soft base with strap slots] */
base = [70, 50];           // footprint of the flared base (length, width)
base_r = 18;               // footprint corner radius (large = oval)
base_edge_t = 1.6;         // thickness at the outer edge
edge_round = 0.8;          // bevel on the skin-side edge
skirt_h = 5;               // where the flare meets the body wall
strap_w = 20;              // velcro strap width
strap_t = 3;               // slot width (strap thickness + play)
slot_inset = 5;            // slot centre distance from the base edge

/* [Branding] */
logo_h = 13;               // symbol height on the side
logo_relief = 0.6;
side_text = "KúuSense";
text_size = 5;
text_relief = 0.6;

view = "top";

$fn = 48;
eps = 0.01;

cav = [inner[0] + 2 * clearance, inner[1] + 2 * clearance, inner[2] + 2 * clearance];
outer = [cav[0] + 2 * wall, cav[1] + 2 * wall, floor_t + cav[2] + top_t];

module rrect(size, r) {
  rr = min(r, size[0] / 2 - eps, size[1] / 2 - eps);
  offset(r = rr) square([size[0] - 2 * rr, size[1] - 2 * rr], center = true);
}

function inset_at(z, h, rb, rt) =
  z < rb ? rb - sqrt(rb * rb - (rb - z) * (rb - z)) :
  z > h - rt ? rt - sqrt(rt * rt - (z - (h - rt)) * (z - (h - rt))) : 0;

// Rounded "soap bar": rounded corners in plan, filleted top and bottom edges.
module soft_body(size, r, rb, rt, steps = 10) {
  h = size[2];
  zs = concat([for (i = [0:steps]) rb * i / steps], [for (i = [0:steps]) h - rt + rt * i / steps]);
  hull() for (z = zs) {
    d = inset_at(z, h, rb, rt);
    translate([0, 0, min(z, h - eps)])
      linear_extrude(eps) rrect([size[0] - 2 * d, size[1] - 2 * d], r - d);
  }
}

// Flared skin-side base: thin at the edge, rising smoothly into the body.
module skirt() {
  hull() {
    // soft skin-side edge
    linear_extrude(eps) rrect([base[0] - 2 * edge_round, base[1] - 2 * edge_round], base_r - edge_round);
    translate([0, 0, edge_round]) linear_extrude(base_edge_t - edge_round) rrect(base, base_r);
    translate([0, 0, skirt_h]) linear_extrude(eps) rrect([outer[0], outer[1]], plan_r);
  }
}

module strap_slots() {
  for (s = [-1, 1])
    translate([0, s * (base[1] / 2 - slot_inset), -1])
      linear_extrude(skirt_h + 2) rrect([strap_w + 1, strap_t], strap_t / 2);
}

module side_logo() {
  zc = (skirt_h + outer[2] - top_fillet) / 2;
  translate([0, outer[1] / 2 - 0.3, zc]) rotate([90, 0, 180])
    linear_extrude(logo_relief + 0.3) scale(logo_h / logo_aspect) logo_symbol_unit();
}

module side_label() {
  zc = (skirt_h + outer[2] - top_fillet) / 2;
  translate([0, -outer[1] / 2 + 0.3, zc]) rotate([90, 0, 0])
    linear_extrude(text_relief + 0.3)
      text(side_text, size = text_size, halign = "center", valign = "center",
           font = "Liberation Sans:style=Bold");
}

module sleeve() {
  difference() {
    union() {
      soft_body(outer, plan_r, bottom_fillet, top_fillet);
      skirt();
      side_logo();
      if (side_text != "") side_label();
    }
    strap_slots();
    // device pocket
    translate([0, 0, floor_t]) linear_extrude(cav[2]) rrect(cav, cav_r);
    // top opening (the rim keeps the device in)
    translate([0, 0, floor_t + cav[2] - eps]) linear_extrude(top_t + 1)
      rrect([cav[0] - 2 * rim_w, cav[1] - 2 * rim_w], cav_r + 2);
    // skin window, flared so its edge is soft against the skin
    translate([window_dx, 0, 0]) {
      hull() {
        translate([0, 0, -eps]) linear_extrude(eps)
          rrect([window[0] + 2 * window_flare, window[1] + 2 * window_flare], window_r + window_flare);
        translate([0, 0, window_flare]) linear_extrude(eps) rrect(window, window_r);
      }
      translate([0, 0, -1]) linear_extrude(floor_t + 2) rrect(window, window_r);
    }
    if (usb_on)
      translate([-max(outer[0], base[0]) / 2 - 1, usb_dy, floor_t + usb_z])
        rotate([0, 90, 0]) linear_extrude(max(0, base[0] - outer[0]) / 2 + wall + 2)
          rrect([usb[1], usb[0]], 2);
  }
}

color(view == "print" ? "#1AAA76" : "#2B5DA6") sleeve();
