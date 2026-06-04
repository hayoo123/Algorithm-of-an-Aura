// ============================================================
//  AuraShape.pde
//  Fully organic animated shape with:
//    - Per-particle noise rates (no two move alike)
//    - Orbit speed modulated by Perlin (never constant)
//    - Radial drift via slow lerp (no teleporting)
//    - Constant gentle drift so particles never freeze
//    - Per-particle breathe rhythm
//    - Smooth lifecycle fade with smoothstep
// ============================================================

class AuraShape {

  float x, y, baseSize, currentSize;
  int   shapeType;
  float baseMoveSpeed, moveSpeed, orbitAngle;
  float orbitRadius, baseOrbitRadius;
  color shapeColor;
  float shapeHue;       // cached hue for interaction checks
  float baseAlpha, alpha;
  float breatheAngle, breatheOffset, breatheRate;
  float noiseOffX, noiseOffY, noiseOffR, noiseOffSpd;
  float noiseRateX, noiseRateY, noiseRateR;
  float driftScale;
  float forceX, forceY; // accumulated interaction forces
  float velX, velY;     // velocity — builds from forces, carries momentum
  int   age, maxAge;

  AuraShape(float x, float y, float sz, int type,
            float spd, float angle, float radius, color c,
            float alpha, float driftScale, int maxAge, boolean fromCenter) {
    this.baseSize         = sz;
    this.currentSize      = sz;
    this.shapeType        = type;
    this.baseMoveSpeed    = spd;
    this.moveSpeed        = spd;
    this.orbitAngle       = angle;
    this.baseOrbitRadius  = radius;
    this.shapeColor       = c;
    this.baseAlpha        = alpha;
    this.alpha            = 0;
    this.driftScale       = driftScale;
    this.maxAge           = maxAge;

    if (fromCenter) {
      // Born at center — hidden inside the glow, will drift outward
      this.orbitRadius = random(10, 35);
      this.age         = 0;
      this.x           = width/2 + random(-10, 10);
      this.y           = height/2 + random(-10, 10);
    } else {
      // Initial batch — already established at orbit position
      this.orbitRadius = radius;
      this.age         = (int) random(maxAge);
      this.x           = x;
      this.y           = y;
    }

    // Per-particle randomised rates — no two particles move alike
    this.breatheOffset = random(TWO_PI);
    this.breatheAngle  = random(TWO_PI);
    this.breatheRate   = random(0.012, 0.032);  // each breathes differently
    this.noiseOffX     = random(10000);
    this.noiseOffY     = random(10000);
    this.noiseOffR     = random(10000);
    this.noiseOffSpd   = random(10000);
    this.noiseRateX    = random(0.0015, 0.004);
    this.noiseRateY    = random(0.0015, 0.004);
    this.noiseRateR    = random(0.0002, 0.0006);
    this.forceX        = 0;
    this.forceY        = 0;
    this.velX          = 0;
    this.velY          = 0;

    // Cache hue for interaction system
    float maxC = max(red(c), max(green(c), blue(c)));
    float minC = min(red(c), min(green(c), blue(c)));
    float delta = maxC - minC;
    this.shapeHue = 0;
    if (delta > 0.001) {
      if      (maxC == red(c))   shapeHue = 60 * (((green(c)-blue(c))/delta) % 6);
      else if (maxC == green(c)) shapeHue = 60 * (((blue(c)-red(c))/delta) + 2);
      else                       shapeHue = 60 * (((red(c)-green(c))/delta) + 4);
    }
    if (shapeHue < 0) shapeHue += 360;
  }

  void update() {
    age++;

    // Orbit speed modulated by Perlin — never perfectly constant
    // ±25% variation around base speed, slowly shifting
    float spdMod = map(noise(noiseOffSpd), 0, 1, 0.75, 1.25);
    noiseOffSpd += 0.0005;
    moveSpeed = baseMoveSpeed * spdMod;
    orbitAngle += moveSpeed;

    // Lateral drift: Perlin + slow constant drift so particles never freeze
    float drift = 3.0 * driftScale;
    float constantDriftX = sin(orbitAngle * 0.3 + breatheOffset) * 0.3;
    float constantDriftY = cos(orbitAngle * 0.2 + breatheOffset) * 0.3;
    float nx = map(noise(noiseOffX), 0, 1, -drift, drift) + constantDriftX;
    float ny = map(noise(noiseOffY), 0, 1, -drift, drift) + constantDriftY;
    noiseOffX += noiseRateX;
    noiseOffY += noiseRateY;

    // Radial drift — very slow lerp toward noise-driven target
    float radialRange = map(driftScale, 0.8, 5.0, 0.05, 0.40);
    float rNoise = map(noise(noiseOffR), 0, 1, -radialRange, radialRange);
    noiseOffR += noiseRateR;
    float targetRadius = baseOrbitRadius * (1.0 + rNoise);
    targetRadius = max(targetRadius, 20);
    orbitRadius = lerp(orbitRadius, targetRadius, 0.005);  // drift outward from center

    x = width/2  + cos(orbitAngle) * orbitRadius + nx;
    y = height/2 + sin(orbitAngle) * orbitRadius + ny;

    // Physics: forces accelerate velocity, velocity moves position
    // Velocity carries momentum — smooth acceleration and deceleration
    velX += forceX * 0.08;  // force → acceleration (scaled down for subtlety)
    velY += forceY * 0.08;
    velX *= 0.96;           // drag — velocity decays slowly, preserving momentum
    velY *= 0.96;
    x += velX;
    y += velY;
    forceX = 0;  // reset forces each frame (AuraSystem recomputes them)
    forceY = 0;

    // Per-particle breathe rhythm
    breatheAngle += breatheRate;

    // Smooth lifecycle
    int fadeInFrames = constrain((int)(maxAge * 0.3), 150, 250);  // 30% of life, min 2.5s max 4s
    int fadeOutStart = maxAge - constrain((int)(maxAge * 0.25), 90, 180);

    float lifeFade = 1.0;
    float lifeScale = 1.0;
    if (age < fadeInFrames) {
      float t = (float) age / fadeInFrames;
      // Cubic ease-in: stays nearly invisible, then slowly blooms
      lifeFade  = t * t * t;
      lifeScale = t * t;  // grows from 0 — emerges from nothing
    } else if (age > fadeOutStart) {
      float t = map(age, fadeOutStart, maxAge, 1, 0);
      lifeFade  = t * t * (3 - 2 * t);
      lifeScale = 0.5 + t * 0.5;
    }
    alpha       = baseAlpha * lifeFade;

    // Distance-based size: particles grow as they move away from center
    // Subtle at first (sqrt curve), never bigger than center glow
    float distFromCenter = dist(x, y, width/2, height/2);
    float maxDist = width * 0.45;
    float distT = constrain(distFromCenter / maxDist, 0, 1);
    float distScale = 0.15 + sqrt(distT) * 0.85;  // 15% at center → 100% at edge

    currentSize = baseSize * (1.0 + sin(breatheAngle + breatheOffset) * 0.2) * lifeScale * distScale;
    currentSize = min(currentSize, 99);  // never bigger than center glow
  }

  boolean isDead() {
    return age >= maxAge;
  }

  void display(float gs) {
    if (alpha < 1) return;

    float sz = currentSize * gs;
    float r  = red(shapeColor);
    float g  = green(shapeColor);
    float b  = blue(shapeColor);

    pushMatrix();
    translate(x, y);
    noStroke();

    // ── Backlight glow — always visibly bright ──
    float brightness = (r + g + b) / 3.0;
    float glowR = max(lerp(r, 255, 0.85), 180);
    float glowG = max(lerp(g, 255, 0.85), 180);
    float glowB = max(lerp(b, 255, 0.85), 180);
    float glowStrength = map(constrain(brightness, 0, 200), 0, 200, 0.7, 0.2);
    float lifeRatio = alpha / max(baseAlpha, 1);
    float glowAlpha    = glowStrength * 35 * lifeRatio * lifeRatio;  // squared: extra suppressed during fade
    float glowSize     = sz * 1.15;

    fill(glowR, glowG, glowB, glowAlpha * 0.3);
    ellipse(0, 0, glowSize * 1.25, glowSize * 1.25);
    fill(glowR, glowG, glowB, glowAlpha);
    ellipse(0, 0, glowSize, glowSize);

    switch (shapeType) {
      case 0: // soft cloud
        for (int layer = 5; layer >= 0; layer--) {
          float layerT = layer / 5.0;
          float layerSz = sz * (0.3 + layerT * 0.9);
          float layerA = alpha * map(layerT, 0, 1, 0.9, 0.08);
          float lnx = (noise(noiseOffX + layer * 0.5) - 0.5) * sz * 0.15;
          float lny = (noise(noiseOffY + layer * 0.5) - 0.5) * sz * 0.15;
          fill(r, g, b, layerA);
          ellipse(lnx, lny, layerSz, layerSz * (0.92 + noise(noiseOffX + layer) * 0.16));
        }
        break;

      case 1: // organic blob
        fill(r, g, b, alpha * 0.85);
        beginShape();
        for (int i = 0; i <= 12; i++) {
          float a  = TWO_PI / 12 * i + breatheAngle * 0.25;
          float nr = sz * (0.65 + noise(noiseOffX + i*0.35 + breatheAngle*0.04) * 0.7);
          curveVertex(cos(a)*nr, sin(a)*nr);
        }
        endShape(CLOSE);
        break;

      case 2: // star / spike
        fill(r, g, b, alpha * 0.9);
        int spikes = constrain(4 + (int)(sz/22), 4, 11);
        beginShape();
        for (int i = 0; i < spikes*2; i++) {
          float a  = TWO_PI / (spikes*2) * i + breatheAngle * 0.12;
          float sr = (i % 2 == 0) ? sz : sz * 0.32;
          vertex(cos(a)*sr, sin(a)*sr);
        }
        endShape(CLOSE);
        break;

      case 3: // organic ring
        noFill();
        strokeWeight(map(sz, 0, 110, 1, 4));
        stroke(r, g, b, alpha * 0.6);
        beginShape();
        for (int i = 0; i <= 24; i++) {
          float a = TWO_PI / 24 * i;
          float rr = sz * (0.9 + noise(noiseOffX + i * 0.3 + breatheAngle * 0.03) * 0.25);
          curveVertex(cos(a) * rr, sin(a) * rr);
        }
        endShape(CLOSE);
        noStroke();
        break;
    }

    popMatrix();
  }
}
