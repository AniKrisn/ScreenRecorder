#!/usr/bin/env python3
"""Generate a film clapperboard app icon for ScreenRecorder."""

from PIL import Image, ImageDraw
import os, subprocess

SIZE = 1024
PAD = 100  # padding from edges
R = 80     # corner radius

img = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
draw = ImageDraw.Draw(img)

# Background: rounded rectangle with dark gradient feel
draw.rounded_rectangle(
    [PAD, PAD, SIZE - PAD, SIZE - PAD],
    radius=R,
    fill=(30, 30, 35),
)

# --- Clapperboard top (hinged stripes) ---
clap_top = PAD + 40
clap_bottom = clap_top + 160
clap_left = PAD + 60
clap_right = SIZE - PAD - 60

# Draw the clapper top background
draw.rounded_rectangle(
    [clap_left, clap_top, clap_right, clap_bottom],
    radius=20,
    fill=(45, 45, 50),
)

# Diagonal stripes on clapper
stripe_colors = [(240, 60, 60), (45, 45, 50)]
stripe_width = 70
for i in range(14):
    color = stripe_colors[i % 2]
    x_start = clap_left + i * stripe_width - 200
    points = [
        (x_start, clap_top),
        (x_start + stripe_width, clap_top),
        (x_start + stripe_width + (clap_bottom - clap_top), clap_bottom),
        (x_start + (clap_bottom - clap_top), clap_bottom),
    ]
    draw.polygon(points, fill=color)

# Clip stripes to clapper shape by re-drawing the rounded rect as a mask
mask = Image.new("L", (SIZE, SIZE), 0)
mask_draw = ImageDraw.Draw(mask)
mask_draw.rounded_rectangle(
    [clap_left, clap_top, clap_right, clap_bottom],
    radius=20,
    fill=255,
)
# Apply mask: set alpha to 0 outside clapper region for the stripes
bg = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
draw_bg = ImageDraw.Draw(bg)
draw_bg.rounded_rectangle(
    [PAD, PAD, SIZE - PAD, SIZE - PAD],
    radius=R,
    fill=(30, 30, 35),
)
img = Image.composite(img, bg, mask=mask.point(lambda p: 255).convert("L"))
# Simpler: just paste the clapper with mask
clapper_layer = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
clapper_draw = ImageDraw.Draw(clapper_layer)
for i in range(14):
    color = stripe_colors[i % 2]
    x_start = clap_left + i * stripe_width - 200
    points = [
        (x_start, clap_top),
        (x_start + stripe_width, clap_top),
        (x_start + stripe_width + (clap_bottom - clap_top), clap_bottom),
        (x_start + (clap_bottom - clap_top), clap_bottom),
    ]
    clapper_draw.polygon(points, fill=color + (255,))

# Restart with a clean image
img = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
draw = ImageDraw.Draw(img)

# Background rounded rect
draw.rounded_rectangle(
    [PAD, PAD, SIZE - PAD, SIZE - PAD],
    radius=R,
    fill=(30, 30, 35),
)

# Paste clapper stripes masked to clapper region
img.paste(clapper_layer, mask=mask)

draw = ImageDraw.Draw(img)

# --- Clapperboard body (screen area) ---
body_top = clap_bottom + 10
body_bottom = SIZE - PAD - 60
body_left = clap_left
body_right = clap_right

draw.rounded_rectangle(
    [body_left, body_top, body_right, body_bottom],
    radius=20,
    fill=(50, 50, 58),
)

# Inner "screen" area
screen_margin = 20
draw.rounded_rectangle(
    [body_left + screen_margin, body_top + screen_margin,
     body_right - screen_margin, body_bottom - screen_margin],
    radius=12,
    fill=(20, 20, 25),
)

# --- Red record dot in center of screen ---
dot_radius = 55
cx = SIZE // 2
cy = (body_top + body_bottom) // 2
draw.ellipse(
    [cx - dot_radius, cy - dot_radius, cx + dot_radius, cy + dot_radius],
    fill=(230, 50, 50),
)

# Highlight on record dot
hl_r = 20
draw.ellipse(
    [cx - hl_r - 15, cy - hl_r - 18, cx - hl_r + 5, cy - hl_r + 2],
    fill=(255, 120, 120, 180),
)

# --- Small webcam circle (bottom-left of screen) ---
cam_r = 28
cam_cx = body_left + screen_margin + 50
cam_cy = body_bottom - screen_margin - 50
# Outer ring
draw.ellipse(
    [cam_cx - cam_r - 3, cam_cy - cam_r - 3, cam_cx + cam_r + 3, cam_cy + cam_r + 3],
    fill=(255, 255, 255, 200),
)
# Inner fill
draw.ellipse(
    [cam_cx - cam_r, cam_cy - cam_r, cam_cx + cam_r, cam_cy + cam_r],
    fill=(80, 130, 200),
)
# Simple person silhouette in webcam circle
# Head
head_r = 9
draw.ellipse(
    [cam_cx - head_r, cam_cy - cam_r + 6, cam_cx + head_r, cam_cy - cam_r + 6 + head_r * 2],
    fill=(200, 210, 230),
)
# Shoulders
draw.ellipse(
    [cam_cx - 18, cam_cy + 2, cam_cx + 18, cam_cy + cam_r + 10],
    fill=(200, 210, 230),
)

# Save as PNG
png_path = os.path.join(os.path.dirname(__file__), "build", "icon.png")
os.makedirs(os.path.dirname(png_path), exist_ok=True)
img.save(png_path, "PNG")
print(f"Saved PNG: {png_path}")

# Convert to .icns using iconutil
iconset_dir = os.path.join(os.path.dirname(__file__), "build", "AppIcon.iconset")
os.makedirs(iconset_dir, exist_ok=True)

sizes = [16, 32, 64, 128, 256, 512, 1024]
for s in sizes:
    resized = img.resize((s, s), Image.LANCZOS)
    resized.save(os.path.join(iconset_dir, f"icon_{s}x{s}.png"))
    # @2x variants
    if s <= 512:
        resized2x = img.resize((s * 2, s * 2), Image.LANCZOS)
        resized2x.save(os.path.join(iconset_dir, f"icon_{s}x{s}@2x.png"))

# Rename to match Apple's expected naming
renames = {
    "icon_16x16.png": "icon_16x16.png",
    "icon_16x16@2x.png": "icon_16x16@2x.png",
    "icon_32x32.png": "icon_32x32.png",
    "icon_32x32@2x.png": "icon_32x32@2x.png",
    "icon_64x64.png": "icon_32x32@2x.png",  # 64 = 32@2x
    "icon_128x128.png": "icon_128x128.png",
    "icon_128x128@2x.png": "icon_128x128@2x.png",
    "icon_256x256.png": "icon_256x256.png",
    "icon_256x256@2x.png": "icon_256x256@2x.png",
    "icon_512x512.png": "icon_512x512.png",
    "icon_512x512@2x.png": "icon_512x512@2x.png",
}

# iconutil expects specific filenames
import shutil
clean_iconset = os.path.join(os.path.dirname(__file__), "build", "ScreenRecorder.iconset")
if os.path.exists(clean_iconset):
    shutil.rmtree(clean_iconset)
os.makedirs(clean_iconset)

icon_sizes = [
    (16, 1), (16, 2), (32, 1), (32, 2),
    (128, 1), (128, 2), (256, 1), (256, 2),
    (512, 1), (512, 2),
]
for base, scale in icon_sizes:
    pixel_size = base * scale
    resized = img.resize((pixel_size, pixel_size), Image.LANCZOS)
    if scale == 1:
        name = f"icon_{base}x{base}.png"
    else:
        name = f"icon_{base}x{base}@2x.png"
    resized.save(os.path.join(clean_iconset, name))

# Remove old iconset dir
shutil.rmtree(iconset_dir)

# Run iconutil
icns_path = os.path.join(os.path.dirname(__file__), "build", "AppIcon.icns")
result = subprocess.run(
    ["iconutil", "-c", "icns", clean_iconset, "-o", icns_path],
    capture_output=True, text=True,
)
if result.returncode == 0:
    print(f"Saved ICNS: {icns_path}")
    shutil.rmtree(clean_iconset)
else:
    print(f"iconutil failed: {result.stderr}")
