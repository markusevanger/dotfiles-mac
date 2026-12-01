// Christmas overlay (Ghostty custom-shader): sparse pixel snowflakes with
// unique 8-fold shapes, twinkling lights along the top, a snowbank tmux bar,
// and a pixel cottage with chimney smoke in the bottom right.

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

// cellSize: px per flake slot, px: screen px per snow "pixel",
// speed: px/sec, density: fraction of slots holding a flake.
float snowLayer(vec2 pos, float cellSize, float px, float speed, float density, float t) {
    pos.y -= t * speed;       // Ghostty's y points down, so subtracting falls downward
    // Gusty wind: velocity swings between calm and gusts (speed * 0..0.3).
    // This is its integral, so flakes speed up and slow down smoothly.
    pos.x -= speed * (0.15 * t - 0.286 * cos(0.35 * t) - 0.056 * cos(0.9 * t + 2.0));
    vec2 cell = floor(pos / cellSize);
    float h = hash(cell);
    if (h > density) return 0.0;

    vec2 center = (cell + 0.5 + (vec2(hash(cell + 1.3), hash(cell + 7.1)) - 0.5) * 0.5) * cellSize;
    center.x += sin(t * 0.8 + h * 60.0) * px * 3.0; // gentle sway
    vec2 q = floor((pos - center) / px + 0.5);      // snow-pixel coords

    // Fold into one octant: mirror x/y, then swap so a.x >= a.y.
    vec2 a = abs(q);
    if (a.y > a.x) a = a.yx;
    if (a.x > 2.0) return 0.0;

    float armLen  = 1.0 + floor(hash(cell + 2.9) * 2.0); // 1..2
    float diagLen = floor(hash(cell + 5.3) * 2.0);       // 0..1
    bool on = a.x == 0.0                                  // center
           || (a.y == 0.0 && a.x <= armLen)               // straight arms
           || (a.x == a.y && a.x <= diagLen)              // diagonal arms
           || (a.x <= armLen && hash(cell * 3.7 + a * vec2(13.1, 29.3)) < 0.2); // random branches
    return on ? 1.0 : 0.0;
}

float lum(vec3 c) { return dot(c, vec3(0.299, 0.587, 0.114)); }

float noise1(float x) {
    float i = floor(x), f = fract(x);
    return mix(hash(vec2(i, 0.0)), hash(vec2(i + 1.0, 0.0)), f * f * (3.0 - 2.0 * f));
}

// Snowbank tmux bar. tmux paints the status bar pure #ffffff, which nothing
// else uses (theme text is off-white #e6e5e5). A row is bar if 3 samples
// across 16px are all pure white, so stray white glyphs don't count.
bool isPureWhite(vec2 p) { return all(greaterThan(texture(iChannel0, p / iResolution.xy).rgb, vec3(0.995))); }
bool isBar(vec2 p) {
    return isPureWhite(p) && isPureWhite(p - vec2(8.0, 0.0)) && isPureWhite(p + vec2(8.0, 0.0));
}

// Pixelated white bumps rising above the bar's top edge, up to 14px.
// Returns true where a bump covers p.
bool drift(vec2 p, float t) {
    if (p.y < iResolution.y - 250.0) return false;        // bar is always near the bottom
    float x = floor(p.x / 2.0) * 2.0;                     // 2px columns
    float grow = 0.75 + 0.25 * sin(t * 0.05);      // slowly builds and settles
    float h = floor(grow * (4.0 + 7.0 * noise1(x / 60.0) + 3.0 * noise1(x / 13.0)) / 2.0) * 2.0;
    for (int d = 1; d <= 14; d++) {                        // distance down to the bar
        if (float(d) > h) return false;
        if (isBar(p + vec2(0.0, float(d)))) return true;
    }
    return false;
}

// Sagging wire of twinkling pixel bulbs along the top edge.
// Returns (color, coverage).
vec4 lights(vec2 p, float t) {
    const float span = 200.0, spacing = 50.0; // wire anchor distance, bulb distance
    float u = fract(p.x / span);
    float wireY = 2.0 + 16.0 * u * (1.0 - u);  // 2..6px sag

    float i = floor(p.x / spacing);
    float bx = (i + 0.5) * spacing;
    float bu = fract(bx / span);
    float by = 2.0 + 16.0 * bu * (1.0 - bu);

    float k = mod(i, 4.0);
    vec3 c = k < 1.0 ? vec3(0.95, 0.18, 0.32)   // red
           : k < 2.0 ? vec3(0.04, 0.80, 0.50)   // green
           : k < 3.0 ? vec3(1.00, 0.82, 0.30)   // gold
           :           vec3(0.40, 0.60, 1.00);  // blue
    float b = 0.3 + 0.7 * smoothstep(-0.2, 0.6,
              sin(t * (0.8 + 1.5 * hash(vec2(i, 9.0))) + 6.28 * hash(vec2(i, 5.0))));

    // Bulb on a 2px grid: 1-pixel cap, then a 3x3 body with a 1-pixel tip.
    vec2 q = vec2(floor((p.x - bx) / 2.0 + 0.5), floor((p.y - by) / 2.0));
    if (q.y == 0.0 && q.x == 0.0) return vec4(vec3(0.3), 1.0);
    if (q.y >= 1.0 && q.y <= 3.0 && abs(q.x) <= 1.0) return vec4(c * b, 1.0);
    if (q.y == 4.0 && q.x == 0.0) return vec4(c * b, 1.0);

    if (abs(p.y - wireY) < 1.0) return vec4(0.12, 0.30, 0.16, 0.7);

    float glow = exp(-length(p - vec2(bx, by + 5.0)) / 5.0) * 0.35 * b;
    return vec4(c, glow);
}

// Any pure-white pixel in a 32px span: true inside the bar even where glyphs
// cover some samples, false on the dark terminal above it.
bool rowWhite(float x, float y) {
    for (int k = -2; k <= 2; k++)
        if (isPureWhite(vec2(x + float(k) * 8.0, y))) return true;
    return false;
}

// Pixel cottage in 3/4 view with chimney smoke, sitting on the bar near the
// right edge. Sprite is 23 cols x 20 rows (top-down):
//   rows 1-6   chimney (cols 15-16)
//   rows 5-9   front gable (apex col 5) + snowy roof plane receding right
//   rows 10-19 front wall (cols 1-9, lit) + side wall (cols 10-21, shaded)
// Returns (color, coverage).
vec4 cottage(vec2 p, float t) {
    const float S = 3.0;                        // screen px per sprite pixel
    float x0 = iResolution.x - 220.0;           // sprite's left edge
    if (p.x < x0 - 4.0 * S || p.x > x0 + 40.0 * S || p.y < iResolution.y - 400.0) return vec4(0.0);

    // Bar (plus its white padding) runs to the window bottom: scan up for its top.
    float xs = x0 + 11.5 * S;
    float y = iResolution.y - 0.5;
    if (!rowWhite(xs, y)) return vec4(0.0);    // no bar, no cottage
    for (int i = 0; i < 200 && rowWhite(xs, y - 1.0); i++) y -= 1.0;
    float top = y - 0.5 - 20.0 * S;             // bottom row rests on the bar

    vec2 s = floor((p - vec2(x0, top)) / S);
    float c = s.x, r = s.y;
    float plank = mod(r, 2.0);                  // alternating log rows
    vec3 snow = vec3(0.96, 0.97, 1.0), snowShade = vec3(0.80, 0.86, 0.95);
    vec3 trim = vec3(0.65, 0.13, 0.16), door = vec3(0.28, 0.15, 0.10);
    vec3 front = mix(vec3(0.58, 0.35, 0.20), vec3(0.50, 0.30, 0.17), plank);
    vec3 side  = mix(vec3(0.42, 0.25, 0.15), vec3(0.36, 0.21, 0.12), plank);
    vec3 brick = mix(vec3(0.52, 0.23, 0.16), vec3(0.42, 0.18, 0.13), plank);
    float flicker = 0.85 + 0.15 * sin(t * 7.0 + sin(t * 3.1) * 2.0);
    vec3 glow = vec3(1.0, 0.80, 0.35) * flicker;

    // Snow heaped along the base (cleared in front of the door).
    float heap = (c >= 2.0 && c <= 4.0) ? 0.0 : floor(hash(vec2(c, 3.0)) * 2.5);
    if (c >= 0.0 && c <= 22.0 && r <= 19.0 && r >= 20.0 - heap) return vec4(snow, 1.0);

    if (c >= 15.0 && c <= 16.0 && r >= 1.0 && r <= 6.0)        // chimney
        return vec4(r == 1.0 ? snow : brick, 1.0);

    if (r >= 5.0 && r <= 9.0) {
        float k = r - 5.0;
        if (c >= 5.0 - k && c <= 5.0 + k) {                    // front gable
            if (c == 5.0 - k) return vec4(snow, 1.0);         // snowy outer edge
            if (c == 5.0 + k) return vec4(trim, 1.0);         // edge against roof
            return vec4(front, 1.0);
        }
        if (c > 5.0 + k && c <= 17.0 + k)                      // roof plane
            return vec4(r == 9.0 ? trim : r == 8.0 ? snowShade : snow, 1.0);
    }

    if (r >= 10.0 && r <= 19.0) {
        if (c >= 1.0 && c <= 9.0) {                            // front wall: door + window
            if (c >= 2.0 && c <= 4.0 && r >= 12.0)
                return vec4(c == 4.0 && r == 16.0 ? vec3(0.9, 0.75, 0.3) : door, 1.0);
            if (c >= 6.0 && c <= 8.0 && r >= 12.0 && r <= 14.0)
                return vec4(r == 13.0 || c == 7.0 ? door : glow, 1.0);
            return vec4(front, 1.0);
        }
        if (c >= 10.0 && c <= 21.0) {                          // side wall, 1 window
            bool win = r >= 12.0 && r <= 14.0 && c >= 14.0 && c <= 16.0;
            bool mullion = r == 13.0 || c == 15.0;
            if (win) return vec4(mullion ? door : glow, 1.0);
            return vec4(side, 1.0);
        }
    }

    // Smoke: 4 puffs rising from the chimney, drifting with the wind, fading.
    vec2 pq = (floor(p / S) + 0.5) * S;
    float smoke = 0.0;
    for (int i = 0; i < 4; i++) {
        float ph = fract(t * 0.18 + float(i) * 0.25);
        vec2 ctr = vec2(x0 + 16.0 * S + ph * 10.0 * S + sin(ph * 6.0 + float(i)) * S,
                        top - ph * 22.0 * S);
        if (length(pq - ctr) < (0.8 + ph * 1.8) * S)
            smoke = max(smoke, 0.45 * (1.0 - ph) * smoothstep(0.0, 0.08, ph));
    }
    return vec4(vec3(0.78, 0.78, 0.82), smoke);
}

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
    vec4 term = texture(iChannel0, fragCoord / iResolution.xy);
    float t = iTime;
    vec3 col = term.rgb;
    float a = term.a;

    // Hide effects behind text: fade them out where the terminal pixel is bright.
    float mask = 1.0 - smoothstep(0.12, 0.3, lum(term.rgb));

    // Snowbank: white bumps on top of the white tmux bar. Never over text.
    if (mask > 0.5 && drift(fragCoord, t)) {
        col = vec3(1.0);
        a = 1.0;
    }

    float snow = max(snowLayer(fragCoord, 110.0, 2.0, 30.0, 0.06, t) * 0.18,  // far
                     snowLayer(fragCoord, 170.0, 2.0, 50.0, 0.08, t) * 0.35)  // near
               * mask;
    col = mix(col, vec3(1.0), snow);
    a = max(a, snow);

    vec4 l = lights(fragCoord, t);
    l.a *= mask;
    col = mix(col, l.rgb, l.a);
    a = max(a, l.a);

    vec4 h = cottage(fragCoord, t);
    h.a *= step(0.5, mask);                     // never over text
    col = mix(col, h.rgb, h.a);
    a = max(a, h.a);

    fragColor = vec4(col, a);
}
