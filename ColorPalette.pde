// ============================================================
//  ColorPalette.pde
//  Manages colour mapping from photo + mood inputs.
//
//  KEY FIX: No longer switches colorMode inside the class.
//  All colours are stored and returned as plain RGB color values.
// ============================================================

class ColorPalette {

  color[] colors;
  float   valence, energy;

  ColorPalette(color[] photoColors, float valence, float energy) {
    this.valence = valence;
    this.energy  = energy;
    this.colors  = buildPalette(photoColors);
    println("ColorPalette built with " + colors.length + " colours.");
  }

  color[] buildPalette(color[] src) {
    color[] out = new color[src.length];
    for (int i = 0; i < src.length; i++) {
      // Extract RGB components
      float r = red(src[i]);
      float g = green(src[i]);
      float b = blue(src[i]);

      // Boost saturation: pull each channel away from the mean
      float mean = (r + g + b) / 3.0;
      float satBoost = map(valence, 0, 1, 0.8, 1.4);
      r = constrain(mean + (r - mean) * satBoost, 0, 255);
      g = constrain(mean + (g - mean) * satBoost, 0, 255);
      b = constrain(mean + (b - mean) * satBoost, 0, 255);

      // Brightness shift from energy
      float brightShift = map(energy, 0, 1, -30, 40);
      r = constrain(r + brightShift, 20, 255);
      g = constrain(g + brightShift, 20, 255);
      b = constrain(b + brightShift, 20, 255);

      float nr = r, ng = g, nb = b;

      out[i] = color(nr, ng, nb);

      // Brightness floor: gently lift colours that are too dark
      // to read against the dark background. Preserves hue identity.
      float bri = (nr + ng + nb) / 3.0;
      float minBrightness = 55;
      if (bri < minBrightness) {
        float lift = map(bri, 0, minBrightness, 0.35, 0.0);
        nr = constrain(nr + (minBrightness - nr) * lift, 0, 255);
        ng = constrain(ng + (minBrightness - ng) * lift, 0, 255);
        nb = constrain(nb + (minBrightness - nb) * lift, 0, 255);
        out[i] = color(nr, ng, nb);
      }
    }
    return out;
  }

  color pickColor(int idx) {
    return colors[idx % colors.length];
  }

  color baseColor() {
    return colors[0];
  }

  color lerpPalette(float t) {
    int   i  = constrain((int)(t * (colors.length-1)), 0, colors.length-2);
    float tt = (t * (colors.length-1)) - i;
    return lerpColor(colors[i], colors[i+1], tt);
  }
}
