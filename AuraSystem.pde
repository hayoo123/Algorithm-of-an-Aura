// ============================================================
//  AuraSystem.pde
//  Two-tier particle system with lifecycle and drift control.
//  Energy  → particle lifespan + orbit speed
//  Focus   → orbit drift discipline
//  Centroid → base orbit speed
// ============================================================

class AuraSystem {

  ColorPalette         palette;
  ArrayList<AuraShape> shapes;
  ArrayList<AuraShape> nuances;
  float[] primaryWeights;
  float[] accentWeights;
  color[] nColors;
  float[] nWeights;
  float   pitch, volume, centroid, energy, focus;
  float   pulseAngle  = 0;
  float   glowAngle   = 0;

  // Derived from sliders
  float   driftScale;   // focus → 1.0 (tight) to 5.0 (wild)
  int     mainMaxAge;   // energy → short or long lifespan
  int     nuanceMaxAge;
  float   speedMult;    // energy → overall speed multiplier

  AuraSystem(ColorPalette pal, float[] pWeights,
             color[] nuanceColors, float[] nuanceWeights,
             float pitch, float volume,
             float centroid, float energy, float focus) {
    this.palette = pal;
    this.primaryWeights = pWeights;
    this.nColors  = nuanceColors;
    this.nWeights = nuanceWeights;
    this.pitch    = pitch;
    this.volume   = volume;
    this.centroid = centroid;
    this.energy   = energy;
    this.focus    = focus;

    // ── Derive slider parameters ──
    // Focus: 0=scattered (high drift), 1=focused (low drift)
    driftScale = map(focus, 0, 1, 5.0, 0.8);

    // Energy: 0=calm (long life, slow), 1=energetic (short life, fast)
    // Minimum 6 seconds even at max energy so particles don't blink
    mainMaxAge   = (int) map(energy, 0, 1, 900, 480);   // 15s → 8s
    nuanceMaxAge = (int) map(energy, 0, 1, 600, 360);   // 10s → 6s
    speedMult    = map(energy, 0, 1, 0.7, 1.4);

    // Build accent-only weights (skip dominant color index 0)
    accentWeights = new float[max(pWeights.length - 1, 1)];
    for (int i = 1; i < pWeights.length; i++) {
      accentWeights[i-1] = pWeights[i];
    }

    // ── Spawn main shapes ──
    int mainCount = (int) map(energy, 0, 1, 14, 50);
    shapes = new ArrayList<AuraShape>();
    for (int i = 0; i < mainCount; i++) {
      shapes.add(spawnMainShape());
    }

    // ── Spawn nuance + dust ──
    nuances = new ArrayList<AuraShape>();
    if (nColors.length > 0) {
      int nuanceCount = (int) map(energy, 0, 1, 30, 80);
      for (int i = 0; i < nuanceCount; i++) {
        nuances.add(spawnNuance());
      }
      int dustCount = (int) map(energy, 0, 1, 15, 40);
      for (int i = 0; i < dustCount; i++) {
        nuances.add(spawnDust());
      }
    }

    println("AuraSystem: " + shapes.size() + " main, " + nuances.size() +
            " nuance+dust | drift=" + nf(driftScale,1,1) +
            " maxAge=" + mainMaxAge + " speedMult=" + nf(speedMult,1,1));
  }

  // ── Weighted colour pick ──
  int weightedColorPick(float[] weights) {
    float total = 0;
    for (float w : weights) total += w;
    if (total <= 0) return 0;
    float target = random(total);
    float cumul = 0;
    for (int i = 0; i < weights.length; i++) {
      cumul += weights[i];
      if (cumul >= target) return i;
    }
    return weights.length - 1;
  }

  // ── Spawn a main shape ──
  AuraShape spawnMainShape() {
    float angle  = random(TWO_PI);
    float maxR   = map(focus, 0, 1, width * 0.7, width * 0.28);
    float minR   = 80;
    float radius = random(minR, max(minR + 20, maxR)) * random(0.6, 1.4);
    float cx     = width/2  + cos(angle) * radius;
    float cy     = height/2 + sin(angle) * radius;

    // Depth: further = bigger (expanding energy)
    float depthT  = constrain(radius / (width * 0.5), 0, 1);
    float baseSz  = map(volume, 0, 1, 6, 50);
    float sz      = baseSz * map(depthT, 0, 1, 0.4, 1.3) * random(0.5, 1.8);
    if (random(1) < 0.08) sz *= random(0.3, 2.5);  // outlier

    float sp = map(centroid, 0, 1, 0.0005, 0.003) * speedMult * random(0.6, 1.4);
    float al = map(depthT, 0, 1, 210, 70) * random(0.7, 1.2);

    // Shape type
    int dominantType = (pitch < 0.33) ? 0 : (pitch < 0.66) ? 1 : 2;
    int type;
    float roll = random(1);
    if      (roll < 0.55) type = dominantType;
    else if (roll < 0.75) type = (dominantType + 1) % 3;
    else if (roll < 0.90) type = (dominantType + 2) % 3;
    else                  type = 3;

    // Colour: accent-weighted, 15% chance of dominant
    int colIdx;
    if (random(1) < 0.15) { colIdx = 0; }
    else { colIdx = 1 + weightedColorPick(accentWeights);
           colIdx = constrain(colIdx, 1, primaryWeights.length - 1); }
    color c = palette.pickColor(colIdx);

    return new AuraShape(cx, cy, sz, type, sp, angle, radius, c,
                          al, driftScale, mainMaxAge + (int)random(-60, 60), false);
  }

  // Respawn variant — born at center
  AuraShape respawnMainShape() {
    AuraShape s = spawnMainShape();
    // Override: born from center, age 0
    return new AuraShape(width/2, height/2, s.baseSize, s.shapeType, s.baseMoveSpeed,
                          s.orbitAngle, s.baseOrbitRadius, s.shapeColor,
                          s.baseAlpha, s.driftScale, s.maxAge, true);
  }

  // ── Spawn nuance particle ──
  AuraShape spawnNuance() {
    float angle  = random(TWO_PI);
    float maxR   = map(focus, 0, 1, width * 0.65, width * 0.30);
    float radius = random(50, max(70, maxR)) * random(0.5, 1.5);
    float cx     = width/2  + cos(angle) * radius;
    float cy     = height/2 + sin(angle) * radius;
    float depthT = constrain(radius / (width * 0.5), 0, 1);
    float sz     = random(2, 10) * map(depthT, 0, 1, 0.5, 1.4) * random(0.6, 1.6);
    float sp     = map(centroid, 0, 1, 0.001, 0.004) * speedMult * random(0.6, 1.4);
    float al     = map(depthT, 0, 1, 80, 25) * random(0.7, 1.3);
    int colIdx   = weightedColorPick(nWeights);
    colIdx = constrain(colIdx, 0, nColors.length - 1);
    color c = nColors[colIdx];

    return new AuraShape(cx, cy, sz, 0, sp, angle, radius, c,
                          al, driftScale * 1.2, nuanceMaxAge + (int)random(-40, 40), false);
  }

  AuraShape respawnNuance() {
    AuraShape s = spawnNuance();
    return new AuraShape(width/2, height/2, s.baseSize, s.shapeType, s.baseMoveSpeed,
                          s.orbitAngle, s.baseOrbitRadius, s.shapeColor,
                          s.baseAlpha, s.driftScale, s.maxAge, true);
  }

  // ── Spawn dust ──
  AuraShape spawnDust() {
    float angle  = random(TWO_PI);
    float radius = random(30, width * 0.75) * random(0.4, 1.6);
    float cx     = width/2  + cos(angle) * radius;
    float cy     = height/2 + sin(angle) * radius;
    float sz     = random(1.5, 5);
    float sp     = map(centroid, 0, 1, 0.0002, 0.0015) * speedMult * random(0.5, 1.5);
    float al     = random(12, 40);
    int colIdx   = weightedColorPick(nWeights);
    colIdx = constrain(colIdx, 0, nColors.length - 1);
    color c = nColors[colIdx];

    return new AuraShape(cx, cy, sz, 0, sp, angle, radius, c,
                          al, driftScale * 0.5, nuanceMaxAge * 2 + (int)random(-60, 60), false);
  }

  AuraShape respawnDust() {
    AuraShape s = spawnDust();
    return new AuraShape(width/2, height/2, s.baseSize, s.shapeType, s.baseMoveSpeed,
                          s.orbitAngle, s.baseOrbitRadius, s.shapeColor,
                          s.baseAlpha, s.driftScale, s.maxAge, true);
  }

  void update() {
    pulseAngle += 0.018;
    glowAngle  += 0.002;

    // Update and respawn dead main shapes — respawns emerge from center
    for (int i = shapes.size() - 1; i >= 0; i--) {
      shapes.get(i).update();
      if (shapes.get(i).isDead()) {
        shapes.set(i, respawnMainShape());
      }
    }

    // Update and respawn dead nuance/dust — respawns emerge from center
    for (int i = nuances.size() - 1; i >= 0; i--) {
      nuances.get(i).update();
      if (nuances.get(i).isDead()) {
        nuances.set(i, random(1) < 0.7 ? respawnNuance() : respawnDust());
      }
    }

    // ── Colour-based interaction (main shapes only) ──
    // Similar hues attract, different hues repel
    float interactRange = 250;

    for (int i = 0; i < shapes.size(); i++) {
      AuraShape a = shapes.get(i);
      if (a.alpha < 5) continue;

      for (int j = i + 1; j < shapes.size(); j++) {
        AuraShape b = shapes.get(j);
        if (b.alpha < 5) continue;

        float dx = b.x - a.x;
        float dy = b.y - a.y;
        float d  = sqrt(dx*dx + dy*dy);

        if (d < 1 || d > interactRange) continue;

        float nx = dx / d;
        float ny = dy / d;

        float hueDist = abs(a.shapeHue - b.shapeHue);
        if (hueDist > 180) hueDist = 360 - hueDist;

        float forceMag = 0;

        if (hueDist < 40) {
          // Similar colours: attract with equilibrium zone
          // < 22px: repel (too close)
          // 22-45px: dead zone (at rest, no force)
          // > 45px: attract (pull together)
          if (d < 22) {
            forceMag = -0.5;
          } else if (d > 45) {
            forceMag = map(d, 45, interactRange, 0.4, 0.08);
          }
          // 22-45px: forceMag stays 0 — equilibrium
        } else if (hueDist > 60) {
          forceMag = -map(d, 0, interactRange, 0.45, 0.05);
        }

        a.forceX += nx * forceMag;
        a.forceY += ny * forceMag;
        b.forceX -= nx * forceMag;
        b.forceY -= ny * forceMag;
      }
    }
  }

  void display() {
    // ── Organic breathing centre glow ──
    color dominant = palette.colors[0];
    int numSec = max(palette.colors.length - 1, 1);
    float drift = glowAngle % (TWO_PI * numSec);
    float seg = drift / TWO_PI;
    int secIdx = 1 + (int) seg % numSec;
    if (secIdx >= palette.colors.length) secIdx = 1;
    int secNext = 1 + ((int) seg + 1) % numSec;
    if (secNext >= palette.colors.length) secNext = 1;
    float segFrac = seg - (int) seg;
    color secondary = lerpColor(palette.colors[secIdx], palette.colors[secNext], segFrac);
    float breathe = map(sin(glowAngle * 1.7), -1, 1, 0.08, 0.25);

    float baseRadius = 180;
    float pulseR = baseRadius + sin(pulseAngle * 0.7) * 15;

    // Single unified glow — no position offsets, no gaps
    for (int r = (int)pulseR; r > 0; r -= 5) {
      float t = (float) r / pulseR;  // 1 at edge, 0 at center

      // Colour: dominant at core, secondary bleeds in at edges
      color ringColor = lerpColor(dominant, secondary, breathe + (1 - t) * 0.12);
      // Core gets brighter (push toward white)
      if (t < 0.35) {
        float whiteT = map(t, 0, 0.35, 0.35, 0);
        ringColor = lerpColor(ringColor, color(255, 255, 255), whiteT);
      }

      // Alpha: bright core, fading edges with subtle noise variation
      float baseA = map(t, 0, 1, 75, 0);
      float noiseA = noise(r * 0.03 + glowAngle) * 8;  // subtle shimmer only
      float a = baseA + noiseA;

      fill(red(ringColor), green(ringColor), blue(ringColor), a);
      noStroke();
      ellipse(width/2, height/2, r, r);
    }

    // Nuance behind, main on top
    float gs = 1.0 + sin(pulseAngle) * 0.05;
    for (AuraShape s : nuances) s.display(gs);
    float mainGs = 1.0 + sin(pulseAngle) * 0.08;
    for (AuraShape s : shapes) s.display(mainGs);
  }
}
